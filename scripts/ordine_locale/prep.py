import datetime
import json
import os
import pathlib
import re
import secrets
import sys
import uuid

import requests
from db import D, sql, token

os.umask(0o077)
a = pathlib.Path(os.environ["AA"])
import subprocess

assert (
    subprocess.check_output(["git", "-C", a, "rev-parse", "HEAD"], text=True).strip()
    == "9f5deeed79df18a766f05affd56a7709e158cd64"
)
assert not subprocess.check_output(["git", "-C", a, "status", "--porcelain"])
case, platform = sys.argv[1:3]
assert case in ("cut", "timeout", "before", "delivery", "double") and platform in (
    "ios",
    "android",
)
name = (
    "cmc054r-"
    + datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d%H%M%S")
    + "-"
    + case
    + "-"
    + platform
)
run = D / name
run.mkdir()
print(name, flush=True)
origin = "http://127.0.0.1:58371"
session = requests.Session()
# Il gateway è esclusivamente locale. Ignorare proxy e .netrc del Mac.
session.trust_env = False
key = token()


def fetch(path, params, jwt=None):
    headers = {"apikey": key}
    if jwt:
        headers["Authorization"] = "Bearer " + jwt
    r = session.post(
        origin + path, json=params, headers=headers, timeout=12, allow_redirects=False
    )
    if r.status_code // 100 != 2:
        (D / "error.json").write_bytes(r.content)
        raise RuntimeError("HTTP " + str(r.status_code) + " " + path)
    return r.json()


def signup():
    e = uuid.uuid4().hex + "@example.com"
    password = secrets.token_urlsafe(27)
    data = fetch("/auth/v1/signup", {"email": e, "password": password})
    assert data["access_token"]
    return {
        "id": data["user"]["id"],
        "email": e,
        "password": password,
        "access": data["access_token"],
    }


def dump(f, d):
    with (run / f).open("x") as out:
        json.dump(d, out)


d = {
    "namespace": name,
    "case": case,
    "stage": "local",
    "port": 58371,
    "publishable": key,
}
for role in ["a", "b"]:
    u = signup()
    dump(role + ".json", u)
    if role == "a":
        d.update(owner=u["id"], email=u["email"], password=u["password"])
    else:
        d.update(ownerB=u["id"], emailB=u["email"], passwordB=u["password"])
source = (a / "supabase/tests/client_commerce_journey_v1.sql").read_text()
fragment = source[
    source.index("insert into public.shops") : source.index(
        "insert into public.customer_orders"
    )
].strip()
assert fragment.endswith("true\n  );")


def shop(alias):
    slug = name + "-" + alias
    ids = list(
        dict.fromkeys(
            re.findall(r"[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}", fragment)
        )
    )
    assert len(ids) == 12, len(ids)
    m = {i: str(uuid.uuid4()) for i in ids}
    result = fragment
    for i in ids:
        result = result.replace(i, m[i])
    result = result.replace("commerce-journey-fixture", slug).replace(
        "SF50", uuid.uuid4().hex[:6].upper()
    )
    merchant = m[ids[1]]
    auth = (
        "insert into auth.users(instance_id,id,aud,role,email,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) values ('00000000-0000-0000-0000-000000000000','"
        + merchant
        + "','authenticated','authenticated','"
        + uuid.uuid4().hex
        + "@example.com','{}','{}',now(),now());"
    )
    dest = {
        "shop": slug,
        "shopId": m[ids[0]],
        "publication": m[ids[6]],
        "pickup": m[ids[8]],
        "slot": m[ids[10 if case == "delivery" else 11]],
        "zone": m[ids[9]],
        "product": m[ids[3]],
    }
    dump(alias + ".json", dest)
    assert (
        sql("select count(*) from public.shops where shop_id='" + dest["shopId"] + "'")
        == "0"
    )
    sql("begin;" + auth + result + "commit;")
    return dest


s = shop("s")
t = shop("t")
d.update(s)
d["secondShop"] = t["shop"]
d["mode"] = "delivery" if case == "delivery" else "pickup"
d["expectedTotal"] = 6970 if case == "delivery" else 3980
auser = json.loads((run / "a.json").read_text())
address = None
if case == "delivery":
    values = json.loads(
        source.split("select public.customer_address_upsert_v2(")[1].split("'")[1]
    )
    args = {"p_address_id": None, "p_expected_version": None, "p_payload": values}
    data = fetch("/rest/v1/rpc/customer_address_upsert_v2", args, auser["access"])
    assert data["status"] == "ok"
    address = data["address"]["id"]
    d["address"] = address
params = {
    "p_shop_slug": s["shop"],
    "p_mode": d["mode"],
    "p_address_id": address,
    "p_pickup_point_id": s["pickup"] if not address else None,
    "p_expected_version": 0,
}
data = fetch(
    "/rest/v1/rpc/customer_delivery_context_select_v1", params, auser["access"]
)
assert data["status"] == "ok"
dump("context.json", data)
print("delivery_context", data.get("status"), data.get("serviceabilityStatus"))
dump("input.json", d)
print("PREPARED", case, platform, flush=True)
