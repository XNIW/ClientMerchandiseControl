"""Native iOS app-shell test and the bounded terminal file contract."""

import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import stat
import tempfile
import time
import uuid


API_VERSION = 'app-shell-smoke-native-ios.v1'
PACKAGE = 'com.xniw.clientmerchandisecontrol'
TARGET = 'integration_test/app_shell_smoke_native_ios_test.dart'
CHECKS = frozenset({
    'coldLaunch', 'navigation', 'backAndTabState', 'lightDark', 'textScale200',
    'portraitLandscape', 'semantics', 'developmentNetworkingDisabled',
    'noFakeCommercialData', 'processAlive',
})


class SmokeFailure(Exception):
    def __init__(self, reason, code=1):
        super().__init__(reason)
        self.code = code


def read_receipt(path, container):
    resolved = path.resolve(strict=True)
    if resolved != path or container not in resolved.parents:
        raise ValueError('ricevuta fuori dal container proprio')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, 'rb') as raw:
        details = os.fstat(raw.fileno())
        if not stat.S_ISREG(details.st_mode) or not 0 < details.st_size <= 4096:
            raise ValueError('ricevuta non regolare o oltre il limite')
        data = raw.read(4097)
        if len(data) != details.st_size:
            raise ValueError('ricevuta cambiata durante la lettura')
        return json.loads(data)


def validate_receipt(receipt, phase, run_id, process_id):
    identity = dict(apiVersion=API_VERSION, phase=phase, runId=run_id,
                    processId=process_id)
    if (not isinstance(receipt, dict) or type(receipt.get('processId')) is not int or
            any(receipt.get(key) != value for key, value in identity.items())):
        raise ValueError('identità della ricevuta nativa non valida')
    if phase == 'engine' and receipt == dict(identity, status='PASS'):
        return receipt
    checks = receipt.get('checks')
    gate = receipt.get('gateMask')
    if (phase == 'terminal' and type(gate) is int and gate == 0 and
            isinstance(checks, dict) and checks.keys() == CHECKS and
            all(value == 'PASS' for value in checks.values()) and
            receipt == dict(identity, status='PASS', gateMask=0, checks=checks)):
        return receipt
    if (phase == 'terminal' and type(gate) is int and 0 < gate <= 31 and
            receipt == dict(identity, status='FAIL', gateMask=gate)):
        raise SmokeFailure(f'fixture nativa FAIL (gateMask={gate})')
    raise ValueError('ricevuta nativa incompleta o non qualificata')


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


