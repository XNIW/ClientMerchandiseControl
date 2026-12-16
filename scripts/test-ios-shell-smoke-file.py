#!/usr/bin/env python3
"""Validate the shared native smoke receipt without a Simulator."""

import json
import os
from pathlib import Path
import plistlib
import shutil
import signal
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).with_name('lib')))
import ios_shell_smoke as smoke
import ios_shell_owner as owner_module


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


class OwnerCustodyTest(unittest.TestCase):
    device = 'e56fee52-4c80-4555-b8e8-bd442a754aac'
    runtime = 'com.apple.CoreSimulator.SimRuntime.iOS-26-2'
    device_type = 'com.apple.CoreSimulator.SimDeviceType.iPhone-16e'

    def simulator(self, directory, create_mode):
        owner = owner_module.SimulatorOwner(self.runtime, self.device_type, directory)
        calls = []
        devices = []

        def command(argv, timeout, *, capture=False, input_text=None, check=True):
            calls.append(argv)
            action = argv[2]
            if action == 'create':
                self.assertTrue(json.loads(owner.path.read_text())['creationStarted'])
                if create_mode != 'unknown':
                    devices.append(dict(udid=self.device, name=owner.name, state='Booted',
                        deviceTypeIdentifier='foreign' if create_mode == 'foreign' else self.device_type))
                if create_mode == 'signal':
                    owner.interrupted(signal.SIGTERM, None)
                    return 0, self.device
                if create_mode == 'nonzero':
                    return 2, self.device
                raise owner_module.CommandFailure('create timeout', 124)
            if action == 'list':
                return json.dumps({'devices': {self.runtime: devices}})
            self.assertIn(self.device, argv)
            if action == 'delete':
                devices.clear()
            return ''

        owner.command = command
        return owner, calls

    def test_create_timeout_recovers_only_exact_own_device(self):
        with tempfile.TemporaryDirectory() as directory:
            owner, calls = self.simulator(directory, 'timeout')
            with self.assertRaisesRegex(owner_module.CommandFailure, 'create timeout'):
                owner.create()
            self.assertIsNone(owner.device)
            self.assertTrue(owner.cleanup())
            self.assertEqual(owner.device, self.device)
            self.assertTrue(owner.receipt['recoveredFromInventory'])
            self.assertTrue(owner.receipt['deviceReleased'])
            self.assertIn(['xcrun', 'simctl', 'delete', self.device], calls)

    def test_explicit_runtime_is_bounded_and_never_uses_an_alternative(self):
        with tempfile.TemporaryDirectory() as directory:
            owner = owner_module.SimulatorOwner(self.runtime, self.device_type, directory)
            owner.command = Mock(return_value=json.dumps({'runtimes': [dict(
                identifier='com.apple.CoreSimulator.SimRuntime.iOS-26-5',
                version='26.5', isAvailable=True)]}))
            with self.assertRaisesRegex(smoke.SmokeFailure, 'runtime richiesto assente'):
                owner.select_runtime()
            owner.command.assert_called_once_with(['xcrun', 'simctl', 'list', 'runtimes', '--json'],
                                                  30, capture=True)
            self.assertFalse(owner.receipt['creationStarted'])

    def test_signal_and_nonzero_create_keep_returned_uuid_for_cleanup(self):
        for mode, error_type, code in (('signal', SystemExit, 143),
                                       ('nonzero', owner_module.CommandFailure, 2)):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as directory:
                owner, calls = self.simulator(directory, mode)
                with self.assertRaises(error_type) as error:
                    owner.create()
                self.assertEqual(error.exception.code, code)
                self.assertEqual(owner.device, self.device)
                self.assertTrue(owner.cleanup())
                self.assertIn(['xcrun', 'simctl', 'delete', self.device], calls)

    def test_foreign_or_unresolved_create_cannot_promote_cleanup(self):
        for mode, expected in (('foreign', 'FAIL'), ('unknown', 'BLOCKED')):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as directory:
                owner, calls = self.simulator(directory, mode)
                with self.assertRaises(owner_module.CommandFailure):
                    owner.create()
                self.assertFalse(owner.cleanup())
                self.assertEqual(owner.receipt['cleanup'], expected)
                self.assertFalse(any(action[2] in ('shutdown', 'delete') for action in calls))

    def test_successful_leader_still_requires_owned_group_cleanup(self):
        with tempfile.TemporaryDirectory() as directory:
            owner = owner_module.SimulatorOwner(self.runtime, self.device_type, directory)
            child = Mock(pid=8459, returncode=0)
            child.communicate.return_value = ('ok', '')
            with patch.object(owner_module.subprocess, 'Popen', return_value=child), \
                 patch.object(owner_module, 'group_has_live_members', return_value=True) as inspect, \
                 patch.object(owner_module, 'stop_owned_process') as stop:
                self.assertEqual(owner.command(['candidate'], 5, capture=True), 'ok')
                inspect.assert_called_once_with(child.pid)
                stop.assert_called_once_with(child)

    def test_unqualified_process_probe_stays_failed_after_own_stop(self):
        with tempfile.TemporaryDirectory() as directory:
            owner = owner_module.SimulatorOwner(self.runtime, self.device_type, directory)
            child = Mock(pid=8459, returncode=0)
            child.communicate.return_value = ('ok', '')
            with patch.object(owner_module.subprocess, 'Popen', return_value=child), \
                 patch.object(owner_module, 'group_has_live_members', side_effect=OSError), \
                 patch.object(owner_module, 'stop_owned_process') as stop:
                with self.assertRaisesRegex(owner_module.CommandFailure, 'probe gruppo proprio'):
                    owner.command(['candidate'], 5, capture=True)
                self.assertTrue(owner.process_cleanup_failed)
                stop.assert_called_once_with(child)

    def descriptor_fixture(self, directory):
        root = Path(directory) / 'Devices'
        owner = owner_module.SimulatorOwner(self.runtime, self.device_type, directory)
        owner.devices_root = root
        owner.receipt.update(creationStarted=True, bootstatusCompleted=True)
        owner.remember_device(self.device)
        descriptor = root / self.device / 'device.plist'
        descriptor.parent.mkdir(parents=True)
        descriptor.write_bytes(plistlib.dumps(dict(UDID=self.device, name=owner.name,
            runtime=self.runtime, deviceType=self.device_type, state='Booted')))
        return owner, descriptor

    def test_postboot_readiness_uses_only_exact_descriptor_and_app_registry(self):
        with tempfile.TemporaryDirectory() as directory:
            owner, _ = self.descriptor_fixture(directory)
            registry = json.dumps({'com.apple.mobilesafari': {
                'ApplicationType': 'System', 'CFBundleIdentifier': 'com.apple.mobilesafari'}})
            def command(argv, timeout, *, capture=False, input_text=None):
                if argv[:3] == ['xcrun', 'simctl', 'list']:
                    raise owner_module.CommandFailure('global inventory timeout', 124)
                return registry

            owner.command = Mock(side_effect=command)
            owner.require_owner()
            proof = owner.receipt['appServices']
            self.assertEqual(proof['kind'], 'owned-descriptor-app-services.v2')
            self.assertEqual(proof['registeredSystemApps'], 1)
            self.assertEqual(owner.command.call_args_list[0].args[0],
                             ['xcrun', 'simctl', 'listapps', self.device])
            self.assertEqual(len(owner.command.call_args_list), 2)
            self.assertTrue(all(call.args[1] <= 30 for call in owner.command.call_args_list))
            owner.command.side_effect = owner_module.CommandFailure('listapps timeout', 124)
            with self.assertRaisesRegex(owner_module.CommandFailure, 'listapps timeout'):
                owner.require_owner()
            self.assertNotIn('appServices', json.loads(owner.path.read_text()))

    def test_registry_success_cannot_replace_the_final_owned_descriptor(self):
        with tempfile.TemporaryDirectory() as directory:
            owner, descriptor = self.descriptor_fixture(directory)

            def command(argv, timeout, *, capture=False, input_text=None):
                if argv[0] == 'plutil':
                    changed = plistlib.loads(descriptor.read_bytes())
                    changed['name'] = 'foreign'
                    descriptor.write_bytes(plistlib.dumps(changed))
                return json.dumps({'com.apple.mobilesafari': {
                    'ApplicationType': 'System', 'CFBundleIdentifier': 'com.apple.mobilesafari'}})

            owner.command = command
            with self.assertRaisesRegex(smoke.SmokeFailure, 'descriptor non coincide'):
                owner.require_owner()
            self.assertNotIn('appServices', json.loads(owner.path.read_text()))

    def test_postboot_cleanup_still_requires_global_owner_and_absence(self):
        with tempfile.TemporaryDirectory() as directory:
            owner, _ = self.descriptor_fixture(directory)
            calls = []

            def command(argv, timeout, *, capture=False):
                calls.append(argv)
                if argv == ['xcrun', 'simctl', 'list', 'devices', '--json']:
                    return json.dumps({'devices': {self.runtime: [] if len(calls) > 1 else [
                        dict(name=owner.name, udid=self.device, state='Booted',
                             deviceTypeIdentifier=self.device_type)]}})
                self.assertIn(self.device, argv)

            owner.command = command
            owner.process_cleanup_failed = True
            self.assertFalse(owner.cleanup())
            self.assertEqual(owner.receipt['cleanup'], 'FAIL')
            self.assertTrue(owner.receipt['deviceReleased'])
            self.assertEqual([argv[2] for argv in calls], ['list', 'shutdown', 'delete', 'list'])

    def test_no_device_cannot_promote_a_failed_process_probe(self):
        with tempfile.TemporaryDirectory() as directory:
            owner = owner_module.SimulatorOwner(self.runtime, self.device_type, directory)
            owner.process_cleanup_failed = True
            self.assertFalse(owner.cleanup())
            self.assertFalse(owner.receipt['creationStarted'])
            self.assertEqual(owner.receipt['cleanup'], 'FAIL')


if __name__ == '__main__':
    unittest.main()
