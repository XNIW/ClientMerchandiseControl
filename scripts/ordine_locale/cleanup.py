import json
import pathlib

from device import app, data, device, installed, ios, mapped, out

if not installed():
    assert ios or not mapped()
    print("Pulizia già verificata")
    raise SystemExit(0)

if ios:
    f = (
        pathlib.Path(out("get_app_container", device, app, "data"))
        / "Library/Application Support/task054-input.json"
    )
    assert json.loads(f.read_text()) == data
    out("uninstall", device, app)
else:
    assert out("emu", "avd", "name").splitlines()[0] == "CMC054R"
    assert (
        json.loads(out("exec-out", "run-as", app, "cat", "files/task054-input.json"))
        == data
    )
    if mapped():
        out("reverse", "--remove", "tcp:58371")
        assert not mapped()
    out("uninstall", app)
assert not installed()
print("Rimossa installazione della prova")
