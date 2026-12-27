#!/usr/bin/env python3
"""CI Linux/KVM: AVD proprio, superfici produzione con repository sintetici.

CLI verificata: developer.android.com/tools/{sdkmanager,avdmanager,variables}
e developer.android.com/studio/run/emulator-{commandline,acceleration}.
Nessuna prova backend autenticato o su device fisico deriva da questo runner.
"""
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import socket
import subprocess
import tarfile
import tempfile
import time
import uuid


VISUAL_PACKAGE = 'com.xniw.clientmerchandisecontrol'
VM_LINE = re.compile(r'The Dart VM service is listening on '
    r'http://127\.0\.0\.1:([1-9][0-9]{0,4})/([A-Za-z0-9_-]{4,128}={0,2})/')


class Failure(Exception):
    def __init__(self, phase, code, reason):
        super().__init__(f'{phase}: {reason}')
        self.phase = phase
        self.code = code


def validate_visual_manifest(manifest):
    expected = {}
    for index, frame in enumerate(manifest, start=1):
        if (not isinstance(frame, dict) or set(frame) != {'screenshotName', 'byteLength', 'sha256'}
                or not isinstance(frame['screenshotName'], str)
                or not re.fullmatch(rf'{index:02d}-[a-zA-Z0-9-]+', frame['screenshotName'])
                or type(frame['byteLength']) is not int or frame['byteLength'] <= 8
                or not isinstance(frame['sha256'], str)
                or not re.fullmatch(r'[0-9a-f]{64}', frame['sha256'])):
            raise Failure('capture-completeness', 1, 'voce manifest Flutter non valida')
        expected[frame['screenshotName'] + '.png'] = frame
    return expected


def stage_visual_frames(archive, expected, directory):
    """Verifica il corpus Flutter dall'APK installato prima di pubblicarlo."""
    try:
        with tarfile.open(archive, 'r:') as frames:
            for entry in frames:
                if entry.name == '.' and entry.isdir():
                    continue
                name = entry.name.removeprefix('./')
                frame = expected.pop(name, None)
                if not entry.isfile() or frame is None or entry.size != frame['byteLength']:
                    raise Failure('capture-completeness', 1, 'voce archivio Flutter inattesa')
                with frames.extractfile(entry) as incoming, (directory / name).open('xb') as output:
                    signature = incoming.read(8)
                    if signature != b'\x89PNG\r\n\x1a\n':
                        raise Failure('capture-completeness', 1, 'firma PNG Flutter non valida')
                    digest = hashlib.sha256(signature)
                    output.write(signature)
                    for chunk in iter(lambda: incoming.read(64 * 1024), b''):
                        digest.update(chunk)
                        output.write(chunk)
                if digest.hexdigest() != frame['sha256']:
                    raise Failure('capture-completeness', 1, 'SHA PNG Flutter non corrispondente')
    except (tarfile.TarError, EOFError) as error:
        raise Failure('capture-completeness', 1, 'archivio Flutter incompleto') from error
    if expected:
        raise Failure('capture-completeness', 1, 'frame Flutter mancanti')


def owned_group_has_live_members(group):
    """Legge solo PGID/stato, senza nomi, argomenti o identificatori applicativi."""
    try:
        snapshot = subprocess.run(['ps', '-A', '-o', 'pgid=', '-o', 'stat='],
            capture_output=True, text=True, timeout=2, check=False)
    except subprocess.TimeoutExpired as error:
        raise Failure('cleanup-process', 1, 'timeout probe gruppo proprio') from error
    if snapshot.returncode:
        raise Failure('cleanup-process', 1, 'stato del gruppo proprio non verificabile')
    live = False
    for line in snapshot.stdout.splitlines():
        fields = line.split()
        if len(fields) != 2 or not fields[0].isdigit():
            raise Failure('cleanup-process', 1, 'snapshot gruppi non verificabile')
        if int(fields[0]) == group and not fields[1].startswith('Z'):
            live = True
    return live


def _stop_owned_group(process, term_grace):
    """Verifica l'intero PGID proprio; leader uscito non implica gruppo fermo."""
    if getattr(process, '_cmc_owned_group_drained', False) is True:
        process.wait(timeout=1)
        return
    probe_error = None
    for sig in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(process.pid, sig)
        except ProcessLookupError:
            process._cmc_owned_group_drained = True
            process.wait(timeout=1)
            if probe_error is not None:
                raise probe_error
            return
        deadline = time.monotonic() + (term_grace if sig == signal.SIGTERM else 5)
        while True:
            try:
                live = owned_group_has_live_members(process.pid)
            except (OSError, Failure) as error:
                probe_error = probe_error or error
                if sig == signal.SIGTERM:
                    # La probe fallita non autorizza PASS e non salta il KILL.
                    break
                # Fallback limitato al PGID allocato: signal0 verifica soltanto
                # l'esistenza. Anche se scompare, la prima probe resta FAIL.
                try:
                    os.killpg(process.pid, 0)
                except ProcessLookupError:
                    process._cmc_owned_group_drained = True
                    process.wait(timeout=1)
                    raise probe_error
                except OSError:
                    break
                live = True
            if not live:
                # Gli zombie non eseguono codice; reap del leader solo a quiescenza.
                process._cmc_owned_group_drained = True
                process.wait(timeout=1)
                if probe_error is not None:
                    raise probe_error
                return
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                break
            time.sleep(min(0.05, remaining))
        # Nessun segnale tardivo dopo avere osservato un gruppo vuoto/quiescente.
    if probe_error is not None:
        # Il reap è indipendente dalla lettura ps, anche quando il gruppo non è
        # verificabile. Nessun ulteriore segnale dopo il KILL già tentato.
        try:
            process.wait(timeout=1)
        except (OSError, subprocess.TimeoutExpired):
            pass
        raise probe_error
    raise Failure('cleanup-process', 1, 'gruppo proprio non terminato')


