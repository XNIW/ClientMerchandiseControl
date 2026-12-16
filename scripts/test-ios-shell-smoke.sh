#!/usr/bin/env bash
set -euo pipefail
umask 077
# Runner macOS26/Xcode26, target prodotto14.0 invariato. Simulatore creato dalla run.
if [[ $# -ne 0 && ! ( $# -eq 1 && "$1" == "--capture-visual" ) ]]; then
    printf 'USAGE: test-ios-shell-smoke.sh [--capture-visual]\n' >&2
    exit 2
fi
cmc_runtime="$(xcrun simctl list runtimes --json | python3 -c '
import json
import os
import sys

available = [r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable")
             and r["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-26-")]
requested = os.environ.get("CMC_TASK054_IOS_RUNTIME")
device_type = os.environ.get("CMC_TASK054_IOS_DEVICE_TYPE")
if bool(requested) != bool(device_type):
    raise SystemExit("BLOCKED: set both the iOS runtime and device type for an explicit profile")
if requested:
    available = [r for r in available if r["identifier"] == requested]
    if len(available) != 1:
        raise SystemExit(f"BLOCKED: expected one available runtime {requested}")
if not available:
    raise SystemExit("BLOCKED: no supported iOS 26 runtime")
print(sorted(available, key=lambda r: tuple(map(int, r["version"].split("."))))[-1]["identifier"])
')"
cmc_device_type="${CMC_TASK054_IOS_DEVICE_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPhone-17}"
python3 - "$cmc_runtime" "$cmc_device_type" "$@" <<'PY'
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import uuid

sys.path.insert(0, str(Path('scripts/lib').resolve()))
from ios_shell_smoke import SmokeFailure, run_native_smoke

runtime, device_type = sys.argv[1:3]
capture_visual = sys.argv[3:] == ['--capture-visual']
name = 'CMC-Task054-' + uuid.uuid4().hex
device = None


def run(command, timeout, *, capture=False, input_text=None, check=True):
    print('+ ' + ' '.join(command), flush=True)
    process = subprocess.Popen(command, start_new_session=True, text=True,
        stdin=subprocess.PIPE if input_text is not None else None,
        stdout=subprocess.PIPE if capture else None,
        stderr=subprocess.PIPE if capture else None)
    try:
        result, _ = process.communicate(input_text, timeout=timeout)
    except BaseException as error:
        try:
            os.killpg(process.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            pass
        # Il leader può essere già uscito mentre un figlio ignora SIGTERM.
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        process.wait(timeout=2)
        if isinstance(error, subprocess.TimeoutExpired):
            print(f'FAIL: timeout dopo {timeout:.2f}s', flush=True)
            raise SystemExit(124) from None
        raise
    code = process.returncode
    if check and code:
        raise SystemExit(code if code > 0 else 128 - code)
    result = (result or '').strip()
    return result if check else (code, result)


def owned_entry(timeout=30):
    inventory = json.loads(run(['xcrun', 'simctl', 'list', 'devices', '--json'], timeout, capture=True))
    devices = inventory.get('devices') if isinstance(inventory, dict) else None
    if not isinstance(devices, dict) or any(not isinstance(rows, list) or
            any(not isinstance(row, dict) for row in rows) for rows in devices.values()):
        raise SmokeFailure('inventory simulatori non verificabile')
    matches = [(runtime_id, row) for runtime_id, rows in devices.items()
               for row in rows if str(row.get('udid', '')).lower() == device.lower()]
    if not matches:
        return None
    if (len(matches) != 1 or matches[0][0] != runtime or matches[0][1].get('name') != name or
            matches[0][1].get('deviceTypeIdentifier') != device_type):
        raise SmokeFailure('inventory UUID non coincide con il simulatore proprio')
    return matches[0][1]


def require_owner(timeout=30):
    entry = owned_entry(timeout)
    if not entry or entry.get('state') != 'Booted' or entry.get('isAvailable') is not True:
        raise SmokeFailure('simulatore proprio non Booted e disponibile')


def interrupted(signum, _frame):
    raise SystemExit(128 + signum)


for signum in (signal.SIGTERM, signal.SIGINT):
    signal.signal(signum, interrupted)
primary_failure = None
owner_receipt = {'schemaVersion': 1, 'runtime': runtime, 'deviceType': device_type,
                 'name': name, 'cleanup': 'NOT_RUN'}
try:
    identifier = run(['xcrun', 'simctl', 'create', name, device_type, runtime], 30, capture=True)
    if not re.fullmatch(r'[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}', identifier):
        raise SmokeFailure('create non ha restituito un UUID valido')
    device = identifier
    owner_receipt['device'] = device
    if owned_entry() is None:
        raise SmokeFailure('device proprio non presente dopo create')
    developer = os.environ.get("DEVELOPER_DIR") or subprocess.check_output(
        ["xcode-select", "-p"], text=True, timeout=15
    ).strip()
    run(["xcrun", "simctl", "boot", device], 60)
    run(["open", "-a", f"{developer}/Applications/Simulator.app",
         "--args", "-CurrentDeviceUDID", device], 60)
    run(["xcrun", "simctl", "bootstatus", device, "-b"], 300)
    owner_receipt['bootstatusCompleted'] = True
    run_native_smoke(run, require_owner, device)
    print('PASS: native iOS shell smoke (owned terminal file)', flush=True)
    if capture_visual:
        run(["xcrun", "simctl", "bootstatus", device, "-b"], 300)
        require_owner()
        # The existing visual driver owns its 900-second subprocess deadline.
        # The smoke wrapper remains the sole owner of the Simulator.
        visual = subprocess.run(["bash", "scripts/test-task054-visual.sh", "--device", device],
                                check=False)
        if visual.returncode:
            raise SystemExit(visual.returncode)
except BaseException as error:
    primary_failure = error
finally:
    for signum in (signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, signal.SIG_IGN)
    if device is not None:
        try:
            entry = owned_entry()
            shutdown_failed = False
            if entry is not None:
                if entry.get('state') != 'Shutdown':
                    try:
                        run(['xcrun', 'simctl', 'shutdown', device], 30)
                    except (OSError, SystemExit, subprocess.TimeoutExpired):
                        shutdown_failed = True
                run(['xcrun', 'simctl', 'delete', device], 30)
            if owned_entry() is not None:
                raise SmokeFailure('simulatore proprio ancora presente')
            owner_receipt['deviceReleased'] = True
            if shutdown_failed:
                raise SmokeFailure('shutdown non verificato prima della rimozione')
            owner_receipt['cleanup'] = 'PASS'
        except (OSError, ValueError, SmokeFailure, SystemExit, subprocess.TimeoutExpired) as error:
            owner_receipt['cleanup'] = 'FAIL'
            print(f'FAIL: rilascio del simulatore non verificato ({type(error).__name__})', flush=True)
    output = Path('build/task054/ios-shell-owner') / name / 'runner.json'
    output.parent.mkdir(parents=True, mode=0o700)
    with output.open('x') as stream:
        json.dump(owner_receipt, stream, indent=2)
        stream.write('\n')

if primary_failure is not None:
    if isinstance(primary_failure, SmokeFailure):
        print(f'FAIL: {primary_failure}', flush=True)
        raise SystemExit(primary_failure.code)
    raise primary_failure
if owner_receipt['cleanup'] != 'PASS':
    raise SystemExit(1)
PY
