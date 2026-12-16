#!/usr/bin/env python3
"""Journal Keychain: stesso bundle, due processi su Simulator proprio già pronto.

Riusa ownership iOS e trasporto/cleanup dei processi esistenti. Nessuna risorsa
viene creata qui: prepare/cleanup del simulatore restano step dedicati del job.
"""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import signal
import tempfile
import time
import uuid


def module(name, filename):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(filename))
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


ANDROID = module('journal_android_contract', 'run-address-journal-android.py')
IOS = module('journal_ios_owner', 'run-task054-ios-owned.py')
Failure = ANDROID.Failure
INSTALL_ADMISSION_DEFINE = '--dart-define=CMC_IOS_NATIVE_INSTALL_ADMISSION=true'
INSTALL_ADMISSION_VERSION = 'ios-native-install-admission.v1'
APP_CONTAINER_ABSENT = (
    'An error was encountered processing the command (domain=NSPOSIXErrorDomain, code=2):\n'
    'The operation couldn’t be completed. No such file or directory\n'
    'No such file or directory'
)


def bundle_digest(bundle):
    digest = hashlib.sha256()
    for path in sorted(bundle.rglob('*')):
        relative = path.relative_to(bundle).as_posix().encode()
        if path.is_symlink():
            value = b'link:' + os.readlink(path).encode()
        elif path.is_file():
            value = hashlib.sha256(path.read_bytes()).digest()
        else:
            continue
        digest.update(relative + b'\0' + value + b'\0')
    return digest.hexdigest()


