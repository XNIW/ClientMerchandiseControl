#!/usr/bin/env python3
"""Un simulatore iOS proprio, riusabile fra smoke e visual in step separati."""
import argparse
import contextlib
import errno
import importlib.util
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import runpy
import signal
import stat
import subprocess
import tempfile
import time
import uuid

UUID = re.compile(r'^[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$')
PREFIX = 'CMC-Task054-Owned-'
OWNER_CONTEXT = ('GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT', 'GITHUB_JOB', 'GITHUB_SHA')
OWNED_ENVIRONMENT = 'owned-launchd-environment'
OWNED_DESCRIPTOR = 'owned-descriptor-launchd'
OWNED_APP_SERVICES = 'owned-descriptor-app-services'
DESCRIPTOR_METHODS = (OWNED_DESCRIPTOR, OWNED_APP_SERVICES)
OWNED_NATIVE_INSTALL = 'owned-descriptor-native-install'
DESCRIPTOR_PROFILES = (*DESCRIPTOR_METHODS, OWNED_NATIVE_INSTALL)
LEGACY_DESCRIPTOR_KIND = 'owned-descriptor-launchd.v2'
DESCRIPTOR_KIND = 'owned-descriptor-launchd.v3'
LEGACY_APP_SERVICES_KIND = 'owned-descriptor-app-services.v1'
APP_SERVICES_KIND = 'owned-descriptor-app-services.v2'
PROFILE = runpy.run_path(str(Path(__file__).with_name('ios-owned-simulator-profile.py')))
OWNED_DEVICE_TYPE = PROFILE['DEFAULT_DEVICE']
READINESS_BUDGET = 30
READINESS_KIND = 'owned-launchd-environment.v1'
SMOKE = ['flutter', 'test', 'integration_test/app_shell_smoke_test.dart',
         '--no-pub', '--reporter', 'expanded', '--verbose']


class Failure(Exception):
    def __init__(self, code, reason, output=''):
        super().__init__(reason)
        self.code, self.output = code, output


def owned_descriptor_observation(record, devices_root=None):
    """Metadata del solo UUID creato, non attestazione readiness o schema nativo."""
    device = record.get('device', '')
    if (not isinstance(device, str) or not UUID.fullmatch(device) or
            record.get('creationStarted') is not True or
            record.get('bootstatusCompleted') is not True or
            record.get('cleanup') != 'NOT_RUN' or
            record.get('processCleanupFailed') or
            record.get('ownerContext') != {key: os.environ.get(key) for key in OWNER_CONTEXT} or
            not re.fullmatch(r'[0-9a-f]{32}', record.get('nonce', '')) or
            record.get('name') != PREFIX + record['nonce']):
        raise Failure(2, 'descriptor observation senza ownership/bootstatus')
    # Parametro interno solo per test filesystem sintetici; CLI senza override.
    base = Path(devices_root) if devices_root is not None else (
        Path.home() / 'Library/Developer/CoreSimulator/Devices')
    owner = os.geteuid()
    base_before = base.lstat()
    if not stat.S_ISDIR(base_before.st_mode) or base_before.st_uid != owner:
        raise Failure(2, 'directory descriptor non propria/regolare')
    fds = []
    try:
        # Openat ancorato a FD propri: O_NOFOLLOW sul solo file finale non
        # impedisce una sostituzione symlink della directory UUID intermedia.
        base_fd = os.open(base, os.O_RDONLY | os.O_NOFOLLOW | os.O_DIRECTORY)
        fds.append(base_fd)
        base_opened = os.fstat(base_fd)
        if (base_opened.st_dev, base_opened.st_ino, base_opened.st_uid) != (
                base_before.st_dev, base_before.st_ino, owner):
            raise Failure(2, 'directory base cambiata prima della lettura')
        device_before = os.stat(device, dir_fd=base_fd, follow_symlinks=False)
        if not stat.S_ISDIR(device_before.st_mode) or device_before.st_uid != owner:
            raise Failure(2, 'directory UUID non propria/regolare')
        device_fd = os.open(device, os.O_RDONLY | os.O_NOFOLLOW | os.O_DIRECTORY,
                            dir_fd=base_fd)
        fds.append(device_fd)
        device_opened = os.fstat(device_fd)
        if (device_opened.st_dev, device_opened.st_ino, device_opened.st_uid) != (
                device_before.st_dev, device_before.st_ino, owner):
            raise Failure(2, 'directory UUID cambiata prima della lettura')
        before = os.stat('device.plist', dir_fd=device_fd, follow_symlinks=False)
        if not stat.S_ISREG(before.st_mode) or before.st_uid != owner or before.st_size > 65536:
            raise Failure(2, 'descriptor non proprio/regolare/bounded')
        # O_NONBLOCK evita attese su FIFO/device sostituiti tra stat e open;
        # fstat sotto mantiene accettabile soltanto il file regolare bounded.
        descriptor = os.open('device.plist', os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK,
                             dir_fd=device_fd)
        fds.append(descriptor)
        opened = os.fstat(descriptor)
        if (not stat.S_ISREG(opened.st_mode) or opened.st_size > 65536 or
                (opened.st_dev, opened.st_ino, opened.st_uid) != (
                    before.st_dev, before.st_ino, owner)):
            raise Failure(2, 'descriptor sostituito prima della lettura')
        data = os.read(descriptor, 65537)
        if len(data) > 65536:
            raise Failure(2, 'descriptor oltre il limite')
        after = os.stat('device.plist', dir_fd=device_fd, follow_symlinks=False)
        device_after = os.stat(device, dir_fd=base_fd, follow_symlinks=False)
        base_after = base.lstat()
        if (not stat.S_ISDIR(base_after.st_mode) or
                not stat.S_ISDIR(device_after.st_mode) or
                not stat.S_ISREG(after.st_mode) or
                (base_after.st_dev, base_after.st_ino, base_after.st_uid) != (
                    base_opened.st_dev, base_opened.st_ino, owner) or
                (device_after.st_dev, device_after.st_ino, device_after.st_uid) != (
                    device_opened.st_dev, device_opened.st_ino, owner) or
                (after.st_dev, after.st_ino, after.st_size, after.st_mtime_ns) != (
                    opened.st_dev, opened.st_ino, opened.st_size, opened.st_mtime_ns)):
            raise Failure(2, 'descriptor/namespace cambiato durante la lettura')
    finally:
        for descriptor in reversed(fds):
            os.close(descriptor)
    try:
        payload = plistlib.loads(data)
    except Failure:
        raise
    except Exception:
        # ExpatError XML e gli altri errori parser non sono tutti ValueError.
        # Normalizzare in Failure mantiene il cleanup del UUID già creato.
        raise Failure(2, 'descriptor plist non decodificabile') from None
    if not isinstance(payload, dict) or len(payload) > 128 or any(
            not isinstance(key, str) or not re.fullmatch(r'[A-Za-z][A-Za-z0-9_]{0,63}', key)
            for key in payload):
        raise Failure(2, 'schema descriptor non bounded/oggetto')
    selected = {}
    expected = {'UDID': device, 'name': record['name'], 'runtime': record.get('runtime')}
    for key in ('UDID', 'name', 'runtime', 'deviceType', 'deviceTypeIdentifier', 'state'):
        field = {'present': key in payload}
        if key in payload:
            value = payload[key]
            field['type'] = type(value).__name__
            if key in expected:
                field['matchesExpected'] = value == expected[key]
            if (key == 'UDID' and isinstance(value, str) and value == device or
                    key == 'name' and isinstance(value, str) and value == record['name'] or
                    key in ('runtime', 'deviceType', 'deviceTypeIdentifier') and
                    isinstance(value, str) and re.fullmatch(
                        r'com\.apple\.CoreSimulator\.Sim(?:Runtime|DeviceType)\.[A-Za-z0-9._-]{1,100}', value) or
                    key == 'state' and type(value) is int and 0 <= value <= 16 or
                    key == 'state' and value in ('Booted', 'Shutdown', 'Booting', 'Creating')):
                field['value'] = value
        selected[key] = field
    return {
        'kind': 'owned-device-descriptor-observation.v1',
        'descriptorRead': 'PASS', 'readiness': 'NOT_RUN', 'nativeApp': 'NOT_RUN',
        'fileBytes': len(data), 'fileSha256': hashlib.sha256(data).hexdigest(),
        'fileOwnerMatches': True, 'fileIdentityStable': True, 'symlinkRejected': True,
        'topLevelKeys': sorted(payload), 'fields': selected,
    }


