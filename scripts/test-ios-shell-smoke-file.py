#!/usr/bin/env python3
"""Validate the shared native smoke receipt without a Simulator."""

import json
import os
from pathlib import Path
import plistlib
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).with_name('lib')))
import ios_shell_smoke as smoke


class SmokeContractTest(unittest.TestCase):
    run_id = '12345678-9abc-4def-8012-3456789abcde'
    pid = 512

    def receipt(self, phase):
        value = dict(apiVersion=smoke.API_VERSION, phase=phase, runId=self.run_id,
                     processId=self.pid, status='PASS')
        if phase == 'terminal':
            value.update(gateMask=0, checks=dict.fromkeys(smoke.CHECKS, 'PASS'))
        return value

    def test_exact_engine_and_terminal_contract(self):
        for phase in ('engine', 'terminal'):
            evidence = self.receipt(phase)
            self.assertEqual(smoke.validate_receipt(evidence, phase, self.run_id, self.pid), evidence)

    def test_all_original_assertions_and_owned_process_required(self):
        changes = (dict(processId=True), dict(processId=515), dict(runId='old'),
                   dict(phase='engine'), dict(gateMask=2), dict(checks={}), dict(unrecognized='PASS'))
        for update in changes:
            with self.subTest(update=update), self.assertRaises(ValueError):
                smoke.validate_receipt(self.receipt('terminal') | update, 'terminal', self.run_id, self.pid)

    def test_post_test_failure_after_green_body_is_failure(self):
        record = self.receipt('terminal') | dict(status='FAIL', gateMask=2)
        record.pop('checks')
        with self.assertRaisesRegex(smoke.SmokeFailure, r'gateMask=2'):
            smoke.validate_receipt(record, 'terminal', self.run_id, self.pid)

    def test_owned_regular_file_and_size(self):
        with tempfile.TemporaryDirectory() as directory:
            container = Path(directory).resolve()
            target = container / 'terminal.json'
            target.write_text(json.dumps(self.receipt('terminal')))
            self.assertEqual(smoke.read_receipt(target, container), self.receipt('terminal'))
            alias = container / 'alias.json'
            alias.symlink_to(target)
            with self.assertRaises(ValueError):
                smoke.read_receipt(alias, container)
            target.write_bytes(b'0' * 4097)
            with self.assertRaises(ValueError):
                smoke.read_receipt(target, container)

    def test_native_terminal_gate_controls_process_and_package_lifecycle(self):
        device = 'e56fee52-4c80-4555-b8e8-bd442a754aac'
        for gate_mask in (0, 2):
            with self.subTest(gate_mask=gate_mask), tempfile.TemporaryDirectory() as directory:
                root = Path(directory).resolve()
                built = root / 'build/ios/iphonesimulator/Runner.app'
                app, data = root / device / 'app/Runner.app', root / device / 'data'
                calls = []
                owner_checks = []
                run_id = None
                installed = False
                stopped = False

                def command(argv, timeout, *, capture=False, input_text=None, check=True):
                    nonlocal run_id, installed, stopped
                    calls.append(argv)
                    self.assertGreater(timeout, 0)
                    if argv[0] == 'git':
                        return 'a' * 40
                    if argv[0] == 'flutter':
                        self.assertEqual(argv[1:3], ['build', 'ios'])
                        run_id = argv[-1].removeprefix('--dart-define=CMC_NATIVE_SMOKE_RUN_ID=')
                        built.mkdir(parents=True)
                        (built / 'Info.plist').write_bytes(plistlib.dumps(dict(
                            CFBundleIdentifier=smoke.PACKAGE, CFBundleExecutable='Runner')))
                        (built / 'Runner').write_bytes(b'synthetic')
                        return ''
                    if argv[0] == 'plutil':
                        return input_text
                    if argv[0] == 'ps':
                        return (1, '') if stopped else str(app / 'Runner')
                    action = argv[2]
                    self.assertIn(device, argv)
                    if action == 'listapps':
                        return json.dumps({smoke.PACKAGE: {}} if installed else {})
                    if action == 'install':
                        shutil.copytree(built, app)
                        data.mkdir()
                        installed = True
                    elif action == 'get_app_container':
                        return str(app if argv[-1] == 'app' else data)
                    elif action == 'launch':
                        launch_data = data / 'Library/Application Support' / ('task054-ios-smoke-' + run_id)
                        launch_data.mkdir(parents=True)
                        for phase in ('engine', 'terminal'):
                            result = self.receipt(phase) | {'runId': run_id}
                            if phase == 'terminal' and gate_mask:
                                result.pop('checks')
                                result.update(status='FAIL', gateMask=gate_mask)
                            (launch_data / (phase + '.json')).write_text(json.dumps(result))
                        return f'{smoke.PACKAGE}: {self.pid}'
                    elif action == 'terminate':
                        stopped = True
                    elif action == 'uninstall':
                        installed = False
                    return ''

                cwd = Path.cwd()
                try:
                    os.chdir(root)
                    if gate_mask:
                        with self.assertRaisesRegex(smoke.SmokeFailure, 'gateMask=2'):
                            smoke.run_native_smoke(command, owner_checks.append, device)
                    else:
                        smoke.run_native_smoke(command, owner_checks.append, device)
                finally:
                    os.chdir(cwd)
                terminal_path = root / 'build/task054/ios-shell-smoke' / run_id / 'runner.json'
                terminal = json.loads(terminal_path.read_text())
                self.assertEqual(terminal['exit_code'], 1 if gate_mask else 0)
                self.assertEqual(stopped, not gate_mask)
                self.assertEqual(installed, bool(gate_mask))
                self.assertGreaterEqual(len(owner_checks), 2)
                self.assertFalse(any('drive' in args or 'spawn' in args for args in calls))


if __name__ == '__main__':
    unittest.main()
