import json
import sys
import uuid

import requests
from db import D, sql, token

session = requests.Session()
# Il gateway è esclusivamente locale. Ignorare proxy e .netrc del Mac.
session.trust_env = False
key = token()


def verify(run):
    data = json.loads((run / "input.json").read_text())
    sid = data["shopId"]
    assert data["case"] == run.name.split("-")[-2]
    assert data["expectedTotal"] == (6970 if data["case"] == "delivery" else 3980)
    assert type(data["expectedTotal"]) is int
    assert (
        str(uuid.UUID(sid)) == sid
        and data["namespace"] == run.name
        and data["stage"] == "local"
    )
    oid = sql(f"select id from customer_orders where shop_id='{sid}'")
    uuid.UUID(oid)

    def rpc(role, op, params):
        jwt = json.loads((run / (role + ".json")).read_text())["access"]
        r = session.post(
            "http://127.0.0.1:58371/rest/v1/rpc/customer_order_" + op,
            json=params,
            headers={"apikey": key, "Authorization": "Bearer " + jwt},
            timeout=10,
            allow_redirects=False,
        )
        assert r.status_code == 200, r.status_code
        return r.json()

    shop = data["shop"]
    t = data["secondShop"]
    req = dict(p_order_id=oid)
    detail = dict(p_shop_slug=shop, **req)
    listing = rpc("a", "list_v1", dict(p_shop_slug=shop))["orders"]
    assert len(listing) == 1
    order = rpc("a", "read_v2", req)
    history = rpc("a", "detail_v1", detail)
    merchant = sql(
        f"select profile_id from public.shop_members where shop_id='{sid}' and role_key='shop_owner'"
    )
    uuid.UUID(merchant)
    claims = json.dumps(dict(sub=merchant, role="authenticated", is_anonymous=False))
    admin = json.loads(
        sql(f"""begin; set local role authenticated;set local "request.jwt.claims"='{claims}';set local "request.jwt.claim.sub"='{merchant}';set local "request.jwt.claim.role"='authenticated';
 select public.admin_customer_orders_read_v1('{sid}','detail','{{"orderId":"{oid}"}}');rollback;""")
    )
    assert (
        admin["ok"] == True and len(admin["timeline"]) == 1 and len(admin["items"]) == 1
    )
    for view in (order, history, listing[0], admin["order"]):
        assert (
            view["orderId"] == oid
            and view["orderCode"] == order["orderCode"]
            and view["orderStatus"] == "confirmed"
            and view["currencyCode"] == "CLP"
            and view["totalClp"] == data["expectedTotal"]
        )
    assert (
        order["subtotalClp"] == 3980
        and order["deliveryFeeClp"] == data["expectedTotal"] - 3980
    )
    assert history["fulfillment"] == order["fulfillment"]
    assert (
        sql(
            f"select (status='ready_for_fulfillment' and attempt_number=1) from customer_payment_attempts where shop_id='{sid}'"
        )
        == "t"
    )
    assert (
        sql(
            f"select payment.status='due_at_fulfillment' and payment.amount_clp={data['expectedTotal']} from customer_order_payments payment where order_id='{oid}'"
        )
        == "t"
    )
    snap = json.loads(
        sql(f"select fulfillment_snapshot from public.customer_orders where id='{oid}'")
    )
    assert snap["slot"]["id"] == data["slot"]
    if data["mode"] == "delivery":
        assert (
            snap["address"]["addressId"] == data["address"]
            and snap["deliveryZone"]["id"] == data["zone"]
        )
        assert (
            snap["address"]["addressLine1"]
            == history["fulfillment"]["address"]["addressLine1"]
        )
    else:
        assert snap["pickupPoint"]["id"] == data["pickup"]
    for response in [
        rpc("b", "read_v2", req),
        rpc("b", "detail_v1", detail),
        rpc("a", "detail_v1", dict(p_shop_slug=t, **req)),
    ]:
        assert response["status"] == "not_found" and oid not in str(response)
    assert not rpc("b", "list_v1", dict(p_shop_slug=shop))["orders"]
    assert not rpc("a", "list_v1", dict(p_shop_slug=t))["orders"]
    if data["case"] == "double":
        params = json.loads((run / "request.json").read_text())["params"]
        params["p_payment_method"] = "cash_on_delivery"
        conflict = rpc("a", "create_v2", params)
        assert conflict["status"] == "idempotency_conflict", conflict["status"]
        assert sql(f"select id from customer_orders where shop_id='{sid}'") == oid
    assert list(json.loads((run / "end.json").read_text()).values()) == [1] * 9 + [0, 1]
    print(
        "PASS",
        data["case"],
        data["mode"],
        run.name.split("-")[-1],
        "A/B S/T Admin RPC snapshot",
    )


import re

assert re.fullmatch(
    "cmc054r-[0-9]{14}-(cut|timeout|before|delivery|double)-(android|ios)", sys.argv[1]
)
target = D / sys.argv[1]
assert not target.is_symlink()
verify(target)