def finish_owned_cleanup_after_error(process, error, *, term_grace=5, handlers=None):
    """Fallback del lifecycle caller se il primo handler interrompe l'ingresso.

    Gli handler CLI ignorano già i segnali successivi al primo. L'eccezione è
    conservata, ma il gruppo proprio viene drenato prima di propagarla.
    """
    signals = (signal.SIGTERM, signal.SIGINT)
    handlers = handlers or {signum: signal.getsignal(signum) for signum in signals}
    interrupted = (getattr(error, 'phase', None) == 'signal' or
                   isinstance(error, (SystemExit, KeyboardInterrupt)))
    for signum in signals:
        signal.signal(signum, signal.SIG_IGN)
    cleanup_error = None
    try:
        # Un segnale dopo una quiescenza già osservata non autorizza un altro
        # TERM/KILL sul valore numerico del PGID che potrebbe essere riutilizzato.
        if getattr(process, '_cmc_owned_group_drained', False) is not True:
            _stop_owned_group(process, term_grace)
    except BaseException as failure:
        cleanup_error = failure
    finally:
        for signum in signals:
            signal.signal(signum, signal.SIG_IGN if interrupted else handlers[signum])
    error.owned_cleanup_quiescent = cleanup_error is None and interrupted
    error.owned_cleanup_error = cleanup_error or (None if interrupted else error)
    return error


def stop_owned_process(process, *, term_grace=5):
    """Drena il gruppo anche se TERM/INT arriva durante il primo cleanup.

    Il primo segnale è differito fino alla quiescenza; il caller conserva il
    proprio tipo di failure e un errore primario già presente. Solo questa fase
    temporanea cambia gli handler del processo che possiede il gruppo.
    """
    signals = (signal.SIGTERM, signal.SIGINT)
    handlers = {signum: signal.getsignal(signum) for signum in signals}
    received = []

    def remember(signum, frame):
        if not received:
            received.append((signum, frame))

    previous_mask = None
    setup_error = None
    try:
        # Legge la mask senza cambiarla prima del vero block: anche un handler
        # dopo il block ma prima del suo return conserva lo stato da ripristinare.
        previous_mask = signal.pthread_sigmask(signal.SIG_BLOCK, [])
        signal.pthread_sigmask(signal.SIG_BLOCK, signals)
        for signum, handler in handlers.items():
            if handler != signal.SIG_IGN:
                signal.signal(signum, remember)
    except BaseException as error:
        # Include il primo SIG_BLOCK: il segnale può arrivare prima che esso
        # diventi effettivo. Il finally caller resta responsabile del gruppo.
        setup_error = error
    finally:
        if previous_mask is not None:
            signal.pthread_sigmask(signal.SIG_SETMASK, previous_mask)
    if setup_error is not None:
        raise finish_owned_cleanup_after_error(process, setup_error,
            term_grace=term_grace, handlers=handlers)
    cleanup_error = None
    try:
        _stop_owned_group(process, term_grace)
    except BaseException as error:
        cleanup_error = error
    finally:
        # Il primo handler CLI ignora ulteriori segnali. Evita che un secondo
        # segnale prevalga nella finestra fra restore e dispatch del primo.
        try:
            previous_mask = signal.pthread_sigmask(signal.SIG_BLOCK, signals)
            try:
                for signum in signals:
                    signal.signal(signum, signal.SIG_IGN if received else handlers[signum])
            finally:
                signal.pthread_sigmask(signal.SIG_SETMASK, previous_mask)
        except BaseException as error:
            error.owned_cleanup_quiescent = cleanup_error is None
            error.owned_cleanup_error = cleanup_error
            raise
    if received:
        signum, frame = received[0]
        try:
            original = handlers[signum]
            if callable(original):
                original(signum, frame)
            else:
                raise Failure('signal', 128 + signum, 'interrotto dopo cleanup proprio')
        except BaseException as error:
            error.owned_cleanup_quiescent = cleanup_error is None
            error.owned_cleanup_error = cleanup_error
            raise
    if cleanup_error is not None:
        cleanup_error.owned_cleanup_quiescent = False
        cleanup_error.owned_cleanup_error = cleanup_error
        raise cleanup_error