def validate_descriptor_readback(observation, record):
    """Solo campi stringa confermati dalla cattura propria, mai state==3."""
    if (not isinstance(observation, dict) or
            observation.get('kind') != 'owned-device-descriptor-observation.v1' or
            observation.get('descriptorRead') != 'PASS' or
            any(observation.get(key) is not True for key in (
                'fileOwnerMatches', 'fileIdentityStable', 'symlinkRejected')) or
            type(observation.get('fileBytes')) is not int or
            not 0 < observation['fileBytes'] <= 65536 or
            not isinstance(observation.get('fileSha256'), str) or not re.fullmatch(
                r'[0-9a-f]{64}', observation['fileSha256'])):
        raise Failure(2, 'descriptor readback non qualificato')
    expected = {'UDID': record['device'], 'name': record['name'],
                'runtime': record['runtime'], 'deviceType': record['deviceType']}
    fields = observation.get('fields', {})
    if not isinstance(fields, dict):
        raise Failure(2, 'descriptor fields non qualificati')
    for key, wanted in expected.items():
        field = fields.get(key, {})
        if (not isinstance(wanted, str) or not isinstance(field, dict) or
                field.get('present') is not True or not isinstance(field.get('value'), str) or
                field.get('type') != 'str' or field.get('value') != wanted or
                key != 'deviceType' and field.get('matchesExpected') is not True):
            raise Failure(2, 'descriptor non coincide con ownership/runtime/type')


def valid_bootstrap_manager_pid(pid):
    return type(pid) is int and 0 < pid <= 2**31 - 1


def descriptor_attestation(before, after, bootstrap_manager_pid=None):
    legacy = bootstrap_manager_pid is None
    attestation = {
        'kind': LEGACY_DESCRIPTOR_KIND if legacy else DESCRIPTOR_KIND,
        'bootstatusExitCode': 0,
        'udidMatches': True, 'nameMatches': True, 'runtimeMatches': True,
        'deviceTypeMatches': True, 'descriptorReadbacksQualified': True,
        'descriptorBeforeSha256': before['fileSha256'],
        'descriptorAfterSha256': after['fileSha256'],
        'spawnExecutable': 'launchctl',
        'spawnArguments': ['list' if legacy else 'managerpid'], 'spawnStandalone': False,
        'spawnExitCode': 0, 'commandBudgetSeconds': READINESS_BUDGET,
        'globalPostBootInventory': 'NOT_RUN',
    }
    if not legacy:
        attestation['bootstrapManagerPid'] = bootstrap_manager_pid
    return attestation


def app_services_attestation(before, after, registry_digest, system_apps, legacy=False):
    if (not isinstance(registry_digest, str) or not re.fullmatch(r'[0-9a-f]{64}', registry_digest) or
            type(system_apps) is not int or not 1 <= system_apps <= 512):
        raise Failure(2, 'registro app del device non qualificato')
    attestation = {
        'kind': LEGACY_APP_SERVICES_KIND if legacy else APP_SERVICES_KIND,
        'bootstatusExitCode': 0, 'descriptorReadbacksQualified': True,
        'udidMatches': True, 'nameMatches': True, 'runtimeMatches': True,
        'deviceTypeMatches': True,
        'descriptorBeforeSha256': before['fileSha256'],
        'descriptorAfterSha256': after['fileSha256'],
        'appRegistryExitCode': 0, 'appRegistrySha256': registry_digest,
        'registeredSystemApps': system_apps, 'commandBudgetSeconds': READINESS_BUDGET,
        'globalPostBootInventory': 'NOT_RUN',
    }
    if legacy:
        attestation['deviceEnvironmentUdidMatches'] = True
    return attestation


def process_diagnostic(operation, error=None, **metadata):
    # Mai str(error), cmd, stdout, stderr o nomi/argomenti di processi altrui.
    detail = dict(operation=operation, **metadata)
    if error is not None:
        detail['errorType'] = type(error).__name__
        if isinstance(error, subprocess.TimeoutExpired):
            detail['timeoutSeconds'] = error.timeout
        elif isinstance(error, OSError):
            detail['errno'] = error.errno
        elif isinstance(error, Failure):
            detail['failureCode'] = error.code
    print('DIAGNOSTIC: ' + json.dumps(detail, sort_keys=True), flush=True)


def group_has_live_members(group):
    if type(group) is not int or group <= 0:
        process_diagnostic('kernelGroupProbe', reason='invalidOwnedPgid',
                           numericPgid=type(group) is int)
        raise Failure(1, 'process-group proprio invalido')
    try:
        os.killpg(group, 0)  # Esistenza/permessi, senza inviare un segnale.
    except ProcessLookupError:
        return False
    except PermissionError as error:
        # EPERM non prova assenza: anche un gruppo proprio zombie può darlo.
        # La probe ps originale resta decisiva e fallisce in modo chiuso.
        process_diagnostic('kernelGroupProbe', error, ownedPgid=group)
    except OSError as error:
        process_diagnostic('kernelGroupProbe', error, ownedPgid=group)
        raise
    # Solo metadati pgid/stato, mai argomenti o dati applicativi.
    try:
        result = subprocess.run(['ps', '-axo', 'pgid=,stat='], capture_output=True,
                                text=True, timeout=2, check=False)
    except (OSError, subprocess.TimeoutExpired) as error:
        process_diagnostic('psProbe', error, ownedPgid=group)
        raise
    if result.returncode:
        process_diagnostic('psProbe', ownedPgid=group, reason='exitStatus',
                           exitCode=result.returncode, rowCount=len(result.stdout.splitlines()))
        raise Failure(1, 'process-group probe fallita')
    alive = False
    rows = result.stdout.splitlines()
    for line in rows:
        fields = line.split()
        if len(fields) != 2 or not fields[0].isdigit():
            process_diagnostic('psProbe', ownedPgid=group, reason='shape',
                               rowCount=len(rows), fieldCount=len(fields),
                               numericPgid=bool(fields and fields[0].isdigit()))
            raise Failure(1, 'process-group probe non verificabile')
        if int(fields[0]) == group and not fields[1].startswith('Z'):
            alive = True
    return alive


