"""Regressioni del pilota, senza credenziali, rete o dispositivi."""
import json
import datetime as dt
import contextlib
import io
import os
import sys
import uuid
from pathlib import Path
import subprocess as sp
import tempfile
import unittest
from unittest.mock import patch

import ordine_test as pilot


class PilotTest(unittest.TestCase):
    def setUp(self):
        scope = tempfile.TemporaryDirectory()
        self.addCleanup(scope.cleanup)
        self.folder = Path(scope.name)
        self.input = self.folder / "input.json"

    def save(self, name, obj):
        f = self.folder / name
        f.write_text(json.dumps(obj))
        f.chmod(0o600)

    def test_native_time_includes_the_before_barrier(self):
        with patch.object(pilot.time, "monotonic", return_value=8):
            with self.assertRaises(pilot.Failure):
                pilot.time_bound({"elapsedMs": 6000}, 1)
            self.assertEqual(pilot.time_bound({"elapsedMs": 1000}, 6), 3002)
            for value in (True, -100, 8000):
                with self.assertRaises(pilot.Failure):
                    pilot.time_bound({"elapsedMs": value}, 6)

    def test_configuration_is_frozen_and_rejects_other_origins(self):
        cfg = {"APP_ENV": "staging", "SUPABASE_URL": f"https://{pilot.PROJECT}.supabase.co"}
        self.save("input.json", cfg)
        with pilot.snapshot(self.input, self.folder) as copy:
            self.save("input.json", dict(cfg, APP_ENV="production"))
            self.assertEqual(pilot.private(copy), cfg)
        self.assertFalse(copy.exists())
        with self.assertRaises(RuntimeError), pilot.snapshot(self.input, self.folder):
            self.fail()
        link = self.folder / "link"
        link.symlink_to(self.input)
        with self.assertRaises(RuntimeError):
            pilot.private(link)

    def test_android_marker_absence_is_explicit_and_transport_errors_propagate(self):
        with patch.object(pilot.sp, "run") as result:
            result.return_value = sp.CompletedProcess([], 0, b"CMC054TEST\nOK", b"")
            device = pilot.Device(False, "emulator-5500", b"42")
            marker = "cmc054r-20261227000000-cut-android.pass"
            for rc, raw in ((0, b"cat: No such file or directory"), (0, b""), (0, b"present:"),
                            (255, b"missing"), (1, b"present:42")):
                result.return_value = sp.CompletedProcess([], rc, raw, b"")
                with self.assertRaises(RuntimeError):
                    device.read(marker)
            for raw, expected in ((b"missing", b""), (b"present:42", b"42")):
                result.return_value = sp.CompletedProcess([], 0, raw, b"")
                self.assertEqual(device.read(marker), expected)
                self.assertEqual(result.call_args.args[0][3:5], ["shell", "-T"])
            result.reset_mock()
            for name in ("../pass", "-x", "pass;exit"):
                with self.assertRaises(RuntimeError):
                    device.read(name)
            result.assert_not_called()

    def test_transport_loss_is_not_process_exit(self):
        with patch.object(pilot.Device, "call") as call, patch.object(pilot.sp, "run") as result:
            call.return_value = b"CMC054TEST"
            device = pilot.Device(False, "emulator-5500", b"42")
            call.side_effect = lambda *args: b"present:42" if "-T" in args else b"42"
            for rc, err in ((255, b""), (1, b"device offline"), (0, b"")):
                result.return_value = sp.CompletedProcess([], rc, b"", err)
                with self.assertRaises(RuntimeError):
                    device.stop(42)
            result.return_value = sp.CompletedProcess([], 1, b"", b"")
            device.stop(42)

    def test_cleanup_keeps_installation_without_successful_teardown(self):
        contents = b'{"namespace":"cmc054r-20261227000000-cut-android"}'
        with patch.object(pilot.Device, "call", return_value=b"CMC054TEST") as call, \
                patch.object(pilot.Device, "exists", return_value=True), \
                patch.object(pilot.Device, "read") as read:
            device = pilot.Device(False, "emulator-5500", contents)
            for value in (b"", b'{"pid":12', b'{"pid":true}', b'{"pid":0}'):
                read.side_effect = [contents, value]
                with self.assertRaises(RuntimeError):
                    device.cleanup(self.folder)
            self.assertEqual(call.call_count, 1)

    def test_ios_interrupted_marker_is_not_absent(self):
        with patch.object(pilot.Device, "folder", return_value=self.folder):
            device = object.__new__(pilot.Device)
            device.ios = True
            path = self.folder / "abc.extra"
            self.assertEqual(device.read(path.name), b"")
            path.touch()
            with self.assertRaises(RuntimeError):
                device.read(path.name)
            path.unlink()
            path.symlink_to(self.folder / "absent")
            with self.assertRaises(RuntimeError):
                device.read(path.name)

    def test_window_is_bound_to_namespace_utc(self):
        manifest = self.example_manifest()
        now = dt.datetime.now(dt.timezone.utc)
        def shifted(minutes):
            return (now + dt.timedelta(minutes=minutes)).strftime('%Y%m%d%H%M%S')
        for stamp in (shifted(-2880), shifted(180), '20260230000000', shifted(-50)):
            name = 'cmc054r-' + stamp + '-cut-ios'
            bad = dict(manifest, namespace=name, shop=name+'-s', secondShop=name+'-t')
            with self.subTest(stamp=stamp), self.assertRaises(RuntimeError):
                pilot.check_case(bad, bad['shop'])
        pilot.check_case(manifest, manifest['shop'])

    def test_query_limit_matches_dart_utf16_before_trimming(self):
        manifest = self.example_manifest()
        for query in ('a' * 80, '☕' * 80, '🍎' * 40):
            pilot.check_case(dict(manifest, query=query), manifest['shop'])
        for query in ('a' * 80 + ' ', '🍎' * 41, ' \ufeff ', None):
            with self.subTest(query=query), self.assertRaises(RuntimeError):
                pilot.check_case(dict(manifest, query=query), manifest['shop'])

    def test_cleanup_conflicting_markers_and_receipts(self):
        m = self.example_manifest()
        m['namespace'] = m['namespace'].replace('-ios', '-android')
        m.update(shop=m['namespace']+'-s', secondShop=m['namespace']+'-t')
        name = m['namespace']
        contents = json.dumps(m).encode()
        files = {pilot.INPUT: contents, name + '.pass': b'{"pid":2}'}
        markers = {
            'before': dict(pid=1, params={'p_quote_id': 'Q'}),
            'commit': dict(pid=1, id='O', attempts=1, elapsedMs=18),
            'killed': dict(pid=1, upperBoundMs=530),
            'offline': dict(pid=2),
        }
        for key, value in markers.items():
            files[name + '.' + key] = json.dumps(value).encode()
        self.save('journey.json', dict(quote='Q', order='O', namespace=name))
        self.save('restart.json', dict(first=1, second=2, upperBoundMs=530))
        inputs = {'manifest': pilot.hashlib.sha256(contents).hexdigest()}
        self.save('inputs.json', inputs)
        self.save('bundle.json', {'inputs': inputs, 'sha256': 'a' * 64})
        accepted = dict(visible=True, scope=True, counts=pilot.ACCEPTED, order='O')
        for stage in ('baseline', 'start', 'before', 'commit', 'offline', 'end'):
            counts = (pilot.QUOTED if stage == 'before' else
                      pilot.BASELINE if stage in ('baseline', 'start') else pilot.ACCEPTED)
            self.save(stage+'.json', dict(accepted, counts=counts, order='O' if counts == pilot.ACCEPTED else None))
        with patch.object(pilot.Device, 'call', return_value=b'CMC054TEST') as call, \
                patch.object(pilot.Device, 'exists', return_value=True) as installed, \
                patch.object(pilot.Device, 'read', side_effect=lambda key: files.get(key, b'')):
            device = pilot.Device(False, 'emulator-5500', contents)
            call.reset_mock()
            def blocked():
                with self.assertRaises((RuntimeError, pilot.Failure)):
                    device.cleanup(self.folder)
                call.assert_not_called()
            blocked()
            self.save('verify-9.json', accepted)
            for ext in ('.fail', '.extra', '.retry-revocations'):
                files[name + ext] = b'errore'
                blocked()
                del files[name + ext]
            for bad in (dict(accepted, order='X'), dict(accepted, visible=False), dict(accepted, counts=[]),
                        dict(accepted, scope=1), dict(accepted, counts=[True, *pilot.ACCEPTED[1:]]),
                        dict(accepted, counts=[float(pilot.ACCEPTED[0]), *pilot.ACCEPTED[1:]])):
                self.save('verify-10.json', bad)
                blocked()
            self.save('verify-10.json', accepted)
            self.save('revocation-pending.json', {})
            blocked()
            (self.folder / 'revocation-pending.json').unlink()
            self.save('inputs.json', {'manifest': 'altro'})
            blocked()
            self.save('inputs.json', inputs)
            for key, value in markers.items():
                for invalid in (b'', b'{', b'null'):
                    files[name + '.' + key] = invalid
                    blocked()
                files[name + '.' + key] = json.dumps(value).encode()
            for key, invalid in [('commit', dict(markers['commit'], id='OTHER')),
                                 ('commit', dict(markers['commit'], attempts=True)),
                                 ('commit', dict(markers['commit'], elapsedMs=530)),
                                 ('before', dict(pid=1, params={'p_quote_id': 'other'})),
                                 ('killed', dict(pid=1, upperBoundMs=531)),
                                 ('offline', dict(pid=1)), ('offline', dict(pid=2.0))]:
                files[name + '.' + key] = json.dumps(invalid).encode()
                blocked()
                files[name + '.' + key] = json.dumps(markers[key]).encode()
            self.save('restart.json', dict(first=3, second=2, upperBoundMs=530))
            blocked()
            self.save('restart.json', dict(first=1, second=2, upperBoundMs=530))
            installed.side_effect = [True, False, False, False]
            device.cleanup(self.folder)
            device.cleanup(self.folder)
            call.assert_called_once_with('uninstall', pilot.APP)

    def test_cleanup_without_restart_requires_its_native_order(self):
        for scenario in ('before', 'double', 'timeout'):
            with self.subTest(scenario=scenario), patch.object(pilot.Device, 'call', return_value=b'CMC054TEST') as call, \
                    patch.object(pilot.Device, 'exists', return_value=True) as installed:
                m = self.example_manifest()
                name = m['namespace'].replace('-cut-ios', '-' + scenario + '-android')
                m.update(namespace=name, case=scenario, shop=name+'-s', secondShop=name+'-t')
                contents = json.dumps(m).encode()
                device = pilot.Device(False, 'emulator-5500', contents)
                call.reset_mock()
                order, quote = str(uuid.uuid4()), str(uuid.uuid4())
                inputs = {'manifest': pilot.hashlib.sha256(contents).hexdigest()}
                self.save('inputs.json', inputs)
                self.save('bundle.json', {'inputs': inputs, 'sha256': 'a' * 64})
                self.save('journey.json', dict(order=order, quote=quote, namespace=name))
                for stage in ('baseline', 'start', 'before', 'commit', 'end', 'verify-1'):
                    counts = (pilot.QUOTED if stage == 'before' else
                              pilot.BASELINE if stage in ('baseline', 'start') else pilot.ACCEPTED)
                    self.save(stage+'.json', dict(visible=True, scope=True, counts=counts,
                                                  order=order if counts == pilot.ACCEPTED else None))
                before = dict(pid=42, params=dict(p_quote_id=quote))
                commit = dict(pid=42, id=order, attempts=2 if scenario == 'before' else 1, elapsedMs=18)
                files = {pilot.INPUT: contents, name+'.pass': b'{"pid":42}',
                         name+'.before': json.dumps(before).encode(), name+'.commit': json.dumps(commit).encode()}
                with patch.object(device, 'read', side_effect=lambda key: files.get(key, b'')):
                    for suffix, bad in [('.commit', dict(commit, id='other')), ('.commit', dict(commit, pid=40)),
                                        ('.before', dict(before, params=dict(p_quote_id='other'))),
                                        ('.before', dict(before, pid=41)), ('.commit', dict(commit, attempts=3))]:
                        original = files[name + suffix]
                        files[name + suffix] = json.dumps(bad).encode()
                        with self.assertRaises((RuntimeError, pilot.Failure)):
                            device.cleanup(self.folder)
                        call.assert_not_called()
                        files[name + suffix] = original
                    installed.side_effect = [True, False]
                    device.cleanup(self.folder)
                    call.assert_called_once_with('uninstall', pilot.APP)

    def test_restart_barriers_are_bound_to_the_two_processes(self):
        check_markers = pilot.Device.check_order_markers
        for scenario in ('cut', 'delivery'):
            with self.subTest(scenario=scenario), patch.object(pilot, 'Device', autospec=True) as factory, \
                    patch.object(pilot, 'observe') as observe, patch.object(pilot.time, 'monotonic', side_effect=[8] * 16):
                folder = self.folder / scenario
                folder.mkdir()
                device = factory.return_value
                m = dict(case=scenario, namespace='example')
                order, quote = str(uuid.uuid4()), str(uuid.uuid4())
                method = 'cash_on_delivery' if scenario == 'delivery' else 'pay_at_pickup'
                files = {
                    'example.before': json.dumps(dict(pid=12, params=dict(
                        p_quote_id=quote, p_payment_method=method))).encode(),
                    'example.commit': json.dumps(dict(pid=12, id=order, attempts=1, elapsedMs=23)).encode(),
                    'example.offline': b'{"pid":21}',
                    'example.pass': b'{"pid":21}',
                }
                device.start.side_effect = [12, 21]
                device.read.side_effect = lambda name: files.get(name, b'')
                device.write.side_effect = files.__setitem__
                # L'import del modulo non passa dall'umask privata della CLI.
                previous = os.umask(0o022)
                try:
                    with contextlib.redirect_stdout(io.StringIO()):
                        pilot.exercise(device, folder, m, 'fixture')
                finally:
                    os.umask(previous)
                device.stop.assert_called_once_with(12)
                self.assertEqual([x.args[3] for x in observe.call_args_list], ['before', 'commit', 'offline', 'end'])
                restart = pilot.read_restart(folder)
                self.assertEqual(restart, dict(first=12, second=21, upperBoundMs=25))
                journey = pilot.private(folder / 'journey.json')
                check_markers(device, m, 21, folder, journey)
                self.assertEqual(journey, dict(order=order, quote=quote, namespace='example'))
                (folder / 'restart.json').chmod(0o644)
                with self.assertRaisesRegex(RuntimeError, 'file privato 0600'):
                    pilot.read_restart(folder)

    def test_preflight_binds_both_receipts_to_the_target_and_frozen_bytes(self):
        cfg = {"APP_ENV": "staging", "SUPABASE_URL": f"https://{pilot.PROJECT}.supabase.co"}
        self.save("input.json", cfg)
        gate = pilot.runpy.run_path(str(pilot.GATE))
        manifest = gate["MANIFEST"].read_bytes()
        parsed = json.loads(manifest)
        identity = dict(current_user=gate['READONLY_ROLE'], session_user=gate['READONLY_ROLE'],
                        database="postgres", transaction_read_only="on", superuser=False,
                        create_role=False, create_db=False, replication=False)
        revision = pilot.client_revision()
        source_hash = pilot.hashlib.sha256(b"".join(
            str(p.relative_to(pilot.ROOT)).encode() + b"\0" + p.read_bytes() + b"\0"
            for p in sorted((pilot.ROOT / "lib").rglob("*.dart")))).hexdigest()
        endpoint = {
            "schema_version": 1, "environment": "staging", "project_ref": pilot.PROJECT,
            "connection_type": "session-pooler", "port": 5432, "database": "postgres",
            "host": "aws-0-region-test.pooler.supabase.com", "username": f"{gate['READONLY_ROLE']}.{pilot.PROJECT}",
            "sslmode": "verify-full", "source": {"kind": "supabase-dashboard-connect",
                "url": f"https://supabase.com/dashboard/project/{pilot.PROJECT}"},
        }
        self.save("pooler.json", endpoint)
        for kind, meta in (("direct", None), ("session-pooler", endpoint)):
            env = {"CMC_BACKEND_PGSERVICE": pilot.SERVICE, "CMC_BACKEND_CONNECTION_TYPE": kind}
            if meta:
                env["CMC_BACKEND_ENDPOINT_METADATA"] = str(self.folder / "pooler.json")
            for target in ("connection-only", "live"):
                for fault in ("", "destination", "bytes", "stale", "scope", "role", "commit",
                              "server", "duration", "consumers", "endpoint", "sources", "disk",
                              "missing", "ambiguous", "schema", "snapshot", "count", "reusable", "policy", "dirty"):
                    stages = []

                    def invoke(args, step, **kwargs):
                        if args[0] == "dart":
                            return b"a" * 64
                        if args[0] == "git":
                            return revision.encode()
                        stages.append(step)
                        instant = dt.datetime.now(dt.timezone.utc)
                        snap = dict(observed_at=instant.isoformat(), connection_identity=identity)
                        receipt = gate["live_receipt"](manifest, self.input.read_bytes(), snap, revision,
                                                       instant, instant, 0, [], kind, meta, step == "connection-only")
                        receipt.update(consumer_sources=parsed["consumer_sources"], source_dirty=False,
                                       client_sources_sha256=source_hash)
                        if target == step:
                            expired = (instant - dt.timedelta(hours=1)).isoformat()
                            receipt.update({
                                "destination": {"connection": {}}, "bytes": {"config_sha256": "b" * 64},
                                "stale": {"started_at_utc": expired, "checked_at_utc": expired, "server_observed_at": expired},
                                "scope": {"scope": "live_schema" if step == "connection-only" else "live_connection_identity"},
                                "role": {"connection_identity": {}}, "commit": {"client_commit": "other"},
                                "policy": {"freshness_policy": "expired"}, "dirty": {"source_dirty": None},
                                "server": {"server_observed_at": expired}, "duration": {"duration_ms": 31000},
                                "consumers": {"consumer_sources": {}}, "endpoint": {"endpoint_metadata_sha256": "b" * 64},
                                "sources": {"client_sources_sha256": "b" * 64},
                                "schema": {"schema_result": "PASS" if step == "connection-only" else "NOT_RUN"},
                                "snapshot": {"scope": "snapshot"}, "count": {"rpcs": 0}, "reusable": {"reusable_for_upload": True},
                            }.get(fault, {}))
                        line = b"BACKEND_LIVE_RECEIPT " + json.dumps(receipt, sort_keys=True).encode()
                        if target == step and fault == "disk":
                            receipt["source_dirty"] = True
                        self.save(args[-1].name, receipt)
                        if target == step and fault == "missing":
                            return b""
                        if target == step and fault == "ambiguous":
                            return line + b"\n" + line
                        return line

                    with self.subTest(kind=kind, step=target, fault=fault), \
                            patch.object(pilot, "command", side_effect=invoke), patch.dict(pilot.os.environ, env, clear=True):
                        if fault:
                            with self.assertRaises((RuntimeError, ValueError)):
                                pilot.preflight(self.input, self.folder)
                            self.assertEqual(stages[-1], target)
                        else:
                            _, conn, verified = pilot.preflight(self.input, self.folder)
                            self.assertEqual(verified["sources"], source_hash)
                            self.assertIn("default_transaction_read_only=on", conn)
                            self.assertEqual(stages, ["connection-only", "live"])

    def test_checker_writes_both_receipts_for_the_runner_without_conversion(self):
        # Trasporto PostgreSQL e attestazione Dart simulati. Le ricevute restano nel
        # temporaneo del test e vengono lette dal preflight senza riscrittura.
        gate = pilot.runpy.run_path(str(pilot.GATE))
        manifest = json.loads(gate["MANIFEST"].read_bytes())
        self.save("input.json", {"APP_ENV": "staging", "SUPABASE_URL": f"https://{pilot.PROJECT}.supabase.co"})
        versions = {r["migration"].split("_")[0] for r in manifest["rpcs"]}
        versions.update(r["version"] for r in manifest["required_migrations"])
        identity = dict(current_user=gate['READONLY_ROLE'], session_user=gate['READONLY_ROLE'],
                        database="postgres", transaction_read_only="on", superuser=False,
                        create_role=False, create_db=False, replication=False)
        real_run = sp.run
        real_command = pilot.command
        steps = []

        def transport(args, **kwargs):
            if args[0] == "git":
                return real_run(args, **kwargs)
            self.assertEqual(args[0], "psql")
            self.assertEqual(kwargs["input"], gate["query"](manifest, connection_only=steps[-1] == "connection-only"))
            response = dict(connection_identity=identity, observed_at=dt.datetime.now(dt.timezone.utc).isoformat(),
                            migrations=sorted(versions), rpcs=manifest["rpcs"], indexes=manifest["indexes"])
            return sp.CompletedProcess(args, 0, json.dumps(response), "")

        def invoke(args, step, **kwargs):
            if args[0] == "dart":
                return b"a" * 64
            if args[0] == "git":
                return real_command(args, step, **kwargs)
            self.assertEqual(args[:3], ["python3", "-B", pilot.GATE])
            steps.append(step)
            with patch.object(sys, "argv", list(map(str, args[2:]))), patch.object(sp, "run", side_effect=transport), \
                    contextlib.redirect_stdout(io.StringIO()) as capture:
                self.assertEqual(gate["main"](), 0)
            return capture.getvalue().strip().encode()

        with patch.object(pilot, "command", side_effect=invoke), \
                patch.dict(pilot.os.environ, {"CMC_BACKEND_PGSERVICE": pilot.SERVICE,
                                              "PATH": pilot.os.environ["PATH"]}, clear=True):
            pilot.preflight(self.input, self.folder)
        self.assertEqual(steps, ["connection-only", "live"])

    def test_every_read_requires_unfiltered_visibility_and_observer(self):
        manifest = self.example_manifest()
        sql = pilot.counts_sql(manifest)
        self.assertIn("row_security_active(t)", sql)
        self.assertIn("session_user=current_user", sql)
        self.assertIn("has_table_privilege", sql)
        self.assertEqual(sql.count("::regclass"), 12)
        self.assertIn("'public.pos_sales'::regclass", sql)
        with patch.object(pilot, "command", return_value=json.dumps(dict(
                visible=False, scope=True, counts=pilot.BASELINE, order=None))):
            with self.assertRaises(RuntimeError):
                pilot.observe(self.folder, manifest, "db", "start", pilot.BASELINE)
        self.assertFalse((self.folder / "start.json").exists())

    @staticmethod
    def example_manifest():
        now = dt.datetime.now(dt.timezone.utc)
        name = f"cmc054r-{now:%Y%m%d%H%M%S}-cut-ios"
        ids = {k: str(uuid.uuid4()) for k in ("shopId", "owner", "ownerB", "slot", "publication", "promotion", "pickup")}
        end = dt.datetime.now(dt.timezone.utc) + dt.timedelta(minutes=20)
        return dict(ids, namespace=name, shop=name + "-s", secondShop=name + "-t", case="cut",
                    stage="staging", project=pilot.PROJECT, mode="pickup", query="Café", expiresAt=end.isoformat(),
                    unitPrice=1990, subtotal=3980, expectedTotal=3980, catalogVersion=7)

    def test_changed_owner_configuration_and_revision_cannot_reuse_baseline(self):
        original = self.example_manifest()
        data = json.dumps(original).encode()
        self.save("input.json", {"callback": "test"})
        pilot.bind_inputs("prepare", self.folder, data, self.input)
        pilot.bind_inputs("prepare", self.folder, data, self.input)
        with self.assertRaises(RuntimeError):
            pilot.bind_inputs("prepare", self.folder, data + b" ", self.input)
        self.save("baseline.json", {})
        with self.assertRaises(RuntimeError):
            pilot.bind_inputs("prepare", self.folder, data, self.input)
        for action in ("run", "verify"):
            pilot.bind_inputs(action, self.folder, data, self.input)
            with self.assertRaises(RuntimeError):
                other = json.dumps(dict(original, ownerB=str(uuid.uuid4()))).encode()
                pilot.bind_inputs(action, self.folder, other, self.input)
            with patch.object(pilot, "client_revision", return_value="b" * 40), self.assertRaises(RuntimeError):
                pilot.bind_inputs(action, self.folder, data, self.input)
        self.save("input.json", {"callback": "other"})
        with self.assertRaises(RuntimeError):
            pilot.bind_inputs("verify", self.folder, data, self.input)
        with self.assertRaises(RuntimeError):
            pilot.bind_inputs("prepare", self.folder, data, self.input)

    def test_bundle_includes_nested_files(self):
        nested = self.folder / "Runner.app" / "Frameworks"
        nested.mkdir(parents=True)
        (nested / "data").write_bytes(b"one")
        initial = pilot.bundle_digest(nested.parent)
        (nested / "data").write_bytes(b"two")
        self.assertNotEqual(initial, pilot.bundle_digest(nested.parent))

    def test_retry_only_revokes_on_the_owned_installation_and_keeps_failure(self):
        manifest = self.example_manifest()
        prefix = manifest['namespace'] + '.'
        original = b'{"pid":8,"phase":"logout"}'
        for marker in (b'{"pid":9}', b'{"pid":8}', b'{"pid":'):
            with self.subTest(marker=marker), patch.object(pilot, 'Device', autospec=True) as factory:
                folder = self.folder / uuid.uuid4().hex
                folder.mkdir()
                device = factory.return_value
                device.start.return_value = 9
                files = {prefix + 'fail': original, prefix + 'extra': b'invio inatteso'}
                device.read.side_effect = lambda name: files.get(name, b'')

                def response(name, data):
                    self.assertEqual(name, prefix + 'retry-revocations')
                    files[prefix + 'revocation-pass-' + data.decode()] = marker

                device.write.side_effect = response
                if marker == b'{"pid":9}':
                    pilot.retry_revocations(device, folder, manifest)
                    receipt, = folder.glob('retry-*.json')
                    self.assertEqual(json.loads(receipt.read_bytes())['pid'], 9)
                    receipt.unlink()
                else:
                    with self.assertRaises((ValueError, RuntimeError)):
                        pilot.retry_revocations(device, folder, manifest)
                device.owned.assert_called_once()
                device.stop_failed.assert_called_once_with(8)
                device.install.assert_not_called()
                device.cleanup.assert_not_called()
                self.assertEqual(files[prefix + 'fail'], original)
                self.assertEqual(files[prefix + 'extra'], b'invio inatteso')
                self.assertNotIn(prefix + 'pass', files)
                self.assertFalse((folder / 'journey.json').exists())

    def test_consumed_revocation_after_timeout_only_reads_the_same_attempt(self):
        manifest = self.example_manifest()
        prefix = manifest['namespace'] + '.'
        files = {prefix + 'fail': b'{"pid":8}'}
        with patch.object(pilot, 'Device', autospec=True) as factory:
            device = factory.return_value
            device.read.side_effect = lambda name: files.get(name, b'')
            device.start.side_effect = [9, 10]
            with patch.object(pilot.time, 'monotonic', side_effect=[0, 181, 182, 365]):
                for _ in range(2):
                    with self.assertRaisesRegex(RuntimeError, 'esito revoca incerto'):
                        pilot.retry_revocations(device, self.folder, manifest)
            device.start.assert_called_once()
            device.write.assert_called_once()
            nonce = device.write.call_args.args[1].decode()
            files[prefix + 'revocation-fail-' + nonce] = b'{"pid":9}'
            with self.assertRaisesRegex(RuntimeError, 'ancora in sospeso'):
                pilot.retry_revocations(device, self.folder, manifest)
            device.start.assert_called_once()
            device.stop_failed.assert_called_once_with(8)
            with patch.object(pilot.time, 'monotonic', side_effect=[0, 181]):
                with self.assertRaisesRegex(RuntimeError, 'esito revoca incerto'):
                    pilot.retry_revocations(device, self.folder, manifest)
            device.stop_failed.assert_called_with(9)
            self.assertEqual(device.start.call_count, 2)

    def test_prepared_sources_must_survive_build_and_verification(self):
        manifest = self.example_manifest()
        self.save('input.json', {'STOREFRONT_SHOP_SLUG': manifest['shop']})
        contents = json.dumps(manifest).encode()
        digest = pilot.runpy.run_path(str(pilot.GATE))['client_sources_digest']()
        pilot.bind_inputs('prepare', self.folder, contents, self.input)
        self.save('baseline.json', dict(visible=True, scope=True, counts=pilot.BASELINE, order=None))
        real_path = pilot.runpy.run_path
        revision = pilot.client_revision().encode()
        state = {'digest': digest}

        def load_gate(name):
            return {**real_path(name), 'client_sources_digest': lambda: state['digest']}

        def invoke(args, step, **kwargs):
            if args[0] == 'flutter':
                state['digest'] = 'b' * 64
            return revision

        with patch.object(pilot.runpy, 'run_path', side_effect=load_gate), \
                patch.object(pilot, 'preflight', return_value=('digest', 'conn', {'sources': digest})), \
                patch.object(pilot, 'command', side_effect=invoke), \
                patch.object(pilot, 'bundle_digest', side_effect=RuntimeError('bundle prematuro')) as bundle, patch.object(pilot, 'observe') as observe:
            with self.assertRaisesRegex(RuntimeError, 'sorgenti'):
                pilot.run('run', self.input, self.folder, manifest, True, contents, None)
            self.assertNotEqual(state['digest'], digest)
            for phase in ('run', 'verify'):
                with self.assertRaisesRegex(RuntimeError, 'sorgenti'):
                    pilot.bind_inputs(phase, self.folder, contents, self.input)
            bundle.assert_not_called()
            observe.assert_not_called()
        self.assertFalse((self.folder / 'bundle.json').exists())

    def test_start_read_failure_does_not_consume_bundle(self):
        manifest = self.example_manifest()
        self.save('input.json', {'STOREFRONT_SHOP_SLUG': manifest['shop']})
        contents = json.dumps(manifest).encode()
        digest = pilot.bind_inputs('prepare', self.folder, contents, self.input)['sources']
        self.save('baseline.json', dict(visible=True, scope=True, counts=pilot.BASELINE, order=None))
        with patch.object(pilot, 'preflight', return_value=('digest', 'conn', {'sources': digest})), \
                patch.object(pilot, 'command', return_value=pilot.client_revision().encode()), \
                patch.object(pilot, 'bundle_digest', return_value='b' * 64), \
                patch.object(pilot, 'observe', side_effect=RuntimeError('offline')) as observe:
            for _ in range(2):
                with self.assertRaisesRegex(RuntimeError, 'offline'):
                    pilot.run('run', self.input, self.folder, manifest, True, contents, None)
            self.assertEqual(observe.call_count, 2)
        self.assertFalse((self.folder / 'bundle.json').exists())

    def test_verify_requires_original_counts_offline_and_restart(self):
        manifest = {"case": "cut", "namespace": "run"}
        self.save("journey.json", {"quote": "Q", "order": "O", "namespace": "run"})
        self.save("restart.json", {"first": 1, "second": 2, "upperBoundMs": 4510})
        for stage in ("baseline", "start", "before", "commit", "offline", "end"):
            counts = (pilot.QUOTED if stage == "before" else
                      pilot.BASELINE if stage in ("baseline", "start") else pilot.ACCEPTED)
            self.save(stage + ".json", {"visible": True, "scope": True, "counts": counts,
                                         "order": "O" if counts == pilot.ACCEPTED else None})
        pilot.verify_receipts(self.folder, manifest)
        for stage in ("commit", "offline"):
            self.save(stage + ".json", {"order": "O", "visible": True, "scope": True, "counts": [2, *pilot.ACCEPTED[1:]]})
            with self.assertRaises(pilot.Failure):
                pilot.verify_receipts(self.folder, manifest)
            self.save(stage + ".json", {"order": "O", "visible": True, "scope": True, "counts": pilot.ACCEPTED})
        for first, second, bound in [(1, 1, 4510), (0, 2, 4510), (-1, 2, 4510),
                                     (True, 2, 4510), (1, 2.0, 4510), (1, 2, True),
                                     (1, 2, 0), (1, 2, 10000), (1, 2, 30.5)]:
            self.save("restart.json", dict(first=first, second=second, upperBoundMs=bound))
            with self.subTest(first=first, second=second, bound=bound), self.assertRaises(pilot.Failure):
                pilot.verify_receipts(self.folder, manifest)


if __name__ == "__main__":
    unittest.main()