def run_native_smoke(command, require_owner, device):
    deadline = time.monotonic() + 900
    run_id = str(uuid.uuid4())
    output = Path('build/task054/ios-shell-smoke') / run_id
    output.mkdir(parents=True, mode=0o700)
    receipt = {'schemaVersion': 1, 'device': device, 'run_id': run_id,
               'transport': 'owned_app_support_terminal_sdk', 'simulator_cleanup': 'NOT_RUN',
               'exit_code': 1, 'failed_phase': 'smoke-owner', 'results': {}}
    results = receipt['results']

    def budget(timeout):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise SmokeFailure('budget globale smoke esaurito', 124)
        return min(timeout, remaining)

    def run(args, timeout=30, **options):
        return command(args, budget(timeout), **options)

    def simctl(action, *args, timeout=30, **options):
        return run(['xcrun', 'simctl', action, device, *args], timeout, **options)

    def require_absent():
        registry = simctl('listapps', capture=True)
        apps = json.loads(run(['plutil', '-convert', 'json', '-o', '-', '--', '-'],
                              15, capture=True, input_text=registry))
        if not isinstance(apps, dict) or PACKAGE in apps:
            raise SmokeFailure('registro app non valido o bundle già installato')

    def identity():
        app = Path(simctl('get_app_container', PACKAGE, 'app', capture=True)).resolve(strict=True)
        data = Path(simctl('get_app_container', PACKAGE, 'data', capture=True)).resolve(strict=True)
        if any(not path.is_dir() or device.lower() not in [part.lower() for part in path.parts]
               for path in (app, data)):
            raise SmokeFailure('container non appartiene al simulatore proprio')
        info = plistlib.loads((app / 'Info.plist').read_bytes())
        executable = info.get('CFBundleExecutable', '')
        if (info.get('CFBundleIdentifier') != PACKAGE or
                not re.fullmatch(r'[A-Za-z0-9_-]+', executable) or not (app / executable).is_file()):
            raise SmokeFailure('eseguibile del bundle installato non valido')
        return app, data, app / executable

    def attest_pid(pid, executable):
        outcome = run(['ps', '-p', str(pid), '-o', 'comm='], 5, capture=True)
        if not outcome or Path(outcome).resolve() != executable:
            raise SmokeFailure('PID non associato al binario installato proprio')

    try:
        require_owner(budget(30))
        revision = run(['git', 'rev-parse', 'HEAD'], 15, capture=True)
        if not re.fullmatch(r'[0-9a-f]{40}', revision):
            raise SmokeFailure('revision non verificabile')
        receipt['revision'] = revision
        receipt['failed_phase'] = 'smoke-build'
        run(['flutter', 'build', 'ios', '--simulator', '--debug', '--no-pub',
             '--target=' + TARGET, '--dart-define=CMC_NATIVE_SMOKE_RUN_ID=' + run_id], 600)
        built = Path('build/ios/iphonesimulator/Runner.app')
        receipt['failed_phase'] = 'smoke-install'
        require_owner(budget(30))
        require_absent()
        simctl('install', str(built), timeout=60)
        app, data, executable = identity()
        digest = bundle_digest(built)
        if bundle_digest(app) != digest:
            raise SmokeFailure('bundle installato diverso dalla build smoke')
        results['app_identity'] = {'bundle_sha256': digest,
            'binary_sha256': hashlib.sha256(executable.read_bytes()).hexdigest(),
            'containers_sha256': hashlib.sha256(f'{app}\0{data}'.encode()).hexdigest()}
        receipt['failed_phase'] = 'smoke-launch'
        with tempfile.TemporaryDirectory(prefix='cmc-native-shell-smoke-') as scratch:
            launched = run(['xcrun', 'simctl', 'launch',
                f'--stdout={scratch}/app.stdout', f'--stderr={scratch}/app.stderr', device, PACKAGE,
                '--enable-dart-profiling', '--enable-checked-mode', '--verify-entry-points',
                '--disable-vm-service-publication'], capture=True)
            match = re.fullmatch(re.escape(PACKAGE) + r': ([1-9][0-9]*)', launched)
            if match is None:
                raise SmokeFailure('launch non ha restituito un PID proprio')
            pid = int(match.group(1))
            for phase, timeout in (('engine', 30), ('terminal', 150)):
                receipt['failed_phase'] = 'smoke-' + phase
                limit = time.monotonic() + budget(timeout)
                path = data / 'Library' / 'Application Support' / (
                    'task054-ios-smoke-' + run_id) / (phase + '.json')
                while time.monotonic() < limit:
                    attest_pid(pid, executable)
                    try:
                        observation = read_receipt(path, data)
                    except FileNotFoundError:
                        time.sleep(min(0.25, max(0, limit - time.monotonic())))
                        continue
                    results[phase] = validate_receipt(observation, phase, run_id, pid)
                    attest_pid(pid, executable)
                    break
                else:
                    raise SmokeFailure('ricevuta nativa assente entro il budget', 124)
        receipt['failed_phase'] = 'smoke-terminate'
        if identity() != (app, data, executable) or bundle_digest(app) != digest:
            raise SmokeFailure('bundle o container cambiato durante smoke')
        require_owner(budget(30))
        attest_pid(pid, executable)
        simctl('terminate', PACKAGE)
        limit = time.monotonic() + budget(10)
        while time.monotonic() < limit:
            code, state = run(['ps', '-p', str(pid), '-o', 'stat='], 5,
                              capture=True, check=False)
            if (code == 1 and not state) or (code == 0 and state.startswith('Z')):
                break
            if code != 0:
                raise SmokeFailure('stato PID dopo terminate non verificabile')
            time.sleep(0.1)
        else:
            raise SmokeFailure('processo fixture ancora attivo dopo terminate', 124)
        results['app_process_terminated'] = 'PASS'
        receipt['failed_phase'] = 'smoke-uninstall'
        simctl('uninstall', PACKAGE)
        require_absent()
        results['package_removed'] = 'PASS'
        receipt.update(exit_code=0, failed_phase=None)
    except (OSError, ValueError, SmokeFailure, SystemExit) as error:
        receipt['exit_code'] = getattr(error, 'code', 1)
        receipt['failure_type'] = type(error).__name__
        raise
    finally:
        with (output / 'runner.json').open('x') as stream:
            json.dump(receipt, stream, indent=2)
            stream.write('\n')