def stop_owned_process(process):
    """Il leader terminato non dimostra che i discendenti siano terminati."""
    probe_error = None
    for sig in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(process.pid, sig)
        except ProcessLookupError:
            pass
        except PermissionError as error:
            if sig != signal.SIGKILL or error.errno != errno.EPERM:
                raise
            # Il rifiuto non prova quiescenza. Tentare solo il wait proprio
            # già bounded2 e mantenere lo stesso EPERM anche se il leader esce.
            try:
                process.wait(timeout=2)
            except (OSError, subprocess.SubprocessError, Failure):
                pass
            raise
        deadline = time.monotonic() + 5
        while True:
            try:
                if not group_has_live_members(process.pid):
                    process.wait(timeout=2)
                    if probe_error:
                        raise probe_error
                    return
            except (OSError, subprocess.TimeoutExpired, Failure) as error:
                probe_error = error
                break  # Il KILL del solo gruppo proprio viene comunque tentato.
            if time.monotonic() >= deadline:
                break
            time.sleep(0.05)
    if probe_error:
        raise probe_error
    process_diagnostic('ownedGroupVerification', ownedPgid=process.pid,
                       reason='liveMembersAfterKill')
    raise Failure(1, 'process-group proprio ancora attivo dopo cleanup bounded')


class IosOwnedRunner:
    def __init__(self, receipt=None):
        self.receipt = Path(receipt) if receipt else None
        self.record = None
        self.owns_receipt = False
        self.phase = 'initial'
        self.pending_signal = None
        self.process_cleanup_signal = None
        self.process_cleanup_failed = False
        self.observed_device_state = None
        self.observe_bootstatus = False
        self.before_readiness = None

    def interrupted(self, signum, _frame):
        if self.phase == 'process_cleanup':
            if self.process_cleanup_signal is None:
                self.process_cleanup_signal = signum
            return  # Quiescenza bounded prima di riproporre il primo segnale.
        if self.phase == 'create':
            # Create bounded30: acquisire UUID prima di reagire consente cleanup
            # quando TERM arriva tra la creazione e la risposta del provider.
            if self.pending_signal is None:
                self.pending_signal = signum
            return
        raise Failure(128 + signum, 'interrotto')

    def command(self, arguments, timeout, capture=False, input_text=None):
        print('+ ' + ' '.join(arguments), flush=True)
        stdin = {'stdin': subprocess.PIPE} if input_text is not None else {}
        process = subprocess.Popen(arguments, start_new_session=True,
                                   stdout=subprocess.PIPE if capture else None,
                                   text=True, **stdin)
        primary, output = None, ''
        try:
            if input_text is None:
                output, _ = process.communicate(timeout=timeout)
            else:
                output, _ = process.communicate(input=input_text, timeout=timeout)
            output = output or ''
            if process.returncode:
                primary = Failure(process.returncode if process.returncode > 0
                                  else 128 - process.returncode,
                                  'comando fallito', output)
        except subprocess.TimeoutExpired as error:
            captured = error.output or ''
            output = captured.decode() if isinstance(captured, bytes) else captured
            primary = Failure(124, f'timeout dopo {timeout}s', output)
        except BaseException as error:
            primary = error
        finally:
            previous_phase = self.phase
            self.phase = 'process_cleanup'
            self.process_cleanup_signal = None
            try:
                must_stop = primary is not None
                if not must_stop:
                    try:
                        must_stop = group_has_live_members(process.pid)
                    except (OSError, subprocess.TimeoutExpired, Failure) as error:
                        process_diagnostic('commandProbe', error, ownedPgid=process.pid)
                        self.process_cleanup_failed = True
                        must_stop = True
                        primary = Failure(1, 'probe processi non verificata', output)
                try:
                    # Anche successo del leader con figli rimasti va verificato.
                    if must_stop:
                        stop_owned_process(process)
                except (OSError, subprocess.TimeoutExpired, Failure) as error:
                    process_diagnostic('commandCleanup', error, ownedPgid=process.pid)
                    self.process_cleanup_failed = True
                    print('FAIL: cleanup del gruppo proprio non verificato', flush=True)
                    if primary is None:
                        primary = Failure(1, 'cleanup processi fallito', output)
            finally:
                self.phase = previous_phase
            if primary is None and self.process_cleanup_signal is not None:
                primary = Failure(128 + self.process_cleanup_signal,
                                  'interrotto durante cleanup processi', output)
        if primary is not None:
            raise primary
        return output

    def persist(self, exclusive=False):
        self.record['processCleanupFailed'] = bool(
            self.process_cleanup_failed or self.record.get('processCleanupFailed'))
        encoded = json.dumps(self.record, indent=2) + '\n'
        if exclusive:
            with os.fdopen(os.open(self.receipt, os.O_WRONLY | os.O_CREAT | os.O_EXCL,
                                   0o600), 'w') as output:
                output.write(encoded)
            self.owns_receipt = True
            return
        with tempfile.NamedTemporaryFile(mode='w', dir=self.receipt.parent,
                                         delete=False) as output:
            temporary = Path(output.name)
            output.write(encoded)
        try:
            os.replace(temporary, self.receipt)
        finally:
            temporary.unlink(missing_ok=True)

    def device_inventory(self):
        payload = json.loads(self.command(
            ['xcrun', 'simctl', 'list', 'devices', '--json'], 30, capture=True))
        inventory = payload.get('devices') if isinstance(payload, dict) else None
        if not isinstance(inventory, dict) or any(
                not isinstance(entries, list) or any(not isinstance(entry, dict) for entry in entries)
                for entries in inventory.values()):
            raise Failure(2, 'inventario Simulator non verificabile')
        return inventory

    def device_record(self, device):
        found = [(entry, runtime) for runtime, entries in self.device_inventory().items()
                 for entry in entries if entry.get('udid', '').lower() == device.lower()]
        if len(found) > 1:
            raise Failure(2, 'identità simulatore ambigua')
        return found[0] if found else (None, None)

    def create_command_quiesced(self):
        return (self.record.get('createCommandQuiesced') is True and
                self.record.get('processCleanupFailed') is False and not self.process_cleanup_failed)

    def may_recover_unknown_device(self):
        if not self.create_command_quiesced():
            return False
        if self.owns_receipt:
            return True
        run, attempt, job, sha = (os.environ.get(key, '') for key in OWNER_CONTEXT)
        # Solo step seriali della stessa job GitHub possono adottare un UUID
        # dopo l'uscita del processo che ha eseguito create.
        return (re.fullmatch(r'[1-9][0-9]*', run) is not None and
                re.fullmatch(r'[1-9][0-9]*', attempt) is not None and
                re.fullmatch(r'[A-Za-z_][A-Za-z0-9_-]*', job) is not None and
                re.fullmatch(r'[0-9a-f]{40}', sha) is not None)

    def recovered_device_record(self, device=None):
        record = self.record
        nonce = record.get('nonce')
        runtime = record.get('runtime')
        if (not self.create_command_quiesced() or record.get('creationStarted') is not True or
                not isinstance(nonce, str) or
                not re.fullmatch(r'[0-9a-f]{32}', nonce) or record.get('name') != PREFIX + nonce or
                not isinstance(runtime, str) or not re.fullmatch(
                    r'com\.apple\.CoreSimulator\.SimRuntime\.iOS-26-[0-9]+(?:-[0-9]+)?', runtime) or
                not PROFILE['descriptor_profile_matches'](record) or
                record.get('ownerContext') != {key: os.environ.get(key) for key in OWNER_CONTEXT} or
                (device is not None and (not isinstance(device, str) or not UUID.fullmatch(device)))):
            raise Failure(2, 'identità durevole insufficiente per recupero UUID')
        inventory = self.device_inventory()
        if runtime not in inventory:
            raise Failure(2, 'inventario privo del runtime proprio: cleanup non verificabile')
        rows = [(entry, entry_runtime) for entry_runtime, entries in inventory.items()
                for entry in entries]
        if any(not isinstance(entry.get('name'), str) or not entry['name'].strip() or
               not isinstance(entry.get('udid'), str) or not UUID.fullmatch(entry['udid'])
               for entry, _ in rows):
            raise Failure(2, 'identità inventario incompleta per recupero UUID')
        found = [(entry, entry_runtime) for entry, entry_runtime in rows
                 if entry.get('name') == record['name'] or
                 (device is not None and entry['udid'].lower() == device.lower())]
        if not found:
            return None, None
        if len(found) != 1:
            raise Failure(2, 'identità recuperata ambigua: nessuna mutazione')
        entry, observed_runtime = found[0]
        identifier = entry['udid']
        if (entry.get('name') != record['name'] or observed_runtime != runtime or
                entry.get('deviceTypeIdentifier') != record['deviceType'] or
                (device is not None and identifier.lower() != device.lower())):
            raise Failure(2, 'identità recuperata non coincide: nessuna mutazione')
        if sum(item['udid'].lower() == identifier.lower() for item, _ in rows) != 1:
            raise Failure(2, 'UUID recuperato ambiguo: nessuna mutazione')
        # Senza UUID da create questo processo non ha mai inviato boot.
        if entry.get('state') != 'Shutdown':
            raise Failure(2, 'simulatore recuperato non Shutdown: nessuna mutazione')
        return entry, observed_runtime

    def check_owned_environment(self, device):
        record = self.record
        if (record is None or
                device.lower() != str(record.get('device')).lower() or
                record.get('readinessMethod') != OWNED_ENVIRONMENT or
                record.get('bootstatusCompleted') is not True or
                record.get('cleanup') != 'NOT_RUN' or
                record.get('processCleanupFailed')):
            raise Failure(2, 'readiness per-device priva di ownership/bootstatus attuale')
        runtime_version = record.get('runtimeVersion')
        if (not isinstance(runtime_version, str) or not re.fullmatch(
                r'26\.[0-9]+(?:\.[0-9]+)?', runtime_version) or
                record.get('runtime') != 'com.apple.CoreSimulator.SimRuntime.iOS-' +
                runtime_version.replace('.', '-') or
                record.get('name') != PREFIX + record.get('nonce', '')):
            raise Failure(2, 'identità runtime/name per-device invalida')
        expected = (
            ('SIMULATOR_UDID', device),
            ('SIMULATOR_DEVICE_NAME', record['name']),
            ('SIMULATOR_RUNTIME_VERSION', runtime_version),
        )
        # Un budget totale equivalente all'inventory precedente, mai 3x30s.
        # Spawn senza --standalone richiede il launchd del device Booted: il
        # semplice simctl getenv consente anche Booting e qui non è sufficiente.
        deadline = time.monotonic() + READINESS_BUDGET
        for variable, wanted in expected:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise Failure(124, 'budget readiness per-device esaurito')
            observed = self.command(
                ['xcrun', 'simctl', 'spawn', device, 'launchctl', 'getenv', variable],
                min(READINESS_BUDGET, remaining), capture=True).strip()
            matches = (observed.lower() == wanted.lower()
                       if variable == 'SIMULATOR_UDID' else observed == wanted)
            if not matches:
                raise Failure(2, 'readiness per-device non coincide con ownership/runtime')
        self.observed_device_state = 'Booted'
        record['readinessAttestation'] = {
            'kind': READINESS_KIND, 'bootstatusExitCode': 0,
            'udidMatches': True, 'nameMatches': True, 'runtimeVersionMatches': True,
            'commandBudgetSeconds': READINESS_BUDGET,
            'globalPostBootInventory': 'NOT_RUN',
        }
        return True

    def require_descriptor_context(self, device):
        record = self.record
        context = {key: os.environ.get(key) for key in OWNER_CONTEXT}
        if (record is None or not isinstance(record.get('device'), str) or
                device.lower() != record['device'].lower() or
                record.get('readinessMethod') not in DESCRIPTOR_PROFILES or
                record.get('creationStarted') is not True or
                record.get('bootstatusCompleted') is not True or
                record.get('cleanup') != 'NOT_RUN' or
                record.get('processCleanupFailed') or self.process_cleanup_failed or
                record.get('ownerContext') != context or
                any(not isinstance(value, str) or not value for value in context.values()) or
                not re.fullmatch(r'[0-9a-f]{32}', record.get('nonce', '')) or
                record.get('name') != PREFIX + record['nonce'] or
                not PROFILE['descriptor_profile_matches'](record) or
                not isinstance(record.get('runtime'), str) or not re.fullmatch(
                    r'com\.apple\.CoreSimulator\.SimRuntime\.iOS-26-[0-9]+(?:-[0-9]+)?',
                    record['runtime'])):
            raise Failure(2, 'descriptor readiness senza ownership/bootstatus attuale')
        observation = record.get('ownedDescriptorObservation')
        if ('ownedDescriptorObservation' in record and
                (not isinstance(observation, dict) or observation.get('descriptorRead') != 'PASS')):
            raise Failure(2, 'osservazione descriptor fallita: nessuna promozione')
        return record

    def native_install_descriptor(self, device):
        deadline = time.monotonic() + READINESS_BUDGET
        record = self.require_descriptor_context(device)
        if (record.get('readinessMethod') != OWNED_NATIVE_INSTALL or
                record.get('launchMode') != 'headless' or record.get('ready') is not False):
            raise Failure(2, 'device non qualificato per installazione nativa')
        observation = owned_descriptor_observation(record)
        validate_descriptor_readback(observation, record)
        if time.monotonic() >= deadline:
            raise Failure(124, 'budget descriptor per installazione esaurito')
        return observation

    def check_owned_descriptor(self, device):
        record = self.require_descriptor_context(device)
        was_ready = record.get('ready') is True
        record['ready'] = False
        record.pop('readinessAttestation', None)
        record.pop('descriptorReadback', None)
        self.persist()  # Nessuna proof durevole precedente copre questo recheck.
        deadline = time.monotonic() + READINESS_BUDGET

        def remaining_budget():
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise Failure(124, 'budget descriptor readiness esaurito')
            return min(READINESS_BUDGET, remaining)

        remaining_budget()
        before = owned_descriptor_observation(record)
        validate_descriptor_readback(before, record)
        application_services = record['readinessMethod'] == OWNED_APP_SERVICES
        if application_services:
            registry_digest, system_apps = self.observe_app_services(record['device'], remaining_budget)
        else:
            # Spawn ordinario di launchctl nel device, mai comando host o standalone.
            manager_pid_text = self.command(
                ['xcrun', 'simctl', 'spawn', record['device'], 'launchctl', 'managerpid'],
                remaining_budget(), capture=True).strip()
            remaining_budget()
            if not re.fullmatch(r'[1-9][0-9]{0,9}', manager_pid_text):
                raise Failure(2, 'PID bootstrap launchd non valido')
            manager_pid = int(manager_pid_text)
            if not valid_bootstrap_manager_pid(manager_pid):
                raise Failure(2, 'PID bootstrap launchd non valido')
        after = owned_descriptor_observation(record)
        validate_descriptor_readback(after, record)
        remaining_budget()
        # Ogni lettura ha il proprio pin FD/path/owner; CoreSimulator può
        # riscrivere atomicamente il plist fra le letture mantenendo la stessa
        # identità semantica. I due hash restano evidence separate, non equality.
        if (record.get('ownerContext') != {key: os.environ.get(key) for key in OWNER_CONTEXT} or
                record.get('cleanup') != 'NOT_RUN' or record.get('processCleanupFailed') or
                self.process_cleanup_failed):
            raise Failure(2, 'identità/context descriptor cambiati durante readiness')
        record['descriptorReadback'] = {'before': before, 'after': after}
        record['readinessAttestation'] = (
            app_services_attestation(before, after, registry_digest, system_apps)
            if application_services else descriptor_attestation(before, after, manager_pid))
        record['ready'] = was_ready
        self.observed_device_state = 'Booted'
        self.persist()
        return True

    def observe_app_services(self, device, remaining_budget):
        # La coppia di descriptor verifica lo UUID: il probe reale interroga
        # direttamente il servizio app sullo stesso UUID e non il suo ambiente.
        registry = self.command(['xcrun', 'simctl', 'listapps', device],
                                remaining_budget(), capture=True)
        payload = registry.encode()
        if not 0 < len(payload) <= 1024 * 1024:
            raise Failure(2, 'registro app vuoto o oltre il limite')
        apps = json.loads(self.command(['plutil', '-convert', 'json', '-o', '-', '--', '-'],
                                       remaining_budget(), capture=True, input_text=registry))
        if not isinstance(apps, dict) or not 1 <= len(apps) <= 512:
            raise Failure(2, 'registro app del device non valido')
        system_apps = sum(isinstance(entry, dict) and entry.get('ApplicationType') == 'System' and
                          entry.get('CFBundleIdentifier') == bundle_id
                          for bundle_id, entry in apps.items())
        return hashlib.sha256(payload).hexdigest(), system_apps

    def check_device(self, device, ready=False, owned=False):
        if not UUID.fullmatch(device):
            raise Failure(2, 'UUID simulatore invalido')
        if ready and owned and self.record is not None and \
                self.record.get('readinessMethod') == OWNED_ENVIRONMENT:
            return self.check_owned_environment(device)
        if ready and owned and self.record is not None and \
                self.record.get('readinessMethod') in DESCRIPTOR_METHODS:
            return self.check_owned_descriptor(device)
        if ready and owned and self.record is not None and \
                self.record.get('readinessMethod') == OWNED_NATIVE_INSTALL:
            raise Failure(2, 'i servizi app richiedono installazione e processo nativi')
        if owned and self.record is not None and self.record.get('recoveredFromInventory') is True:
            entry, runtime = self.recovered_device_record(device)
        else:
            entry, runtime = self.device_record(device)
        self.observed_device_state = entry.get('state') if entry else None
        if entry is None:
            if ready:
                raise Failure(2, 'simulatore richiesto assente')
            return False
        if owned and (entry.get('name') != self.record['name'] or
                      runtime != self.record['runtime'] or
                      ('simulatorProfile' in self.record and
                       entry.get('deviceTypeIdentifier') != self.record['deviceType'])):
            raise Failure(2, 'ownership simulatore non coincide: nessuna mutazione')
        if ready and (not entry.get('isAvailable') or entry.get('state') != 'Booted'):
            raise Failure(2, 'simulatore richiesto non Booted/disponibile')
        return True

    def prepare(self, headless=False, readiness_attestation='inventory', observe_descriptor=False,
                simulator_profile=None):
        self.record = {'schemaVersion': 1, 'nonce': uuid.uuid4().hex, 'deviceType': OWNED_DEVICE_TYPE,
                       'device': None, 'creationStarted': False, 'cleanup': 'NOT_RUN'}
        if readiness_attestation not in ('inventory', OWNED_ENVIRONMENT, *DESCRIPTOR_PROFILES):
            raise Failure(2, 'metodo readiness non autorizzato')
        if readiness_attestation == OWNED_NATIVE_INSTALL and not headless:
            raise Failure(2, 'installazione nativa richiede un simulatore headless')
        if simulator_profile is not None and (simulator_profile != PROFILE['CI_PROFILE'] or
                                               readiness_attestation not in DESCRIPTOR_PROFILES):
            raise Failure(2, 'profilo Simulator richiesto senza readiness descriptor')
        if readiness_attestation != 'inventory':
            self.record['readinessMethod'] = readiness_attestation
        if simulator_profile is not None:
            self.record.update(simulatorProfile=simulator_profile, deviceType=PROFILE['CI_DEVICE'],
                               runtime=PROFILE['CI_RUNTIME'], runtimeVersion=PROFILE['CI_RUNTIME_VERSION'])
        self.record['ownerContext'] = {key: os.environ.get(key) for key in OWNER_CONTEXT}
        self.record['name'] = PREFIX + self.record['nonce']
        if headless:
            self.record['launchMode'] = 'headless'
        self.persist(exclusive=True)  # Nessuna creazione se la receipt esiste.
        if not headless:
            developer = os.environ.get('DEVELOPER_DIR') or self.command(
                ['xcode-select', '-p'], 15, capture=True).strip()
            simulator = developer + '/Applications/Simulator.app'
            if not Path(simulator).is_dir():
                raise Failure(2, 'Simulator.app assente nella toolchain selezionata')
        payload = json.loads(self.command(['xcrun', 'simctl', 'list', 'runtimes',
                                          '--json'], 30, capture=True))
        available = [runtime for runtime in payload['runtimes']
                     if runtime.get('isAvailable') and runtime['identifier'].startswith(
                         'com.apple.CoreSimulator.SimRuntime.iOS-26-')]
        if simulator_profile is not None:
            available = [runtime for runtime in available if runtime['identifier'] == PROFILE['CI_RUNTIME']
                         and runtime['version'] == PROFILE['CI_RUNTIME_VERSION']]
            if len(available) != 1:
                raise Failure(2, 'runtime iOS 26.2 del profilo richiesto assente o ambiguo')
        if not available:
            raise Failure(2, 'runtime iOS26 compatibile assente')
        runtime = max(available, key=lambda row: tuple(map(int, row['version'].split('.'))))
        self.record['runtime'] = runtime['identifier']
        if readiness_attestation != 'inventory':
            self.record['runtimeVersion'] = runtime['version']
        self.record['creationStarted'] = True
        self.persist()
        self.phase = 'create'
        creation_failure, device = None, ''
        try:
            device = self.command(['xcrun', 'simctl', 'create', self.record['name'],
                                  self.record.get('deviceType', OWNED_DEVICE_TYPE),
                                  self.record['runtime']], 30, capture=True).strip()
        except Failure as error:
            creation_failure, device = error, error.output.strip()
        self.phase = 'prepare'
        if UUID.fullmatch(device):
            self.record['device'] = device
            self.persist()  # Ownership durevole prima di boot/open.
        elif not self.process_cleanup_failed and self.record.get('processCleanupFailed') is False:
            # command() è tornato dopo la verifica di quiescenza del proprio gruppo.
            self.record['createCommandQuiesced'] = True
            try:
                self.persist()
            except OSError:
                self.record.pop('createCommandQuiesced')
                print('FAIL: quiescenza create non persistita', flush=True)
        if self.pending_signal:
            raise Failure(128 + self.pending_signal, 'interrotto durante create')
        if creation_failure:
            raise creation_failure
        if not self.record['device']:
            raise Failure(2, 'create non ha restituito un UUID verificabile')
        created_identity_matched = self.check_device(device, owned=True)
        if readiness_attestation == OWNED_NATIVE_INSTALL and created_identity_matched is not True:
            raise Failure(2, 'identità inventario iniziale non attestata')
        self.command(['xcrun', 'simctl', 'boot', device], 60)
        if not headless:
            self.command(['open', '-a', simulator, '--args', '-CurrentDeviceUDID', device], 60)
        if self.observe_bootstatus:
            if created_identity_matched is True:
                # Fatti della sequenza esistente: create0, check identita proprio,
                # boot0; nessuna nuova query o attestazione di completamento boot.
                proof = {key: self.record[key] for key in (
                    'device', 'name', 'nonce', 'runtime', 'deviceType', 'ownerContext')}
                proof.update(kind='owned-created-boot-command.v1', createExitCode=0,
                             inventoryIdentityMatched=True, bootCommandExitCode=0)
                self.record['bootstatusObservationOwnership'] = proof
            else:
                self.record['bootstatusObservation'] = {
                    'result': 'NOT_RUN', 'reason': 'createdIdentityNotMatched',
                }
            self.persist()
        self.command(['xcrun', 'simctl', 'bootstatus', device, '-b'], 300)
        if readiness_attestation != 'inventory' or observe_descriptor:
            self.record['bootstatusCompleted'] = True
            self.persist()
        if self.before_readiness is not None:
            # Solo il guest può anticipare la propria build. La verifica del
            # dispositivo e il suo budget restano interamente successivi.
            self.before_readiness(self)
        if observe_descriptor:
            try:
                self.record['ownedDescriptorObservation'] = owned_descriptor_observation(self.record)
            except (Failure, OSError, ValueError) as error:
                if isinstance(error, Failure) and error.code >= 128:
                    raise
                self.record['ownedDescriptorObservation'] = {
                    'kind': 'owned-device-descriptor-observation.v1',
                    'descriptorRead': 'FAIL', 'readiness': 'NOT_RUN', 'nativeApp': 'NOT_RUN',
                    'errorType': type(error).__name__,
                }
            self.persist()
        if readiness_attestation == OWNED_NATIVE_INSTALL:
            self.record['ready'] = False
            self.record['installOwnerDescriptor'] = self.native_install_descriptor(device)
        else:
            self.check_device(device, ready=True, owned=True)
            self.record['ready'] = True
        self.persist()
        return device

    def load(self):
        metadata = self.receipt.lstat()
        if not stat.S_ISREG(metadata.st_mode) or metadata.st_uid != os.geteuid() or \
                metadata.st_mode & 0o077:
            raise Failure(2, 'receipt ownership non privata/regolare')
        record = json.loads(self.receipt.read_text())
        if record.get('schemaVersion') != 1 or not re.fullmatch(
                r'[0-9a-f]{32}', record.get('nonce', '')) or \
                record.get('name') != PREFIX + record['nonce']:
            raise Failure(2, 'receipt ownership invalida')
        if record.get('ownerContext') != {key: os.environ.get(key) for key in OWNER_CONTEXT}:
            raise Failure(2, 'receipt di altra run/job/revisione: nessuna mutazione')
        if ('createCommandQuiesced' in record and
                (record['createCommandQuiesced'] is not True or
                 type(record.get('processCleanupFailed')) is not bool)):
            raise Failure(2, 'receipt quiescenza create incompleta')
        if 'recoveredFromInventory' in record and (record['recoveredFromInventory'] is not True or
                                                  record.get('createCommandQuiesced') is not True):
            raise Failure(2, 'receipt UUID recuperato senza quiescenza attestata')
        method = record.get('readinessMethod')
        if method is not None and method not in (OWNED_ENVIRONMENT, *DESCRIPTOR_PROFILES):
            raise Failure(2, 'receipt metodo readiness invalido')
        if 'simulatorProfile' in record and (method not in DESCRIPTOR_PROFILES or
                                             not PROFILE['descriptor_profile_matches'](record)):
            raise Failure(2, 'receipt profilo Simulator invalido')
        if method == OWNED_NATIVE_INSTALL:
            if ('readinessAttestation' in record or
                    record.get('launchMode') != 'headless' or record.get('ready') is True):
                raise Failure(2, 'receipt installazione nativa invalida')
            if 'installOwnerDescriptor' in record:
                validate_descriptor_readback(record['installOwnerDescriptor'], record)
        if method == OWNED_ENVIRONMENT and record.get('ready'):
            expected = {
                'kind': READINESS_KIND, 'bootstatusExitCode': 0,
                'udidMatches': True, 'nameMatches': True, 'runtimeVersionMatches': True,
                'commandBudgetSeconds': READINESS_BUDGET,
                'globalPostBootInventory': 'NOT_RUN',
            }
            if record.get('bootstatusCompleted') is not True or \
                    record.get('readinessAttestation') != expected:
                raise Failure(2, 'receipt readiness per-device non attestata')
        if method in DESCRIPTOR_METHODS and record.get('ready'):
            readback = record.get('descriptorReadback')
            if (record.get('bootstatusCompleted') is not True or
                    record.get('creationStarted') is not True or
                    not PROFILE['descriptor_profile_matches'](record) or
                    not isinstance(readback, dict) or set(readback) != {'before', 'after'}):
                raise Failure(2, 'receipt descriptor readiness non attestata')
            validate_descriptor_readback(readback['before'], record)
            validate_descriptor_readback(readback['after'], record)
            actual = record.get('readinessAttestation')
            if not isinstance(actual, dict):
                raise Failure(2, 'receipt descriptor attestazione invalida')
            if method == OWNED_APP_SERVICES:
                expected = app_services_attestation(readback['before'], readback['after'],
                    actual.get('appRegistrySha256'), actual.get('registeredSystemApps'),
                    legacy=actual.get('kind') == LEGACY_APP_SERVICES_KIND)
            else:
                manager_pid = None
                if actual.get('kind') != LEGACY_DESCRIPTOR_KIND:
                    manager_pid = actual.get('bootstrapManagerPid')
                    if not valid_bootstrap_manager_pid(manager_pid):
                        raise Failure(2, 'receipt descriptor PID bootstrap non valido')
                expected = descriptor_attestation(readback['before'], readback['after'], manager_pid)
            if (actual != expected or
                    any(type(actual.get(key)) is not type(value) for key, value in expected.items())):
                raise Failure(2, 'receipt descriptor attestazione invalida')
        self.record = record

    def cleanup(self):
        self.phase = 'cleanup'
        if not self.owns_receipt:
            self.load()
        # Solo receipt acquisita con O_EXCL o appena validata da load().
        attempts = self.record.setdefault('cleanupAttempts', [])
        if not isinstance(attempts, list):
            raise Failure(2, 'receipt tentativi cleanup invalida')
        incomplete = any(attempt.get('result') == 'NOT_RUN' for attempt in attempts)
        process_failed = bool(self.process_cleanup_failed or self.record.get('processCleanupFailed'))
        failed = process_failed or self.record.get('cleanup') == 'FAIL'
        attempt = {'attempt': len(attempts) + 1, 'result': 'NOT_RUN',
                   'resourceCleanup': 'NOT_RUN', 'processCleanupFailed': process_failed}
        attempts.append(attempt)
        if failed:
            self.record['cleanup'] = 'FAIL'
        self.persist()  # Flag durevole prima di inventory/readback che possono sollevare.
        primary = None
        try:
            resource_result = self.cleanup_device()
        except (Failure, OSError, ValueError, KeyError) as error:
            primary, resource_result = error, 'FAIL'
            attempt['errorType'] = type(error).__name__
        process_failed = bool(self.process_cleanup_failed or self.record.get('processCleanupFailed'))
        failed = failed or process_failed or resource_result == 'FAIL'
        self.record['cleanup'] = 'FAIL' if failed else 'BLOCKED' if incomplete else resource_result
        attempt.update(result=self.record['cleanup'], resourceCleanup=resource_result,
                       processCleanupFailed=process_failed)
        try:
            self.persist()
        except (OSError, ValueError, KeyError) as error:
            print(f'FAIL: persistenza cleanup ({type(error).__name__})', flush=True)
            if primary is None:
                primary = error
        if primary is not None:
            raise primary
        return self.record['cleanup'] == 'PASS'

    def cleanup_device(self):
        device = self.record.get('device')
        if not device:
            if self.record.get('creationStarted') is False:
                return 'PASS'
            if self.record.get('creationStarted') is not True:
                raise Failure(2, 'receipt stato creazione invalido')
            # Le ricevute storiche prive del tipo non identificano un device recuperabile.
            if 'deviceType' not in self.record or not self.may_recover_unknown_device():
                return 'BLOCKED'
            entry, _ = self.recovered_device_record()
            if entry is None:
                return 'BLOCKED'
            device = entry['udid']
            self.record.update(device=device, recoveredFromInventory=True)
            self.persist()
        # Identità diversa impedisce sia shutdown sia delete.
        if not self.check_device(device, owned=True):
            return 'PASS'
        failed = False
        actions = ('delete',) if self.observed_device_state == 'Shutdown' else ('shutdown', 'delete')
        for action in actions:
            try:
                self.command(['xcrun', 'simctl', action, device], 30)
            except (OSError, Failure) as error:
                failed = True
                print(f'FAIL: cleanup {action} {type(error).__name__}', flush=True)
        if self.check_device(device, owned=True):
            failed = True
        return 'FAIL' if failed else 'PASS'

    def smoke(self, device):
        self.phase = 'smoke'
        primary = None
        try:
            if self.receipt is None:
                raise Failure(2, 'smoke --device richiede la receipt privata della run')
            if self.record is None:
                self.load()
            if not UUID.fullmatch(device) or device.lower() != str(
                    self.record.get('device')).lower():
                raise Failure(2, 'UUID smoke non coincide con la receipt: nessuna mutazione')
            if not self.record.get('ready') or self.record.get('cleanup') != 'NOT_RUN' or \
                    self.record.get('processCleanupFailed'):
                raise Failure(2, 'receipt smoke non pronta o cleanup precedente fallito')
            self.check_device(device, ready=True, owned=True)
            self.command(SMOKE + ['-d', device], 900)
        except (Failure, OSError, ValueError, KeyError) as error:
            primary = error
        finally:
            if self.record is not None and self.process_cleanup_failed:
                try:
                    self.persist()
                except (OSError, ValueError, KeyError) as error:
                    print(f'FAIL: persistenza cleanup processi ({type(error).__name__})', flush=True)
                    if primary is None:
                        primary = Failure(2, 'receipt cleanup processi non aggiornata')
        if primary is not None:
            raise primary


