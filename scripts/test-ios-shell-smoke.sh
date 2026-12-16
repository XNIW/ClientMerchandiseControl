#!/usr/bin/env bash
set -euo pipefail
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
cmc_device="$(xcrun simctl create CMC-Task054 "$cmc_device_type" "$cmc_runtime")"
# Un processo Flutter bloccato deve fallire prima del timeout del job, lasciando
# visibile l'ultimo comando install/launch/discovery. Si termina solo il suo gruppo.
python3 - "$cmc_device" "$@" <<'PY'
import os
import signal
import subprocess
import sys

device = sys.argv[1]
capture_visual = sys.argv[2:] == ["--capture-visual"]


def run(command, timeout):
    print("+ " + " ".join(command), flush=True)
    process = subprocess.Popen(command, start_new_session=True)
    try:
        code = process.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        print(f"FAIL: timeout dopo {timeout}s", flush=True)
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
        process.wait()
        raise SystemExit(124)
    if code:
        raise SystemExit(code)


primary_failure = None
cleanup_failed = False
try:
    developer = os.environ.get("DEVELOPER_DIR") or subprocess.check_output(
        ["xcode-select", "-p"], text=True, timeout=15
    ).strip()
    run(["xcrun", "simctl", "boot", device], 60)
    run(["open", "-a", f"{developer}/Applications/Simulator.app",
         "--args", "-CurrentDeviceUDID", device], 60)
    run(["xcrun", "simctl", "bootstatus", device, "-b"], 300)
    run(["flutter", "test", "integration_test/app_shell_smoke_test.dart",
         "-d", device, "--no-pub", "--reporter", "expanded", "--verbose"], 900)
    if capture_visual:
        print("PASS: native iOS shell smoke", flush=True)
        run(["xcrun", "simctl", "bootstatus", device, "-b"], 300)
        # The existing visual driver owns its 900-second subprocess deadline.
        # The smoke wrapper remains the sole owner of the Simulator.
        visual = subprocess.run(["bash", "scripts/test-task054-visual.sh", "--device", device],
                                check=False)
        if visual.returncode:
            raise SystemExit(visual.returncode)
except BaseException as error:
    primary_failure = error
finally:
    # Stato tecnico, senza esportare dati applicativi o argomenti dei processi.
    for command in (["xcrun", "simctl", "list", "devices", "booted"],
                    ["ps", "-axo", "pid,ppid,stat,comm"],
                    ["xcrun", "simctl", "shutdown", device],
                    ["xcrun", "simctl", "delete", device]):
        try:
            result = subprocess.run(command, timeout=30, check=False)
            if command[-1] == device and result.returncode:
                cleanup_failed = True
                print("Simulator cleanup failed: " + command[2], flush=True)
        except (OSError, subprocess.TimeoutExpired):
            if command[-1] == device:
                cleanup_failed = True
            print("Diagnostica/cleanup non concluso: " + command[0], flush=True)

if primary_failure is not None:
    raise primary_failure
if capture_visual and cleanup_failed:
    raise SystemExit(1)
PY
