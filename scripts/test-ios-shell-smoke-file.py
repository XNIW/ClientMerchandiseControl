#!/usr/bin/env python3
"""Fail-closed contract for the iOS app-shell file handoff."""

import json
from pathlib import Path
import runpy
import tempfile
import time
import unittest
from unittest.mock import Mock, patch


SMOKE = runpy.run_path(str(Path(__file__).with_name('run-ios-shell-smoke-file.py')))
RUN_ID = '12345678-9abc-4def-8012-3456789abcde'
DEVICE = 'e56fee52-4c80-4555-b8e8-bd442a754aac'
PID = 512


def receipt(phase):
    value = dict(apiVersion=SMOKE['API_VERSION'], phase=phase, runId=RUN_ID,
                 processId=PID, status='PASS')
    if phase == 'terminal':
        value.update(gateMask=0, checks=dict.fromkeys(SMOKE['CHECKS'], 'PASS'))
    return value


class SmokeContractTest(unittest.TestCase):
    def test_green_engine_and_terminal(self):
        for phase in ('engine', 'terminal'):
            value = receipt(phase)
            self.assertEqual(SMOKE['validate_receipt'](value, phase, RUN_ID, PID), value)

    def test_wrong_identity_or_premature_pass_are_rejected(self):
        for update in (dict(processId=True), dict(processId=515), dict(runId=DEVICE),
                       dict(phase='engine'), dict(gateMask=True), dict(gateMask=2),
                       dict(checks={}), dict(unrecognized='PASS')):
            with self.subTest(update=update), self.assertRaises(ValueError):
                SMOKE['validate_receipt'](receipt('terminal') | update, 'terminal', RUN_ID, PID)

    def test_sdk_post_test_error_overrides_passing_body(self):
        value = receipt('terminal') | dict(status='FAIL', gateMask=2)
        value.pop('checks')
        with self.assertRaisesRegex(SMOKE['Failure'], r'gateMask=2'):
            SMOKE['validate_receipt'](value, 'terminal', RUN_ID, PID)

    def test_terminal_requires_all_original_checks_to_pass(self):
        for missing in ('semantics', 'portraitLandscape'):
            value = receipt('terminal')
            value['checks'].pop(missing)
            with self.assertRaises(ValueError):
                SMOKE['validate_receipt'](value, 'terminal', RUN_ID, PID)
        value = receipt('terminal')
        value['checks']['developmentNetworkingDisabled'] = 'FAIL'
        with self.assertRaises(ValueError):
            SMOKE['validate_receipt'](value, 'terminal', RUN_ID, PID)

    def test_regular_bounded_owned_file_required(self):
        with tempfile.TemporaryDirectory() as directory:
            container = Path(directory).resolve()
            target = container / 'terminal.json'
            target.write_text(json.dumps(receipt('terminal')))
            self.assertEqual(SMOKE['read_receipt'](target, container), receipt('terminal'))
            alias = container / 'alias.json'
            alias.symlink_to(target)
            with self.assertRaises(ValueError):
                SMOKE['read_receipt'](alias, container)
            target.write_bytes(b'0' * 4097)
            with self.assertRaises(ValueError):
                SMOKE['read_receipt'](target, container)

    def test_only_new_terminal_from_the_live_pid_completes_the_phase(self):
        cls = SMOKE['IosShellSmokeFileRunner']
        with tempfile.TemporaryDirectory() as directory:
            runner = cls(Path(directory).resolve(), Path(directory) / 'owner.json', DEVICE)
            runner.data = Path(directory).resolve()
            runner.run_id = RUN_ID
            runner.deadline = time.monotonic() + 10
            path = runner.data / 'Library/Application Support' / ('task054-ios-smoke-' + RUN_ID)
            path.mkdir(parents=True)
            runner.attest_pid = Mock()
            with patch('time.sleep', side_effect=AssertionError('unexpected polling')):
                (path / 'engine.json').write_text(json.dumps(receipt('engine')))
                runner.await_receipt('engine', PID, 1)
                self.assertEqual(runner.attest_pid.call_count, 2)
                (path / 'terminal.json').write_text(json.dumps(receipt('terminal')))
                runner.attest_pid.side_effect = [None, SMOKE['Failure']('pid', 1, 'stopped')]
                with self.assertRaisesRegex(SMOKE['Failure'], 'stopped'):
                    runner.await_receipt('terminal', PID, 1)


if __name__ == '__main__':
    unittest.main()