def main(argv=None, *, before_readiness=None):
    parser = argparse.ArgumentParser(description=__doc__)
    subcommands = parser.add_subparsers(dest='action', required=True)
    prepare = subcommands.add_parser('prepare')
    prepare.add_argument('--receipt', required=True)
    prepare.add_argument('--github-output')
    prepare.add_argument('--headless', action='store_true',
                         help='prepara il solo simulatore proprio via simctl, senza interfaccia GUI')
    prepare.add_argument('--simulator-profile', choices=(PROFILE['CI_PROFILE'],))
    prepare.add_argument('--readiness-attestation',
                         choices=('inventory', OWNED_ENVIRONMENT, *DESCRIPTOR_PROFILES), default='inventory',
                         help='opt-in per-device; inventory globale resta il comportamento storico')
    prepare.add_argument('--observe-owned-descriptor', action='store_true',
                         help='osserva solo metadata del UUID creato; non sostituisce readiness')
    prepare.add_argument('--observe-readiness', action='store_true',
                         help='un campione bounded del solo PID/UUID readiness; non sostituisce il gate')
    prepare.add_argument('--observe-bootstatus', action='store_true',
                         help='un campione bounded del solo PID/UUID durante bootstatus300 proprio')
    prepare.add_argument('--trace-processes', action='store_true',
                         help='metadati passivi dei processi; senza observer usa .processes.jsonl')
    cleanup = subcommands.add_parser('cleanup')
    cleanup.add_argument('--receipt', required=True)
    smoke = subcommands.add_parser('smoke')
    smoke.add_argument('--device')
    smoke.add_argument('--receipt', default=os.environ.get('CMC_IOS_OWNED_RECEIPT'))
    options = parser.parse_args(argv)
    standalone = options.action == 'smoke' and options.device is None
    receipt = getattr(options, 'receipt', None)
    if standalone:
        receipt = Path(tempfile.mkdtemp(prefix='cmc-ios-owned-')) / 'receipt.json'
    runner = IosOwnedRunner(receipt)
    if before_readiness is not None:
        if (options.action != 'prepare' or not options.headless or not options.trace_processes or
                options.readiness_attestation != OWNED_DESCRIPTOR or options.observe_bootstatus or
                options.observe_readiness or options.observe_owned_descriptor):
            parser.error('build guest solo per prepare headless con traccia passiva e launchd')
        runner.before_readiness = before_readiness
    for signum in (signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, runner.interrupted)
    trace_context = contextlib.nullcontext()
    observe_readiness = getattr(options, 'observe_readiness', False)
    observe_bootstatus = getattr(options, 'observe_bootstatus', False)
    trace_processes = getattr(options, 'trace_processes', False)
    passive_trace = trace_processes and not (observe_readiness or observe_bootstatus)
    if observe_bootstatus:
        runner.observe_bootstatus = True
    if trace_processes or observe_readiness or observe_bootstatus:
        if (observe_readiness or observe_bootstatus) and options.readiness_attestation != OWNED_DESCRIPTOR:
            parser.error('le osservazioni native richiedono owned-descriptor-launchd')
        spec = importlib.util.spec_from_file_location(
            'ios_readiness_trace', Path(__file__).with_name('trace-ios-owned-process.py'))
        trace = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(trace)
        trace_context = trace.trace_processes(
            Path(receipt).with_suffix('.processes.jsonl' if passive_trace else
                '.readiness.jsonl' if observe_readiness else '.bootstatus.jsonl'),
            readiness_record=(lambda: runner.record) if observe_readiness else None,
            readiness_cleanup_failed=(lambda: setattr(runner, 'process_cleanup_failed', True))
                if observe_readiness or observe_bootstatus else None,
            bootstatus_record=(lambda: runner.record if runner.owns_receipt else None)
                if observe_bootstatus else None,
            bootstatus_destination=Path(receipt).with_suffix('.bootstatus.jsonl')
                if observe_readiness and observe_bootstatus else None)
    primary = 0
    must_cleanup = options.action == 'cleanup'
    cleanup_attempted = False

    def cleanup_owned():
        nonlocal primary, cleanup_attempted
        cleanup_attempted = True
        # Non interrompere il cleanup proprio per un secondo TERM/INT.
        for signum in (signal.SIGTERM, signal.SIGINT):
            signal.signal(signum, signal.SIG_IGN)
        try:
            if not runner.cleanup() and primary == 0:
                primary = 1
        except (Failure, OSError, ValueError, KeyError) as error:
            print(f'FAIL: cleanup non verificato ({type(error).__name__})', flush=True)
            if primary == 0:
                primary = 1

    trace_entered = False
    try:
        with trace_context:
            trace_entered = True
            try:
                if options.action == 'prepare' or standalone:
                    device = runner.prepare(
                        headless=getattr(options, 'headless', False),
                        readiness_attestation=getattr(options, 'readiness_attestation', 'inventory'),
                        observe_descriptor=getattr(options, 'observe_owned_descriptor', False),
                        simulator_profile=getattr(options, 'simulator_profile', None))
                    if options.action == 'prepare' and options.github_output:
                        with open(options.github_output, 'a') as output:
                            output.write('device_id=' + device + '\n')
                    if options.action == 'prepare':
                        if options.readiness_attestation == OWNED_NATIVE_INSTALL:
                            print('PASS: identità boot del simulatore attestata per installazione nativa',
                                  flush=True)
                        else:
                            print('READY: simulatore proprio preparato per smoke e visual', flush=True)
                if options.action == 'smoke':
                    runner.smoke(device if standalone else options.device)
            except (Failure, OSError, ValueError, KeyError) as error:
                primary = error.code if isinstance(error, Failure) else 2
                print(f'FAIL: {error}', flush=True)
                must_cleanup = must_cleanup or runner.owns_receipt
            finally:
                must_cleanup = must_cleanup or (standalone and runner.owns_receipt)
                if must_cleanup:
                    cleanup_owned()
    except (Failure, OSError, ValueError, KeyError) as error:
        # Il codice primario gia ottenuto non viene sostituito da un errore
        # di persistenza/chiusura del tracer. Nessun output privato dell'errore.
        print('FAIL: evidence trace (' + type(error).__name__ + ')', flush=True)
        if primary == 0:
            primary = error.code if isinstance(error, Failure) else 2
        if runner.owns_receipt and isinstance(runner.record, dict):
            detail = {'result': 'FAIL', 'errorType': type(error).__name__,
                      'phase': 'exit' if trace_entered else 'enter'}
            if observe_readiness and getattr(error, 'trace_kind', 'readiness') == 'readiness':
                runner.record['readinessTraceEvidence'] = detail
            if observe_bootstatus and getattr(error, 'trace_kind', 'bootstatus') == 'bootstatus':
                runner.record['bootstatusTraceEvidence'] = detail
            if passive_trace and getattr(error, 'trace_kind', 'process') == 'process':
                runner.record['processTraceEvidence'] = detail
        # Se __exit__ fallisce dopo prepare PASS il finally interno non aveva
        # motivo di distruggere il device: farlo ora con le stesse guardie.
        if runner.owns_receipt and not cleanup_attempted:
            cleanup_owned()
        if runner.owns_receipt and isinstance(runner.record, dict):
            try:
                runner.persist()
            except (Failure, OSError, ValueError, KeyError) as persistence_error:
                print('FAIL: evidence trace non persistita (' +
                      type(persistence_error).__name__ + ')', flush=True)
    return primary


if __name__ == '__main__':
    raise SystemExit(main())
