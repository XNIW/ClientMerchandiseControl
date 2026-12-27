import json
import pathlib
import re
import subprocess as sp
import time
import uuid

from db import sql
from device import app, case, data, device, installed, ios, mapped, name, out, run


def status(k):
    key = name + "." + k
    if ios:
        f = folder / key
        if not f.exists():
            return None
        v = f.read_text()
    else:
        v = out("exec-out", "run-as", app, "cat", "files/" + key, check=False)
    return json.loads(v) if v.startswith("{") else None


def write(k, v):
    if ios:
        with (folder / k).open("x") as f:
            f.write(v)
    else:
        out(
            "shell",
            "-T",
            "run-as",
            app,
            "sh",
            "-c",
            "'umask 077; cat >files/" + k + "'",
            input=v,
        )


def stop():
    if ios:
        assert out(
            "get_app_container", device, app, "app"
        ) == exe and exe in sp.check_output(
            ["ps", "-p", str(pid), "-o", "command="], text=True
        )
        out("terminate", device, app)
        assert sp.run(["ps", "-p", str(pid)], stdout=sp.DEVNULL).returncode == 1
    else:
        assert out("shell", "pidof", app) == str(pid)
        out("shell", "am", "force-stop", app)
        assert not out("shell", "pidof", app, check=False)


def start():
    if ios:
        return int(out("launch", device, app).split(":")[-1])
    out("shell", "am", "start", "-W", "-n", app + "/.MainActivity")
    return int(out("shell", "pidof", app))


def wait(key):
    deadline = time.monotonic() + 70
    while time.monotonic() < deadline:
        value = status(key)
        if value and value["pid"] == pid:
            return value
        fail = status("fail")
        if fail:
            print(
                "FAIL",
                fail["type"],
                re.sub("[0-9a-f-]{30,}", "-X", fail["phase"]),
                flush=True,
            )
            raise RuntimeError(key)
        time.sleep(0.14)
    raise TimeoutError(key)


sid = data["shopId"]
slot = data["slot"]

for u in [sid, slot]:
    assert str(uuid.UUID(u)) == u


def observe(label):
    keys = [
        "orders",
        "lines",
        "quotes",
        "holds",
        "confirmation",
        "outbox",
        "due",
        "attempt",
        "payment_due",
        "pos",
        "slot",
    ]
    queries = [
        ("customer_orders", ""),
        ("customer_order_items", " and quantity=2 and unit_price_clp=1990"),
        ("customer_checkout_quotes", " and status='consumed'"),
        ("customer_reservation_holds", " and status='consumed'"),
        ("customer_order_status_events", " and status='confirmed'"),
        (
            "customer_order_outbox",
            " and payload->>'eventType'='customer_order.confirmed.v1' and payload->>'fiscalStatus'='not_created'",
        ),
        ("customer_order_payments", " and status='due_at_fulfillment'"),
        ("customer_payment_attempts", " and attempt_number=1"),
        ("customer_payment_events", " and event_type='payment_due'"),
        ("pos_sales", ""),
    ]
    q = ",".join(
        [
            "(select count(*) from public."
            + tab
            + " where shop_id='"
            + sid
            + "'"
            + filt
            + ")"
            for tab, filt in queries
        ]
        + [
            "app_private.storefront_fulfillment_slot_active_uses_v1('"
            + slot
            + "',null,statement_timestamp())"
        ]
    )
    c = list(map(int, sql("select " + q).split("|")))
    print(label, c, flush=True)
    (run / (label + ".json")).write_text(json.dumps(dict(zip(keys, c))))
    return c


assert not (run / "start.json").exists()
assert observe("start") == [0] * 11
assert not installed()
if ios:
    out("install", device, "build/ios/iphonesimulator/Runner.app")
    exe = out("get_app_container", device, app, "app")
    folder = (
        pathlib.Path(out("get_app_container", device, app, "data"))
        / "Library/Application Support"
    )
    folder.mkdir(exist_ok=True, parents=True)
else:
    assert out("emu", "avd", "name").splitlines()[0] == "CMC054R"
    assert not mapped()
    out("install", "build/app/outputs/flutter-apk/app-debug.apk")
    out("shell", "run-as", app, "mkdir", "-p", "files")
write("task054-input.json", json.dumps(data))
if not ios:
    out("reverse", "--no-rebind", "tcp:58371", "tcp:58371")
    assert mapped()
pid = start()
print("avviato", flush=True)
before = wait("before")
(run / "request.json").write_text(json.dumps(before))
assert observe("before") == [0] * 10 + [1]
released = time.monotonic()
write(name + ".allow-before", "ok")
commit = wait("commit")
assert sql("select id from customer_orders where shop_id='" + sid + "'") == commit["id"]
committed = observe("commit")
if case in ("cut", "delivery"):
    stop()
    bound = commit["elapsedMs"] + int((time.monotonic() - released) * 1000) + 2
    assert bound < 10000 and commit["attempts"] == 1 and not status("fail")
    proof = {"pid": pid, "upperBoundMs": bound}
    print("arresto verificato entro", bound, "ms", flush=True)
    write(name + ".killed", json.dumps(proof))
    (run / "killed.json").write_text(json.dumps(proof))
    old = pid
    pid = start()
    assert old != pid
    print("riavviato altro pid", flush=True)
    wait("offline")
    assert observe("offline") == committed
    write(name + ".allow-offline", "ok")
else:
    write(name + ".allow-commit", "ok")
wait("pass")
assert (
    not status("fail") and committed == [1] * 9 + [0, 1] and observe("end") == committed
)
print("UI PASS", flush=True)