class AndroidVisualRunner:
    def __init__(self, repository):
        self.repository = Path(repository)
        self.environment = dict(os.environ)
        self.owned_directory = None
        self.emulator = None
        self.avd_name = 'cmc-task054-' + uuid.uuid4().hex
        self.serial = None
        self.phase = 'preflight'
        self.log = None
        self.avdmanager = None
        self.cleanup_failed = False
        self.revision = None
        self.capture_count = 0
        self.declared_capture_count = 0
        self.capture_manifest = None
        self.capture_archive = None
        self.capture_archive_attempts = []
        self.fixture_apk = None
        self.fixture_apk_sha256 = None
        self.installed_fixture = None
        self.build_before_emulator = False
        self.startup_diagnostics = None
        self.visual_forward = None
        self.visual_forward_attempt = None
        self.visual_vm_pid = None
        self.application_tests = None
        self.os_capture_count = 0

    def command(self, arguments, timeout, *, input_text=None, capture=True,
                check=True, stdout_file=None, stderr_file=None):
        child = subprocess.Popen(arguments, cwd=self.repository,
            env=self.environment, start_new_session=True, text=True,
            stdin=subprocess.PIPE if input_text is not None else subprocess.DEVNULL,
            stdout=subprocess.PIPE if capture else stdout_file,
            stderr=subprocess.STDOUT if capture else stderr_file)
        primary_failure = None
        try:
            output, _ = child.communicate(input=input_text, timeout=timeout)
            if check and child.returncode:
                if output:
                    print(output, flush=True)
                code = child.returncode if child.returncode > 0 else 128 - child.returncode
                raise Failure(self.phase, code, 'comando fallito')
        except subprocess.TimeoutExpired:
            primary_failure = Failure(self.phase, 124, f'timeout {timeout}s')
        except BaseException as error:
            primary_failure = error
        finally:
            try:
                self.stop_command(child)
            except BaseException as error:
                if getattr(error, 'owned_cleanup_quiescent', None) is None:
                    # Il primo handler può interrompere il wrapper prima che il
                    # suo try sia entrato: il lifecycle conserva ancora child.
                    error = finish_owned_cleanup_after_error(child, error,
                        term_grace=30 if self.phase == 'native-fixture-capture' else 5)
                    if not error.owned_cleanup_quiescent:
                        self.cleanup_failed = True
                if primary_failure is None:
                    # Anche check=False deve conservare un exit nonzero già
                    # osservato, fermando la lane se il cleanup è interrotto.
                    primary_failure = (Failure(self.phase,
                        child.returncode if child.returncode > 0 else 128 - child.returncode,
                        'exit primario prima del cleanup') if child.returncode else error)
        if primary_failure is not None:
            raise primary_failure
        return child.returncode, (output or '').strip()

    def stop_command(self, child):
        try:
            # Il processo visuale deve poter drenare Flutter e il bridge OS prima
            # del KILL esterno. È grace di cleanup, non timeout build/test.
            stop_owned_process(child,
                term_grace=30 if self.phase == 'native-fixture-capture' else 5)
        except BaseException as error:
            if getattr(error, 'owned_cleanup_quiescent', None) is None:
                # Copre anche un primo segnale prima del corpo del helper.
                error = finish_owned_cleanup_after_error(child, error,
                    term_grace=30 if self.phase == 'native-fixture-capture' else 5)
            if not getattr(error, 'owned_cleanup_quiescent', False):
                self.cleanup_failed = True
                print(f'FAIL: cleanup command {type(error).__name__}', flush=True)
            if isinstance(error, Failure) and error.phase == 'signal':
                raise error
            if isinstance(error, (SystemExit, KeyboardInterrupt)):
                raise error
            failure = Failure('cleanup-process', 1, 'cleanup command non verificato')
            failure.owned_cleanup_quiescent = False
            failure.owned_cleanup_error = error
            raise failure from None

    def wait_ready(self, phase, seconds, arguments, expected):
        self.phase = phase
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            emulator_code = self.emulator.poll()
            if emulator_code is not None:
                raise Failure(phase, emulator_code or 1, 'emulatore terminato')
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                break
            code, output = self.command(arguments, min(10, remaining), check=False)
            if code == 0 and expected(output):
                print(f'PASS: {phase}', flush=True)
                return
            # Polling di readiness; nessuna ripetizione di build o test falliti.
            time.sleep(min(1, max(0, deadline - time.monotonic())))
        raise Failure(phase, 124, f'readiness non raggiunta entro {seconds}s')

    def free_console_port(self):
        # Un bind su entrambe le porte evita di scegliere un device già attivo.
        for port in range(5554, 5682, 2):
            with socket.socket() as console, socket.socket() as bridge:
                try:
                    console.bind(('127.0.0.1', port))
                    bridge.bind(('127.0.0.1', port + 1))
                except OSError:
                    continue
                return port
        raise Failure('preflight', 2, 'nessuna coppia di porte libera')

    def prepare_output(self):
        visual_output = self.repository / 'build/task054/visual'
        driver_receipt = visual_output.parent / 'android-visual-driver.json'
        if visual_output.exists() and any(visual_output.iterdir()):
            raise Failure(self.phase, 2, 'directory capture non vuota; nessuna cancellazione')
        if driver_receipt.exists() or driver_receipt.is_symlink():
            raise Failure(self.phase, 2, 'ricevuta driver precedente; nessuna sovrascrittura')
        os_output = visual_output.parent / 'os-visual'
        if os_output.exists() and any(os_output.iterdir()):
            raise Failure(self.phase, 2, 'directory catture OS non vuota; nessuna cancellazione')
        self.environment['CMC_VISUAL_OUTPUT_DIR'] = str(visual_output)

    def prepare_device(self):
        """Prepara e verifica esclusivamente il proprio AVD; nessuna app avviata."""
        if platform.system() != 'Linux' or platform.machine() != 'x86_64':
            raise Failure(self.phase, 2, 'richiede runner Linux x86_64')
        _, self.revision = self.command(['git', 'rev-parse', 'HEAD'], 15)
        if len(self.revision) != 40 or any(char not in '0123456789abcdef' for char in self.revision):
            raise Failure(self.phase, 2, 'revision Git non verificabile')
        if not os.access('/dev/kvm', os.R_OK | os.W_OK):
            raise Failure(self.phase, 2, 'KVM non accessibile al runner')
        sdk = self.environment.get('ANDROID_HOME') or self.environment.get('ANDROID_SDK_ROOT')
        if not sdk:
            raise Failure(self.phase, 2, 'SDK Android non configurato')
        sdk = Path(sdk)
        sdkmanager = sdk / 'cmdline-tools/latest/bin/sdkmanager'
        self.avdmanager = sdk / 'cmdline-tools/latest/bin/avdmanager'
        emulator = sdk / 'emulator/emulator'
        adb = sdk / 'platform-tools/adb'
        for tool in (sdkmanager, self.avdmanager, adb):
            executable = os.access(tool, os.X_OK)
            print(f'SDK_TOOL name={tool.name} path={tool} executable={executable}', flush=True)
            if not executable:
                raise Failure(self.phase, 2, f'tool SDK richiesto non disponibile: {tool}')
        self.prepare_output()

        self.owned_directory = Path(tempfile.mkdtemp(prefix='cmc-task054-',
            dir=self.environment.get('RUNNER_TEMP')))
        user_directory = self.owned_directory / 'user'
        avd_directory = self.owned_directory / 'avd'
        user_directory.mkdir()
        avd_directory.mkdir()
        self.environment.update(ANDROID_USER_HOME=str(user_directory),
            ANDROID_EMULATOR_HOME=str(user_directory),
            ANDROID_AVD_HOME=str(avd_directory))
        self.phase = 'sdk-install'
        # Usa le licenze già accettate nel runner; non ne accetta di nuove.
        self.command([str(sdkmanager), '--sdk_root=' + str(sdk),
            'emulator', 'system-images;android-35;google_apis;x86_64'], 180)
        executable = os.access(emulator, os.X_OK)
        print(f'SDK_TOOL name=emulator path={emulator} executable={executable}', flush=True)
        if not executable:
            raise Failure(self.phase, 2, 'tool emulator assente dopo SDK install')
        self.phase = 'kvm-check'
        self.command([str(emulator), '-accel-check'], 15)
        self.phase = 'avd-create'
        self.command([str(self.avdmanager), 'create', 'avd', '-n', self.avd_name,
            '-k', 'system-images;android-35;google_apis;x86_64',
            '-p', str(avd_directory / (self.avd_name + '.avd'))], 30,
            input_text='no\n')
        self.phase = 'adb-start'
        self.command([str(adb), 'start-server'], 15)
        port = self.free_console_port()
        self.serial = f'emulator-{port}'
        self.phase = 'emulator-start'
        output = self.repository / 'build/task054/android-emulator.log'
        output.parent.mkdir(parents=True, exist_ok=True)
        self.log = output.open('w')
        self.emulator = subprocess.Popen([str(emulator), '-avd', self.avd_name,
            '-port', str(port), '-no-window', '-no-audio', '-no-snapshot',
            '-accel', 'on', '-memory', '2048', '-gpu', 'swiftshader_indirect'],
            cwd=self.repository, env=self.environment, start_new_session=True,
            stdin=subprocess.DEVNULL, stdout=self.log, stderr=subprocess.STDOUT)
        target = [str(adb), '-s', self.serial]
        self.wait_ready('adb-online', 60, target + ['get-state'],
            lambda text: text == 'device')
        self.phase = 'device-identity'
        self.verify_owned_device(adb, 10)
        self.wait_ready('android-boot', 120,
            target + ['shell', 'getprop', 'sys.boot_completed'],
            lambda text: text == '1')
        self.wait_ready('package-service', 30, target + ['shell', 'pm', 'path', 'android'],
            lambda text: text.startswith('package:'))
        self.phase = 'device-platform'
        _, api = self.command(target + ['shell', 'getprop', 'ro.build.version.sdk'], 10)
        _, abi = self.command(target + ['shell', 'getprop', 'ro.product.cpu.abi'], 10)
        if (api, abi) != ('35', 'x86_64'):
            raise Failure(self.phase, 2, 'API/ABI del device differenti dal contratto')
        self.command(target + ['shell', 'input', 'keyevent', '82'], 10)
        return adb

    def verify_owned_device(self, adb, timeout):
        if self.serial is None or self.emulator is None or self.emulator.poll() is not None:
            raise Failure(self.phase, 2, 'emulatore proprio non attivo')
        _, name = self.command([str(adb), '-s', self.serial, 'emu', 'avd', 'name'], timeout)
        if name.splitlines()[0:1] != [self.avd_name] or self.emulator.poll() is not None:
            raise Failure(self.phase, 2, 'seriale non associato al proprio AVD attivo')

    def preflight_visual_host(self):
        # Lo stesso gate read-only originale deve precedere anche la nuova build.
        self.phase = 'preflight'
        if platform.system() != 'Linux' or platform.machine() != 'x86_64':
            raise Failure(self.phase, 2, 'richiede runner Linux x86_64')
        _, self.revision = self.command(['git', 'rev-parse', 'HEAD'], 15)
        if len(self.revision) != 40 or any(char not in '0123456789abcdef' for char in self.revision):
            raise Failure(self.phase, 2, 'revision Git non verificabile')
        if not os.access('/dev/kvm', os.R_OK | os.W_OK):
            raise Failure(self.phase, 2, 'KVM non accessibile al runner')

    def build_fixture_binary(self):
        self.phase = 'visual-fixture-build'
        if self.emulator is not None:
            raise Failure(self.phase, 2, 'build fixture richiede emulatore non avviato')
        if self.environment.get('CMC_TASK054_VISUAL_SELECTION', 'full') != 'full':
            raise Failure(self.phase, 2, 'runner canonico richiede matrice completa')
        target = self.repository / 'build/task054/android-visual-fixture/app-debug.apk'
        if target.exists() or target.is_symlink():
            raise Failure(self.phase, 2, 'APK fixture precedente; nessuna sovrascrittura')
        started = time.monotonic()
        self.command(['bash', 'scripts/build-task054-android-visual.sh'],
            600, capture=False)
        source = self.repository / 'build/app/outputs/flutter-apk/app-debug.apk'
        if not source.is_file() or source.is_symlink():
            raise Failure(self.phase, 1, 'APK fixture build assente o non regolare')
        target.parent.mkdir(parents=True, exist_ok=True)
        with source.open('rb') as incoming, target.open('xb') as frozen:
            shutil.copyfileobj(incoming, frozen, length=1024 * 1024)
        target.chmod(0o400)
        self.fixture_apk = target.resolve()
        self.fixture_apk_sha256 = self.fixture_digest()
        # Il cap originale900 comprendeva build+drive. Il nuovo ordine conserva
        # quella somma: il boot AVD continua ad avere i suoi gate separati.
        remaining = 900 - math.ceil(time.monotonic() - started)
        if remaining < 1:
            raise Failure(self.phase, 124, 'budget build+drive900s esaurito')
        self.environment.update(CMC_TASK054_VISUAL_APK=str(self.fixture_apk),
            CMC_TASK054_VISUAL_APK_SHA256=self.fixture_apk_sha256,
            CMC_TASK054_VISUAL_TIMEOUT_SECONDS=str(remaining))
        self.build_before_emulator = True

    def fixture_digest(self):
        if self.fixture_apk is None:
            raise Failure(self.phase, 1, 'APK fixture non attestato')
        digest = hashlib.sha256()
        with self.fixture_apk.open('rb') as stream:
            for chunk in iter(lambda: stream.read(1024 * 1024), b''):
                digest.update(chunk)
        return digest.hexdigest()

    def attest_fixture_installed(self, adb, *, deadline=None):
        self.phase = 'fixture-apk-identity'
        if self.fixture_digest() != self.fixture_apk_sha256:
            raise Failure(self.phase, 1, 'APK fixture modificato durante capture')
        package = VISUAL_PACKAGE
        target = [str(adb), '-s', self.serial, 'shell']

        def read(*arguments):
            timeout = 15 if deadline is None else min(15, self.transfer_time_remaining(deadline))
            return self.command(target + list(arguments), timeout)[1]

        packages = read('cmd', 'package', 'list', 'packages', '-U', package)
        match = re.fullmatch(r'package:' + re.escape(package) + r' uid:([0-9]+)', packages)
        if match is None:
            raise Failure(self.phase, 1, 'UID fixture installata non verificabile')
        installed = read('pm', 'path', package)
        if not re.fullmatch(r'package:/data/app/[A-Za-z0-9_./=+~-]+/base\.apk', installed):
            raise Failure(self.phase, 1, 'APK fixture installato non univoco')
        checksum = read('sha256sum', installed.removeprefix('package:'))
        digest = checksum.split()[0] if checksum else ''
        if digest != self.fixture_apk_sha256:
            raise Failure(self.phase, 1, 'APK installato differente dalla fixture congelata')
        self.installed_fixture = {'uid': int(match.group(1)), 'apk_sha256': digest}

    def prepare_visual_vm(self, adb, deadline):
        """Installa e attacca un solo processo visuale sul proprio AVD."""
        target = [str(adb), '-s', self.serial]

        def remaining(cap):
            seconds = deadline - time.monotonic()
            if seconds <= 0:
                raise Failure(self.phase, 124, 'budget visuale esaurito prima del driver')
            return min(cap, seconds)

        self.phase = 'visual-vm-install'
        self.verify_owned_device(adb, remaining(10))
        code, prior = self.command(target + ['shell', 'pm', 'path', VISUAL_PACKAGE],
            remaining(15), check=False)
        if code not in (0, 1) or prior:
            raise Failure(self.phase, 2, 'package visuale già presente o stato non verificabile')
        self.command(target + ['install', str(self.fixture_apk)], remaining(60))
        self.attest_fixture_installed(adb)
        launch_identity, self.installed_fixture = self.installed_fixture, None

        self.phase = 'visual-vm-launch'
        self.command(target + ['shell', 'am', 'start', '-W', '-a', 'android.intent.action.MAIN',
            '-c', 'android.intent.category.LAUNCHER', '-f', '0x20000000',
            '--ez', 'enable-checked-mode', 'true', '--ez', 'verify-entry-points', 'true',
            '--ez', 'start-paused', 'true', '-n', VISUAL_PACKAGE + '/.MainActivity'], remaining(20))
        pid_args = target + ['shell', 'pidof', VISUAL_PACKAGE]
        self.wait_ready('visual-vm-process', remaining(20), pid_args,
            lambda output: re.fullmatch(r'[1-9][0-9]*', output) is not None)
        _, pid = self.command(pid_args, remaining(5))
        if re.fullmatch(r'[1-9][0-9]*', pid) is None:
            raise Failure(self.phase, 2, 'PID visuale non univoco')
        self.visual_vm_pid = int(pid)

        endpoint = None

        def read_endpoint(output):
            nonlocal endpoint
            matches = {match.groups() for line in output.splitlines()
                       if (match := VM_LINE.fullmatch(line.strip())) and int(match[1]) <= 65535}
            if len(matches) > 1:
                raise Failure(self.phase, 2, 'endpoint VM del PID ambiguo')
            if matches:
                endpoint = matches.pop()
            return endpoint is not None

        # L'output PID-filtered può contenere il path di autenticazione; rimane in memoria.
        self.wait_ready('visual-vm-discovery', remaining(20),
            self.visual_flutter_log(adb), read_endpoint)
        guest_port, auth_path = endpoint
        self.phase = 'visual-vm-forward'
        self.verify_owned_device(adb, remaining(10))
        _, current = self.command(pid_args, remaining(5))
        if current != pid:
            raise Failure(self.phase, 2, 'PID visuale cambiato prima del forward')
        remote = 'tcp:' + guest_port
        prior_ports = {local for _, local, _ in self.visual_forward_rows(str(adb), self.serial, remaining(5))}
        self.visual_forward_attempt = (str(adb), self.serial, remote, prior_ports)
        _, host_port = self.command(target + ['forward', '--no-rebind', 'tcp:0',
            remote], remaining(10))
        if re.fullmatch(r'[1-9][0-9]{0,4}', host_port) is None or int(host_port) > 65535:
            raise Failure(self.phase, 2, 'porta del forward visuale non verificabile')
        local = 'tcp:' + host_port
        if local in prior_ports:
            raise Failure(self.phase, 2, 'porta del forward visuale già presente')
        self.visual_forward = (str(adb), self.serial, local, remote)
        if self.visual_forward_mapping(remaining(5)) is not True:
            raise Failure(self.phase, 2, 'mapping visuale non associato al seriale proprio')
        return f'http://127.0.0.1:{host_port}/{auth_path}/', launch_identity

    def visual_forward_rows(self, adb, serial, timeout):
        _, output = self.command([adb, '-s', serial, 'forward', '--list'], timeout)
        rows = [line.split() for line in output.splitlines() if line.strip()]
        if any(len(row) != 3 for row in rows):
            raise Failure(self.phase, 2, 'inventario forward non verificabile')
        return rows

    def visual_forward_mapping(self, timeout):
        adb, serial, local, remote = self.visual_forward
        matches = [row for row in self.visual_forward_rows(adb, serial, timeout) if row[1] == local]
        if not matches:
            return None
        return matches == [[serial, local, remote]]

    def recover_visual_forward(self):
        # ADB può creare la tupla prima che il caller riceva la porta allocata.
        adb, serial, remote, prior_ports = self.visual_forward_attempt
        matches = [local for owner, local, guest in self.visual_forward_rows(adb, serial, 5)
                   if owner == serial and guest == remote and local not in prior_ports]
        if not matches:
            return
        if (len(matches) != 1 or re.fullmatch(r'tcp:[1-9][0-9]{0,4}', matches[0]) is None or
                int(matches[0][4:]) > 65535):
            raise Failure(self.phase, 2, 'forward di risposta persa ambiguo; nessuna rimozione')
        self.visual_forward = (adb, serial, matches[0], remote)

    def visual_flutter_log(self, adb):
        return [str(adb), '-s', self.serial, 'logcat', '-d', '--pid',
            str(self.visual_vm_pid), '-v', 'raw', '-s', 'flutter:I']

    def attest_visual_terminal(self, adb, deadline, launch_identity):
        self.attest_fixture_installed(adb)
        self.phase = 'visual-terminal'
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise Failure(self.phase, 124, 'budget visuale esaurito prima della verifica terminale')
        _, current_pid = self.command([str(adb), '-s', self.serial, 'shell', 'pidof',
            VISUAL_PACKAGE], min(5, remaining))
        if self.installed_fixture != launch_identity or current_pid != str(self.visual_vm_pid):
            raise Failure(self.phase, 2, 'identità visuale cambiata dopo il driver')
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise Failure(self.phase, 124, 'budget visuale esaurito prima delle asserzioni')

        def exact_tests(log):
            tests = re.findall(r'(?m)^\d+:\d+ \+([0-9]+): All tests passed!\s*$', log)
            if tests and tests != ['93']:
                raise Failure(self.phase, 1, 'esito Flutter ambiguo o diverso da 93 test')
            return tests == ['93']

        self.wait_ready('visual-terminal-tests', min(5, remaining),
            self.visual_flutter_log(adb), exact_tests)
        self.application_tests = 93
        print('PASS: visual Flutter +93: All tests passed!', flush=True)

    def attest_visual_os_frames(self, directory, manifest):
        names = {entry['screenshotName'] for entry in manifest
                 if re.search(r'(^|-)focus(-|$)', entry['screenshotName'])}
        if (len(names) != 4 or {path.stem for path in directory.glob('*.png')} != names or
                {path.stem for path in directory.glob('*.json')} != names):
            raise Failure(self.phase, 1, 'attesi quattro frame OS sincronizzati')
        for name in sorted(names):
            image = directory / (name + '.png')
            metadata = directory / (name + '.json')
            try:
                receipt = json.loads(metadata.read_text())
            except ValueError as error:
                raise Failure(self.phase, 1, 'ricevuta OS non valida') from error
            if (not isinstance(receipt, dict) or image.is_symlink() or metadata.is_symlink() or
                    receipt.get('gitHead') != self.revision or receipt.get('marker') != name or
                    receipt.get('platform') != 'android' or receipt.get('source') != 'os_display' or
                    receipt.get('frame_status') != 'PASS' or receipt.get('cleanup_status') != 'PASS' or
                    receipt.get('probe_status') != 'PASS' or receipt.get('failed_phase') is not None or
                    type(receipt.get('exit_code')) is not int or receipt['exit_code'] != 0 or
                    any(type(receipt.get(flag)) is not bool for flag in ('mInputShown', 'mIsInputViewShown')) or
                    receipt.get('frame_sha256') != hashlib.sha256(image.read_bytes()).hexdigest()):
                raise Failure(self.phase, 1, 'cattura OS non corrispondente alla ricevuta')
        self.os_capture_count = len(names)

    def transfer_time_remaining(self, deadline):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise Failure(self.phase, 124, 'budget trasferimento archivio esaurito')
        return remaining

    def attest_archive_identity(self, adb, deadline):
        self.phase = 'capture-retry-identity'
        if self.installed_fixture is None or self.visual_vm_pid is None or self.visual_vm_pid <= 0:
            raise Failure(self.phase, 2, 'identità originale della fixture assente')
        # Una chiusura prematura del trasporto può lasciare temporaneamente
        # offline lo stesso seriale. Nessun restart ADB, cambio device o
        # proroga: la nuova attestazione consuma il budget originale del tar.
        while True:
            if self.emulator.poll() is not None:
                raise Failure(self.phase, 2, 'emulatore terminato prima del recupero')
            code, state = self.command([str(adb), '-s', self.serial, 'get-state'],
                min(3, self.transfer_time_remaining(deadline)), check=False)
            if code == 0 and state == 'device':
                break
            missing = f"device '{self.serial}' not found"
            if state not in ('offline', 'error: device offline', 'adb: error: device offline',
                             'error: ' + missing, 'adb: error: ' + missing):
                raise Failure(self.phase, 2, 'stato ADB non attestabile')
            print('ADB temporaneamente assente, attendo lo stesso seriale', flush=True)
            time.sleep(min(0.5, self.transfer_time_remaining(deadline)))
        self.verify_owned_device(adb, min(10, self.transfer_time_remaining(deadline)))
        original_fixture = self.installed_fixture
        try:
            self.attest_fixture_installed(adb, deadline=deadline)
            current_fixture = self.installed_fixture
        finally:
            self.installed_fixture = original_fixture
        self.phase = 'capture-retry-identity'
        if current_fixture != original_fixture:
            raise Failure(self.phase, 2, 'identità APK o UID cambiata dopo il trasferimento')
        _, current_pid = self.command([str(adb), '-s', self.serial, 'shell', 'pidof', VISUAL_PACKAGE],
            min(5, self.transfer_time_remaining(deadline)))
        if current_pid != str(self.visual_vm_pid) or self.emulator.poll() is not None:
            raise Failure(self.phase, 2, 'processo visuale cambiato dopo il trasferimento')

    def transfer_visual_archive(self, adb, archive, deadline):
        self.phase = 'capture-transport'
        if archive.exists() or archive.is_symlink():
            raise Failure(self.phase, 2, 'destinazione di trasferimento già presente')
        attempt = {'protocol': 'adb_sync', 'byte_count': 0, 'exit_code': None, 'verified': False}
        self.capture_archive = attempt
        self.capture_archive_attempts.append(attempt)
        # Directory privata nel solo AVD effimero. In caso di perdita del
        # seriale la rimuove il cleanup dell'AVD, senza toccare altri device.
        folder = '/data/local/tmp/cmc-' + uuid.uuid4().hex
        remote = folder + '/frames.tar'
        target = [str(adb), '-s', self.serial]
        # shell_v2 restituisce solo esito, dimensione e digest. pipefail
        # propaga anche un errore tar successivo all'ultimo byte scritto.
        code, metadata = self.command(target + ['shell', '-T', '-n',
            'set', '-o', 'pipefail', '&&', 'umask', '077', '&&',
            'mkdir', folder, '&&', 'run-as', VISUAL_PACKAGE, 'tar', '-cf', '-',
            '-C', 'cache/task054-flutter-frames', '.', '|', 'cat', '>', remote,
            '&&', 'stat', '-c', '%s', remote, '&&', 'sha256sum', remote],
            self.transfer_time_remaining(deadline), check=False)
        if code:
            attempt['exit_code'] = code
            return code
        match = re.fullmatch(r'([1-9][0-9]{0,11})\n([a-f0-9]{64})  ' + re.escape(remote), metadata)
        if match is None:
            raise Failure(self.phase, 1, 'dimensione o SHA archivio remoto non verificabile')
        try:
            code, _ = self.command(target + ['pull', '-Z', remote, str(archive)],
                self.transfer_time_remaining(deadline), check=False)
            attempt['exit_code'] = code
        finally:
            if archive.is_file() and not archive.is_symlink():
                attempt['byte_count'] = archive.stat().st_size
        if code:
            return code
        self.phase = 'capture-completeness'
        if attempt['byte_count'] != int(match[1]):
            raise Failure(self.phase, 1, 'dimensione archivio diversa dal tar sul dispositivo')
        digest = hashlib.sha256()
        with archive.open('rb') as stream:
            for chunk in iter(lambda: stream.read(65536), b''):
                digest.update(chunk)
        if digest.hexdigest() != match[2]:
            raise Failure(self.phase, 1, 'SHA archivio diverso dal tar sul dispositivo')
        return 0

    def collect_visual_frames(self, adb, visual_output, deadline):
        self.phase = 'capture-completeness'
        driver_receipt = visual_output.parent / 'android-visual-driver.json'
        if not driver_receipt.is_file() or driver_receipt.is_symlink():
            raise Failure(self.phase, 1, 'risposta terminale Flutter assente')
        try:
            receipt = json.loads(driver_receipt.read_text())
        except ValueError as error:
            raise Failure(self.phase, 1, 'ricevuta driver Flutter non valida') from error
        manifest = receipt.get('screenshots') if isinstance(receipt, dict) else None
        if not isinstance(manifest, list):
            raise Failure(self.phase, 1, 'manifest Flutter assente')
        if type(receipt.get('vmPid')) is not int or receipt['vmPid'] != self.visual_vm_pid:
            raise Failure(self.phase, 2, 'PID nella ricevuta Flutter non corrispondente')
        self.declared_capture_count = len(manifest)
        if self.declared_capture_count != 137:
            raise Failure(self.phase, 1, 'attesi 137 frame nella risposta Flutter')
        expected = validate_visual_manifest(manifest)
        minimum_payload_bytes = sum(frame['byteLength'] for frame in expected.values())

        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise Failure(self.phase, 124, 'budget visuale esaurito prima del trasferimento')
        self.phase = 'capture-device-identity'
        self.verify_owned_device(adb, min(10, remaining))
        with tempfile.TemporaryDirectory(prefix='.flutter-frames-', dir=visual_output.parent) as spool:
            archive = Path(spool) / 'frames.tar'
            staged = Path(spool) / 'visual'
            staged.mkdir()
            transfer_deadline = min(deadline, time.monotonic() + 25)
            code = self.transfer_visual_archive(adb, archive, transfer_deadline)
            if (code in (1, 255) and 0 < self.capture_archive['byte_count'] < minimum_payload_bytes
                    and time.monotonic() < transfer_deadline):
                # Una sola ripresa su file nuovo, esclusivamente davanti a
                # un pull fallito e certamente più corto dei soli PNG.
                self.attest_archive_identity(adb, transfer_deadline)
                archive = Path(spool) / 'frames-recovered.tar'
                code = self.transfer_visual_archive(adb, archive, transfer_deadline)
            if code:
                exit_code = code if code > 0 else 128 - code
                raise Failure(self.phase, exit_code, 'esportazione archivio Flutter fallita')
            if self.emulator.poll() is not None:
                raise Failure(self.phase, 2, 'emulatore proprio terminato durante il trasferimento')
            self.attest_archive_identity(adb, transfer_deadline)
            self.transfer_time_remaining(transfer_deadline)
            self.phase = 'capture-completeness'
            stage_visual_frames(archive, expected, staged)
            self.capture_archive['verified'] = True
            self.attest_visual_os_frames(visual_output.parent / 'os-visual', manifest)
            if time.monotonic() >= deadline:
                raise Failure(self.phase, 124, 'budget visuale esaurito prima della pubblicazione')
            staged.rename(visual_output)
        self.capture_count = len(manifest)
        self.capture_manifest = receipt

    def execute(self):
        self.preflight_visual_host()
        self.build_fixture_binary()
        adb = self.prepare_device()
        visual_output = Path(self.environment['CMC_VISUAL_OUTPUT_DIR'])
        self.phase = 'native-fixture-capture'
        self.environment.update(CMC_OS_FRAME_PLATFORM='android',
            CMC_OS_FRAME_DEVICE=self.serial, CMC_OS_FRAME_ADB=str(adb),
            CMC_ANDROID_VISUAL_SPOOL='true')
        # Il runner visuale esistente possiede già il timeout drive900 e i suoi figli.
        observe = self.environment.get('CMC_TASK054_ANDROID_STARTUP_OBSERVER') == 'true'
        deadline = time.monotonic() + int(self.environment['CMC_TASK054_VISUAL_TIMEOUT_SECONDS'])
        try:
            uri, launch_identity = self.prepare_visual_vm(adb, deadline)
            remaining = math.floor(deadline - time.monotonic())
            if remaining < 1:
                raise Failure(self.phase, 124, 'budget visuale esaurito prima del driver')
            self.environment.update(VM_SERVICE_URL=uri,
                CMC_ANDROID_VISUAL_VM_PID=str(self.visual_vm_pid),
                CMC_TASK054_VISUAL_TIMEOUT_SECONDS=str(remaining))
            self.phase = 'native-fixture-capture'
            self.command(['bash', 'scripts/test-task054-visual.sh', '--device', self.serial],
                None, capture=False)
        finally:
            self.environment.pop('VM_SERVICE_URL', None)
            self.environment.pop('CMC_ANDROID_VISUAL_VM_PID', None)
            if observe:
                # Indipendente dal gate post-driver: installed_fixture resta null
                # quando il driver fallisce; il dump non modifica quell'acceptance.
                try:
                    spec = importlib.util.spec_from_file_location('cmc_android_startup',
                        Path(__file__).with_name('task054-android-startup-diagnostics.py'))
                    diagnostic = importlib.util.module_from_spec(spec)
                    spec.loader.exec_module(diagnostic)
                    self.startup_diagnostics = diagnostic.collect(self, adb, deadline)
                except Exception as error:
                    if getattr(error, 'phase', None) == 'signal':
                        raise
                    self.startup_diagnostics = {'status': 'FAIL',
                        'error_type': type(error).__name__}
        self.attest_visual_terminal(adb, deadline, launch_identity)
        self.collect_visual_frames(adb, visual_output, deadline)

    def cleanup(self):
        # Mai adb kill-server, emu kill, shutdown-all o selezione di device altrui.
        deferred_signal = None

        def record(error, resource):
            nonlocal deferred_signal
            if not getattr(error, 'owned_cleanup_quiescent', False):
                self.cleanup_failed = True
                print(f'FAIL: cleanup {resource} {type(error).__name__}', flush=True)
            if isinstance(error, Failure) and error.phase == 'signal' and deferred_signal is None:
                deferred_signal = error

        if self.visual_forward_attempt is not None:
            self.phase = 'visual-vm-forward-cleanup'
            try:
                if self.visual_forward is None:
                    self.recover_visual_forward()
                if self.visual_forward is not None:
                    adb, serial, local, _ = self.visual_forward
                    mapping = self.visual_forward_mapping(5)
                    if mapping is False:
                        raise Failure(self.phase, 2, 'forward visuale sostituito; nessuna rimozione')
                    if mapping is True:
                        self.command([adb, '-s', serial, 'forward', '--remove', local], 5)
                        if self.visual_forward_mapping(5) is not None:
                            raise Failure(self.phase, 2, 'forward visuale ancora presente')
            except BaseException as error:
                record(error, 'visual-forward')
        if self.emulator is not None:
            try:
                stop_owned_process(self.emulator)
            except BaseException as error:
                if getattr(error, 'owned_cleanup_quiescent', None) is None:
                    error = finish_owned_cleanup_after_error(self.emulator, error)
                record(error, 'emulator')
        if self.log is not None:
            try:
                self.log.close()
            except BaseException as error:
                record(error, 'log')
        if self.owned_directory is not None:
            self.phase = 'avd-delete'
            try:
                # Nome random e ANDROID_AVD_HOME isolato, anche dopo create parziale.
                avd_path = self.owned_directory / 'avd' / (self.avd_name + '.avd')
                if avd_path.exists():
                    self.command([str(self.avdmanager), 'delete', 'avd', '-n',
                        self.avd_name], 20)
            except BaseException as error:
                record(error, 'avd')
            finally:
                try:
                    shutil.rmtree(self.owned_directory)
                except BaseException as error:
                    record(error, 'directory')
        if deferred_signal is not None:
            raise deferred_signal

    def run(self):
        code = 0
        failed_phase = None
        emulator_before_cleanup = None
        try:
            self.execute()
        except Failure as error:
            code = error.code
            failed_phase = self.phase
            print(f'FAIL: {error}', flush=True)
        except OSError as error:
            code = 1
            failed_phase = self.phase
            print(f'FAIL: {self.phase} {type(error).__name__}', flush=True)
        finally:
            try:
                if (code and (failed_phase == 'native-fixture-capture' or self.capture_archive_attempts) and
                        self.emulator is not None):
                    # Osservazione non bloccante prima dei segnali di cleanup:
                    # non identifica la causa né modifica il risultato primario.
                    emulator_code = self.emulator.poll()
                    emulator_before_cleanup = {
                        'state': 'alive' if emulator_code is None else 'exited',
                        'exit_code': (None if emulator_code is None else
                            emulator_code if emulator_code >= 0 else 128 - emulator_code),
                    }
            except (OSError, Failure):
                emulator_before_cleanup = {'state': 'unavailable', 'exit_code': None}
            finally:
                try:
                    self.cleanup()
                except Failure as error:
                    if not code:
                        code, failed_phase = error.code, error.phase
        code = code or (1 if self.cleanup_failed else 0)
        receipt = self.repository / 'build/task054/android-visual-receipt.json'
        receipt.parent.mkdir(parents=True, exist_ok=True)
        temporary = receipt.with_suffix('.json.tmp')
        temporary.write_text(json.dumps({'evidence_level': 'native_android_fixture',
            'revision': self.revision, 'capture_count': self.capture_count,
            'declared_capture_count': self.declared_capture_count,
            'capture_manifest': self.capture_manifest,
            'capture_archive': self.capture_archive,
            'capture_archive_attempts': self.capture_archive_attempts,
            'build_before_emulator': self.build_before_emulator,
            'fixture_apk_sha256': self.fixture_apk_sha256,
            'installed_fixture': self.installed_fixture,
            'visual_vm_pid': self.visual_vm_pid, 'application_tests': self.application_tests,
            'os_capture_count': self.os_capture_count,
            'startup_diagnostics': self.startup_diagnostics,
            'api': 35, 'abi': 'x86_64', 'exit_code': code,
            'failed_phase': failed_phase, 'emulator_before_cleanup': emulator_before_cleanup,
            'cleanup': 'FAIL' if self.cleanup_failed else 'PASS'},
            indent=2) + '\n')
        temporary.replace(receipt)
        return code


def interrupted(signum, _frame):
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    signal.signal(signal.SIGINT, signal.SIG_IGN)
    raise Failure('signal', 128 + signum, 'esecuzione interrotta')


if __name__ == '__main__':
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGINT, interrupted)
    raise SystemExit(AndroidVisualRunner(Path(__file__).resolve().parent.parent).run())
