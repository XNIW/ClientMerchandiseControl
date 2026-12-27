import json
import os
import re
import subprocess as sp
import sys

from db import D

os.umask(0o077)
assert re.fullmatch(
    "cmc054r-[0-9]{14}-(cut|timeout|before|delivery|double)-(android|ios)", sys.argv[1]
)
run = D / sys.argv[1]
assert not run.is_symlink() and (run / "input.json").stat().st_mode & 0o077 == 0
data = json.loads((run / "input.json").read_text())
name = run.name
assert data["namespace"] == name and data["stage"] == "local" and data["port"] == 58371

ios = name.endswith("-ios")
case = data["case"]
device = os.environ["CMC_SIM_ID" if ios else "CMC_ANDROID_SERIAL"]
if ios:
    assert re.fullmatch("[0-9A-F-]{36}", device)
else:
    assert re.fullmatch("emulator-[0-9]{4,5}", device)
tool = ["xcrun", "simctl"] if ios else ["adb", "-s", device]
app = "com.xniw.clientmerchandisecontrol"


def out(*args, check=True, input=None):
    p = sp.run(
        tool + list(args),
        stdout=sp.PIPE,
        stderr=sp.DEVNULL,
        check=False,
        input=input,
        text=True,
        timeout=45,
    )
    if check and p.returncode:
        raise RuntimeError("comando dispositivo non riuscito")
    return p.stdout.strip()


if ios:
    devices = json.loads(out("list", "devices", "available", "-j"))["devices"]
    assert any(
        item["udid"] == device
        and item["state"] == "Booted"
        and item["name"].startswith("CMC054-")
        for group in devices.values()
        for item in group
    )
else:
    assert out("emu", "avd", "name").splitlines()[0] == "CMC054R"


def installed():
    if ios:
        import plistlib

        apps = out("listapps", device)
        raw = sp.check_output(
            ["plutil", "-convert", "xml1", "-o", "-", "--", "-"],
            input=apps.encode(),
            timeout=10,
        )
        return app in plistlib.loads(raw)
    packages = out("shell", "pm", "list", "packages").splitlines()
    assert "package:android" in packages
    return "package:" + app in packages


def mapped():
    assert not ios
    mappings = [line.split()[-2:] for line in out("reverse", "--list").splitlines()]
    targets = [row for row in mappings if row and row[0] == "tcp:58371"]
    assert targets in ([], [["tcp:58371", "tcp:58371"]])
    return bool(targets)