class IosJournalRunner(ANDROID.OWNED.AndroidVisualRunner):
    # La base fornisce esclusivamente command() e cleanup dei PGID propri;
    # execute/cleanup Android non sono mai chiamati.
    fixture_name = 'journal'

    def __init__(self, repository, owner_receipt, expected_device=None):
        super().__init__(repository)
        self.expected_device = expected_device
        self.owner = IOS.IosOwnedRunner(owner_receipt)
        # Anche l'inventory owner deve usare lo stesso handler/cleanup dei PGID.
        # Prepare e cleanup Simulator esterni conservano il proprio lifecycle.
        self.owner.command = self.owner_command
        self.output = self.repository / 'build/task054/ios-address-journal'
        self.run_id = str(uuid.uuid4())
        self.private = None
        self.owns_output = False
        self.private_cleanup_failed = False
        self.results = {}
        self.app = None
        self.data = None
        self.executable = None
        self.diagnostics = {}
        self.current_probe = None
        self.install_admission = False
        self.install_descriptor = None
        self.before_install_descriptor_sha = None
        self.phase_started_at = None

    def owner_command(self, arguments, timeout, capture=False, input_text=None):
        return self.command(arguments, timeout, capture=True, input_text=input_text)[1]

    def check_owner(self):
        previous = self.owner.record
        self.owner.load()
        record = self.owner.record
        if previous is not None and any(previous.get(key) != record.get(key)
               for key in ('device', 'nonce', 'readinessMethod')):
            raise Failure(self.phase, 2, 'identità della receipt iOS cambiata')
        self.install_admission = record.get('readinessMethod') == IOS.OWNED_NATIVE_INSTALL
        admitted = 'installOwnerDescriptor' in record if self.install_admission else record.get('ready')
        if not admitted or record.get('cleanup') != 'NOT_RUN' or record.get('processCleanupFailed'):
            raise Failure(self.phase, 2, 'receipt iOS non pronta')
        self.serial = record['device']
        if self.expected_device is not None and self.serial.lower() != self.expected_device.lower():
            raise Failure(self.phase, 2, 'UUID fixture diverso dal device proprio richiesto')
        if self.install_admission:
            self.install_descriptor = self.owner.native_install_descriptor(self.serial)
        else:
            self.owner.check_device(self.serial, ready=True, owned=True)

    def simctl(self, arguments, timeout=30, *, check=True):
        return self.command(['xcrun', 'simctl'] + arguments, timeout, check=check)

    def identity(self):
        _, app = self.simctl(['get_app_container', self.serial, ANDROID.PACKAGE, 'app'])
        _, data = self.simctl(['get_app_container', self.serial, ANDROID.PACKAGE, 'data'])
        app, data = Path(app).resolve(), Path(data).resolve()
        for container in (app, data):
            if not container.is_dir() or self.serial.lower() not in [p.lower() for p in container.parts]:
                raise Failure(self.phase, 1, 'container non appartenente al simulatore proprio')
        if self.install_admission:
            root = (Path.home() / 'Library/Developer/CoreSimulator/Devices').resolve()
            containers = root / self.serial / 'data/Containers'
            if (containers / 'Bundle/Application' not in app.parents or
                    containers / 'Data/Application' not in data.parents):
                raise Failure(self.phase, 1, 'container fuori dalla directory del simulatore attestato')
        info = plistlib.loads((app / 'Info.plist').read_bytes())
        executable = info.get('CFBundleExecutable', '')
        if info.get('CFBundleIdentifier') != ANDROID.PACKAGE or not re.fullmatch(r'[A-Za-z0-9_-]+', executable):
            raise Failure(self.phase, 1, 'bundle installato non valido')
        binary = app / executable
        if not binary.is_file() or self.install_admission and binary.is_symlink():
            raise Failure(self.phase, 1, 'binario installato assente')
        self.app, self.data, self.executable = app, data, binary
        return {'bundle_sha256': bundle_digest(app),
                'binary_sha256': hashlib.sha256(binary.read_bytes()).hexdigest(),
                'containers_sha256': hashlib.sha256(f'{app}\0{data}'.encode()).hexdigest()}

    def attest_pid(self, process_id):
        code, executable = self.command(['ps', '-p', str(process_id), '-o', 'comm='], 5, check=False)
        matches = code == 0 and bool(executable.strip()) and Path(executable.strip()).resolve() == self.executable
        probe = self.diagnostics.setdefault(self.current_probe or 'unscoped', {})
        probe.update(process_id=process_id, process_state='alive' if code == 0 else 'absent' if code == 1 else 'unknown',
                     executable_matches=matches)
        if not matches:
            raise Failure(self.phase, 1, 'PID non associato al binario installato proprio')

    def launch(self, phase):
        self.check_owner()
        self.current_probe = phase
        self.phase = f'{self.fixture_name}-{phase}-launch'
        stdout, stderr = [self.private / f'{phase}.{stream}' for stream in ('stdout', 'stderr')]
        for path in (stdout, stderr):
            path.touch(mode=0o600, exist_ok=False)
        _, launched = self.simctl(['launch', '--stdout=' + str(stdout), '--stderr=' + str(stderr),
            self.serial, ANDROID.PACKAGE, '--enable-dart-profiling',
            '--enable-checked-mode', '--verify-entry-points', '--disable-vm-service-publication'])
        match = re.fullmatch(re.escape(ANDROID.PACKAGE) + r': ([1-9][0-9]*)', launched)
        if match is None:
            raise Failure(self.phase, 1, 'launch non restituisce il PID atteso')
        process_id = int(match.group(1))
        self.attest_pid(process_id)
        self.phase_started_at = time.monotonic()
        return process_id, (stdout, stderr)

    def admit_installed_fixture(self, phase, process_id):
        if not self.install_admission:
            return
        self.phase = f'{self.fixture_name}-{phase}-install-admission'
        before = self.install_descriptor
        app_identity = self.results['app_identity']
        self.check_owner()
        self.attest_pid(process_id)
        proof = {
            'apiVersion': INSTALL_ADMISSION_VERSION, 'runId': self.run_id,
            'processId': process_id, 'device': self.serial,
        }
        deadline = self.phase_started_at + 15
        while time.monotonic() < deadline:
            try:
                self.write_install_admission(process_id, proof, deadline)
            except FileNotFoundError:
                time.sleep(min(0.1, max(0, deadline - time.monotonic())))
                continue
            self.attest_pid(process_id)
            self.results.setdefault('app_install_admission', {})[phase] = {
                **proof, 'package': ANDROID.PACKAGE, 'installExitCode': 0,
                'services': 'PASS', 'descriptorBeforeInstallSha256': self.before_install_descriptor_sha,
                'descriptorBeforeLaunchSha256': before['fileSha256'],
                'descriptorBeforeAckSha256': self.install_descriptor['fileSha256'],
                **app_identity,
            }
            return
        raise Failure(self.phase, 124, 'nessuna attesa di ammissione dal container nativo')

    def write_install_admission(self, process_id, proof, deadline):
        flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
        directories = []
        filename = f'{process_id}.json'
        pending = f'{filename}.pending'
        try:
            directories.append(os.open(self.data, flags))
            for name in ('Library', 'Application Support', 'task054-ios-admission-' + self.run_id):
                directories.append(os.open(name, flags, dir_fd=directories[-1]))
            if any(os.fstat(fd).st_uid != os.geteuid() for fd in directories):
                raise Failure(self.phase, 2, 'directory di ammissione non propria')
            directory = directories[-1]
            descriptor = os.open(pending, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                                 0o600, dir_fd=directory)
            try:
                with os.fdopen(descriptor, 'w') as stream:
                    json.dump(proof, stream)
                    stream.flush()
                    os.fsync(stream.fileno())
                self.attest_pid(process_id)
                if time.monotonic() >= deadline:
                    raise Failure(self.phase, 124, 'budget ammissione esaurito prima del rilascio')
                os.link(pending, filename, src_dir_fd=directory, dst_dir_fd=directory,
                        follow_symlinks=False)
            finally:
                os.unlink(pending, dir_fd=directory)
        finally:
            for directory in reversed(directories):
                os.close(directory)

    def log_metadata(self, logs):
        payloads = []
        sizes = []
        for path in logs:
            sizes.append(path.stat().st_size)
            with path.open('rb') as stream:
                payloads.append(stream.read(256 * 1024))
        text = b'\n'.join(payloads).decode(errors='replace')
        uris = set(re.findall(r'http://127\.0\.0\.1:[0-9]+/[A-Za-z0-9_=-]*/', text))
        probe = self.diagnostics.setdefault(self.current_probe or 'unscoped', {})
        probe.update(stdout_bytes=sizes[0], stderr_bytes=sizes[1],
            vm_uri='found' if len(uris) == 1 else 'ambiguous' if uris else 'not_found',
            stderr_markers=[marker for marker in ('PlatformException', 'MissingPluginException',
                'Unhandled Exception', 'EXC_BAD_ACCESS', 'SIGABRT', 'SIGSEGV') if marker in text],
            crash_cause='NOT_CONFIRMED')
        return uris

    def service_uri(self, process_id, logs):
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline:
            uris = self.log_metadata(logs)
            self.attest_pid(process_id)
            if len(uris) == 1:
                return uris.pop()
            if len(uris) > 1:
                raise Failure(self.phase, 1, 'URI VM ambigua')
            time.sleep(0.1)
        raise Failure(self.phase, 124, 'URI VM propria non disponibile entro 30s')

    def drive(self, phase, process_id, seed_pid, logs):
        self.phase = 'journal-' + phase
        uri = self.service_uri(process_id, logs)
        receipt = self.output / (phase + '.json')
        self.environment['CMC_ADDRESS_JOURNAL_RECEIPT'] = str(receipt)
        # command non stampa argv; check=False evita log della VM anche in failure.
        code, _ = self.command(['flutter', 'drive', '--no-pub', '--use-existing-app=' + uri,
            '--keep-app-running', '-d', self.serial, '--driver=test_driver/address_creation_journal.dart',
            '--target=' + ANDROID.TARGET], 150, check=False)
        if code:
            try:
                self.log_metadata(logs)
            except OSError:
                self.diagnostics.setdefault(phase, {})['log_metadata'] = 'unavailable'
            raise Failure(self.phase, code if code > 0 else 128 - code, 'driver journal fallito')
        data = json.loads(receipt.read_text())
        self.results[phase] = ANDROID.validate_receipt(data, phase, self.run_id, process_id, seed_pid)
        self.attest_pid(process_id)

    def terminate_fixture(self, process_id):
        self.check_owner()
        self.attest_pid(process_id)
        # Comando documentato limitato a bundle + UDID attestati, mai kill PID grezzo.
        self.simctl(['terminate', self.serial, ANDROID.PACKAGE])
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            code, state = self.command(['ps', '-p', str(process_id), '-o', 'stat='], 5, check=False)
            if code == 1 and not state or code == 0 and state.startswith('Z'):
                return
            if code not in (0, 1):
                raise Failure(self.phase, 1, 'stato PID non verificabile')
            time.sleep(0.1)
        raise Failure(self.phase, 124, 'processo fixture ancora attivo')

    def stop_seed(self, process_id):
        self.phase = 'journal-seed-terminate'
        self.terminate_fixture(process_id)
        self.results['seed_terminated'] = 'PASS'

    def require_fixture_absent(self):
        if self.install_admission:
            code, output = self.simctl(['get_app_container', self.serial, ANDROID.PACKAGE, 'app'],
                                       check=False)
            if code == 0:
                raise Failure(self.phase, 1, 'package già presente; nessuna reinstallazione')
            if code != 2 or output != APP_CONTAINER_ABSENT:
                raise Failure(self.phase, 1, 'assenza del package non dimostrata')
            return
        _, inventory = self.simctl(['listapps', self.serial])
        _, converted = self.command(['plutil', '-convert', 'json', '-o', '-', '--', '-'],
            15, input_text=inventory)
        apps = json.loads(converted)
        if not isinstance(apps, dict):
            raise Failure(self.phase, 1, 'inventario app non valido')
        if ANDROID.PACKAGE in apps:
            raise Failure(self.phase, 1, 'package già presente; nessuna reinstallazione')

    def install_fixture(self, app):
        self.require_fixture_absent()
        if self.install_admission:
            self.check_owner()
            self.before_install_descriptor_sha = self.install_descriptor['fileSha256']
        self.simctl(['install', self.serial, str(app)], 60)

    def execute(self):
        self.check_owner()
        _, self.revision = self.command(['git', 'rev-parse', 'HEAD'], 15)
        if not re.fullmatch(r'[0-9a-f]{40}', self.revision):
            raise Failure(self.phase, 2, 'revision non verificabile')
        if self.output.exists():
            raise Failure(self.phase, 2, 'output già presente; nessuna sovrascrittura')
        self.output.mkdir(parents=True)
        self.owns_output = True
        self.private = Path(tempfile.mkdtemp(prefix='cmc-ios-journal-', dir=self.environment.get('RUNNER_TEMP')))
        self.phase = 'journal-build'
        admission = [INSTALL_ADMISSION_DEFINE] if self.install_admission else []
        self.command(['flutter', 'build', 'ios', '--simulator', '--debug', '--no-pub',
            '--target=' + ANDROID.TARGET, '--dart-define=ADDRESS_JOURNAL_RUN_ID=' + self.run_id,
            '--dart-define=ADDRESS_JOURNAL_IOS_SIMULATOR=true', *admission], 600)
        app = self.repository / 'build/ios/iphonesimulator/Runner.app'
        self.phase = 'journal-install-once'
        if self.install_admission:
            self.check_owner()
        self.install_fixture(app)
        identity = self.identity()
        if identity['bundle_sha256'] != bundle_digest(app):
            raise Failure(self.phase, 1, 'bundle installato diverso dalla build')
        self.results['app_identity'] = identity
        seed, logs = self.launch('seed')
        self.admit_installed_fixture('seed', seed)
        self.drive('seed', seed, seed, logs)
        self.stop_seed(seed)
        if self.identity() != identity:
            raise Failure(self.phase, 1, 'bundle/container variati dopo terminate')
        recover, logs = self.launch('recover')
        if recover == seed:
            raise Failure(self.phase, 1, 'PID riutilizzato; restart non attestabile')
        self.admit_installed_fixture('recover', recover)
        self.drive('recover', recover, seed, logs)
        if self.identity() != identity:
            raise Failure(self.phase, 1, 'bundle/container variati durante recover')
        self.results['same_bundle_and_containers'] = 'PASS'
        self.phase = 'journal-complete'

    def run(self):
        code, failed_phase, failure_reason = 0, None, None
        try:
            self.execute()
        except (Failure, IOS.Failure, OSError, ValueError, KeyError) as error:
            code = error.code if isinstance(error, (Failure, IOS.Failure)) else 1
            failed_phase = self.phase
            failure_reason = str(error) if isinstance(error, (Failure, IOS.Failure)) else type(error).__name__
            print(f'FAIL: {self.phase} {type(error).__name__}', flush=True)
        finally:
            try:
                if self.private is not None:
                    for phase in ('seed', 'recover'):
                        logs = [self.private / f'{phase}.{stream}' for stream in ('stdout', 'stderr')]
                        if all(path.is_file() for path in logs):
                            self.current_probe = phase
                            self.log_metadata(logs)
            except OSError:
                self.diagnostics['log_metadata'] = 'unavailable'
            try:
                if self.private is not None:
                    shutil.rmtree(self.private)
            except OSError:
                self.private_cleanup_failed = True
            if (self.cleanup_failed or self.owner.process_cleanup_failed) and self.owner.record is not None:
                self.owner.process_cleanup_failed = True
                try:
                    self.owner.persist()
                except OSError:
                    self.cleanup_failed = True
        code = code or (1 if self.cleanup_failed or self.owner.process_cleanup_failed or self.private_cleanup_failed else 0)
        if not code and self.results.get('same_bundle_and_containers') != 'PASS':
            code, failed_phase = 1, 'journal-incomplete'
        # Ownership Simulator resta al workflow, che esegue cleanup anche in FAIL.
        if self.owns_output:
            receipt = self.output / 'runner.json'
            if receipt.exists():
                return code or 1
            receipt.write_text(json.dumps({'schemaVersion': 1, 'revision': self.revision,
                'evidence_level': 'native_ios_simulator_fixture', 'run_id': self.run_id,
                'exit_code': code, 'failed_phase': failed_phase, 'backend': 'NOT_RUN',
                'failure_reason': failure_reason, 'diagnostics': self.diagnostics,
                'restart': 'PASS' if not code else 'FAIL' if 'seed' in self.results else 'NOT_RUN',
                'private_log_cleanup': 'FAIL' if self.private_cleanup_failed else 'PASS',
                'process_cleanup': 'FAIL' if self.cleanup_failed or self.owner.process_cleanup_failed else 'PASS',
                'simulator_cleanup': 'NOT_RUN', 'simulator_cleanup_reason': 'separate_owned_cleanup_receipt',
                'termination': 'simctl_terminate', 'results': self.results}, indent=2) + '\n')
        return code


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--owner-receipt', required=True)
    options = parser.parse_args()
    signal.signal(signal.SIGTERM, ANDROID.OWNED.interrupted)
    signal.signal(signal.SIGINT, ANDROID.OWNED.interrupted)
    raise SystemExit(IosJournalRunner(Path(__file__).resolve().parent.parent, options.owner_receipt).run())
