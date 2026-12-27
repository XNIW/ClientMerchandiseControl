import json
import os
import pathlib
import re
import subprocess as sp

if not __debug__:
    raise SystemExit("Vietata la disattivazione delle asserzioni")
os.umask(0o077)
D = pathlib.Path(os.environ["CMC_RUN_DIR"]).resolve(strict=True)
assert D.stat().st_uid == os.getuid() and D.stat().st_mode & 0o077 == 0
assert not os.getenv("DOCKER_HOST") or os.getenv("DOCKER_HOST").startswith("unix://")
assert json.loads(
    sp.check_output(
        ["docker", "context", "inspect", "--format", "{{json .Endpoints.docker.Host}}"]
    )
).startswith("unix://")
assert json.loads((D / "stack-ownership.json").read_text())["workdir"] == str(
    D / "supabase-local"
)

P = json.loads((D / "stack-ownership.json").read_text())["project"]
assert re.fullmatch("r4-ci-preflight-[0-9a-f]{12}", P)
assert json.loads((D / "evidence/common-stack-ready.json").read_text())["project"] == P
C = "supabase_db_" + P
assert (
    sp.check_output(
        [
            "docker",
            "inspect",
            "--format",
            '{{index .Config.Labels "com.supabase.cli.project"}}',
            C,
        ],
        text=True,
    ).strip()
    == P
)
gateway = json.loads(
    sp.check_output(
        [
            "docker",
            "inspect",
            "--format",
            "{{json .NetworkSettings.Ports}}",
            "supabase_kong_" + P,
        ]
    )
)
assert [
    (b["HostIp"], b["HostPort"]) for group in gateway.values() if group for b in group
] == [("127.0.0.1", "58371")]
cmd = [
    "docker",
    "exec",
    "-i",
    C,
    "psql",
    "-XAtq",
    "-v",
    "ON_ERROR_STOP=1",
    "-U",
    "postgres",
    "-d",
    "postgres",
]


def sql(query):
    r = sp.run(cmd, input=query, text=True, stdout=sp.PIPE, stderr=sp.PIPE, timeout=40)
    if r.returncode:
        (D / "sql-error-private").write_text(r.stderr)
        raise RuntimeError("SQL locale fallito")
    return r.stdout.strip()


def token():
    r = sp.check_output(
        [
            os.environ["CMC_SUPABASE_CLI"],
            "--workdir",
            str(D / "supabase-local"),
            "status",
            "-o",
            "json",
        ],
        stderr=sp.DEVNULL,
        text=True,
    )
    v = json.loads(r)
    assert v["API_URL"] == "http://127.0.0.1:58371"
    return v.get("PUBLISHABLE_KEY") or v["ANON_KEY"]
