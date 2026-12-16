#!/usr/bin/env python3
"""Regressioni della misura: solo processi Python propri, nessun simulatore."""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import types
import unittest
from unittest.mock import Mock, patch


SPEC = importlib.util.spec_from_file_location('measured_ios_process',
    Path(__file__).with_name('trace-ios-owned-process.py'))
TRACE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(TRACE)
PREFLIGHT_SPEC = importlib.util.spec_from_file_location('measured_ios_preflight',
    Path(__file__).with_name('run-ios-preflight-measured.py'))
PREFLIGHT = importlib.util.module_from_spec(PREFLIGHT_SPEC)
PREFLIGHT_SPEC.loader.exec_module(PREFLIGHT)


class ProcessTraceTest(unittest.TestCase):
    def rows(self, path):
        rows = [json.loads(line) for line in path.read_text().splitlines()]
        self.assertEqual([row['sequence'] for row in rows], list(range(1, len(rows) + 1)))
        self.assertEqual(sorted(row['monotonic_ns'] for row in rows),
                         [row['monotonic_ns'] for row in rows])
        return rows

    def test_success_has_complete_valid_output_and_reap_without_payload_or_argv(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'trace.jsonl'
            with TRACE.trace_processes(path):
                result = subprocess.run([sys.executable, '-c',
                    'print("{\\\"SECRET_SENTINEL\\\": 1}")'], start_new_session=True,
                    capture_output=True, text=True, timeout=2, check=True)
            self.assertEqual(result.returncode, 0)
            rows = self.rows(path)
            ending = [row for row in rows if row['event'] == 'communicate-end'][-1]
            self.assertTrue(ending['output_complete'])
            self.assertEqual(ending['stdout']['json'], 'valid')
            self.assertTrue(any(row.get('reaped') for row in rows))
            self.assertNotIn('SECRET_SENTINEL', path.read_text())
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)

    def test_live_timeout_is_distinct_and_group_signals_and_reap_are_measured(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'trace.jsonl'
            with TRACE.trace_processes(path):
                process = subprocess.Popen([sys.executable, '-c',
                    'import time;time.sleep(10)'], start_new_session=True,
                    stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                try:
                    with self.assertRaises(subprocess.TimeoutExpired):
                        process.communicate(timeout=.1)
                finally:
                    os.killpg(process.pid, signal.SIGKILL)
                    process.communicate(timeout=2)
            rows = self.rows(path)
            timeout = [row for row in rows if row['event'] == 'communicate-timeout'][0]
            self.assertEqual(timeout['leader_state'], 'alive')
            self.assertEqual(timeout['inherited_pipe'], 'not_demonstrated')
            self.assertFalse(timeout['output_complete'])
            self.assertTrue(any(row['event'] == 'group-signal-end' and
                                row['signal'] == signal.SIGKILL for row in rows))
            self.assertIsNotNone(process.returncode)

    def test_exited_leader_with_inherited_pipe_is_distinct_from_live_process(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'trace.jsonl'
            child = 'import time;time.sleep(.5)'
            leader = f'import subprocess,sys;subprocess.Popen([sys.executable,"-c",{child!r}])'
            with TRACE.trace_processes(path):
                process = subprocess.Popen([sys.executable, '-c', leader],
                    start_new_session=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                try:
                    with self.assertRaises(subprocess.TimeoutExpired):
                        process.communicate(timeout=.15)
                finally:
                    os.killpg(process.pid, signal.SIGKILL)
                    process.communicate(timeout=2)
            rows = self.rows(path)
            timeout = [row for row in rows if row['event'] == 'communicate-timeout'][0]
            self.assertEqual(timeout['leader_state'], 'terminated')
            self.assertEqual(timeout['inherited_pipe'], 'possible')
            self.assertTrue(timeout['observer_poll_may_reap'])
            waits = [row for row in rows if row['event'] == 'communicate-start']
            self.assertEqual([row['timeout_seconds'] for row in waits], [.15, 2])
            self.assertIsNotNone(process.returncode)

    def test_trace_is_exclusive_and_restores_global_functions_after_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'trace.jsonl'
            original_popen, original_killpg = subprocess.Popen, os.killpg
            with self.assertRaisesRegex(RuntimeError, 'injected'):
                with TRACE.trace_processes(path):
                    raise RuntimeError('injected')
            self.assertIs(subprocess.Popen, original_popen)
            self.assertIs(os.killpg, original_killpg)
            with self.assertRaises(FileExistsError):
                with TRACE.trace_processes(path):
                    self.fail('existing trace cannot be overwritten')

    def test_output_metadata_never_exposes_invalid_or_partial_content(self):
        value = TRACE.output_metadata(b'SECRET_SENTINEL{')
        self.assertEqual(value['json'], 'invalid')
        self.assertEqual(value['bytes'], 16)
        self.assertNotIn('SECRET_SENTINEL', json.dumps(value))

    def test_ps_metadata_retains_only_owned_group_states_and_strict_shape(self):
        result = TRACE.owned_ps_metadata('111 Z\n111 ZN\n222 S\n333 R\n', {111, 222, 444})
        self.assertEqual(result, {'ps_shape': 'valid', 'owned_groups': [
            {'pgid': 111, 'states': ['Z', 'ZN'], 'state': 'zombie_only'},
            {'pgid': 222, 'states': ['S'], 'state': 'live'},
            {'pgid': 444, 'states': [], 'state': 'absent'}]})
        self.assertNotIn('333', json.dumps(result))
        self.assertEqual(TRACE.owned_ps_metadata('111 Z SECRET_SENTINEL', {111}),
                         {'ps_shape': 'invalid', 'owned_groups': []})


class ReadinessObservationTest(unittest.TestCase):
    DEVICE = '12345678-1234-1234-1234-123456789ABC'
    CONTEXT = {'GITHUB_RUN_ID': '1', 'GITHUB_RUN_ATTEMPT': '1',
               'GITHUB_JOB': 'ios-build', 'GITHUB_SHA': 'a' * 40}

    def record(self):
        return dict(device=self.DEVICE, nonce='b' * 32, name='CMC-Task054-Owned-' + 'b' * 32,
                    readinessMethod='owned-descriptor-launchd',
                    deviceType='com.apple.CoreSimulator.SimDeviceType.iPhone-17',
                    runtime='com.apple.CoreSimulator.SimRuntime.iOS-26-5', creationStarted=True,
                    bootstatusCompleted=True, cleanup='NOT_RUN', ownerContext=self.CONTEXT)

    def observer(self):
        result = object.__new__(TRACE.ReadinessObservation)
        result.process = Mock(pid=123, returncode=None)
        result.device, result.timeout = self.DEVICE, 30
        result.stop = Mock(is_set=Mock(return_value=False), wait=Mock(return_value=False))
        result.emit = Mock()
        result.capture = Mock()
        result.failure = result.cleanup_error = None
        result.started = TRACE.datetime.datetime(2026, 10, 16, tzinfo=TRACE.datetime.timezone.utc)
        return result

    def test_ownership_is_exact_and_fails_closed_without_probe(self):
        args = ['xcrun', 'simctl', 'spawn', self.DEVICE, 'launchctl', 'managerpid']
        with patch.dict(os.environ, self.CONTEXT):
            self.assertEqual(TRACE.readiness_owner(self.record(), args), self.DEVICE)
            for change in ({'device': 'not-uuid'}, {'bootstatusCompleted': False},
                           {'ownerContext': {}}, {'cleanup': 'PASS'}, {'nonce': 'private'},
                           {'processCleanupFailed': True}, {'creationStarted': False},
                           {'readinessMethod': 'inventory'}, {'name': 'foreign'}):
                with self.subTest(change=change):
                    record = self.record()
                    record.update(change)
                    self.assertIsNone(TRACE.readiness_owner(record, args))
            self.assertIsNone(TRACE.readiness_owner(self.record(), args[:-1] + ['getenv']))
            self.assertIsNone(TRACE.readiness_owner(self.record(), args + ['foreign']))

    def test_explicit_ci_profile_binds_runtime_and_device_for_readiness_sampling(self):
        args = ['xcrun', 'simctl', 'spawn', self.DEVICE, 'launchctl', 'managerpid']
        record = self.record()
        record.update(simulatorProfile='ios-26.2-iphone-16e',
                      deviceType='com.apple.CoreSimulator.SimDeviceType.iPhone-16e',
                      runtime='com.apple.CoreSimulator.SimRuntime.iOS-26-2', runtimeVersion='26.2')
        with patch.dict(os.environ, self.CONTEXT):
            self.assertEqual(TRACE.readiness_owner(record, args), self.DEVICE)
            for change in ({'simulatorProfile': None}, {'runtimeVersion': '26.5'},
                           {'deviceType': 'com.apple.CoreSimulator.SimDeviceType.iPhone-17'}):
                with self.subTest(change=change):
                    self.assertIsNone(TRACE.readiness_owner({**record, **change}, args))

    def test_state_accepts_only_numeric_own_pid_parent_group_uid(self):
        observer = self.observer()
        good = f'123 {os.getpid()} 123 {os.geteuid()} S Fri Oct 16 00:00:00 2026\n'.encode()
        observer.capture.return_value = ({'status': 'PASS'}, good, b'')
        _, state = observer.state()
        self.assertEqual(state['pid'], 123)
        self.assertEqual(observer.capture.call_args.args[0][:4], ['/bin/ps', '-p', '123', '-o'])
        for bad in (good.replace(b'123 ', b'124 ', 1), b'123 1 123 501 S private-path',
                    good.replace(b' S ', b' SECRET_PATH '), good + b'124 foreign process'):
            observer.capture.return_value = ({'status': 'PASS'}, bad, b'')
            self.assertIsNone(observer.state()[1])

    def test_stack_drops_paths_binary_images_arguments_unknown_images_and_wrong_pid(self):
        raw = (b'Process: simctl [123]\nPath: /Users/SECRET_PATH/simctl\n'
               b'Command: SECRET_TOKEN\nCall graph:\n'
               b'    + 100 mach_msg2_trap (in libsystem_kernel.dylib) + 8 [0x123]\n'
               b'    ! 100 -[SimDevice spawn:] (in CoreSimulator) + 9\n'
               b'    ! 100 SECRET_TOKEN (in CustomerData) + 9\n'
               b'    ! 100 /Users/SECRET_PATH (in CoreSimulator) + 9\n'
               b'Binary Images:\n    /Users/SECRET_PATH\n')
        result = TRACE.ReadinessObservation.frames(raw, 123)
        self.assertTrue(result['qualified'])
        self.assertEqual(len(result['frames']), 2)
        self.assertNotIn('SECRET', json.dumps(result))
        self.assertFalse(TRACE.ReadinessObservation.frames(raw, 124)['qualified'])

    def test_core_logs_filter_uuid_subsystem_and_keep_only_safe_metadata(self):
        selected = {'eventMessage': self.DEVICE + ' spawn timeout /Users/SECRET_PATH TOKEN',
                    'subsystem': 'com.apple.CoreSimulator.SimDevice', 'category': 'SECRET_CATEGORY',
                    'processImagePath': '/Users/SECRET_PATH', 'messageType': 'Error',
                    'timestamp': '2026-10-16 00:00:01+0000'}
        foreign = dict(selected, eventMessage='FOREIGN uuid SECRET_TOKEN')
        wrong = dict(selected, subsystem='com.apple.CoreSimulatorMalicious')
        raw = b'\n'.join(json.dumps(value).encode() for value in (selected, foreign, wrong, []))
        result = TRACE.ReadinessObservation.logs(raw, self.DEVICE)
        self.assertEqual(len(result['rows']), 1)
        self.assertEqual(result['rejected'], 3)
        self.assertEqual(result['rows'][0]['tokens'], ['spawn', 'timeout'])
        self.assertNotIn('SECRET', json.dumps(result))
        self.assertLessEqual(len(TRACE.ReadinessObservation.logs(
            b'\n'.join(json.dumps(selected).encode() for _ in range(100)), self.DEVICE)['rows']), 64)

    def test_fast_return_or_short_budget_has_no_observing_command(self):
        for short in (True, False):
            observer = self.observer()
            observer.timeout = 23 if short else 30
            observer.stop.wait.return_value = True
            observer.run()
            observer.capture.assert_not_called()
            self.assertIsNone(observer.failure)

    def test_one_sample_and_uuid_filtered_window_with_unchanged_timeout(self):
        observer = self.observer()
        state = {'startIdentitySha256': 'c' * 64}
        observer.state = Mock(return_value=({'status': 'PASS'}, state))
        observer.capture.side_effect = [({'status': 'PASS'}, b'Process: simctl [123]\n', b''),
                                       ({'status': 'PASS'}, b'', b'')]
        observer.run()
        self.assertEqual(observer.timeout, 30)
        observer.stop.wait.assert_called_once_with(10)
        self.assertEqual(observer.state.call_count, 2)
        sample, logs = [call.args for call in observer.capture.call_args_list]
        self.assertEqual(sample, (['/usr/bin/sample', '123', '1', '10', '-file', '/dev/stdout'], 3))
        self.assertEqual(logs[0][:4], ['/usr/bin/log', 'show', '--style', 'ndjson'])
        self.assertIn(self.DEVICE, logs[0][5])
        self.assertIn('subsystem BEGINSWITH', logs[0][5])
        self.assertIn('--start', logs[0])
        self.assertIn('--end', logs[0])
        self.assertEqual(logs[1], 3)
        self.assertIsNone(observer.failure)

    def test_identity_change_discards_stack_and_stops_before_logs(self):
        observer = self.observer()
        observer.state = Mock(side_effect=[({'status': 'PASS'}, {'startIdentitySha256': 'a'}),
                                           ({'status': 'PASS'}, {'startIdentitySha256': 'b'})])
        observer.capture.return_value = ({'status': 'PASS'}, b'Process: simctl [123]\n', b'')
        observer.run()
        self.assertEqual(observer.capture.call_count, 1)
        stack = [c.kwargs for c in observer.emit.call_args_list if c.args[0] == 'readiness-owned-stack'][0]
        self.assertFalse(stack['identityStable'])
        self.assertFalse(stack['sample']['qualified'])

    def test_permission_refusal_has_no_retry_or_alternate_stack_tool(self):
        observer = self.observer()
        observer.state = Mock(return_value=({'status': 'PASS'}, {'startIdentitySha256': 'a'}))
        observer.capture.side_effect = [({'status': 'BLOCKED', 'permissionRefused': True}, b'', b''),
                                       ({'status': 'BLOCKED', 'permissionRefused': True}, b'', b'')]
        observer.run()
        self.assertEqual(observer.capture.call_count, 1)
        self.assertEqual([c.args[0][0] for c in observer.capture.call_args_list],
                         ['/usr/bin/sample'])
        self.assertFalse(any('sudo' in str(c) for c in observer.capture.call_args_list))

    def test_close_cancel_joins_and_unresolved_cleanup_is_an_error(self):
        observer = self.observer()
        observer.thread = Mock(is_alive=Mock(return_value=False))
        observer.close()
        observer.stop.set.assert_called_once_with()
        observer.thread.join.assert_called_once_with(timeout=2.5)
        observer.thread.is_alive.return_value = True
        with self.assertRaises(OSError):
            observer.close()
        observer.thread.is_alive.return_value = False
        observer.cleanup_error = OSError('synthetic cleanup')
        with self.assertRaises(OSError):
            observer.close()

    def test_capture_cap_terminates_only_own_group_and_reaps(self):
        observer = self.observer()
        # Restore the real bounded reader, while every OS/process call is mock.
        observer.capture = TRACE.ReadinessObservation.capture.__get__(observer)
        child = Mock(pid=321, returncode=0, stdout=Mock(), stderr=Mock(), poll=Mock(return_value=None))
        probe = Mock(pid=322, returncode=1, stdout=Mock())
        probe.communicate.return_value = (b'', None)
        observer.popen = Mock(side_effect=[child, probe])
        selector = Mock()
        selector.get_map.return_value = {1: 'present'}
        selector.select.return_value = [(Mock(fileobj=child.stdout, data=bytearray()), None)]
        with patch.object(TRACE.selectors, 'DefaultSelector') as factory, \
             patch.object(TRACE.os, 'read', return_value=b'x' * (observer.CAP + 1)), \
             patch.object(TRACE.os, 'killpg') as kill:
            factory.return_value.__enter__.return_value = selector
            meta, output, errors = observer.capture(['/usr/bin/sample', '123'], 3)
        self.assertEqual(meta['reason'], 'byteCap')
        self.assertLessEqual(len(output) + len(errors), observer.CAP)
        self.assertEqual([call.args[0] for call in kill.call_args_list], [321, 321])
        self.assertEqual([call.kwargs['timeout'] for call in child.wait.call_args_list], [.25, .5])
        self.assertEqual(observer.popen.call_args_list[1].args[0],
                         ['/bin/ps', '-g', '321', '-o', 'pgid=,stat='])
        self.assertTrue(child.stdout.close.called)
        self.assertTrue(child.stderr.close.called)

    def test_capture_recognizes_sample_permission_phrase_without_exposing_it(self):
        observer = self.observer()
        observer.capture = TRACE.ReadinessObservation.capture.__get__(observer)
        child = Mock(pid=321, returncode=1, stdout=Mock(), stderr=Mock())
        probe = Mock(pid=322, returncode=1, stdout=Mock(), stderr=Mock())
        probe.communicate.return_value = (b'', b'')
        observer.popen = Mock(side_effect=[child, probe])
        output = bytearray()
        key = Mock(fileobj=child.stdout, data=output)
        selector = Mock()
        selector.get_map.side_effect = [{1: key}, {1: key}, {}]
        selector.register.side_effect = lambda file, _events, data: (
            setattr(key, 'data', data) if file is child.stdout else None)
        selector.select.return_value = [(key, None)]
        phrase = b'You do not have permission to sample process 123'
        with patch.object(TRACE.selectors, 'DefaultSelector') as factory, \
             patch.object(TRACE.os, 'read', side_effect=[phrase, b'']), \
             patch.object(TRACE.os, 'killpg'):
            factory.return_value.__enter__.return_value = selector
            meta, _, _ = observer.capture(['/usr/bin/sample', '123'], 3)
        self.assertEqual(meta['status'], 'BLOCKED')
        self.assertTrue(meta['permissionRefused'])
        self.assertNotIn('permission to sample', json.dumps(meta))

    def test_capture_cancel_before_spawn_never_starts_a_process(self):
        observer = self.observer()
        observer.capture = TRACE.ReadinessObservation.capture.__get__(observer)
        observer.stop.is_set.return_value = True
        observer.popen = Mock()
        meta, _, _ = observer.capture(['/usr/bin/sample', '123'], 3)
        self.assertEqual(meta['reason'], 'gateCompleted')
        observer.popen.assert_not_called()

    def test_cli_rejects_opt_in_outside_descriptor_before_any_command(self):
        with patch.object(PREFLIGHT.IOS.subprocess, 'Popen') as popen, \
             patch('sys.stderr'):
            with self.assertRaises(SystemExit) as raised:
                PREFLIGHT.IOS.main(['prepare', '--receipt', '/unused', '--observe-readiness'])
            self.assertEqual(raised.exception.code, 2)
            popen.assert_not_called()

    def test_cli_opt_in_uses_same_prepare_and_restores_trace_after_failure(self):
        with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, self.CONTEXT):
            receipt = Path(directory) / 'owned.json'
            owner = Mock(record=None, owns_receipt=False)
            owner.prepare.side_effect = PREFLIGHT.IOS.Failure(124, 'synthetic gate timeout')
            original = subprocess.Popen
            with patch.object(PREFLIGHT.IOS, 'IosOwnedRunner', return_value=owner):
                self.assertEqual(PREFLIGHT.IOS.main(['prepare', '--receipt', str(receipt),
                    '--readiness-attestation', 'owned-descriptor-launchd', '--observe-readiness']), 124)
            owner.prepare.assert_called_once_with(headless=False,
            readiness_attestation='owned-descriptor-launchd', observe_descriptor=False, simulator_profile=None)
            self.assertIs(subprocess.Popen, original)
            self.assertTrue(receipt.with_suffix('.readiness.jsonl').is_file())

    def test_owner_timeout_primary_124_survives_observer_cleanup_failure_durably(self):
        with tempfile.TemporaryDirectory() as directory:
            owner = PREFLIGHT.IOS.IosOwnedRunner(Path(directory) / 'owned.json')
            owner.record = self.record()
            owner.persist(exclusive=True)
            with patch.object(TRACE, 'readiness_owner', return_value=self.DEVICE), \
                 patch.object(TRACE, 'ReadinessObservation', autospec=True) as observation, \
                 patch.object(PREFLIGHT.IOS, 'group_has_live_members', return_value=False):
                observation.return_value.close.side_effect = OSError('synthetic observer reap')
                with TRACE.trace_processes(Path(directory) / 'trace.jsonl',
                        readiness_record=lambda: owner.record,
                        readiness_cleanup_failed=lambda: setattr(owner, 'process_cleanup_failed', True)):
                    with self.assertRaises(PREFLIGHT.IOS.Failure) as raised:
                        owner.command([sys.executable, '-c', 'import time; time.sleep(1)'], .01, capture=True)
                self.assertEqual(raised.exception.code, 124)
                # Il processo Python fixture e reaped; chiudere la PIPE che
                # communicate ha lasciato aperta al timeout prima del testend.
                observed_process = observation.call_args.args[0]
                if observed_process.stdout is not None:
                    observed_process.stdout.close()
                self.assertTrue(owner.process_cleanup_failed)
                with patch.object(owner, 'cleanup_device', return_value='PASS'):
                    self.assertFalse(owner.cleanup())
            receipt = json.loads(owner.receipt.read_text())
            self.assertTrue(receipt['processCleanupFailed'])
            self.assertEqual(receipt['cleanup'], 'FAIL')
            self.assertEqual(receipt['cleanupAttempts'][-1]['resourceCleanup'], 'PASS')
            rows = [json.loads(line) for line in (Path(directory) / 'trace.jsonl').read_text().splitlines()]
            failed = [row for row in rows if row['event'] == 'readiness-observation-cleanup']
            self.assertEqual(len(failed), 1)
            self.assertEqual(failed[0]['status'], 'FAIL')
            self.assertTrue(failed[0]['primary_preserved'])

    def test_owner_success_cannot_hide_observer_cleanup_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            owner = PREFLIGHT.IOS.IosOwnedRunner()
            with patch.object(TRACE, 'readiness_owner', return_value=self.DEVICE), \
                 patch.object(TRACE, 'ReadinessObservation', autospec=True) as observation, \
                 patch.object(PREFLIGHT.IOS, 'group_has_live_members', return_value=False):
                observation.return_value.close.side_effect = OSError('synthetic observer reap')
                with TRACE.trace_processes(Path(directory) / 'trace.jsonl',
                        readiness_record=lambda: self.record(),
                        readiness_cleanup_failed=lambda: setattr(owner, 'process_cleanup_failed', True)):
                    with self.assertRaises(OSError):
                        owner.command([sys.executable, '-c', 'pass'], 1, capture=True)
                self.assertTrue(owner.process_cleanup_failed)

    def test_capture_eof_before_exit_allows_natural_exit_before_group_teardown(self):
        observer = self.observer()
        observer.capture = TRACE.ReadinessObservation.capture.__get__(observer)
        child = Mock(pid=321, returncode=None, stdout=Mock(), stderr=Mock())
        probe = Mock(pid=322, returncode=1, stdout=Mock(), stderr=Mock())
        probe.communicate.return_value = (b'', b'')
        observer.popen = Mock(side_effect=[child, probe])
        order = []

        def wait(**_kwargs):
            order.append('wait')
            child.returncode = 0
            return 0

        def kill(group, signum):
            order.append(('kill', group, signum))
            if child.returncode is None:
                child.returncode = -signum

        child.wait.side_effect = wait
        child.poll.side_effect = lambda: child.returncode
        selector = Mock(get_map=Mock(return_value={}))
        with patch.object(TRACE.selectors, 'DefaultSelector') as factory, \
             patch.object(TRACE.os, 'killpg', side_effect=kill):
            factory.return_value.__enter__.return_value = selector
            meta, _, _ = observer.capture(['/usr/bin/sample', '123'], 3)
        self.assertEqual(meta['status'], 'PASS')
        self.assertEqual(meta['exitCode'], 0)
        self.assertEqual(order[0], 'wait')
        self.assertNotIn(('kill', 321, signal.SIGTERM), order)
        # Il gruppo dei discendenti rimane terminato e verificato, anche su0.
        self.assertIn(('kill', 321, signal.SIGKILL), order)
        self.assertEqual(observer.popen.call_args_list[1].args[0],
                         ['/bin/ps', '-g', '321', '-o', 'pgid=,stat='])

    def test_every_nonpass_sample_stops_without_afterstate_logs_or_retry(self):
        for detail in ({'permissionRefused': True}, {'permissionRefused': False},
                       {'reason': 'byteCap'}, {'reason': 'observerBudget'}):
            observer = self.observer()
            observer.state = Mock(return_value=({'status': 'PASS'}, {'startIdentitySha256': 'a'}))
            observer.capture.return_value = (dict(status='BLOCKED', **detail),
                b'You do not have permission to sample process 123', b'')
            observer.run()
            observer.state.assert_called_once_with()
            observer.capture.assert_called_once()
            self.assertFalse(any(c.args[0] == 'readiness-owned-coresimulator'
                                 for c in observer.emit.call_args_list))

    def trace_write_fault(self, *, prepare_code, owned=True,
                          trace_flags=('--observe-readiness',), fault_index=0):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        receipt = Path(directory.name) / 'owned.json'
        owner = PREFLIGHT.IOS.IosOwnedRunner(receipt)
        real_fdopen, trace_fds = os.fdopen, []
        fdopen_count = 0

        @contextlib.contextmanager
        def fdopen(fd, *args, **kwargs):
            nonlocal fdopen_count
            index, fdopen_count = fdopen_count, fdopen_count + 1
            with real_fdopen(fd, *args, **kwargs) as stream:
                if index == fault_index:
                    trace_fds.append(fd)
                    yield Mock(write=Mock(side_effect=OSError('SECRET_TRACE_PAYLOAD')))
                else:
                    yield stream

        def prepare(**_kwargs):
            if owned:
                owner.record = self.record()
                owner.persist(exclusive=True)
            if prepare_code:
                raise PREFLIGHT.IOS.Failure(prepare_code, 'synthetic prepare failure')
            return self.DEVICE

        output = io.StringIO()
        with patch.object(PREFLIGHT.IOS, 'IosOwnedRunner', return_value=owner), \
             patch.object(owner, 'prepare', side_effect=prepare) as prepared, \
             patch.object(owner, 'cleanup_device', return_value='PASS') as cleanup, \
             patch.object(os, 'fdopen', side_effect=fdopen), patch('sys.stdout', output):
            code = PREFLIGHT.IOS.main(['prepare', '--receipt', str(receipt),
                '--readiness-attestation', 'owned-descriptor-launchd', *trace_flags])
        self.assertEqual(prepared.call_count, 1)
        self.assertEqual(len(trace_fds), 1)
        with self.assertRaises(OSError):
            os.fstat(trace_fds[0])
        self.assertNotIn('SECRET_TRACE_PAYLOAD', output.getvalue())
        return code, owner, cleanup, output.getvalue()

    def test_cli_trace_exit_write_failure_keeps_primary_124_owned_or_unowned(self):
        for owned in (False, True):
            with self.subTest(owned=owned):
                code, owner, cleanup, output = self.trace_write_fault(prepare_code=124, owned=owned)
                self.assertEqual(code, 124)
                self.assertIn('FAIL: evidence trace (OSError)', output)
                self.assertEqual(cleanup.call_count, 1 if owned else 0)
                if owned:
                    receipt = json.loads(owner.receipt.read_text())
                    self.assertEqual(receipt['cleanup'], 'PASS')
                    self.assertEqual(receipt['readinessTraceEvidence'], {
                        'result': 'FAIL', 'errorType': 'OSError', 'phase': 'exit'})

    def test_cli_trace_exit_failure_after_prepare_pass_fails_and_cleans_owned(self):
        code, owner, cleanup, output = self.trace_write_fault(prepare_code=0)
        self.assertNotEqual(code, 0)
        cleanup.assert_called_once_with()
        receipt = json.loads(owner.receipt.read_text())
        self.assertEqual(receipt['cleanup'], 'PASS')
        self.assertEqual(receipt['readinessTraceEvidence']['result'], 'FAIL')
        self.assertEqual(receipt['readinessTraceEvidence']['phase'], 'exit')
        self.assertIn('FAIL: evidence trace (OSError)', output)

    def test_cli_trace_enter_failure_never_prepares_or_cleans_unowned(self):
        with tempfile.TemporaryDirectory() as directory:
            receipt = Path(directory) / 'owned.json'
            occupied = receipt.with_suffix('.readiness.jsonl')
            occupied.write_text('retained trace')
            owner = PREFLIGHT.IOS.IosOwnedRunner(receipt)
            original_popen = subprocess.Popen
            with patch.object(PREFLIGHT.IOS, 'IosOwnedRunner', return_value=owner), \
                 patch.object(owner, 'prepare') as prepared, \
                 patch.object(owner, 'cleanup') as cleanup, patch('sys.stdout'):
                code = PREFLIGHT.IOS.main(['prepare', '--receipt', str(receipt),
                    '--readiness-attestation', 'owned-descriptor-launchd', '--observe-readiness'])
            self.assertNotEqual(code, 0)
            prepared.assert_not_called()
            cleanup.assert_not_called()
            self.assertIs(subprocess.Popen, original_popen)
            self.assertEqual(occupied.read_text(), 'retained trace')
            self.assertFalse(receipt.exists())

    def test_opt_in_never_changes_call_timeout_and_observer_is_one_shot(self):
        owner = self.record()
        with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, self.CONTEXT), \
             patch.object(TRACE, 'ReadinessObservation', autospec=True) as observation:
            # Pure Python child; argv/context are synthetic, no simctl execution.
            with patch.object(TRACE, 'readiness_owner', return_value=self.DEVICE), \
                 TRACE.trace_processes(Path(directory) / 'trace.jsonl', readiness_record=lambda: owner):
                for _ in range(2):
                    child = subprocess.Popen([sys.executable, '-c', 'pass'], start_new_session=True)
                    child.communicate(timeout=1)
            observation.assert_called_once()
            self.assertEqual(observation.call_args.args[2], 1)
            observation.return_value.close.assert_called_once_with()
            rows = [json.loads(line) for line in (Path(directory) / 'trace.jsonl').read_text().splitlines()]
            self.assertTrue(all(row['timeout_seconds'] == 1 for row in rows
                                if row['event'] == 'communicate-start'))


class ObserverFirstTermRegressionTest(unittest.TestCase):
    """Primo TERM negato: solo mock, nessuna permission o processo privilegiato."""

    def scenario(self, kind, cause, *, wait_timeout=False, denied=True,
                 observed_group=321, identity_error=None, session_error=None,
                 wait_exit=0, signal_errno=TRACE.errno.EPERM):
        observer = object.__new__(kind)
        observer.stop = Mock(is_set=Mock(return_value=False))
        if cause == 'cancel':
            observer.stop.is_set.side_effect = [False, True, True, True]
        observer.authorize = Mock(return_value=True)
        observer.cleanup_error = None
        observer.emit = Mock()
        child = Mock(pid=321, returncode=None, stdout=Mock(), stderr=Mock())
        child.poll.return_value = None
        original_error = PermissionError(signal_errno, 'PRIVATE_ERROR_MESSAGE')
        read_error = OSError(TRACE.errno.EIO, 'PRIVATE_READ_MESSAGE')
        waits = [subprocess.TimeoutExpired('PRIVATE_CMD', .5)] if cause == 'readerror' else []
        if wait_timeout:
            waits.append(subprocess.TimeoutExpired('PRIVATE_CMD', .25))
        else:
            waits.append(wait_exit)
        if not denied:
            waits.append(0)
        child.wait.side_effect = waits
        observer.popen = Mock(return_value=child)
        key = Mock(fileobj=child.stdout, data=bytearray())
        selector = Mock(get_map=Mock(return_value={1: key}), select=Mock(return_value=[(key, None)]))
        failure = result = None
        clocks = [0, 2] if cause == 'budget' else None
        def kill(group, signum):
            if denied:
                raise original_error
            if signum == signal.SIGKILL:
                raise ProcessLookupError(TRACE.errno.ESRCH, 'PRIVATE_ABSENT_MESSAGE')
        with patch.object(TRACE.selectors, 'DefaultSelector') as factory, \
             patch.object(TRACE.os, 'read', side_effect=read_error), \
             patch.object(TRACE.os, 'getpgid', return_value=observed_group, side_effect=identity_error) as group_read, \
             patch.object(TRACE.os, 'getsid', return_value=321, side_effect=session_error) as session_read, \
             patch.object(TRACE.os, 'killpg', side_effect=kill) as signal_group, \
             patch.object(TRACE.time, 'monotonic', side_effect=clocks, return_value=0):
            factory.return_value.__enter__.return_value = selector
            try:
                result = observer.capture(['/usr/bin/sample', '123', 'PRIVATE_ARGV'], 1)
            except (OSError, subprocess.SubprocessError) as error:
                failure = error
        observer.fixture_identity_calls = (group_read.call_count, session_read.call_count)
        return observer, child, signal_group, result, failure, original_error

    def assert_denied(self, kind, cause, wait_timeout):
        observer, child, kill, result, failure, original_error = self.scenario(
            kind, cause, wait_timeout=wait_timeout)
        self.assertIs(failure, original_error)
        self.assertIs(observer.cleanup_error, original_error)
        self.assertIsNone(result)
        kill.assert_called_once_with(321, signal.SIGTERM)
        expected_waits = [.5, .25] if cause == 'readerror' else [.25]
        self.assertEqual([call.kwargs['timeout'] for call in child.wait.call_args_list], expected_waits)
        observer.popen.assert_called_once_with(['/usr/bin/sample', '123', 'PRIVATE_ARGV'],
            start_new_session=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        child.stdout.close.assert_called_once_with()
        child.stderr.close.assert_called_once_with()
        records = [call.kwargs for call in observer.emit.call_args_list
            if call.args[0] == 'readiness-probe-lifecycle']
        self.assertEqual(len(records), 1)
        record = records[0]
        self.assertEqual(record['schema_version'], 1)
        self.assertEqual(record['operation'], 'observer-stack')
        self.assertEqual((record['pid'], record['requested_pgid'], record['observed_spawn_pgid']),
            (321, 321, 321))
        self.assertEqual(record['capture']['reason'],
            {'budget': 'observerBudget', 'readerror': 'observerReadError', 'cancel': 'gateCompleted'}[cause])
        self.assertEqual(record['capture']['status'], 'NOT_RUN' if cause == 'cancel' else 'BLOCKED')
        self.assertEqual(record['capture']['error'],
            {'type': 'OSError', 'errno': TRACE.errno.EIO} if cause == 'readerror' else None)
        self.assertEqual(record['requested_sid'], 321)
        self.assertEqual(record['observed_spawn_sid'], 321)
        self.assertEqual(record['cleanup']['pre_signal_identity'],
            {'pgid': 321, 'sid': 321, 'errors': {'pgid': None, 'sid': None}})
        self.assertEqual(observer.fixture_identity_calls, (2, 2))
        self.assertEqual(record['cleanup']['last_operation'], 'child-stderr-close')
        self.assertEqual(record['cleanup']['failed_operation'], 'signal-term')
        self.assertEqual(record['cleanup']['error'], {'type': 'PermissionError', 'errno': TRACE.errno.EPERM})
        after = record['cleanup']['post_error_wait']
        self.assertTrue(after['attempted'])
        self.assertEqual(after['timeout_seconds'], .25)
        self.assertEqual(after['reaped'], not wait_timeout)
        self.assertEqual(after['exit_code'], None if wait_timeout else 0)
        self.assertEqual(after['error'], {'type': 'TimeoutExpired', 'errno': None} if wait_timeout else None)
        self.assertLessEqual(record['phase_ns']['spawn_observed'], record['phase_ns']['pre_cleanup'])
        self.assertLessEqual(record['phase_ns']['pre_cleanup'], record['phase_ns']['pre_signal_identity_started'])
        self.assertLessEqual(record['phase_ns']['pre_signal_identity_started'],
            record['phase_ns']['pre_signal_identity_finished'])
        self.assertLessEqual(record['phase_ns']['pre_signal_identity_finished'], record['phase_ns']['cleanup_error'])
        self.assertLessEqual(record['phase_ns']['cleanup_error'], record['phase_ns']['post_error_wait'])
        self.assertLessEqual(len(json.dumps(record).encode()), 2048)
        self.assertNotIn('PRIVATE_', json.dumps(record))

    def test_first_term_eperm_after_budget_preserves_reason_and_bounded_reap(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            for wait_timeout in (False, True):
                with self.subTest(kind=kind.__name__, wait_timeout=wait_timeout):
                    self.assert_denied(kind, 'budget', wait_timeout)

    def test_first_term_eperm_after_readerror_preserves_initial_error_and_bounded_reap(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            for wait_timeout in (False, True):
                with self.subTest(kind=kind.__name__, wait_timeout=wait_timeout):
                    self.assert_denied(kind, 'readerror', wait_timeout)

    def test_cancel_first_term_eperm_cannot_hide_cleanup_failure_after_reap_zero(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            with self.subTest(kind=kind.__name__):
                self.assert_denied(kind, 'cancel', False)

    def test_successful_cancellation_retains_same_signals_waits_and_not_run(self):
        observer, child, kill, result, failure, _ = self.scenario(
            TRACE.ReadinessObservation, 'cancel', denied=False)
        self.assertIsNone(failure)
        self.assertIsNone(observer.cleanup_error)
        self.assertEqual(result[0]['status'], 'NOT_RUN')
        self.assertEqual(result[0]['reason'], 'gateCompleted')
        self.assertEqual([call.args for call in kill.call_args_list],
            [(321, signal.SIGTERM), (321, signal.SIGKILL)])
        self.assertEqual([call.kwargs['timeout'] for call in child.wait.call_args_list], [.25, .5])
        observer.popen.assert_called_once()
        child.stdout.close.assert_called_once_with()
        child.stderr.close.assert_called_once_with()


    def test_observed_spawn_group_or_identity_error_never_retargets_signals(self):
        for observed, identity_error in ((999, None),
                (None, ProcessLookupError(TRACE.errno.ESRCH, 'PRIVATE_IDENTITY_ERROR'))):
            with self.subTest(observed=observed):
                observer, child, kill, result, failure, original = self.scenario(
                    TRACE.ReadinessObservation, 'budget', observed_group=observed,
                    identity_error=identity_error)
                self.assertIs(failure, original)
                kill.assert_called_once_with(321, signal.SIGTERM)
                record = [call.kwargs for call in observer.emit.call_args_list
                    if call.args[0] == 'readiness-probe-lifecycle'][0]
                self.assertEqual(record['requested_pgid'], 321)
                self.assertEqual(record['observed_spawn_pgid'], observed)
                self.assertEqual(record['spawn_identity_errors']['pgid'], None if identity_error is None else
                    {'type': 'ProcessLookupError', 'errno': TRACE.errno.ESRCH})
                self.assertEqual(record['cleanup']['pre_signal_identity']['pgid'], observed)
                self.assertEqual(record['requested_sid'], 321)
                self.assertEqual(record['observed_spawn_sid'], 321)
                self.assertEqual(observer.fixture_identity_calls, (2, 2))
                self.assertNotIn('PRIVATE_', json.dumps(record))

    def test_error_metadata_has_finite_types_bounded_errno_and_no_message(self):
        private_kind = type('PRIVATE_CLASS_NAME', (PermissionError,), {})
        for error, expected in ((private_kind(TRACE.errno.EPERM, 'PRIVATE_ERROR'),
                    {'type': 'PermissionError', 'errno': TRACE.errno.EPERM}),
                (OSError(100000, 'PRIVATE_ERROR'), {'type': 'OSError', 'errno': None}),
                (RuntimeError('PRIVATE_ERROR'), {'type': 'other', 'errno': None})):
            with self.subTest(expected=expected):
                value = TRACE.ReadinessObservation.error_metadata(error)
                self.assertEqual(value, expected)
                self.assertNotIn('PRIVATE_', json.dumps(value))

    def test_lifecycle_byte_cap_preserves_original_failure_and_compact_receipt(self):
        with patch.object(TRACE.time, 'monotonic_ns', return_value=10 ** 1000):
            observer, child, kill, result, failure, original = self.scenario(
                TRACE.ReadinessObservation, 'budget')
        self.assertIs(failure, original)
        kill.assert_called_once_with(321, signal.SIGTERM)
        record = [call.kwargs for call in observer.emit.call_args_list
            if call.args[0] == 'readiness-probe-lifecycle'][0]
        self.assertEqual(record, {'schema_version': 1, 'operation': 'observer-stack',
            'diagnostic_status': 'BLOCKED', 'reason': 'lifecycleByteCap'})
        self.assertLessEqual(len(json.dumps(record).encode()), 2048)

    def test_spawn_span_is_separate_from_reader_and_cleanup_without_changing_budget(self):
        ticks = iter(range(100, 10000, 100))
        with patch.object(TRACE.time, 'monotonic_ns', side_effect=lambda: next(ticks)):
            observer, child, kill, result, failure, original = self.scenario(
                TRACE.ReadinessObservation, 'budget')
        self.assertIs(failure, original)
        record = [call.kwargs for call in observer.emit.call_args_list
            if call.args[0] == 'readiness-probe-lifecycle'][0]
        phase = record['phase_ns']
        self.assertLessEqual(phase['spawn_started'], phase['spawn_finished'])
        self.assertLessEqual(phase['spawn_finished'], phase['capture_started'])
        self.assertLessEqual(phase['capture_started'], phase['spawn_observed'])
        self.assertLessEqual(phase['spawn_observed'], phase['pre_cleanup'])
        self.assertLessEqual(phase['post_error_wait'], phase['cleanup_finished'])
        self.assertEqual(record['duration_ns'], {
            'spawn': phase['spawn_finished'] - phase['spawn_started'],
            'capture': phase['pre_cleanup'] - phase['capture_started'],
            'cleanup': phase['cleanup_finished'] - phase['pre_cleanup']})
        self.assertEqual([call.kwargs['timeout'] for call in child.wait.call_args_list], [.25])

    def test_spawn_failure_retains_same_error_and_reports_no_invented_pid(self):
        observer = object.__new__(TRACE.ReadinessObservation)
        observer.stop = Mock(is_set=Mock(return_value=False))
        observer.emit = Mock()
        original = OSError(TRACE.errno.EAGAIN, 'PRIVATE_SPAWN_ERROR')
        observer.popen = Mock(side_effect=original)
        with patch.object(TRACE.os, 'getpgid') as identity, \
             patch.object(TRACE.os, 'killpg') as signal_group, \
             patch.object(TRACE.time, 'monotonic_ns', side_effect=[10, 20]):
            with self.assertRaises(OSError) as caught:
                observer.capture(['/usr/bin/sample', '123', 'PRIVATE_ARGV'], 3)
        self.assertIs(caught.exception, original)
        identity.assert_not_called()
        signal_group.assert_not_called()
        observer.emit.assert_called_once_with('readiness-probe-spawn-error', schema_version=1,
            operation='observer-stack', pid=None, requested_pgid=None, requested_sid=None,
            observed_spawn_pgid=None, observed_spawn_sid=None,
            error={'type': 'OSError', 'errno': TRACE.errno.EAGAIN},
            spawn_started_ns=10, spawn_finished_ns=20)
        self.assertNotIn('PRIVATE_', json.dumps(observer.emit.call_args.kwargs))

    def test_missing_session_observation_is_explicit_and_not_requested_identity(self):
        observer, child, kill, result, failure, original = self.scenario(
            TRACE.ReadinessObservation, 'budget', session_error=PermissionError(
                TRACE.errno.EPERM, 'PRIVATE_SESSION_ERROR'))
        self.assertIs(failure, original)
        kill.assert_called_once_with(321, signal.SIGTERM)
        record = [call.kwargs for call in observer.emit.call_args_list
            if call.args[0] == 'readiness-probe-lifecycle'][0]
        self.assertEqual(record['requested_sid'], 321)
        self.assertIsNone(record['observed_spawn_sid'])
        self.assertIsNone(record['cleanup']['pre_signal_identity']['sid'])
        self.assertEqual(record['spawn_identity_errors']['sid'],
            {'type': 'PermissionError', 'errno': TRACE.errno.EPERM})
        self.assertEqual(record['cleanup']['pre_signal_identity']['errors']['sid'],
            {'type': 'PermissionError', 'errno': TRACE.errno.EPERM})
        self.assertEqual(observer.fixture_identity_calls, (2, 2))
        self.assertNotIn('PRIVATE_', json.dumps(record))

    def test_nonzero_or_signal_exit_after_eperm_is_only_reap_metadata(self):
        for code in (2, -15):
            with self.subTest(exit_code=code):
                observer, child, kill, result, failure, original = self.scenario(
                    TRACE.ReadinessObservation, 'budget', wait_exit=code)
                self.assertIs(failure, original)
                self.assertIs(observer.cleanup_error, original)
                kill.assert_called_once_with(321, signal.SIGTERM)
                record = [call.kwargs for call in observer.emit.call_args_list
                    if call.args[0] == 'readiness-probe-lifecycle'][0]
                self.assertTrue(record['cleanup']['post_error_wait']['reaped'])
                self.assertEqual(record['cleanup']['post_error_wait']['exit_code'], code)
                self.assertEqual(record['cleanup']['error'],
                    {'type': 'PermissionError', 'errno': TRACE.errno.EPERM})
                self.assertEqual(observer.fixture_identity_calls, (2, 2))

    def test_other_signal_errno_keeps_existing_no_wait_no_retry_failure(self):
        observer, child, kill, result, failure, original = self.scenario(
            TRACE.ReadinessObservation, 'budget', signal_errno=TRACE.errno.EACCES)
        self.assertIs(failure, original)
        self.assertIs(observer.cleanup_error, original)
        kill.assert_called_once_with(321, signal.SIGTERM)
        child.wait.assert_not_called()
        record = [call.kwargs for call in observer.emit.call_args_list
            if call.args[0] == 'readiness-probe-lifecycle'][0]
        self.assertEqual(record['cleanup']['error'],
            {'type': 'PermissionError', 'errno': TRACE.errno.EACCES})
        self.assertFalse(record['cleanup']['post_error_wait']['attempted'])
        self.assertIsNone(record['phase_ns']['post_error_wait'])

class ObserverCleanupPhaseRegressionTest(unittest.TestCase):
    """Errore propagato e ultimo passo di finally sono osservabili distinti."""

    def scenario(self, kind, *, inner_close_error=False, outer_close_error=False,
                 invalid_group=False):
        observer = object.__new__(kind)
        observer.stop = Mock(is_set=Mock(return_value=False))
        observer.authorize = Mock(return_value=True)
        observer.cleanup_error = None
        observer.emit = Mock()
        child = Mock(pid=321, returncode=0, stdout=Mock(), stderr=Mock())
        child.poll.return_value = 0
        child.wait.return_value = 0
        probe = Mock(pid=322, returncode=1, stdout=Mock(), stderr=Mock())
        probe.poll.return_value = 1
        original = subprocess.TimeoutExpired('PRIVATE_PROBE_ARGV', .5)
        replacement = OSError(TRACE.errno.EIO, 'PRIVATE_INNER_CLOSE') if inner_close_error else (
            OSError(TRACE.errno.EBADF, 'PRIVATE_OUTER_CLOSE') if outer_close_error else None)
        if invalid_group:
            probe.communicate.return_value = (b'321 R\n', b'')
        else:
            probe.communicate.side_effect = original
        if inner_close_error:
            probe.stdout.close.side_effect = replacement
        if outer_close_error:
            child.stderr.close.side_effect = replacement
        observer.popen = Mock(side_effect=[child, probe])
        selected = Mock(get_map=Mock(return_value={}))
        caught = None
        with patch.object(TRACE.selectors, 'DefaultSelector') as factory, \
             patch.object(TRACE.os, 'getpgid', return_value=321), \
             patch.object(TRACE.os, 'getsid', return_value=321), \
             patch.object(TRACE.os, 'killpg') as kill:
            factory.return_value.__enter__.return_value = selected
            try:
                observer.capture(['/bin/ps', 'PRIVATE_ARGV'], 1)
            except (OSError, subprocess.SubprocessError) as error:
                caught = error
        if invalid_group:
            self.assertIsInstance(caught, OSError)
            self.assertEqual(caught.errno, TRACE.errno.EBUSY)
        else:
            self.assertIs(caught, replacement or original)
        # Nessuna variazione del flag V1: il close esterno è fuori dal try cleanup.
        self.assertIs(observer.cleanup_error, caught if invalid_group else (
            replacement if inner_close_error else original))
        kill.assert_called_once_with(321, signal.SIGKILL)
        self.assertEqual([call.kwargs['timeout'] for call in child.wait.call_args_list], [.5, .5])
        probe.communicate.assert_called_once_with(timeout=.5)
        probe.poll.assert_called_once_with()
        probe.stdout.close.assert_called_once_with()
        self.assertEqual(probe.stderr.close.call_count, 0 if inner_close_error else 1)
        child.stdout.close.assert_called_once_with()
        child.stderr.close.assert_called_once_with()
        self.assertEqual(observer.popen.call_count, 2)
        records = [call.kwargs for call in observer.emit.call_args_list
            if call.args[0] == 'readiness-probe-lifecycle']
        self.assertEqual(len(records), 1)
        self.assertNotIn('PRIVATE_', json.dumps(records[0]))
        return records[0], caught

    def test_communicate_timeout_survives_successful_inner_finally_with_own_failed_phase(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            with self.subTest(kind=kind.__name__):
                record, caught = self.scenario(kind)
                self.assertEqual(record['cleanup'].get('failed_operation'), 'group-probe-communicate')
                self.assertEqual(record['cleanup'].get('last_operation'), 'child-stderr-close')
                self.assertNotIn('operation', record['cleanup'])
                self.assertEqual(record['cleanup']['error'], {'type': 'TimeoutExpired', 'errno': None})

    def test_new_error_in_inner_finally_is_attributed_to_its_close_site(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            with self.subTest(kind=kind.__name__):
                record, caught = self.scenario(kind, inner_close_error=True)
                self.assertEqual(record['cleanup'].get('failed_operation'), 'group-probe-close')
                self.assertEqual(record['cleanup'].get('last_operation'), 'child-stderr-close')
                self.assertEqual(record['cleanup']['error'], {'type': 'OSError', 'errno': TRACE.errno.EIO})

    def test_new_error_in_outer_pipe_close_is_the_diagnostic_propagated_error(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            with self.subTest(kind=kind.__name__):
                record, caught = self.scenario(kind, outer_close_error=True)
                self.assertEqual(record['cleanup'].get('failed_operation'), 'child-stderr-close')
                self.assertEqual(record['cleanup'].get('last_operation'), 'child-stderr-close')
                self.assertEqual(record['cleanup']['error'], {'type': 'OSError', 'errno': TRACE.errno.EBADF})


    def test_group_validation_error_is_separate_from_successful_communicate(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            with self.subTest(kind=kind.__name__):
                record, caught = self.scenario(kind, invalid_group=True)
                self.assertEqual(record['cleanup'].get('failed_operation'), 'group-probe-validate')
                self.assertEqual(record['cleanup'].get('last_operation'), 'child-stderr-close')
                self.assertEqual(record['cleanup']['error'], {'type': 'OSError', 'errno': TRACE.errno.EBUSY})

class ObserverReapRegressionTest(unittest.TestCase):
    """ESRCH sul gruppo e reap del leader: prove distinte, nessun comando reale."""

    def scenario(self, kind, group_error=None, final_wait_error=False):
        observer = object.__new__(kind)
        observer.stop = Mock(is_set=Mock(return_value=False))
        observer.cleanup_error = None
        observer.thread = Mock(is_alive=Mock(return_value=False))
        observer.emit = Mock()
        observer.authorize = Mock(return_value=True)
        child = Mock(pid=321, returncode=0, stdout=Mock(), stderr=Mock())
        child.poll.return_value = 0
        child.wait.side_effect = [0, subprocess.TimeoutExpired('owned-fixture', .5)] if (
            final_wait_error) else [0, 0]
        probe = Mock(pid=322, returncode=1, stdout=Mock(), stderr=Mock())
        probe.poll.return_value = 1
        probe.communicate.side_effect = subprocess.TimeoutExpired('owned-group-fixture', .5)
        observer.popen = Mock(side_effect=[child, probe])
        selector = Mock(get_map=Mock(return_value={}))
        result, failure = None, None
        with patch.object(TRACE.selectors, 'DefaultSelector') as factory, \
             patch.object(TRACE.os, 'killpg', side_effect=group_error) as kill:
            factory.return_value.__enter__.return_value = selector
            try:
                result = observer.capture(['owned-state-fixture'], 1)
            except (OSError, subprocess.SubprocessError) as error:
                failure = error
        return observer, child, probe, kill, result, failure

    def test_esrch_and_successful_wait_skip_redundant_group_probe(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            with self.subTest(kind=kind.__name__):
                observer, child, probe, kill, result, failure = self.scenario(
                    kind, ProcessLookupError(TRACE.errno.ESRCH, 'synthetic absence'))
                self.assertIsNone(failure)
                self.assertEqual(result, ({'status': 'PASS', 'exitCode': 0,
                    'bytes': 0, 'permissionRefused': False}, b'', b''))
                observer.popen.assert_called_once_with(['owned-state-fixture'],
                    start_new_session=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                self.assertEqual([call.kwargs['timeout'] for call in child.wait.call_args_list], [.5, .5])
                kill.assert_called_once_with(child.pid, signal.SIGKILL)
                child.stdout.close.assert_called_once_with()
                child.stderr.close.assert_called_once_with()
                probe.communicate.assert_not_called()
                self.assertIsNone(observer.cleanup_error)
                observer.close()

    def test_reaped_leader_without_kernel_absence_still_requires_group_probe(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            for group_error in (None, ProcessLookupError()):
                with self.subTest(kind=kind.__name__, errno=getattr(group_error, 'errno', None)):
                    observer, child, probe, kill, result, failure = self.scenario(kind, group_error)
                    self.assertIsInstance(failure, subprocess.TimeoutExpired)
                    self.assertIs(observer.cleanup_error, failure)
                    self.assertIsNone(result)
                    self.assertEqual(observer.popen.call_count, 2)
                    self.assertEqual(observer.popen.call_args_list[1].args[0],
                        ['/bin/ps', '-g', str(child.pid), '-o', 'pgid=,stat='])
                    probe.communicate.assert_called_once_with(timeout=.5)
                    self.assertEqual(probe.poll.return_value, 1)
                    probe.stdout.close.assert_called_once_with()
                    probe.stderr.close.assert_called_once_with()
                    child.stdout.close.assert_called_once_with()
                    child.stderr.close.assert_called_once_with()
                    kill.assert_called_once_with(child.pid, signal.SIGKILL)
                    with self.assertRaisesRegex(OSError, 'process reap unresolved'):
                        observer.close()

    def test_esrch_does_not_skip_required_leader_wait_or_hide_failure(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            with self.subTest(kind=kind.__name__):
                observer, child, probe, kill, result, failure = self.scenario(kind,
                    ProcessLookupError(TRACE.errno.ESRCH, 'synthetic absence'), final_wait_error=True)
                self.assertIsInstance(failure, subprocess.TimeoutExpired)
                self.assertIs(observer.cleanup_error, failure)
                self.assertIsNone(result)
                self.assertEqual(observer.popen.call_count, 1)
                self.assertEqual([call.kwargs['timeout'] for call in child.wait.call_args_list], [.5, .5])
                child.stdout.close.assert_called_once_with()
                child.stderr.close.assert_called_once_with()
                probe.communicate.assert_not_called()
                with self.assertRaisesRegex(OSError, 'process reap unresolved'):
                    observer.close()

    def test_permission_failure_does_not_qualify_group_absence_or_retry(self):
        for kind in (TRACE.ReadinessObservation, TRACE.BootstatusObservation):
            with self.subTest(kind=kind.__name__):
                observer, child, probe, kill, result, failure = self.scenario(
                    kind, PermissionError(TRACE.errno.EPERM, 'synthetic refusal'))
                self.assertIsInstance(failure, PermissionError)
                self.assertIs(observer.cleanup_error, failure)
                self.assertIsNone(result)
                self.assertEqual(observer.popen.call_count, 1)
                self.assertEqual(child.wait.call_count, 1)
                child.stdout.close.assert_called_once_with()
                child.stderr.close.assert_called_once_with()
                probe.communicate.assert_not_called()
                with self.assertRaisesRegex(OSError, 'process reap unresolved'):
                    observer.close()


class BootstatusObservationTest(unittest.TestCase):
    DEVICE = ReadinessObservationTest.DEVICE
    CONTEXT = ReadinessObservationTest.CONTEXT

    def record(self):
        record = ReadinessObservationTest.record(self)
        record.pop('bootstatusCompleted')
        record['runtimeVersion'] = '26.5'
        proof = {key: record[key] for key in (
            'device', 'name', 'nonce', 'runtime', 'deviceType', 'ownerContext')}
        proof.update(kind='owned-created-boot-command.v1', createExitCode=0,
                     inventoryIdentityMatched=True, bootCommandExitCode=0)
        record['bootstatusObservationOwnership'] = proof
        return record

    def observer(self):
        result = ReadinessObservationTest.observer(self)
        result.__class__ = TRACE.BootstatusObservation
        result.authorize = Mock(return_value=True)
        return result

    # Stesse primitive V3, con la nuova classe e autorizzazione bootstrap.
    test_byte_cap = ReadinessObservationTest.test_capture_cap_terminates_only_own_group_and_reaps
    test_eof = ReadinessObservationTest.test_capture_eof_before_exit_allows_natural_exit_before_group_teardown
    test_refusal = ReadinessObservationTest.test_every_nonpass_sample_stops_without_afterstate_logs_or_retry
    test_cleanup = ReadinessObservationTest.test_close_cancel_joins_and_unresolved_cleanup_is_an_error
    test_fast_return = ReadinessObservationTest.test_fast_return_or_short_budget_has_no_observing_command

    def test_boot_owner_requires_new_created_proof_and_current_context_before_any_probe(self):
        args = ['xcrun', 'simctl', 'bootstatus', self.DEVICE, '-b']
        with patch.dict(os.environ, self.CONTEXT):
            self.assertEqual(TRACE.bootstatus_owner(self.record(), args), self.DEVICE)
            for change in ({'creationStarted': False}, {'bootstatusCompleted': True},
                    {'ready': True}, {'ready': 0}, {'bootstatusCompleted': 0}, {'device': 'invalid'}, {'ownerContext': {}},
                    {'name': 'foreign'}, {'nonce': 'bad'}, {'cleanup': 'PASS'},
                    {'runtimeVersion': '26.6'}, {'runtime': 'foreign'},
                    {'deviceType': 'foreign'}, {'processCleanupFailed': True},
                    {'bootstatusObservationOwnership': {}},
                    {'bootstatusObservationOwnership': {'device': 'foreign'}}):
                with self.subTest(change=change):
                    record = self.record()
                    record.update(change)
                    self.assertIsNone(TRACE.bootstatus_owner(record, args))
            self.assertIsNone(TRACE.bootstatus_owner(self.record(), args[:-1]))
            self.assertIsNone(TRACE.bootstatus_owner(self.record(), args[:3] + ['foreign', '-b']))
            self.assertNotIn('bootstatusCompleted', self.record())

    def test_boot_guard_rechecked_before_each_probe_and_refuses_without_spawning(self):
        observer = self.observer()
        observer.capture = TRACE.BootstatusObservation.capture.__get__(observer)
        observer.authorize.side_effect = [True, False]
        with patch.object(TRACE.ReadinessObservation, 'capture', return_value=({'status': 'PASS'}, b'', b'')) as capture:
            self.assertEqual(observer.capture(['/bin/ps', '-p', '123'], 1)[0]['status'], 'PASS')
            self.assertEqual(observer.capture(['/usr/bin/sample', '123'], 3)[0]['reason'], 'ownershipChanged')
        capture.assert_called_once()
        self.assertEqual(observer.authorize.call_count, 2)

    def test_trigger_is_during_pending_300_not_after_timeout_or_completed_boot(self):
        observer = self.observer()
        observer.timeout = 300
        record = self.record()
        active = []

        def trigger(seconds):
            self.assertEqual(seconds, 100)
            self.assertIsNone(observer.process.returncode)
            self.assertFalse(observer.stop.is_set())
            self.assertNotIn('bootstatusCompleted', record)
            active.append('during-pending')
            return False

        observer.stop.wait.side_effect = trigger
        observer.state = Mock(return_value=({'status': 'PASS'}, {'startIdentitySha256': 'a'}))
        observer.capture.side_effect = [({'status': 'PASS'}, b'Process: simctl [123]\n', b''),
                                       ({'status': 'PASS'}, b'', b'')]
        observer.run()
        self.assertEqual(active, ['during-pending'])
        self.assertEqual(observer.timeout, 300)
        self.assertEqual(observer.capture.call_count, 2)
        self.assertNotIn('bootstatusCompleted', record)

    def test_dual_profiles_have_separate_jsonl_and_one_observer_each_no_nested_patch(self):
        with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, self.CONTEXT):
            ready, boot = Path(directory) / 'ready.jsonl', Path(directory) / 'boot.jsonl'
            def for_boot(record, args):
                return self.DEVICE if args[-1] == 'pass # boot' else None
            def for_ready(record, args):
                return self.DEVICE if args[-1] == 'pass # ready' else None
            with patch.object(TRACE, 'bootstatus_owner', side_effect=for_boot), \
                 patch.object(TRACE, 'readiness_owner', side_effect=for_ready), \
                 patch.object(TRACE, 'BootstatusObservation', autospec=True) as boot_observer, \
                 patch.object(TRACE, 'ReadinessObservation', autospec=True) as ready_observer:
                def observed(*args, **_kwargs):
                    args[3]('readiness-owned-stack', synthetic=True)
                    return Mock()
                boot_observer.side_effect = ready_observer.side_effect = observed
                with TRACE.trace_processes(ready, readiness_record=self.record,
                        bootstatus_record=self.record, bootstatus_destination=boot):
                    wrapper = subprocess.Popen
                    for kind, timeout in [('boot', 300), ('ready', 30), ('boot', 300), ('ready', 30)]:
                        child = subprocess.Popen([sys.executable, '-c', 'pass # ' + kind], start_new_session=True)
                        child.communicate(timeout=timeout)
                        self.assertIs(subprocess.Popen, wrapper)
                boot_observer.assert_called_once()
                ready_observer.assert_called_once()
                self.assertEqual(boot_observer.call_args.args[2], 300)
                self.assertEqual(ready_observer.call_args.args[2], 30)
            ready_rows = [json.loads(line) for line in ready.read_text().splitlines()]
            boot_rows = [json.loads(line) for line in boot.read_text().splitlines()]
            self.assertTrue(any(row['event'] == 'readiness-owned-stack' for row in ready_rows))
            self.assertTrue(any(row['event'] == 'bootstatus-owned-stack' for row in boot_rows))
            self.assertFalse(any(row['event'].startswith('bootstatus-') for row in ready_rows))
            self.assertFalse(any(row['event'].startswith('readiness-') for row in boot_rows))
            ready_pids = {row['pid'] for row in ready_rows if row['event'] == 'spawn-end'}
            boot_pids = {row['pid'] for row in boot_rows if row['event'] == 'spawn-end'}
            self.assertFalse(ready_pids & boot_pids)
            for rows in (ready_rows, boot_rows):
                self.assertEqual([row['sequence'] for row in rows], list(range(1, len(rows) + 1)))
            self.assertEqual(ready.stat().st_mode & 0o777, 0o600)
            self.assertEqual(boot.stat().st_mode & 0o777, 0o600)

    def test_boot_timeout300_preserved_as_124_when_observer_cleanup_fails(self):
        class Process:
            pid = 99001
            returncode = None
            stdout = stderr = None
            def __init__(self, *_args, **_kwargs):
                pass
            def communicate(self, *_args, **kwargs):
                raise subprocess.TimeoutExpired('owned synthetic bootstatus', kwargs['timeout'])
            def poll(self):
                return None
        with tempfile.TemporaryDirectory() as directory:
            owner = PREFLIGHT.IOS.IosOwnedRunner()
            with patch.object(TRACE.subprocess, 'Popen', Process), \
                 patch.object(TRACE.os, 'getpgid', return_value=99001), \
                 patch.object(TRACE, 'bootstatus_owner', return_value=self.DEVICE), \
                 patch.object(TRACE, 'BootstatusObservation', autospec=True) as observer, \
                 patch.object(PREFLIGHT.IOS, 'stop_owned_process'):
                observer.return_value.close.side_effect = OSError('synthetic observer cleanup')
                with TRACE.trace_processes(Path(directory) / 'boot.jsonl', bootstatus_record=self.record,
                        readiness_cleanup_failed=lambda: setattr(owner, 'process_cleanup_failed', True)):
                    with self.assertRaises(PREFLIGHT.IOS.Failure) as raised:
                        owner.command(['synthetic-bootstatus'], 300)
                self.assertEqual(raised.exception.code, 124)
                self.assertTrue(owner.process_cleanup_failed)
                observer.assert_called_once()
                self.assertEqual(observer.call_args.args[2], 300)
            rows = [json.loads(line) for line in (Path(directory) / 'boot.jsonl').read_text().splitlines()]
            timeout = next(row for row in rows if row['event'] == 'communicate-timeout')
            self.assertEqual(timeout['timeout_seconds'], 300)
            failure = next(row for row in rows if row['event'] == 'bootstatus-observation-cleanup')
            self.assertEqual(failure['status'], 'FAIL')
            self.assertTrue(failure['primary_preserved'])

    def test_boot_config_rejects_missing_secondary_or_same_trace_before_open(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'trace'
            for options in ({'readiness_record': self.record, 'bootstatus_record': self.record},
                            {'bootstatus_record': self.record, 'bootstatus_destination': path},
                            {'bootstatus_destination': path.with_suffix('.other')}):
                with self.subTest(options=options), self.assertRaises(ValueError):
                    with TRACE.trace_processes(path, **options):
                        self.fail('invalid config cannot enter')
                self.assertFalse(path.exists())

    def test_boot_cli_rejects_non_descriptor_before_prepare(self):
        with patch.object(PREFLIGHT.IOS.IosOwnedRunner, 'prepare') as prepare, patch('sys.stderr'):
            with self.assertRaises(SystemExit) as error:
                PREFLIGHT.IOS.main(['prepare', '--receipt', '/unused', '--observe-bootstatus'])
            self.assertEqual(error.exception.code, 2)
            prepare.assert_not_called()

    def test_cli_proof_is_durable_before_pending_boot_and_sdk_sequence_is_unchanged(self):
        spec = importlib.util.spec_from_file_location('boot_owner_fixture',
            Path(__file__).with_name('test-task054-ios-owned.py'))
        fixtures = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(fixtures)
        sequences = []
        for observed in (False, True):
            with tempfile.TemporaryDirectory() as directory:
                fixture = fixtures.Fixture(directory)
                seen = []

                def command(runner, arguments, timeout, capture=False):
                    if arguments[:3] == ['xcrun', 'simctl', 'bootstatus']:
                        fixture.calls.append((arguments, timeout))
                        record = json.loads(fixture.path.read_text())
                        self.assertNotIn('bootstatusCompleted', record)
                        if observed:
                            self.assertEqual(TRACE.bootstatus_owner(record, arguments), fixtures.DEVICE)
                            self.assertTrue(record['bootstatusObservationOwnership']['inventoryIdentityMatched'])
                        else:
                            self.assertNotIn('bootstatusObservationOwnership', record)
                        self.assertEqual(timeout, 300)
                        seen.append('pending owned bootstatus')
                        raise PREFLIGHT.IOS.Failure(124, 'synthetic bootstatus300 timeout')
                    return fixture.command(runner, arguments, timeout, capture)

                args = ['prepare', '--receipt', str(fixture.path),
                        '--readiness-attestation', 'owned-descriptor-launchd']
                if observed:
                    args += ['--observe-readiness', '--observe-bootstatus']
                with patch.object(PREFLIGHT.IOS.IosOwnedRunner, 'command', command), \
                     patch.object(PREFLIGHT.IOS.Path, 'is_dir', return_value=True), \
                     patch.object(PREFLIGHT.IOS.signal, 'signal'), \
                     patch.object(PREFLIGHT.IOS.uuid, 'uuid4', return_value=Mock(hex='b' * 32)), \
                     patch.dict(os.environ, self.CONTEXT):
                    code = PREFLIGHT.IOS.main(args)
                self.assertEqual(code, 124)
                self.assertEqual(seen, ['pending owned bootstatus'])
                saved = json.loads(fixture.path.read_text())
                self.assertEqual(saved['cleanup'], 'PASS')
                self.assertFalse(saved['processCleanupFailed'])
                self.assertNotIn('bootstatusCompleted', saved)
                sequences.append(fixture.calls)
        self.assertEqual(sequences[0], sequences[1])

    def test_missing_created_uuid_inventory_never_claims_match_or_authorizes_observer(self):
        spec = importlib.util.spec_from_file_location('boot_missing_owner_fixture',
            Path(__file__).with_name('test-task054-ios-owned.py'))
        fixtures = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(fixtures)
        sequences, observed_record = [], None
        for observed in (False, True):
            with tempfile.TemporaryDirectory() as directory:
                fixture = fixtures.Fixture(directory)
                before_bootstatus = []
                checked = []
                real_check = PREFLIGHT.IOS.IosOwnedRunner.check_device

                def check(runner, *args, **kwargs):
                    result = real_check(runner, *args, **kwargs)
                    if kwargs.get('owned') and not kwargs.get('ready'):
                        checked.append(result)
                    return result

                def command(runner, arguments, timeout, capture=False):
                    if arguments[:4] == ['xcrun', 'simctl', 'list', 'devices']:
                        fixture.calls.append((arguments, timeout))
                        return json.dumps({'devices': {fixtures.RUNTIME: []}})
                    if arguments[:3] == ['xcrun', 'simctl', 'bootstatus']:
                        fixture.calls.append((arguments, timeout))
                        before_bootstatus.append(json.loads(fixture.path.read_text()))
                        raise PREFLIGHT.IOS.Failure(124, 'synthetic bootstatus300 timeout')
                    return fixture.command(runner, arguments, timeout, capture)

                args = ['prepare', '--receipt', str(fixture.path),
                        '--readiness-attestation', 'owned-descriptor-launchd']
                if observed:
                    args += ['--observe-readiness', '--observe-bootstatus']
                with patch.object(PREFLIGHT.IOS.IosOwnedRunner, 'command', command), \
                     patch.object(PREFLIGHT.IOS.IosOwnedRunner, 'check_device', check), \
                     patch.object(PREFLIGHT.IOS.Path, 'is_dir', return_value=True), \
                     patch.object(PREFLIGHT.IOS.signal, 'signal'), \
                     patch.object(PREFLIGHT.IOS.uuid, 'uuid4', return_value=Mock(hex='b' * 32)), \
                     patch.dict(os.environ, self.CONTEXT):
                    code = PREFLIGHT.IOS.main(args)
                    self.assertEqual(code, 124)
                    self.assertTrue(checked)
                    self.assertIs(checked[0], False)  # helper reale, non ritorno mock
                    self.assertEqual(len(before_bootstatus), 1)
                    if observed:
                        observed_record = before_bootstatus[0]
                        self.assertIsNone(TRACE.bootstatus_owner(observed_record,
                            ['xcrun', 'simctl', 'bootstatus', fixtures.DEVICE, '-b']))
                saved = json.loads(fixture.path.read_text())
                self.assertNotIn('bootstatusCompleted', saved)
                self.assertEqual(saved['cleanup'], 'PASS')
                sequences.append(fixture.calls)
        self.assertEqual(sequences[0], sequences[1])
        self.assertNotIn('bootstatusObservationOwnership', observed_record)
        self.assertEqual(observed_record['bootstatusObservation'], {
            'result': 'NOT_RUN', 'reason': 'createdIdentityNotMatched'})

    def test_boot_second_sink_write_fault_preserves_primary_and_failure_scope(self):
        code, owner, cleanup, _ = ReadinessObservationTest.trace_write_fault(self,
            prepare_code=124, trace_flags=('--observe-readiness', '--observe-bootstatus'), fault_index=1)
        self.assertEqual(code, 124)
        cleanup.assert_called_once_with()
        receipt = json.loads(owner.receipt.read_text())
        self.assertEqual(receipt['bootstatusTraceEvidence']['result'], 'FAIL')
        self.assertNotIn('readinessTraceEvidence', receipt)

    def test_trace_fdopen_failure_closes_real_untransferred_fd(self):
        with tempfile.TemporaryDirectory() as directory:
            original_open = os.open
            descriptors = []
            def opened(*args, **kwargs):
                fd = original_open(*args, **kwargs)
                descriptors.append(fd)
                return fd
            with patch.object(TRACE.os, 'open', side_effect=opened), \
                 patch.object(TRACE.os, 'fdopen', side_effect=OSError('synthetic enter')):
                with self.assertRaises(OSError):
                    with TRACE.trace_processes(Path(directory) / 'boot.jsonl', bootstatus_record=self.record):
                        self.fail('enter cannot finish')
            self.assertEqual(len(descriptors), 1)
            with self.assertRaises(OSError):
                os.fstat(descriptors[0])

    def test_boot_second_trace_enter_failure_never_prepares_and_closes_first_fd(self):
        with tempfile.TemporaryDirectory() as directory:
            receipt = Path(directory) / 'owned.json'
            occupied = receipt.with_suffix('.bootstatus.jsonl')
            occupied.write_text('preserve boot evidence')
            with patch.object(PREFLIGHT.IOS.IosOwnedRunner, 'prepare') as prepare, patch('sys.stdout'):
                code = PREFLIGHT.IOS.main(['prepare', '--receipt', str(receipt),
                    '--readiness-attestation', 'owned-descriptor-launchd',
                    '--observe-readiness', '--observe-bootstatus'])
            self.assertNotEqual(code, 0)
            prepare.assert_not_called()
            self.assertEqual(occupied.read_text(), 'preserve boot evidence')
            self.assertFalse(receipt.exists())

class PreflightLifecycleTest(unittest.TestCase):
    def exercise(self, directory, *, failure=None, cleanup=True, keep=False,
                 developer="/Applications/Xcode_26.5.app/Contents/Developer",
                 present=True, version="Xcode 26.5\nBuild version TEST", sdk="26.5",
                 runtime="com.apple.CoreSimulator.SimRuntime.iOS-26-5"):
        owner = Mock(record=None, owns_receipt=False)
        owner.command.side_effect = lambda arguments, *_args, **_kwargs: (
            'a' * 40 if arguments[0] == 'git' else
            version if arguments[0] == 'xcodebuild' else
            sdk if arguments[-1] == '--show-sdk-version' else
            'usage: simctl --set <path>' if arguments[-1] == 'help' else
            'list devices [<search term>]' if arguments[-1] == 'list' else
            '{"devices":{}}')

        def prepare():
            owner.record, owner.owns_receipt = {'device': 'owned', 'runtime': runtime}, True
            if failure is not None:
                raise failure
            return 'owned'

        owner.prepare.side_effect = prepare
        owner.cleanup.return_value = cleanup
        output = Path(directory) / 'output'
        arguments = ['--output', str(output)] + (['--keep-ready'] if keep else [])
        with patch.object(PREFLIGHT.IOS, 'IosOwnedRunner', return_value=owner), \
             patch.dict(os.environ, {'DEVELOPER_DIR': developer}), \
             patch.object(PREFLIGHT.Path, 'is_dir', return_value=present), \
             patch.object(PREFLIGHT.Path, 'glob', return_value=[]):
            code = PREFLIGHT.main(arguments)
        return code, owner, json.loads((output / 'result.json').read_text())

    def test_missing_wrong_or_incompatible_toolchain_never_prepares(self):
        for change in ({'present': False}, {'developer': '/unrelated'},
                       {'version': 'Xcode 26.6'}, {'version': ''}, {'sdk': '26.6'}):
            with self.subTest(change=change), tempfile.TemporaryDirectory() as directory:
                code, owner, result = self.exercise(directory, **change)
                self.assertEqual(code, 2)
                self.assertEqual(result['preflight'], 'FAIL')
                owner.prepare.assert_not_called()
                owner.cleanup.assert_not_called()

    def test_wrong_runtime_cleans_and_does_not_keep_ready(self):
        with tempfile.TemporaryDirectory() as directory:
            code, owner, result = self.exercise(directory, keep=True,
                runtime='com.apple.CoreSimulator.SimRuntime.iOS-26-6')
            self.assertEqual(code, 2)
            self.assertEqual(result['preflight'], 'FAIL')
            owner.cleanup.assert_called_once_with()

    def test_preflight_pass_requires_terminal_cleanup(self):
        with tempfile.TemporaryDirectory() as directory:
            code, owner, result = self.exercise(directory)
            self.assertEqual(code, 0)
            self.assertEqual(result['preflight'], 'PASS')
            self.assertEqual(result['cleanup'], 'PASS')
            owner.cleanup.assert_called_once_with()
            self.assertTrue(result['cli']['device_set_option'])
            self.assertTrue(result['cli']['list_search_term'])

    def test_cleanup_failure_preserves_negative_result(self):
        with tempfile.TemporaryDirectory() as directory:
            code, _, result = self.exercise(directory, cleanup=False)
            self.assertEqual(code, 1)
            self.assertEqual(result['cleanup'], 'FAIL')

    def test_primary_timeout_kept_and_cleanup_not_skipped_by_keep_ready(self):
        with tempfile.TemporaryDirectory() as directory:
            code, owner, result = self.exercise(directory,
                failure=PREFLIGHT.IOS.Failure(124, 'timeout'), cleanup=False, keep=True)
            self.assertEqual(code, 124)
            self.assertEqual(result['preflight'], 'FAIL')
            self.assertEqual(result['cleanup'], 'FAIL')
            owner.cleanup.assert_called_once_with()

    def test_keep_ready_defers_cleanup_only_after_pass(self):
        with tempfile.TemporaryDirectory() as directory:
            code, owner, result = self.exercise(directory, keep=True)
            self.assertEqual(code, 0)
            self.assertEqual(result['cleanup'], 'NOT_RUN')
            self.assertEqual(result['cleanup_reason'], 'owned_workflow_finally_after_native_steps')
            owner.cleanup.assert_not_called()


class ReadinessResourceFirstTest(unittest.TestCase):
    DEVICE = ReadinessObservationTest.DEVICE
    CONTEXT = ReadinessObservationTest.CONTEXT

    def observer(self):
        observer = ReadinessObservationTest.observer(self)
        observer.resource_authorize = Mock(return_value=True)
        order = []
        state = {'startIdentitySha256': 'c' * 64}
        def read_state():
            order.append('state')
            return {'status': 'PASS'}, state
        def capture(arguments, seconds):
            kind = 'log' if arguments[0] == '/usr/bin/log' else 'sample'
            order.append(kind)
            if kind == 'log':
                raw = json.dumps({'subsystem': 'com.apple.CoreSimulator.SimDevice',
                    'eventMessage': self.DEVICE + ' spawn SECRET_SENTINEL',
                    'timestamp': '2026-10-16 00:00:01+0000'}).encode()
            else:
                raw = b'Process: simctl [123]\n'
            return {'status': 'PASS'}, raw, b''
        observer.state = Mock(side_effect=read_state)
        observer.capture.side_effect = capture
        return observer, order

    def test_existing_uuid_query_survives_state_budget_without_sampling(self):
        observer, order = self.observer()
        def blocked_state():
            order.append('state')
            return {'status': 'BLOCKED', 'reason': 'observerBudget'}, None
        observer.state.side_effect = blocked_state
        observer.run()
        self.assertEqual(order, ['log', 'state'])
        observer.resource_authorize.assert_called_once_with()
        observer.stop.wait.assert_called_once_with(10)
        observer.capture.assert_called_once()
        args, seconds = observer.capture.call_args.args
        self.assertEqual(args[:4], ['/usr/bin/log', 'stream', '--style', 'ndjson'])
        self.assertEqual(seconds, 3)
        self.assertEqual(args[5], 'subsystem BEGINSWITH "com.apple.CoreSimulator" AND '
                         'eventMessage CONTAINS[c] "' + self.DEVICE + '"')
        event = next(call.kwargs for call in observer.emit.call_args_list
                     if call.args[0] == 'readiness-owned-coresimulator')
        self.assertEqual(len(event['logs']['rows']), 1)
        self.assertEqual(event['logs']['rows'][0]['tokens'], ['spawn'])
        self.assertNotIn('SECRET_SENTINEL', str(observer.emit.call_args_list))
        self.assertFalse(any(call.args[0] == 'readiness-owned-stack'
                             for call in observer.emit.call_args_list))

    def test_success_keeps_pid_guards_and_one_query_with_same_budgets(self):
        observer, order = self.observer()
        observer.run()
        self.assertEqual(order, ['log', 'state', 'sample', 'state'])
        self.assertEqual(observer.state.call_count, 2)
        self.assertEqual([call.args[1] for call in observer.capture.call_args_list], [3, 3])
        self.assertEqual(observer.capture.call_args_list[1].args[0],
                         ['/usr/bin/sample', '123', '1', '10', '-file', '/dev/stdout'])
        self.assertEqual(sum(call.args[0] == 'readiness-owned-coresimulator'
                             for call in observer.emit.call_args_list), 1)
        stack = next(call.kwargs for call in observer.emit.call_args_list
                     if call.args[0] == 'readiness-owned-stack')
        self.assertTrue(stack['identityStable'])
        self.assertTrue(stack['sample']['qualified'])
        self.assertEqual(observer.timeout, 30)

    def test_fresh_authorization_must_be_true_and_errors_are_finite(self):
        for callback in (Mock(return_value=False), Mock(return_value=1),
                         Mock(side_effect=RuntimeError('SECRET_SENTINEL')), 'not-callable'):
            with self.subTest(callback=type(callback).__name__):
                observer, _ = self.observer()
                observer.resource_authorize = callback
                observer.run()
                observer.capture.assert_not_called()
                observer.state.assert_not_called()
                event = next(call.kwargs for call in observer.emit.call_args_list
                             if call.args[0] == 'readiness-resource-authorization')
                self.assertEqual(event['status'], 'NOT_RUN')
                self.assertIn(event['reason'], ('ownershipChanged', 'callbackError'))
                self.assertNotIn('SECRET_SENTINEL', str(observer.emit.call_args_list))

    def test_completed_gate_before_or_during_authorization_does_not_query(self):
        for when in ('before-target', 'before-stop', 'during-target', 'during-stop'):
            with self.subTest(when=when):
                observer, _ = self.observer()
                def complete():
                    if when.endswith('target'):
                        observer.process.returncode = 0
                    else:
                        observer.stop.is_set.return_value = True
                    return True
                if when.startswith('before'):
                    complete()
                else:
                    observer.resource_authorize.side_effect = complete
                observer.run()
                observer.capture.assert_not_called()
                observer.state.assert_not_called()
                self.assertEqual(observer.resource_authorize.call_count,
                                 0 if when.startswith('before') else 1)

    def test_completed_gate_after_query_does_not_start_pid_probes(self):
        for target in (True, False):
            observer, order = self.observer()
            capture = observer.capture.side_effect
            def complete(arguments, seconds):
                result = capture(arguments, seconds)
                if target:
                    observer.process.returncode = 0
                else:
                    observer.stop.is_set.return_value = True
                return result
            observer.capture.side_effect = complete
            observer.run()
            self.assertEqual(order, ['log'])
            observer.state.assert_not_called()

    def test_query_nonpass_refusal_cap_or_timeout_stops_without_fallback(self):
        for meta in ({'status': 'BLOCKED', 'reason': 'observerBudget'},
                     {'status': 'BLOCKED', 'reason': 'byteCap'},
                     {'status': 'NOT_RUN', 'reason': 'gateCompleted'},
                     {'status': 'BLOCKED', 'permissionRefused': True},
                     {'status': 'PASS', 'permissionRefused': True}):
            with self.subTest(meta=meta):
                observer, _ = self.observer()
                observer.capture.side_effect = None
                observer.capture.return_value = (meta, b'', b'')
                observer.run()
                observer.capture.assert_called_once()
                self.assertEqual(observer.capture.call_args.args[0][0], '/usr/bin/log')
                observer.state.assert_not_called()
                self.assertIsNone(observer.failure)
        observer, _ = self.observer()
        observer.capture.side_effect = subprocess.TimeoutExpired('SECRET_SENTINEL', 3)
        observer.run()
        observer.capture.assert_called_once()
        observer.state.assert_not_called()
        self.assertIsInstance(observer.failure, subprocess.TimeoutExpired)
        self.assertNotIn('SECRET_SENTINEL', str(observer.emit.call_args_list))

    def test_pid_guard_and_sample_failure_after_query_still_stop(self):
        observer, order = self.observer()
        observer.state.return_value = ({'status': 'PASS'}, None)
        observer.state.side_effect = None
        observer.run()
        self.assertEqual(order, ['log'])
        self.assertEqual(observer.state.call_count, 1)
        observer.capture.assert_called_once()
        observer, order = self.observer()
        capture = observer.capture.side_effect
        def refuse_sample(arguments, seconds):
            if arguments[0] == '/usr/bin/sample':
                order.append('sample')
                return {'status': 'BLOCKED', 'permissionRefused': True}, b'', b''
            return capture(arguments, seconds)
        observer.capture.side_effect = refuse_sample
        observer.run()
        self.assertEqual(order, ['log', 'state', 'sample'])
        self.assertEqual(observer.state.call_count, 1)
        observer, order = self.observer()
        observer.state.side_effect = [({'status': 'PASS'}, {'startIdentitySha256': 'a'}),
                                      ({'status': 'PASS'}, {'startIdentitySha256': 'b'})]
        observer.run()
        self.assertEqual(order, ['log', 'sample'])
        self.assertEqual(observer.state.call_count, 2)
        self.assertEqual(observer.capture.call_count, 2)
        stack = next(call.kwargs for call in observer.emit.call_args_list
                     if call.args[0] == 'readiness-owned-stack')
        self.assertFalse(stack['identityStable'])
        self.assertFalse(stack['sample']['qualified'])

    def test_default_and_boot_keep_legacy_order_and_separate_authorizer(self):
        for boot in (False, True):
            observer, order = self.observer()
            del observer.resource_authorize
            if boot:
                observer.__class__ = TRACE.BootstatusObservation
                observer.authorize = Mock(return_value=True)
                observer.timeout = 300
            observer.run()
            self.assertEqual(order, ['state', 'sample', 'state', 'log'])
            self.assertFalse(any(call.args[0] == 'readiness-resource-authorization'
                                 for call in observer.emit.call_args_list))
        with patch.object(TRACE.threading.Thread, 'start'):
            boot_authorize = Mock(return_value=True)
            boot = TRACE.BootstatusObservation(Mock(), self.DEVICE, 300, Mock(), Mock(), boot_authorize)
            self.assertIsNone(boot.resource_authorize)
            self.assertIs(boot.authorize, boot_authorize)
            self.assertEqual(boot.thread.name, 'owned-bootstatus-observer')

    def test_visual_factory_callback_revalidates_exact_record_and_context(self):
        class Process:
            pid = 99001
            returncode = None
            stdout = stderr = stdin = None
            def __init__(self, *_args, **_kwargs):
                pass
            def communicate(self, *_args, **_kwargs):
                self.returncode = 0
                return b'', b''
            def poll(self):
                return self.returncode
        record = ReadinessObservationTest.record(self)
        arguments = ['xcrun', 'simctl', 'spawn', self.DEVICE, 'launchctl', 'managerpid']
        with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, self.CONTEXT), \
             patch.object(TRACE.subprocess, 'Popen', Process), \
             patch.object(TRACE.os, 'getpgid', return_value=99001), \
             patch.object(TRACE.ReadinessObservation, '__init__', return_value=None) as constructor, \
             patch.object(TRACE.ReadinessObservation, 'close'):
            with TRACE.trace_processes(Path(directory) / 'ready.jsonl', readiness_record=lambda: record):
                child = subprocess.Popen(arguments, start_new_session=True)
                child.communicate(timeout=30)
            constructor.assert_called_once()
            callback = constructor.call_args.kwargs['resource_authorize']
            self.assertIs(callback(), True)
            record['cleanup'] = 'PASS'
            self.assertIs(callback(), False)
            record['cleanup'] = 'NOT_RUN'
            with patch.dict(os.environ, GITHUB_RUN_ID='foreign'):
                self.assertIs(callback(), False)
            self.assertIs(callback(), True)
            arguments[-1] = 'foreign'
            self.assertIs(callback(), False)


class ReadinessLiveQueryTest(unittest.TestCase):
    DEVICE = ReadinessObservationTest.DEVICE
    CONTEXT = ReadinessObservationTest.CONTEXT

    def scenario(self, *, output=b'', exit_code=0, mode='eof'):
        observer, _ = ReadinessResourceFirstTest.observer(self)
        observer.capture = TRACE.ReadinessObservation.capture.__get__(observer)
        observer.state = Mock(return_value=({'status': 'BLOCKED', 'reason': 'observerBudget'}, None))
        child = Mock(pid=321, returncode=None, stdout=Mock(), stderr=Mock())
        child.stdout.fileno.return_value = 11
        child.stderr.fileno.return_value = 12
        child.poll.side_effect = lambda: child.returncode
        def wait(**_kwargs):
            child.returncode = exit_code
            return exit_code
        child.wait.side_effect = wait
        observer.popen = Mock(return_value=child)
        chunks = [output[i:i + 4096] for i in range(0, len(output), 4096)] + [b'']
        reads = {11: chunks, 12: [b'']}
        class Selector:
            def __init__(self):
                self.mapping = {}
            def __enter__(self):
                return self
            def __exit__(self, *_args):
                return False
            def register(self, pipe, _events, data):
                self.mapping[pipe.fileno()] = Mock(fileobj=pipe, data=data)
            def unregister(self, pipe):
                self.mapping.pop(pipe.fileno())
            def get_map(self):
                return self.mapping
            def select(self, _timeout):
                if mode == 'cancel':
                    observer.stop.is_set.return_value = True
                    return []
                return [(key, None) for key in list(self.mapping.values())]
        def read(descriptor, count):
            self.assertEqual(count, 4096)
            if mode == 'readerror':
                raise OSError(TRACE.errno.EIO, 'SECRET_READ_MESSAGE')
            return reads[descriptor].pop(0)
        def signal_group(group, signum):
            if signum == signal.SIGKILL:
                if mode == 'cleanuperror':
                    raise PermissionError(TRACE.errno.EPERM, 'SECRET_CLEANUP_MESSAGE')
                raise ProcessLookupError(TRACE.errno.ESRCH, 'SECRET_ABSENT_MESSAGE')
        with patch.object(TRACE.selectors, 'DefaultSelector', Selector), \
             patch.object(TRACE.os, 'read', side_effect=read), \
             patch.object(TRACE.os, 'getpgid', return_value=321), \
             patch.object(TRACE.os, 'getsid', return_value=321), \
             patch.object(TRACE.os, 'killpg', side_effect=signal_group) as kill, \
             patch.object(TRACE.time, 'monotonic', side_effect=[0, 4] if mode == 'budget' else None,
                          return_value=0):
            observer.run()
        observer.fixture_kill_calls = list(kill.call_args_list)
        return observer, child

    def log_event(self, observer):
        return next(call.kwargs for call in observer.emit.call_args_list
                    if call.args[0] == 'readiness-owned-coresimulator')

    def test_resource_query_replaces_historical_show_with_one_self_timed_stream(self):
        observer, order = ReadinessResourceFirstTest.observer(self)
        observer.state.side_effect = None
        observer.state.return_value = ({'status': 'BLOCKED'}, None)
        observer.run()
        arguments, seconds = observer.capture.call_args.args
        self.assertEqual(arguments, ['/usr/bin/log', 'stream', '--style', 'ndjson', '--predicate',
            'subsystem BEGINSWITH "com.apple.CoreSimulator" AND eventMessage CONTAINS[c] "' + self.DEVICE + '"',
            '--level', 'debug', '--timeout', '1'])
        self.assertEqual(seconds, 3)
        observer.capture.assert_called_once()
        observer.resource_authorize.assert_called_once_with()
        observer.stop.wait.assert_called_once_with(10)
        self.assertEqual(order, ['log'])

    def test_real_capture_finite_eof_zero_exit_without_uuid_is_collection_only(self):
        for raw in (b'', b'Filtering data using predicate\n{"finished":true}\n'):
            with self.subTest(bytes=len(raw)):
                observer, child = self.scenario(output=raw)
                event = self.log_event(observer)
                self.assertEqual(event['probe']['status'], 'PASS')
                self.assertEqual(event['probe']['exitCode'], 0)
                self.assertEqual(event['logs']['rows'], [])
                self.assertEqual(set(event), {'probe', 'logs', 'queryMode', 'nominalWindowSeconds'})
                self.assertEqual((event['queryMode'], event['nominalWindowSeconds']), ('live', 1))
                self.assertNotIn('eventCoverage', event)
                # Zero rows qualifica solo la raccolta: nessuna prova di assenza.
                observer.state.assert_called_once_with()
                observer.popen.assert_called_once()
                self.assertEqual([call.kwargs['timeout'] for call in child.wait.call_args_list], [.5, .5])
                child.stdout.close.assert_called_once_with()
                child.stderr.close.assert_called_once_with()
                self.assertEqual([(call.args[0], call.args[1]) for call in observer.fixture_kill_calls],
                                 [(321, signal.SIGKILL)])

    def test_existing_parser_keeps_only_uuid_metadata_and_rejects_service_partial_foreign_rows(self):
        good = {'subsystem': 'com.apple.CoreSimulator.SimDevice',
                'eventMessage': self.DEVICE + ' spawn SECRET_SENTINEL',
                'timestamp': '2026-10-16 00:00:01+0000', 'processID': 999,
                'processImagePath': '/Users/SECRET_SENTINEL'}
        raw = b'\n'.join([json.dumps(good).encode(),
            json.dumps(dict(good, eventMessage='FOREIGN_UUID SECRET_SENTINEL')).encode(),
            b'Filtering data using predicate', b'{"finished":true}',
            b'{"eventMessage":"SECRET_PARTIAL',
            json.dumps(dict(good, subsystem='com.apple.CustomerData')).encode()])
        observer, _ = self.scenario(output=raw)
        event = self.log_event(observer)
        self.assertEqual(len(event['logs']['rows']), 1)
        self.assertEqual(event['logs']['rejected'], 5)
        self.assertEqual(event['logs']['rows'][0]['tokens'], ['spawn'])
        self.assertNotIn('SECRET_', str(observer.emit.call_args_list))
        self.assertNotIn('processID', json.dumps(event))
        self.assertNotIn('processImagePath', json.dumps(event))

    def test_real_capture_nonzero_including_internal_timeout_never_becomes_pass_or_fallback(self):
        for code in (1, 64, 124, -15):
            with self.subTest(exit_code=code):
                observer, child = self.scenario(exit_code=code)
                event = self.log_event(observer)
                self.assertEqual(event['probe']['status'], 'BLOCKED')
                self.assertEqual(event['probe']['reason'], 'observerExit')
                self.assertEqual(event['probe']['exitCode'], code)
                self.assertIsNone(event['logs'])
                observer.state.assert_not_called()
                observer.popen.assert_called_once()
                child.stdout.close.assert_called_once_with()
                child.stderr.close.assert_called_once_with()

    def test_real_capture_refusal_cap_budget_and_readerror_stop_without_pid_or_second_query(self):
        for mode, raw, reason in [('eof', b'Operation not permitted', None),
                                 ('bytecap', b'x' * (TRACE.ReadinessObservation.CAP + 1), 'byteCap'),
                                 ('budget', b'', 'observerBudget'),
                                 ('readerror', b'', 'observerReadError')]:
            with self.subTest(mode=mode):
                observer, child = self.scenario(mode=mode, output=raw)
                observer.state.assert_not_called()
                observer.popen.assert_called_once()
                child.stdout.close.assert_called_once_with()
                child.stderr.close.assert_called_once_with()
                if mode == 'readerror':
                    self.assertIsInstance(observer.failure, OSError)
                    lifecycle = next(call.kwargs for call in observer.emit.call_args_list
                                     if call.args[0] == 'readiness-probe-lifecycle')
                    self.assertEqual(lifecycle['capture']['reason'], reason)
                    self.assertFalse(any(call.args[0] == 'readiness-owned-coresimulator'
                                         for call in observer.emit.call_args_list))
                else:
                    event = self.log_event(observer)
                    self.assertIsNone(event['logs'])
                    if reason is None:
                        self.assertTrue(event['probe']['permissionRefused'])
                    else:
                        self.assertEqual(event['probe']['reason'], reason)
                        self.assertEqual(event['probe']['status'], 'BLOCKED')
                self.assertNotIn('SECRET_', str(observer.emit.call_args_list))

    def test_real_capture_cancellation_and_failed_cleanup_remain_unqualified(self):
        observer, child = self.scenario(mode='cancel')
        event = self.log_event(observer)
        self.assertEqual(event['probe']['status'], 'NOT_RUN')
        self.assertEqual(event['probe']['reason'], 'gateCompleted')
        observer.state.assert_not_called()
        observer.popen.assert_called_once()
        self.assertEqual([(call.args[0], call.args[1]) for call in observer.fixture_kill_calls],
                         [(321, signal.SIGTERM), (321, signal.SIGKILL)])
        observer, child = self.scenario(mode='cleanuperror')
        self.assertIsInstance(observer.failure, PermissionError)
        self.assertIs(observer.cleanup_error, observer.failure)
        observer.state.assert_not_called()
        observer.popen.assert_called_once()
        observer.thread = Mock(is_alive=Mock(return_value=False))
        with self.assertRaises(OSError):
            observer.close()
        child.stdout.close.assert_called_once_with()
        child.stderr.close.assert_called_once_with()
        self.assertNotIn('SECRET_', str(observer.emit.call_args_list))

    def test_default_and_boot_still_query_show_without_live_metadata(self):
        for boot in (False, True):
            observer, order = ReadinessResourceFirstTest.observer(self)
            del observer.resource_authorize
            if boot:
                observer.__class__ = TRACE.BootstatusObservation
                observer.authorize = Mock(return_value=True)
                observer.timeout = 300
            observer.run()
            self.assertEqual(order, ['state', 'sample', 'state', 'log'])
            arguments, seconds = observer.capture.call_args.args
            self.assertEqual(arguments[:4], ['/usr/bin/log', 'show', '--style', 'ndjson'])
            self.assertIn('--start', arguments)
            self.assertIn('--end', arguments)
            self.assertIn('--no-pager', arguments)
            self.assertNotIn('--timeout', arguments)
            self.assertEqual(seconds, 3)
            self.assertEqual(set(self.log_event(observer)), {'probe', 'logs'})


class TimeoutOriginDiagnosticTest(unittest.TestCase):
    @staticmethod
    def raised_coordinates(function, originals, ignored=()):
        try:
            function()
        except subprocess.TimeoutExpired as error:
            return TRACE.timeout_coordinates(error, originals,
                (TimeoutOriginDiagnosticTest.raised_coordinates.__code__, *ignored))
        raise AssertionError('synthetic timeout expected')

    @staticmethod
    def pipe_deadline():
        raise subprocess.TimeoutExpired('SECRET_ARGV', .01, output=b'SECRET_OUTPUT')

    @staticmethod
    def wait_deadline():
        raise subprocess.TimeoutExpired('SECRET_OTHER_ARGV', .01)

    def test_runtime_pins_loaded_code_without_process_or_private_path(self):
        with patch.object(TRACE.sys, 'executable', '/Users/SECRET_USER/python3'), \
             patch.object(subprocess, 'run') as run, patch.object(os, 'killpg') as killpg:
            metadata, originals = TRACE.timeout_runtime(subprocess.Popen)
        self.assertEqual(metadata['collection_status'], 'PASS')
        self.assertEqual(metadata['qualification'], 'UNKNOWN')
        self.assertEqual(metadata['executable']['kind'], 'path_digest')
        self.assertEqual(len(metadata['module_sha256']), 64)
        self.assertIsInstance(originals, tuple)
        self.assertEqual({item[1] for item in originals},
                         {'communicate', '_communicate', '_check_timeout', 'wait', '_wait'})
        self.assertNotIn('SECRET_', json.dumps(metadata))
        self.assertLessEqual(len(json.dumps(metadata).encode()), 4096)
        run.assert_not_called()
        killpg.assert_not_called()

    def test_runtime_source_read_cap_is_strict(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'SECRET_SOURCE.py'
            source.write_bytes(b'x' * (256 * 1024 + 1))
            with patch.object(TRACE.subprocess, '__file__', str(source)):
                with self.assertRaises(ValueError):
                    TRACE.timeout_runtime(subprocess.Popen)

    def test_coordinates_distinguish_originals_but_never_classify_offline(self):
        for function, name in ((self.pipe_deadline, '_communicate'),
                               (self.wait_deadline, '_wait')):
            with self.subTest(name=name):
                result = self.raised_coordinates(function,
                    ((function.__code__, name, 'a' * 64),))
                self.assertEqual(result['status'], 'PASS')
                self.assertEqual(result['classification'], 'UNKNOWN')
                self.assertEqual(result['coordinates'][0]['method_id'], name)
                self.assertGreaterEqual(result['coordinates'][0]['instruction_offset'], 0)
                self.assertGreater(result['coordinates'][0]['line'], 0)
                self.assertNotIn('SECRET_', json.dumps(result))
                self.assertLessEqual(len(json.dumps(result).encode()), 2048)

    def test_foreign_frame_or_equal_but_distinct_code_is_not_qualified(self):
        function = self.pipe_deadline
        clone = types.FunctionType(function.__code__.replace(), function.__globals__)
        self.assertIsNot(clone.__code__, function.__code__)
        for originals in ((), ((function.__code__, '_communicate', 'a' * 64),)):
            result = self.raised_coordinates(clone, originals)
            self.assertEqual(result['status'], 'BLOCKED')
            self.assertEqual(result['coordinates'], [])
            self.assertEqual(result['classification'], 'UNKNOWN')

    def test_frame_and_coordinate_caps_discard_partial_results(self):
        def recursive(count=20):
            if count:
                recursive(count - 1)
            else:
                self.pipe_deadline()

        result = self.raised_coordinates(recursive,
            ((self.pipe_deadline.__code__, '_communicate', 'a' * 64),),
            (recursive.__code__,))
        self.assertEqual(result['reason'], 'frameCap')
        self.assertEqual(result['coordinates'], [])
        result = self.raised_coordinates(recursive,
            ((recursive.__code__, '_communicate', 'a' * 64),
             (self.pipe_deadline.__code__, '_check_timeout', 'b' * 64)))
        self.assertEqual(result['reason'], 'coordinateCap')
        self.assertEqual(result['coordinates'], [])

    def test_invalid_original_pin_is_not_exported(self):
        for name, digest in (('SECRET_METHOD', 'a' * 64), ('_wait', 'SECRET_HASH'),
                             ('_wait', None)):
            result = self.raised_coordinates(self.pipe_deadline,
                ((self.pipe_deadline.__code__, name, digest),))
            self.assertEqual(result['status'], 'BLOCKED')
            self.assertEqual(result['coordinates'], [])
            self.assertNotIn('SECRET_', json.dumps(result))

    def fake_trace(self, directory, calls, primary, runtime_fault=None, origin_fault=None,
                   clock_fault=None):
        class OriginalPopen:
            def __init__(self, *_args, **_kwargs):
                calls.append('spawn')
                self.pid, self.returncode = 321, None
                self.stdin = self.stdout = self.stderr = None

            def communicate(self, **_kwargs):
                calls.append('primary')
                raise primary

            def poll(self):
                calls.append('poll')
                return None

        real_clock, real_origin = TRACE.time.monotonic_ns, TRACE.timeout_coordinates
        caught_clock = False

        def clock():
            nonlocal caught_clock
            if 'primary' in calls and not caught_clock:
                caught_clock = True
                calls.append('catch-clock')
                if clock_fault is not None:
                    raise clock_fault
            return real_clock()

        def coordinates(*args):
            calls.append('coordinates')
            if origin_fault is not None:
                raise origin_fault
            return real_origin(*args)

        path = Path(directory) / 'trace.jsonl'
        with contextlib.ExitStack() as stack:
            stack.enter_context(patch.object(subprocess, 'Popen', OriginalPopen))
            stack.enter_context(patch.object(os, 'getpgid', return_value=321))
            stack.enter_context(patch.object(TRACE.time, 'monotonic_ns', side_effect=clock))
            stack.enter_context(patch.object(TRACE, 'timeout_coordinates', side_effect=coordinates))
            if runtime_fault is not None:
                stack.enter_context(patch.object(TRACE, 'timeout_runtime', side_effect=runtime_fault))
            with TRACE.trace_processes(path):
                child = subprocess.Popen(['SECRET_ARGV'])
                try:
                    child.communicate(timeout=.01)
                except BaseException as error:
                    raised = error
                    frames = []
                    cursor = error.__traceback__
                    while cursor is not None:
                        frames.append(cursor.tb_frame.f_code)
                        cursor = cursor.tb_next
                    del cursor
                else:
                    self.fail('synthetic timeout expected')
        rows = [json.loads(line) for line in path.read_text().splitlines()]
        return raised, frames, rows, OriginalPopen.communicate.__code__

    def test_catch_clock_precedes_poll_and_wrapper_is_traversed_without_export(self):
        primary, calls = subprocess.TimeoutExpired('SECRET_ARGV', .01), []
        with tempfile.TemporaryDirectory() as directory:
            raised, frames, rows, original_code = self.fake_trace(directory, calls, primary)
        self.assertIs(raised, primary)
        self.assertIn(original_code, frames)
        self.assertEqual(calls, ['spawn', 'primary', 'catch-clock', 'poll', 'coordinates'])
        row = next(row for row in rows if row['event'] == 'communicate-timeout')
        start = next(row for row in rows if row['event'] == 'communicate-start')
        self.assertGreaterEqual(row['catch_enter_monotonic_ns'], start['monotonic_ns'])
        self.assertLessEqual(row['catch_enter_monotonic_ns'], row['monotonic_ns'])
        self.assertEqual(row['timeout_origin']['status'], 'PASS')
        self.assertEqual([item['method_id'] for item in row['timeout_origin']['coordinates']],
                         ['communicate'])
        self.assertEqual(row['timeout_origin']['classification'], 'UNKNOWN')
        self.assertNotIn('SECRET_', json.dumps(rows))

    def test_builtin_diagnostic_faults_preserve_primary_and_finite_unqualified_fields(self):
        for name in ('runtime_fault', 'origin_fault', 'clock_fault'):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as directory:
                primary, calls = subprocess.TimeoutExpired('SECRET_ARGV', .01), []
                raised, frames, rows, code = self.fake_trace(directory, calls, primary,
                    **{name: RuntimeError('SECRET_DIAGNOSTIC')})
                self.assertIs(raised, primary)
                self.assertIn(code, frames)
                row = next(row for row in rows if row['event'] == 'communicate-timeout')
                if name == 'clock_fault':
                    self.assertIsNone(row['catch_enter_monotonic_ns'])
                    self.assertEqual(row['catch_clock_status'], 'BLOCKED')
                else:
                    self.assertEqual(row['timeout_origin']['status'], 'BLOCKED')
                self.assertNotIn('SECRET_', json.dumps(rows))

    def test_custom_cancel_before_primary_is_not_swallowed(self):
        cancellation = PREFLIGHT.IOS.Failure(143, 'SECRET_CANCEL')
        calls = []
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(PREFLIGHT.IOS.Failure) as caught:
                self.fake_trace(directory, calls, subprocess.TimeoutExpired('x', .01),
                                runtime_fault=cancellation)
        self.assertIs(caught.exception, cancellation)
        self.assertEqual(calls, [])

    def test_custom_cancel_during_catch_still_propagates(self):
        for name in ('origin_fault', 'clock_fault'):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as directory:
                cancellation, calls = PREFLIGHT.IOS.Failure(143, 'SECRET_CANCEL'), []
                raised, _, _, _ = self.fake_trace(directory, calls,
                    subprocess.TimeoutExpired('x', .01), **{name: cancellation})
                self.assertIs(raised, cancellation)

    def test_actual_python_timeout_has_qualified_coordinates_and_no_payload(self):
        for capture, expected in ((True, '_check_timeout'), (False, '_wait')):
            with self.subTest(capture=capture), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / 'trace.jsonl'
                with TRACE.trace_processes(path):
                    child = subprocess.Popen([sys.executable, '-c', 'import time;time.sleep(2)'],
                        stdout=subprocess.PIPE if capture else None,
                        stderr=subprocess.PIPE if capture else None)
                    try:
                        with self.assertRaises(subprocess.TimeoutExpired):
                            child.communicate(timeout=.05)
                    finally:
                        child.kill()
                        child.communicate(timeout=2)
                rows = [json.loads(line) for line in path.read_text().splitlines()]
            row = next(row for row in rows if row['event'] == 'communicate-timeout')
            self.assertEqual(row['timeout_origin']['status'], 'PASS')
            self.assertEqual(row['timeout_origin']['classification'], 'UNKNOWN')
            self.assertIn(expected,
                          [item['method_id'] for item in row['timeout_origin']['coordinates']])
            self.assertEqual(rows[0]['timeout_runtime']['collection_status'], 'PASS')


if __name__ == '__main__':
    unittest.main()
