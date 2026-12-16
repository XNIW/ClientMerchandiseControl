"""Own one Simulator for the legacy Client main smoke and visual job."""

import errno
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time
import uuid

import ios_shell_app_services as services
from ios_shell_smoke import SmokeFailure, run_native_smoke


UUID = re.compile(r'[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}')


def group_has_live_members(group):
    try:
        os.killpg(group, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        pass  # EPERM can also describe a zombie; it is not absence proof.
    result = subprocess.run(['ps', '-axo', 'pgid=,stat='], capture_output=True,
                            text=True, timeout=2, check=False)
    rows = [line.split() for line in result.stdout.splitlines()]
    if result.returncode or not rows or any(len(row) != 2 or not row[0].isdigit() for row in rows):
        raise SmokeFailure('probe del gruppo processi non verificabile')
    return any(int(pgid) == group and not state.startswith('Z') for pgid, state in rows)


def stop_owned_process(child):
    probe_error = None
    for signum in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(child.pid, signum)
        except ProcessLookupError:
            pass
        except PermissionError as error:
            if signum != signal.SIGKILL or error.errno != errno.EPERM:
                raise
            try:
                child.wait(timeout=2)
            except (OSError, subprocess.SubprocessError):
                pass
            raise
        until = time.monotonic() + 5
        while True:
            try:
                if not group_has_live_members(child.pid):
                    child.wait(timeout=2)
                    if probe_error is not None:
                        raise probe_error
                    return
            except (OSError, subprocess.TimeoutExpired, SmokeFailure) as error:
                probe_error = error
                break
            if time.monotonic() >= until:
                break
            time.sleep(0.05)
    if probe_error is not None:
        raise probe_error
    raise SmokeFailure('gruppo processi ancora attivo dopo cleanup')


class CommandFailure(SmokeFailure):
    def __init__(self, reason, code, output=''):
        super().__init__(reason, code)
        self.output = output


class SimulatorOwner:
    def __init__(self, runtime, device_type, directory):
        self.runtime, self.device_type = runtime, device_type
        self.nonce = uuid.uuid4().hex
        self.name = services.PREFIX + self.nonce
        self.devices_root = None  # Test-only injection. The CLI uses the actual device directory.
        self.device = None
        self.creating = False
        self.pending_signal = None
        self.process_cleanup_failed = False
        self.receipt = dict(schemaVersion=1, name=self.name, runtime=runtime,
                            nonce=self.nonce, deviceType=device_type, creationStarted=False, cleanup='NOT_RUN',
                            ownerContext={key: os.environ.get(key) for key in services.OWNER_CONTEXT})
        self.path = Path(directory) / self.name / 'runner.json'

    def persist(self):
        self.path.parent.mkdir(parents=True, mode=0o700, exist_ok=True)
        pending = self.path.with_suffix('.partial')
        with pending.open('x') as stream:
            json.dump(self.receipt, stream, indent=2)
            stream.write('\n')
            stream.flush()
            os.fsync(stream.fileno())
        pending.replace(self.path)

    def interrupted(self, signum, _frame):
        if self.creating:
            self.pending_signal = self.pending_signal or signum
            return  # Keep the one bounded create alive long enough to acquire its UUID.
        raise SystemExit(128 + signum)

    def command(self, arguments, timeout, *, capture=False, input_text=None, check=True):
        print('+ ' + ' '.join(arguments), flush=True)
        child = subprocess.Popen(arguments, start_new_session=True, text=True,
            stdin=subprocess.PIPE if input_text is not None else None,
            stdout=subprocess.PIPE if capture else None,
            stderr=subprocess.PIPE if capture else None)
        primary, output = None, ''
        try:
            result, _ = child.communicate(input_text, timeout=timeout)
            output = (result or '').strip()
            if check and child.returncode:
                code = child.returncode if child.returncode > 0 else 128 - child.returncode
                primary = CommandFailure('comando fallito', code, output)
        except subprocess.TimeoutExpired as error:
            captured = error.output or ''
            output = captured.decode(errors='replace') if isinstance(captured, bytes) else captured
            primary = CommandFailure(f'timeout dopo {timeout:.2f}s', 124, output.strip())
        except BaseException as error:
            primary = error
        try:
            must_stop = primary is not None or group_has_live_members(child.pid)
        except (OSError, subprocess.TimeoutExpired, SmokeFailure) as error:
            self.process_cleanup_failed = True
            print(f'FAIL: probe gruppo proprio non verificata ({type(error).__name__})', flush=True)
            primary = primary or CommandFailure('probe gruppo proprio non verificata', 1, output)
            must_stop = True
        try:
            if must_stop:
                stop_owned_process(child)
        except (OSError, subprocess.TimeoutExpired, SmokeFailure) as error:
            self.process_cleanup_failed = True
            print(f'FAIL: custodia gruppo proprio non verificata ({type(error).__name__})', flush=True)
            if primary is None:
                primary = CommandFailure('cleanup gruppo proprio non verificato', 1, output)
        if primary is not None:
            raise primary
        return output if check else (child.returncode, output)

    def owned_entry(self, timeout=30):
        inventory = json.loads(self.command(['xcrun', 'simctl', 'list', 'devices', '--json'],
                                            timeout, capture=True))
        devices = inventory.get('devices') if isinstance(inventory, dict) else None
        if not isinstance(devices, dict) or any(not isinstance(rows, list) or
                any(not isinstance(row, dict) for row in rows) for rows in devices.values()):
            raise SmokeFailure('inventory simulatori non verificabile')
        matches = [(runtime, row) for runtime, rows in devices.items() for row in rows
                   if row.get('name') == self.name or (self.device is not None and
                       str(row.get('udid', '')).lower() == self.device.lower())]
        if not matches:
            return None
        runtime, row = matches[0]
        if (len(matches) != 1 or runtime != self.runtime or row.get('name') != self.name or
                row.get('deviceTypeIdentifier') != self.device_type or
                not UUID.fullmatch(str(row.get('udid', ''))) or (self.device is not None and
                    row['udid'].lower() != self.device.lower())):
            raise SmokeFailure('inventory UUID non coincide con il simulatore proprio')
        return row

    def require_owner(self, timeout=30):
        self.receipt.pop('appServices', None)
        self.receipt.pop('descriptorReadback', None)
        self.persist()
        if self.process_cleanup_failed:
            raise SmokeFailure('custodia processi precedente non verificata')
        deadline = time.monotonic() + min(timeout, services.READINESS_BUDGET)

        def remaining():
            budget = deadline - time.monotonic()
            if budget <= 0:
                raise SmokeFailure('budget servizi app del device esaurito', 124)
            return budget

        before = self.read_descriptor()
        registry_digest, system_apps = services.observe_app_services(self.command, self.device, remaining)
        after = self.read_descriptor()
        remaining()
        self.receipt['appServices'] = services.app_services_attestation(
            before, after, registry_digest, system_apps)
        self.receipt['descriptorReadback'] = {'before': before, 'after': after}
        self.persist()

    def read_descriptor(self):
        observation = services.owned_descriptor_observation(self.receipt, self.devices_root)
        services.validate_descriptor_readback(observation, self.receipt)
        return observation

    def select_runtime(self):
        catalog = json.loads(self.command(['xcrun', 'simctl', 'list', 'runtimes', '--json'],
                                          30, capture=True))
        rows = catalog.get('runtimes') if isinstance(catalog, dict) else None
        if not isinstance(rows, list) or not all(isinstance(row, dict) for row in rows):
            raise SmokeFailure('catalogo runtime non verificabile')
        available = [row for row in rows if row.get('isAvailable') is True and
                     re.fullmatch(r'com\.apple\.CoreSimulator\.SimRuntime\.iOS-26(?:-[0-9]+)+',
                                  str(row.get('identifier', ''))) and
                     re.fullmatch(r'26(?:\.[0-9]+)+', str(row.get('version', '')))]
        if self.runtime:
            available = [row for row in available if row['identifier'] == self.runtime]
            if len(available) != 1:
                raise SmokeFailure('runtime richiesto assente o ambiguo')
        if not available:
            raise SmokeFailure('runtime iOS 26 disponibile assente')
        selected = max(available, key=lambda row: tuple(map(int, row['version'].split('.'))))
        self.runtime = selected['identifier']
        self.receipt['runtime'] = self.runtime

    def remember_device(self, value, recovered=False):
        if UUID.fullmatch(value):
            self.device = value
            self.receipt.update(device=value, recoveredFromInventory=recovered)
            self.persist()

    def create(self):
        self.receipt['creationStarted'] = True
        self.persist()
        self.creating = True
        try:
            code, identifier = self.command(['xcrun', 'simctl', 'create', self.name,
                self.device_type, self.runtime], 30, capture=True, check=False)
            self.remember_device(identifier)
        except CommandFailure as error:
            self.remember_device(error.output)
            raise
        finally:
            self.creating = False
        if self.pending_signal is not None:
            raise SystemExit(128 + self.pending_signal)
        if code:
            raise CommandFailure('create non riuscito', code if code > 0 else 128 - code)
        if self.device is None or self.owned_entry() is None:
            raise SmokeFailure('create non ha restituito un UUID proprio verificabile')

    def cleanup(self):
        try:
            if not self.receipt['creationStarted']:
                self.receipt['cleanup'] = 'FAIL' if self.process_cleanup_failed else 'PASS'
                return not self.process_cleanup_failed
            entry = self.owned_entry()
            if self.device is None:
                if entry is None:
                    self.receipt['cleanup'] = 'BLOCKED'
                    return False
                self.remember_device(entry['udid'], recovered=True)
            shutdown_failed = False
            if entry is not None:
                if entry.get('state') != 'Shutdown':
                    try:
                        self.command(['xcrun', 'simctl', 'shutdown', self.device], 30)
                    except (OSError, SmokeFailure):
                        shutdown_failed = True
                self.command(['xcrun', 'simctl', 'delete', self.device], 30)
            if self.owned_entry() is not None:
                raise SmokeFailure('simulatore proprio ancora presente')
            self.receipt['deviceReleased'] = True
            self.receipt['cleanup'] = 'FAIL' if shutdown_failed or self.process_cleanup_failed else 'PASS'
        except (OSError, ValueError, SmokeFailure) as error:
            self.receipt['cleanup'] = 'FAIL'
            print(f'FAIL: rilascio del simulatore non verificato ({type(error).__name__})', flush=True)
        finally:
            self.receipt['processCleanupFailed'] = self.process_cleanup_failed
            self.persist()
        return self.receipt['cleanup'] == 'PASS'


def main(argv):
    runtime = os.environ.get('CMC_TASK054_IOS_RUNTIME')
    device_type = os.environ.get('CMC_TASK054_IOS_DEVICE_TYPE')
    if bool(runtime) != bool(device_type):
        print('FAIL: configurare insieme runtime e device type iOS', flush=True)
        return 2
    owner = SimulatorOwner(runtime, device_type or 'com.apple.CoreSimulator.SimDeviceType.iPhone-17',
                           'build/task054/ios-shell-owner')
    capture_visual = argv == ['--capture-visual']
    for signum in (signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, owner.interrupted)
    primary = None
    try:
        owner.select_runtime()
        owner.create()
        developer = os.environ.get('DEVELOPER_DIR') or owner.command(['xcode-select', '-p'], 15, capture=True)
        owner.command(['xcrun', 'simctl', 'boot', owner.device], 60)
        owner.command(['open', '-a', f'{developer}/Applications/Simulator.app',
                       '--args', '-CurrentDeviceUDID', owner.device], 60)
        owner.command(['xcrun', 'simctl', 'bootstatus', owner.device, '-b'], 300)
        owner.receipt['bootstatusCompleted'] = True
        owner.persist()
        run_native_smoke(owner.command, owner.require_owner, owner.device)
        print('PASS: native iOS shell smoke (owned terminal file)', flush=True)
        if capture_visual:
            owner.command(['xcrun', 'simctl', 'bootstatus', owner.device, '-b'], 300)
            owner.require_owner()
            # The existing visual wrapper owns its 900 s and subprocess cleanup.
            visual = subprocess.run(['bash', 'scripts/test-task054-visual.sh', '--device', owner.device],
                                    check=False)
            if visual.returncode:
                raise SystemExit(visual.returncode)
    except BaseException as error:
        primary = error
    finally:
        for signum in (signal.SIGTERM, signal.SIGINT):
            signal.signal(signum, signal.SIG_IGN)
        released = owner.cleanup()
    if isinstance(primary, SmokeFailure):
        print(f'FAIL: {primary}', flush=True)
        return primary.code
    if primary is not None:
        raise primary
    return 0 if released else 1


if __name__ == '__main__':
    raise SystemExit(main(sys.argv[1:]))
