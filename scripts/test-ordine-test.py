"""Regressioni del pilota, senza credenziali, rete o dispositivi."""
import json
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

    def test_transport_loss_is_not_process_exit(self):
        with patch.object(pilot.Device, "call") as call, patch.object(pilot.sp, "run") as result:
            call.return_value = b"CMC054TEST"
            device = pilot.Device(False, "emulator-5500", b"42")
            call.return_value = b"42"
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
                    device.cleanup()
            self.assertEqual(call.call_count, 1)

    def test_preflight_binds_both_receipts_to_the_target_and_frozen_bytes(self):
        cfg = {"APP_ENV": "staging", "SUPABASE_URL": f"https://{pilot.PROJECT}.supabase.co"}
        self.save("input.json", cfg)
        gate = pilot.runpy.run_path(str(pilot.GATE))
        target = gate["connection_target"](cfg)
        digest = pilot.hashlib.sha256(self.input.read_bytes()).hexdigest()
        for fault in ("", "connection-only", "live", "bytes"):
            stages = []

            def invoke(args, step, **kwargs):
                if args[0] == "dart":
                    return b"a" * 64
                stages.append(step)
                self.save(args[-1].name, {
                    "project_ref": pilot.PROJECT, "environment": "staging", "result": "PASS",
                    "connection": {} if fault == step else target, "connection_result": "PASS",
                    "schema_result": "PASS" if step == "live" else "NOT_RUN",
                    "config_sha256": digest if fault != "bytes" else "b" * 64,
                })

            with self.subTest(fault=fault), patch.object(pilot, "command", side_effect=invoke), \
                    patch.dict(pilot.os.environ, {"CMC_BACKEND_PGSERVICE": pilot.SERVICE}, clear=True):
                if fault:
                    with self.assertRaises(RuntimeError):
                        pilot.preflight(self.input, self.folder)
                else:
                    _, conn = pilot.preflight(self.input, self.folder)
                    self.assertIn("default_transaction_read_only=on", conn)
                    self.assertEqual(stages, ["connection-only", "live"])

    def test_verify_requires_original_counts_offline_and_restart(self):
        manifest = {"case": "cut", "namespace": "run"}
        self.save("journey.json", {"quote": "Q", "order": "O", "namespace": "run"})
        self.save("restart.json", {"first": 1, "second": 2, "upperBoundMs": 4510})
        for stage in ("baseline", "start", "before", "commit", "offline", "end"):
            counts = (pilot.QUOTED if stage == "before" else
                      pilot.BASELINE if stage in ("baseline", "start") else pilot.ACCEPTED)
            self.save(stage + ".json", {"scope": True, "counts": counts,
                                         "order": "O" if counts == pilot.ACCEPTED else None})
        pilot.verify_receipts(self.folder, manifest)
        for stage in ("commit", "offline"):
            self.save(stage + ".json", {"order": "O", "scope": True, "counts": [2, *pilot.ACCEPTED[1:]]})
            with self.assertRaises(pilot.Failure):
                pilot.verify_receipts(self.folder, manifest)
            self.save(stage + ".json", {"order": "O", "scope": True, "counts": pilot.ACCEPTED})
        self.save("restart.json", {"first": 1, "second": 1, "upperBoundMs": 4510})
        with self.assertRaises(pilot.Failure):
            pilot.verify_receipts(self.folder, manifest)


if __name__ == "__main__":
    unittest.main()
