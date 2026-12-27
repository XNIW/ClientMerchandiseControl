#!/usr/bin/env python3
"""Processi/SDK simulati: verifica ownership e failure, senza build o emulatori."""
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import signal
import subprocess
import sys
import tarfile
import tempfile
import time
import unittest
from unittest.mock import Mock, patch


SCRIPT = Path(__file__).with_name('run-task054-android-visual.py')
SPEC = importlib.util.spec_from_file_location('android_visual_runner', SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class AndroidVisualRunnerTest(unittest.TestCase):
    def test_real_descendant_ignoring_term_is_stopped_after_leader_exit(self):
        with tempfile.TemporaryDirectory() as directory:
            pid_file = Path(directory) / 'child.pid'
            child_source = (
                'import os, signal, time; from pathlib import Path; '
                'signal.signal(signal.SIGTERM, signal.SIG_IGN); '
                f'Path({str(pid_file)!r}).write_text(str(os.getpid())); time.sleep(60)')
            leader_source = (
                'import subprocess, sys, time; '
                f'subprocess.Popen([sys.executable, "-c", {child_source!r}]); time.sleep(60)')
            leader = subprocess.Popen([sys.executable, '-c', leader_source],
                start_new_session=True, stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            child_pid = None
            try:
                deadline = time.monotonic() + 3
                while not pid_file.exists() and time.monotonic() < deadline:
                    time.sleep(0.01)
                self.assertTrue(pid_file.exists(), 'child readiness bounded')
                child_pid = int(pid_file.read_text())
                MODULE.stop_owned_process(leader)
                status = subprocess.run(['ps', '-p', str(child_pid), '-o', 'stat='],
                    capture_output=True, text=True, timeout=2, check=False).stdout.strip()
                self.assertTrue(not status or status.startswith('Z'),
                    f'discendente proprio ancora vivo: {status}')
                self.assertEqual(leader.returncode, -signal.SIGTERM)
            finally:
                try:
                    MODULE.os.killpg(leader.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                leader.wait(timeout=5)
                if child_pid is not None:
                    deadline = time.monotonic() + 2
                    while time.monotonic() < deadline:
                        status = subprocess.run(['ps', '-p', str(child_pid), '-o', 'stat='],
                            capture_output=True, text=True, timeout=2, check=False).stdout.strip()
                        if not status or status.startswith('Z'):
                            break
                        time.sleep(0.01)
                    self.assertTrue(not status or status.startswith('Z'), 'cleanup test bounded')

    def execute(self, failure=None, cleanup_failure=False, foreign=False,
                early_exit=False, wrong_api=False, capture_count=137,
                emulator_install_failure=False, capture_failure_emulator_exit=None,
                archive_fault=None):
        calls = []
        environments = []
        emulator = Mock(pid=12345)
        emulator.poll.return_value = 19 if early_exit else None
        emulator.wait.return_value = 0
        with tempfile.TemporaryDirectory() as directory:
            runner = MODULE.AndroidVisualRunner(directory)
            runner.environment = {'ANDROID_HOME': '/fake/sdk', 'RUNNER_TEMP': directory}
            owned_paths = []
            sdk_installed = []
            installed, forwards = [], []
            if archive_fault in ('forward-output-lost', 'forward-malformed', 'forward-ambiguous'):
                forwards.append('emulator-5554 tcp:11223 tcp:23321')
            image = b'\x89PNG\r\n\x1a\n\xff\x80\x00transport fixture'
            monotonic = time.monotonic
            offset = 0
            transfer_outputs = []
            device_archives = {}
            stage_frames = MODULE.stage_visual_frames
            manifest = [{'screenshotName': f'{index:02d}-' + ('focus' if 2 <= index <= 5 else 'fake'),
                         'byteLength': len(image),
                         'sha256': hashlib.sha256(image).hexdigest()}
                        for index in range(1, capture_count + 1)]
            if archive_fault == 'malformed-manifest':
                manifest[0]['byteLength'] = True

            def executable(path, _mode):
                if str(path) == '/fake/sdk/emulator/emulator':
                    return bool(sdk_installed) and not emulator_install_failure
                return True

            def process(arguments, **kwargs):
                nonlocal offset
                calls.append(arguments)
                environments.append(kwargs['env'].copy())
                self.assertTrue(kwargs['start_new_session'])
                if '-avd' in arguments:
                    return emulator
                child = Mock(pid=54321, returncode=0)
                phase = runner.phase
                child.returncode = 7 if phase == failure else 0
                if phase == 'native-fixture-capture' and child.returncode:
                    if isinstance(capture_failure_emulator_exit, (OSError, MODULE.Failure)):
                        emulator.poll.side_effect = capture_failure_emulator_exit
                    else:
                        emulator.poll.return_value = capture_failure_emulator_exit
                if phase == 'sdk-install' and not child.returncode:
                    sdk_installed.append(True)
                if phase == 'avd-create' and not child.returncode:
                    path = Path(arguments[arguments.index('-p') + 1])
                    path.mkdir()
                    owned_paths.append(runner.owned_directory)
                if phase == 'avd-delete' and cleanup_failure:
                    child.returncode = 11
                output = ''
                if arguments[0] == 'git':
                    output = 'a' * 40
                elif 'get-state' in arguments:
                    output = 'device'
                    if transfer_outputs and phase == 'capture-retry-identity':
                        if archive_fault == 'retry-offline' and offset == 19:
                            child.returncode, output, offset = 1, 'error: device offline', 20
                        if archive_fault == 'retry-missing' and offset == 19:
                            child.returncode, output, offset = 1, f"error: device '{runner.serial}' not found", 20
                        if archive_fault == 'retry-missing-other':
                            child.returncode, output = 1, "error: device 'another' not found"
                        if archive_fault == 'retry-still-offline':
                            child.returncode, output, offset = 1, 'error: device offline', 28
                        if archive_fault == 'retry-unauthorized':
                            child.returncode, output = 1, 'error: device unauthorized'
                elif arguments[-3:] == ['emu', 'avd', 'name']:
                    transfer_mismatch = (phase == 'capture-device-identity'
                                         and archive_fault == 'foreign-avd') or (
                        bool(transfer_outputs) and archive_fault == 'retry-foreign-avd')
                    output = ('foreign-avd' if foreign or transfer_mismatch else runner.avd_name) + '\nOK'
                    if phase == 'capture-device-identity' and archive_fault == 'emulator-exited':
                        emulator.poll.return_value = 0
                elif arguments[-1] == 'sys.boot_completed':
                    output = '1'
                elif arguments[-3:] == ['pm', 'path', 'android']:
                    output = 'package:/system/framework/framework-res.apk'
                elif arguments[-1] == 'ro.build.version.sdk':
                    output = '34' if wrong_api else '35'
                elif arguments[-1] == 'ro.product.cpu.abi':
                    output = 'x86_64'
                elif arguments[3:4] == ['install']:
                    installed.append(True)
                elif arguments[-2:] == ['pidof', MODULE.VISUAL_PACKAGE]:
                    wrong_pid = (phase == 'visual-terminal' and archive_fault == 'pid-changed'
                                 or bool(transfer_outputs) and archive_fault in ('retry-wrong-pid', 'post-pid'))
                    output = '6754' if wrong_pid else '2640'
                elif 'logcat' in arguments and phase == 'visual-vm-discovery':
                    output = ('The Dart VM service is listening on '
                        'http://127.0.0.1:23321/fixture-auth=/')
                    if archive_fault == 'ambiguous-vm':
                        output += '\nThe Dart VM service is listening on http://127.0.0.1:23322/second=/ '
                elif 'logcat' in arguments and phase == 'visual-terminal-tests':
                    output = '04:49 +92: All tests passed!' if archive_fault == 'wrong-tests' else '04:49 +93: All tests passed!'
                elif arguments[3:6] == ['forward', '--no-rebind', 'tcp:0']:
                    self.assertEqual(arguments[-1], 'tcp:23321')
                    output = '65432'
                    serial = 'emulator-5556' if archive_fault == 'wrong-forward' else runner.serial
                    forwards.append(f'{serial} tcp:{output} tcp:23321')
                    if archive_fault == 'forward-ambiguous':
                        forwards.append(f'{serial} tcp:65433 tcp:23321')
                    if archive_fault in ('forward-output-lost', 'forward-ambiguous'):
                        child.returncode, output = 124, ''
                    elif archive_fault == 'forward-malformed':
                        output = 'unparseable port'
                elif arguments[3:] == ['forward', '--list']:
                    output = '\n'.join(forwards)
                elif arguments[3:] == ['forward', '--remove', 'tcp:65432']:
                    forwards[:] = [row for row in forwards if row.split()[1] != 'tcp:65432']
                elif arguments[:2] == ['bash', 'scripts/build-task054-android-visual.sh'] and not child.returncode:
                    apk = Path(directory) / 'build/app/outputs/flutter-apk/app-debug.apk'
                    apk.parent.mkdir(parents=True)
                    apk.write_bytes(b'fixture apk sintetico')
                elif arguments[:2] == ['bash', 'scripts/test-task054-visual.sh'] and not child.returncode:
                    captures = Path(kwargs['env']['CMC_VISUAL_OUTPUT_DIR'])
                    captures.mkdir(parents=True)
                    if archive_fault != 'no-ack':
                        (captures.parent / 'android-visual-driver.json').write_text(
                            json.dumps({'screenshots': manifest, 'responseBytes': 20000,
                                        'vmPid': 6754 if archive_fault == 'wrong-ack-pid' else 2640}))
                    os_output = captures.parent / 'os-visual'
                    os_output.mkdir()
                    for item in manifest[1:4 if archive_fault == 'missing-os' else 5]:
                        name = item['screenshotName']
                        (os_output / f'{name}.png').write_bytes(image)
                        (os_output / f'{name}.json').write_text(json.dumps({
                            'gitHead': runner.revision, 'marker': name, 'frame_status': 'PASS',
                            'platform': 'android', 'source': 'os_display',
                            'probe_status': 'FAIL' if archive_fault == 'probe-255' else 'PASS',
                            'exit_code': 255 if archive_fault == 'probe-255' else 0,
                            'failed_phase': 'probe' if archive_fault == 'probe-255' else None,
                            'mInputShown': False,
                            'mIsInputViewShown': None if archive_fault == 'probe-missing' else True,
                            'cleanup_status': 'PASS', 'frame_sha256': item['sha256']}))
                elif 'run-as' in arguments and 'tar' in arguments and not child.returncode:
                    self.assertEqual(arguments[1:3], ['-s', runner.serial])
                    self.assertEqual(arguments[3:6], ['shell', '-T', '-n'])
                    self.assertEqual(kwargs['stdout'], subprocess.PIPE)
                    remote = arguments[-1]
                    self.assertRegex(remote, r'^/data/local/tmp/cmc-[0-9a-f]{32}/frames\.tar$')
                    self.assertNotIn(remote, device_archives)
                    transfer_outputs.append(remote)
                    first = len(transfer_outputs) == 1
                    retry = bool(archive_fault and archive_fault.startswith('retry-'))
                    payload = io.BytesIO()
                    with tarfile.open(fileobj=payload, mode='w') as archive:
                        frames = [f"./{item['screenshotName']}.png" for item in manifest]
                        if archive_fault == 'missing':
                            frames.pop()
                        if archive_fault == 'unexpected-path':
                            frames.append('../outside.png')
                        if archive_fault == 'duplicate':
                            frames.append(frames[0])
                        for index, name in enumerate(frames):
                            bad_digest = archive_fault == 'digest' or (
                                not first and archive_fault == 'retry-bad-digest')
                            data = image[:-1] + b'!' if index == 0 and bad_digest else image
                            entry = tarfile.TarInfo(name)
                            entry.size = len(data)
                            archive.addfile(entry, io.BytesIO(data))
                    data = payload.getvalue()
                    if archive_fault == 'truncated-tar':
                        data = data[:520]
                    device_archives[remote] = data
                    output = f'{len(data)}\n{hashlib.sha256(data).hexdigest()}  {remote}'
                    if archive_fault == 'remote-tar-exit':
                        child.returncode = 7
                    if archive_fault == 'bad-stat':
                        output = 'wrong'
                elif arguments[3:5] == ['pull', '-Z']:
                    self.assertEqual(arguments[1:3], ['-s', runner.serial])
                    target = Path(arguments[-1])
                    self.assertFalse(target.exists())
                    data = device_archives[arguments[-2]]
                    first = len(transfer_outputs) == 1
                    retry = bool(archive_fault and archive_fault.startswith('retry-'))
                    if archive_fault == 'adb-disconnect':
                        data = b''
                    elif first and archive_fault in (
                            'retry-at-payload-bound', 'retry-below-payload-bound'):
                        minimum = len(image) * capture_count
                        if archive_fault == 'retry-below-payload-bound':
                            minimum -= 1
                        data = data[:minimum]
                    elif archive_fault == 'tar-timeout' or (
                            retry and (first and archive_fault != 'retry-complete-archive'
                                       or archive_fault == 'retry-second-disconnect')):
                        data = data[:520]
                    elif archive_fault == 'pull-changed':
                        data = data[:-1] + b'!'
                    elif archive_fault == 'pull-short':
                        data = data[:520]
                    target.write_bytes(data)
                    child.returncode = {'adb-disconnect': 255,
                        'adb-signalled': -signal.SIGTERM}.get(archive_fault, 0)
                    if retry and (first or archive_fault == 'retry-second-disconnect'):
                        child.returncode = 1 if archive_fault == 'retry-sync' else 255

                    def complete_transfer(*, input, timeout):
                        nonlocal offset
                        self.assertIsNone(input)
                        self.assertGreater(timeout, 0)
                        self.assertLessEqual(timeout, 25)
                        if first and retry:
                            offset += {'retry-exhausted': 25, 'retry-exhausted-during-identity': 23
                                }.get(archive_fault, 19)
                        if not first:
                            self.assertLessEqual(timeout, 6)
                        if archive_fault == 'tar-timeout':
                            raise subprocess.TimeoutExpired(arguments, timeout)
                        return None, None

                    child.communicate.side_effect = complete_transfer
                elif arguments[-6:] == ['cmd', 'package', 'list', 'packages', '-U', 'com.xniw.clientmerchandisecontrol']:
                    uid = (10456 if transfer_outputs and archive_fault == 'retry-wrong-uid'
                        else 10123)
                    output = f'package:com.xniw.clientmerchandisecontrol uid:{uid}'
                    if transfer_outputs and archive_fault == 'retry-exhausted-during-identity':
                        offset += 3
                elif arguments[-3:] == ['pm', 'path', 'com.xniw.clientmerchandisecontrol']:
                    output = 'package:/data/app/owned/base.apk' if installed else ''
                elif 'sha256sum' in arguments:
                    data = (b'altro apk' if transfer_outputs and archive_fault == 'retry-wrong-apk'
                        else b'fixture apk sintetico')
                    output = hashlib.sha256(data).hexdigest() + '  /data/app/owned/base.apk'
                child.communicate.return_value = (output, None)
                return child

            def stage(*arguments):
                nonlocal offset
                stage_frames(*arguments)
                if archive_fault == 'late-validation':
                    offset = 900

            with patch.object(MODULE.platform, 'system', return_value='Linux'), \
                 patch.object(MODULE.platform, 'machine', return_value='x86_64'), \
                 patch.object(MODULE.os, 'access', side_effect=executable), \
                 patch.object(MODULE.socket, 'socket') as socket_type, \
                 patch.object(MODULE, 'owned_group_has_live_members', return_value=False), \
                 patch.object(MODULE.subprocess, 'Popen', side_effect=process), \
                 patch.object(MODULE.time, 'monotonic', side_effect=lambda: monotonic() + offset), \
                 patch.object(MODULE, 'stage_visual_frames', side_effect=stage), \
                 patch.object(MODULE.os, 'killpg') as kill:
                def stopped(group, sig):
                    if group == emulator.pid:
                        emulator.poll.side_effect = None
                        emulator.poll.return_value = -sig

                kill.side_effect = stopped
                code = runner.run()
                receipt = json.loads((Path(directory) /
                    'build/task054/android-visual-receipt.json').read_text())
                self.assertTrue(all(not path.exists() for path in owned_paths))
                self.assertEqual(code, receipt['exit_code'])
                self.assertEqual(receipt['evidence_level'], 'native_android_fixture')
                visible = Path(directory) / 'build/task054/visual'
                if receipt['capture_count'] == 137:
                    self.assertEqual(len(list(visible.glob('*.png'))), 137)
                    self.assertEqual((visible / '01-fake.png').read_bytes(), image)
                else:
                    self.assertFalse(any(visible.glob('*.png')))
                self.assertFalse((visible.parent / 'outside.png').exists())
                self.assertEqual(list(visible.parent.glob('.flutter-frames-*')), [])
                killed = kill.call_args_list
        return code, calls, environments, killed, receipt, runner

    def test_success_checks_readiness_identity_platform_and_owns_cleanup(self):
        code, calls, environments, killed, receipt, runner = self.execute()
        self.assertEqual(code, 0)
        self.assertEqual(receipt['cleanup'], 'PASS')
        self.assertIsNone(receipt['emulator_before_cleanup'])
        self.assertEqual(receipt['revision'], 'a' * 40)
        self.assertEqual(receipt['capture_count'], 137)
        self.assertEqual(receipt['visual_vm_pid'], 2640)
        self.assertEqual(receipt['application_tests'], 93)
        self.assertEqual(receipt['os_capture_count'], 4)
        self.assertEqual(len(receipt['capture_manifest']['screenshots']), 137)
        build_index = next(index for index, args in enumerate(calls)
            if args[:2] == ['bash', 'scripts/build-task054-android-visual.sh'])
        emulator_index = next(index for index, args in enumerate(calls) if '-avd' in args)
        drive_index = next(index for index, args in enumerate(calls)
            if args[:2] == ['bash', 'scripts/test-task054-visual.sh'])
        self.assertLess(build_index, emulator_index)
        self.assertLess(emulator_index, drive_index)
        self.assertEqual(environments[drive_index]['CMC_OS_FRAME_PLATFORM'], 'android')
        self.assertEqual(environments[drive_index]['CMC_OS_FRAME_DEVICE'], runner.serial)
        self.assertEqual(environments[drive_index]['CMC_ANDROID_VISUAL_SPOOL'], 'true')
        self.assertEqual(environments[drive_index]['CMC_ANDROID_VISUAL_VM_PID'], '2640')
        self.assertEqual(environments[drive_index]['VM_SERVICE_URL'], 'http://127.0.0.1:65432/fixture-auth=/')
        self.assertNotIn('VM_SERVICE_URL', environments[-1])
        self.assertTrue(1 <= int(environments[drive_index]['CMC_TASK054_VISUAL_TIMEOUT_SECONDS']) <= 900)
        self.assertTrue(receipt['build_before_emulator'])
        self.assertEqual(receipt['fixture_apk_sha256'],
            hashlib.sha256(b'fixture apk sintetico').hexdigest())
        self.assertEqual(receipt['installed_fixture'],
            {'uid': 10123, 'apk_sha256': receipt['fixture_apk_sha256']})
        drive = calls[drive_index]
        self.assertEqual(drive, ['bash', 'scripts/test-task054-visual.sh',
            '--device', runner.serial])
        self.assertEqual(runner.serial, 'emulator-5554')
        self.assertEqual(killed[0].args, (54321, signal.SIGTERM))
        self.assertEqual(sum(call.args == (12345, signal.SIGTERM) for call in killed), 1)
        self.assertEqual(sum(call.args == (54321, signal.SIGTERM) for call in killed),
            sum('-avd' not in command for command in calls))
        delete = calls[-1]
        self.assertEqual(delete[-4:], ['delete', 'avd', '-n', runner.avd_name])
        self.assertEqual(environments[-1]['ANDROID_AVD_HOME'],
            str(runner.owned_directory / 'avd'))
        self.assertNotIn('HOME', environments[-1])
        self.assertFalse(any('kill-server' in args or 'kill' in args for args in calls))

    def test_binary_tar_requires_verified_remote_exit_and_retains_all_frames(self):
        code, calls, _, _, receipt, runner = self.execute()
        self.assertEqual(code, 0)
        transfers = [args for args in calls if 'tar' in args and 'run-as' in args]
        self.assertEqual(len(transfers), 1)
        remote = transfers[0][-1]
        self.assertEqual(transfers[0], ['/fake/sdk/platform-tools/adb', '-s', runner.serial,
            'shell', '-T', '-n', 'set', '-o', 'pipefail', '&&', 'umask', '077', '&&',
            'mkdir', remote.rsplit('/', 1)[0], '&&', 'run-as', MODULE.VISUAL_PACKAGE,
            'tar', '-cf', '-', '-C', 'cache/task054-flutter-frames', '.', '|', 'cat', '>',
            remote, '&&', 'stat', '-c', '%s', remote, '&&', 'sha256sum', remote])
        pull, = [args for args in calls if 'pull' in args]
        self.assertEqual(pull[:-1], transfers[0][:3] + ['pull', '-Z', remote])
        self.assertEqual(receipt['capture_archive']['protocol'], 'adb_sync')
        self.assertEqual(receipt['capture_archive']['exit_code'], 0)
        self.assertGreater(receipt['capture_archive']['byte_count'], 137 * 512)
        self.assertTrue(receipt['capture_archive']['verified'])
        self.assertEqual(receipt['capture_count'], 137)
        self.assertEqual(receipt['os_capture_count'], 4)

    def test_remote_tar_failure_with_complete_payload_never_publishes(self):
        for fault, raw, expected in (('remote-tar-exit', 7, 7), ('adb-disconnect', 255, 255),
                ('adb-signalled', -signal.SIGTERM, 128 + signal.SIGTERM)):
            with self.subTest(fault=fault):
                code, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertEqual(code, expected)
                self.assertEqual(receipt['failed_phase'], 'capture-transport')
                self.assertEqual(receipt['capture_count'], 0)
                self.assertEqual(receipt['cleanup'], 'PASS')
                self.assertEqual(receipt['capture_archive']['exit_code'], raw)
                if fault == 'remote-tar-exit':
                    self.assertFalse(any('pull' in args for args in calls))
                if fault in ('remote-tar-exit', 'adb-disconnect'):
                    self.assertEqual(receipt['capture_archive']['byte_count'], 0)
                else:
                    self.assertGreater(receipt['capture_archive']['byte_count'], 137 * 512)
                self.assertFalse(receipt['capture_archive']['verified'])
                self.assertEqual(sum('tar' in args and 'run-as' in args for args in calls), 1)

    def test_probe_failure_never_attests_png_or_publishes(self):
        for fault in ('probe-255', 'probe-missing'):
            with self.subTest(fault=fault):
                code, _, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertEqual(code, 1)
                self.assertEqual(receipt['os_capture_count'], 0)
                self.assertEqual(receipt['capture_count'], 0)

    def test_sync_must_match_size_digest_and_apk_pid_after_download(self):
        for fault in ('bad-stat', 'pull-short', 'pull-changed', 'post-pid'):
            with self.subTest(fault=fault):
                code, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertNotEqual(code, 0)
                self.assertEqual(receipt['capture_count'], 0)
                self.assertFalse(receipt['capture_archive']['verified'])
                self.assertEqual(sum('pull' in args for args in calls), int(fault != 'bad-stat'))

    def test_partial_sync_exit_one_recovers_once_with_full_identity(self):
        code, calls, _, _, receipt, _ = self.execute(archive_fault='retry-sync')
        self.assertEqual(code, 0)
        self.assertEqual(sum('pull' in args for args in calls), 2)
        self.assertEqual(receipt['capture_archive_attempts'][0]['exit_code'], 1)
        self.assertTrue(receipt['capture_archive']['verified'])

    def test_partial_archive_waits_only_for_own_missing_or_offline_device_within_original_budget(self):
        for fault, expected in (('retry-offline', 0), ('retry-still-offline', 124),
                                ('retry-unauthorized', 2), ('retry-missing', 0), ('retry-missing-other', 2)):
            with self.subTest(fault=fault):
                code, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertEqual(code, expected)
                self.assertEqual(receipt['capture_count'], 0 if code else 137)
                self.assertEqual(len(receipt['capture_archive_attempts']), 1 if code else 2)
                if code:
                    self.assertEqual(receipt['emulator_before_cleanup']['state'], 'alive')
                first = next(i for i, args in enumerate(calls) if 'tar' in args)
                self.assertEqual(sum('get-state' in args for args in calls[first:]), 1 if code else 3)

    def test_partial_disconnect_recovers_once_with_same_identity_and_fresh_tar(self):
        code, calls, _, _, receipt, _ = self.execute(archive_fault='retry-success')
        self.assertEqual(code, 0)
        transfers = [index for index, args in enumerate(calls) if 'tar' in args and 'run-as' in args]
        self.assertEqual(len(transfers), 2)
        self.assertEqual(calls[transfers[0]+1][3:5], ['pull', '-Z'])
        custody = calls[transfers[0] + 2:transfers[1]]
        self.assertEqual([args[3:7] for args in custody], [
            ['get-state'], ['emu', 'avd', 'name'], ['shell', 'cmd', 'package', 'list'],
            ['shell', 'pm', 'path', MODULE.VISUAL_PACKAGE],
            ['shell', 'sha256sum', '/data/app/owned/base.apk'],
            ['shell', 'pidof', MODULE.VISUAL_PACKAGE]])
        first, second = receipt['capture_archive_attempts']
        self.assertEqual(first, {'protocol': 'adb_sync', 'byte_count': 520,
            'exit_code': 255, 'verified': False})
        self.assertEqual(second, receipt['capture_archive'])
        self.assertEqual(second['exit_code'], 0)
        self.assertTrue(second['verified'])
        self.assertEqual(receipt['capture_count'], 137)
        self.assertEqual(receipt['os_capture_count'], 4)
        self.assertEqual(receipt['cleanup'], 'PASS')

    def test_complete_tar_with_remote_exit_255_never_starts_recovery(self):
        code, calls, _, _, receipt, _ = self.execute(archive_fault='retry-complete-archive')
        self.assertEqual(code, 255)
        self.assertEqual(receipt['failed_phase'], 'capture-transport')
        self.assertEqual(receipt['capture_count'], 0)
        self.assertEqual(receipt['cleanup'], 'PASS')
        self.assertEqual(sum('tar' in args and 'run-as' in args for args in calls), 1)
        self.assertEqual(len(receipt['capture_archive_attempts']), 1)
        self.assertEqual(receipt['capture_archive']['exit_code'], 255)
        self.assertGreater(receipt['capture_archive']['byte_count'], 137 * 512)
        self.assertFalse(receipt['capture_archive']['verified'])

    def test_only_stream_strictly_below_manifest_payload_size_can_recover(self):
        received = {}
        for fault, expected, transfers in (('retry-at-payload-bound', 255, 1),
                ('retry-below-payload-bound', 0, 2)):
            with self.subTest(fault=fault):
                code, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                receipt_first = receipt['capture_archive_attempts'][0]
                received[fault] = receipt_first['byte_count']
                self.assertEqual(code, expected)
                self.assertEqual(sum('tar' in args and 'run-as' in args for args in calls),
                    transfers)
                self.assertEqual(len(receipt['capture_archive_attempts']), transfers)
                self.assertEqual(receipt_first['exit_code'], 255)
                self.assertFalse(receipt_first['verified'])
                self.assertEqual(receipt['capture_count'], 137 if transfers == 2 else 0)
        self.assertEqual(received['retry-at-payload-bound'],
            received['retry-below-payload-bound'] + 1)

    def test_malformed_manifest_never_starts_transport_or_recovery(self):
        code, calls, _, _, receipt, _ = self.execute(archive_fault='malformed-manifest')
        self.assertEqual(code, 1)
        self.assertEqual(receipt['failed_phase'], 'capture-completeness')
        self.assertEqual(receipt['declared_capture_count'], 137)
        self.assertEqual(receipt['capture_archive_attempts'], [])
        self.assertIsNone(receipt['capture_archive'])
        self.assertFalse(any('tar' in args and 'run-as' in args for args in calls))

    def test_recovery_stops_at_second_disconnect_or_validation_failure(self):
        for fault, phase, expected in (('retry-second-disconnect', 'capture-transport', 255),
                ('retry-bad-digest', 'capture-completeness', 1)):
            with self.subTest(fault=fault):
                code, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertEqual(code, expected)
                self.assertEqual(receipt['failed_phase'], phase)
                self.assertEqual(receipt['capture_count'], 0)
                self.assertEqual(receipt['cleanup'], 'PASS')
                self.assertEqual(sum('tar' in args and 'run-as' in args for args in calls), 2)
                first, second = receipt['capture_archive_attempts']
                self.assertEqual((first['exit_code'], first['byte_count']), (255, 520))
                self.assertFalse(first['verified'])
                self.assertFalse(second['verified'])

    def test_partial_disconnect_does_not_retry_with_lost_custody_or_exhausted_budget(self):
        for fault, code in (('retry-foreign-avd', 2), ('retry-wrong-uid', 2),
                ('retry-wrong-apk', 1), ('retry-wrong-pid', 2), ('retry-exhausted', 255),
                ('retry-exhausted-during-identity', 124)):
            with self.subTest(fault=fault):
                returned, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertEqual(returned, code)
                self.assertEqual(receipt['capture_count'], 0)
                self.assertEqual(receipt['installed_fixture']['uid'], 10123)
                self.assertEqual(receipt['installed_fixture']['apk_sha256'],
                    receipt['fixture_apk_sha256'])
                self.assertEqual(receipt['cleanup'], 'PASS')
                self.assertEqual(sum('tar' in args and 'run-as' in args for args in calls), 1)
                self.assertEqual(receipt['capture_archive_attempts'], [{'protocol': 'adb_sync',
                    'byte_count': 520, 'exit_code': 255, 'verified': False}])

    def test_partial_bytes_distinguish_parser_failure_from_transfer_timeout(self):
        for fault, phase, raw, expected in (('truncated-tar', 'capture-completeness', 0, 1),
                ('tar-timeout', 'capture-transport', None, 124)):
            with self.subTest(fault=fault):
                code, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertEqual(code, expected)
                self.assertEqual(receipt['failed_phase'], phase)
                self.assertEqual(receipt['capture_count'], 0)
                self.assertEqual(receipt['cleanup'], 'PASS')
                self.assertEqual(receipt['capture_archive'], {'protocol': 'adb_sync',
                    'byte_count': 520, 'exit_code': raw, 'verified': False})
                self.assertEqual(sum('tar' in args and 'run-as' in args for args in calls), 1)

    def test_owned_vm_boundaries_reject_ambiguous_endpoint_foreign_forward_and_wrong_terminal(self):
        for fault, expected in (
                ('ambiguous-vm', 'visual-vm-discovery'), ('wrong-forward', 'visual-vm-forward'),
                ('pid-changed', 'visual-terminal'), ('wrong-tests', 'visual-terminal-tests'),
                ('wrong-ack-pid', 'capture-completeness')):
            with self.subTest(fault=fault):
                code, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertNotEqual(code, 0)
                self.assertEqual(receipt['failed_phase'], expected)
                self.assertEqual(receipt['capture_count'], 0)
                self.assertFalse(any('tar' in args and 'run-as' in args for args in calls))
                if fault == 'wrong-forward':
                    self.assertFalse(any('forward' in args and '--remove' in args for args in calls))

    def test_forward_cleanup_recovers_only_a_unique_new_mapping_after_lost_response(self):
        for fault, code, cleanup in (('forward-output-lost', 124, 'PASS'),
                ('forward-malformed', 2, 'PASS'), ('forward-ambiguous', 124, 'FAIL')):
            with self.subTest(fault=fault):
                returned, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertEqual(returned, code)
                self.assertEqual(receipt['failed_phase'], 'visual-vm-forward')
                self.assertEqual(receipt['cleanup'], cleanup)
                self.assertEqual(receipt['capture_count'], 0)
                removals = [args[-1] for args in calls if 'forward' in args and '--remove' in args]
                self.assertEqual(removals, ['tcp:65432'] if cleanup == 'PASS' else [])
                self.assertFalse(any('tar' in args and 'run-as' in args for args in calls))

    def test_bad_frame_transport_or_missing_ack_cannot_publish_partial_corpus(self):
        for fault in ('missing', 'unexpected-path', 'duplicate', 'digest', 'no-ack', 'missing-os'):
            with self.subTest(fault=fault):
                code, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertEqual(code, 1)
                self.assertEqual(receipt['failed_phase'], 'capture-completeness')
                self.assertEqual(receipt['cleanup'], 'PASS')
                self.assertIsNone(receipt['capture_manifest'])
                self.assertEqual(any('tar' in args and 'run-as' in args for args in calls),
                    fault != 'no-ack')

    def test_archive_transfer_rechecks_the_running_owned_avd(self):
        for fault in ('foreign-avd', 'emulator-exited'):
            with self.subTest(fault=fault):
                code, calls, _, _, receipt, _ = self.execute(archive_fault=fault)
                self.assertEqual(code, 2)
                self.assertEqual(receipt['failed_phase'], 'capture-device-identity')
                self.assertEqual(receipt['declared_capture_count'], 137)
                self.assertEqual(receipt['capture_count'], 0)
                self.assertFalse(any('tar' in args and 'run-as' in args for args in calls))

    def test_deadline_during_validation_cannot_publish_complete_corpus(self):
        code, calls, _, _, receipt, _ = self.execute(archive_fault='late-validation')
        self.assertEqual(code, 124)
        self.assertEqual(receipt['failed_phase'], 'capture-completeness')
        self.assertEqual(receipt['declared_capture_count'], 137)
        self.assertEqual(receipt['capture_count'], 0)
        self.assertTrue(any('tar' in args and 'run-as' in args for args in calls))

    def test_capture_failure_and_cleanup_failure_preserve_primary_code(self):
        for observed, state, normalized in (
                (None, 'alive', None), (0, 'exited', 0), (19, 'exited', 19),
                (-signal.SIGKILL, 'exited', 137),
                (OSError('poll failed'), 'unavailable', None),
                (MODULE.Failure('signal', 143, 'interruzione durante poll'),
                    'unavailable', None)):
            with self.subTest(observed=observed):
                code, calls, _, _, receipt, _ = self.execute(
                    failure='native-fixture-capture', cleanup_failure=True,
                    capture_failure_emulator_exit=observed)
                self.assertEqual(code, 7)
                self.assertEqual(receipt['exit_code'], 7)
                self.assertEqual(receipt['cleanup'], 'FAIL')
                self.assertEqual(receipt['failed_phase'], 'native-fixture-capture')
                self.assertEqual(receipt['emulator_before_cleanup'],
                    {'state': state, 'exit_code': normalized})
                self.assertIn('delete', calls[-1])

    def test_cleanup_failure_fails_successful_capture(self):
        code, _, _, _, receipt, _ = self.execute(cleanup_failure=True)
        self.assertEqual(code, 1)
        self.assertEqual(receipt['cleanup'], 'FAIL')

    def test_sdk_failure_never_launches_emulator_or_fixture(self):
        code, calls, _, killed, receipt, runner = self.execute(failure='sdk-install')
        self.assertEqual(code, 7)
        self.assertEqual(receipt['failed_phase'], 'sdk-install')
        self.assertEqual(len(calls), 4)
        self.assertEqual([call.args for call in killed],
            [(54321, signal.SIGTERM)] * 4)
        self.assertFalse(runner.owned_directory.exists())

    def test_fixture_build_failure_blocks_sdk_avd_and_capture(self):
        code, calls, _, killed, receipt, runner = self.execute(failure='visual-fixture-build')
        self.assertEqual(code, 7)
        self.assertEqual(receipt['failed_phase'], 'visual-fixture-build')
        self.assertEqual(len(calls), 2)
        self.assertEqual(calls[0], ['git', 'rev-parse', 'HEAD'])
        self.assertEqual(calls[1], ['bash', 'scripts/build-task054-android-visual.sh'])
        self.assertEqual([call.args for call in killed], [(54321, signal.SIGTERM)] * 2)
        self.assertIsNone(runner.owned_directory)
        self.assertIsNone(runner.emulator)
        self.assertFalse(receipt['build_before_emulator'])
        self.assertIsNone(receipt['installed_fixture'])

    def test_emulator_is_installed_with_image_before_it_is_required(self):
        code, calls, _, _, _, _ = self.execute()
        self.assertEqual(code, 0)
        install = next(args for args in calls if args[0].endswith('/sdkmanager'))
        self.assertIn('emulator', install)
        self.assertIn('system-images;android-35;google_apis;x86_64', install)

    def test_missing_emulator_after_install_is_explicit_failure(self):
        code, calls, _, killed, receipt, _ = self.execute(emulator_install_failure=True)
        self.assertEqual(code, 2)
        self.assertEqual(receipt['failed_phase'], 'sdk-install')
        self.assertFalse(any('-avd' in args or args[:2] == ['bash', 'scripts/test-task054-visual.sh'] for args in calls))
        self.assertEqual([call.args for call in killed],
            [(54321, signal.SIGTERM)] * 4)

    def test_foreign_identity_is_never_used_or_stopped_via_adb(self):
        code, calls, _, killed, receipt, _ = self.execute(foreign=True)
        self.assertEqual(code, 2)
        self.assertEqual(receipt['failed_phase'], 'device-identity')
        self.assertFalse(any('shell' in args or args[:2] == ['bash', 'scripts/test-task054-visual.sh'] for args in calls))
        self.assertTrue(all(call.args[0] in (12345, 54321) for call in killed))

    def test_early_emulator_exit_stops_dependent_phases(self):
        code, calls, _, _, receipt, _ = self.execute(early_exit=True)
        self.assertEqual(code, 19)
        self.assertEqual(receipt['failed_phase'], 'adb-online')
        self.assertFalse(any('get-state' in args or args[:2] == ['bash', 'scripts/test-task054-visual.sh'] for args in calls))

    def test_wrong_device_api_fails_before_capture(self):
        code, calls, _, _, receipt, _ = self.execute(wrong_api=True)
        self.assertEqual(code, 2)
        self.assertEqual(receipt['failed_phase'], 'device-platform')
        self.assertFalse(any(args[:2] == ['bash', 'scripts/test-task054-visual.sh'] for args in calls))

    def test_partial_capture_is_not_promoted_to_success(self):
        for count in (113, 136):
            with self.subTest(count=count):
                code, _, _, _, receipt, _ = self.execute(capture_count=count)
                self.assertEqual(code, 1)
                self.assertEqual(receipt['failed_phase'], 'capture-completeness')
                self.assertEqual(receipt['declared_capture_count'], count)
                self.assertEqual(receipt['capture_count'], 0)

    def test_readiness_polls_then_runs_only_once_when_ready(self):
        runner = MODULE.AndroidVisualRunner('/fake')
        runner.emulator = Mock()
        runner.emulator.poll.return_value = None
        with patch.object(runner, 'command', side_effect=[(1, 'offline'), (0, 'device')]) as command, \
             patch.object(MODULE.time, 'sleep'):
            runner.wait_ready('adb-online', 60, ['adb', '-s', 'owned', 'get-state'],
                lambda output: output == 'device')
        self.assertEqual(command.call_count, 2)
        self.assertTrue(all(0 < call.args[1] <= 10 for call in command.call_args_list))

    def test_readiness_deadline_is_bounded_and_reports_124(self):
        runner = MODULE.AndroidVisualRunner('/fake')
        runner.emulator = Mock()
        runner.emulator.poll.return_value = None
        ticks = iter(range(100))
        with patch.object(runner, 'command', return_value=(1, 'offline')) as command, \
             patch.object(MODULE.time, 'monotonic', side_effect=lambda: next(ticks)), \
             patch.object(MODULE.time, 'sleep'), self.assertRaises(MODULE.Failure) as failure:
            runner.wait_ready('adb-online', 4, ['adb', '-s', 'owned', 'get-state'],
                lambda output: output == 'device')
        self.assertEqual(failure.exception.code, 124)
        self.assertEqual(command.call_count, 1)

    def test_command_timeout_kills_only_its_group_and_preserves_124(self):
        runner = MODULE.AndroidVisualRunner('/fake')
        child = Mock(pid=54321)
        child.communicate.side_effect = subprocess.TimeoutExpired('fake', 3)
        child.wait.return_value = 0
        with patch.object(MODULE.subprocess, 'Popen', return_value=child), \
             patch.object(MODULE.os, 'killpg') as kill, \
             patch.object(MODULE, 'owned_group_has_live_members', side_effect=[True, False]), \
             patch.object(MODULE.time, 'monotonic', side_effect=[0, 6, 6]), \
             self.assertRaises(MODULE.Failure) as failure:
            runner.command(['fake'], 3)
        self.assertEqual(failure.exception.code, 124)
        self.assertEqual([call.args for call in kill.call_args_list],
            [(54321, signal.SIGTERM), (54321, signal.SIGKILL)])

    def test_interrupt_is_translated_and_owned_child_is_stopped(self):
        runner = MODULE.AndroidVisualRunner('/fake')
        child = Mock(pid=54321)
        child.communicate.side_effect = MODULE.Failure('signal', 143, 'interrotto')
        with patch.object(MODULE.subprocess, 'Popen', return_value=child), \
             patch.object(MODULE, 'owned_group_has_live_members', return_value=False), \
             patch.object(MODULE.os, 'killpg') as kill, \
             self.assertRaises(MODULE.Failure) as failure:
            runner.command(['fake'], None, capture=False)
        self.assertEqual(failure.exception.code, 143)
        kill.assert_called_once_with(54321, signal.SIGTERM)

    def test_cleanup_error_cannot_mask_command_timeout(self):
        runner = MODULE.AndroidVisualRunner('/fake')
        child = Mock(pid=54321)
        child.communicate.side_effect = subprocess.TimeoutExpired('fake', 3)
        with patch.object(MODULE.subprocess, 'Popen', return_value=child), \
             patch.object(MODULE, 'stop_owned_process', side_effect=OSError('mock')), \
             patch.object(MODULE.os, 'killpg'), \
             patch.object(MODULE, 'owned_group_has_live_members', return_value=False), \
             self.assertRaises(MODULE.Failure) as failure:
            runner.command(['fake'], 3)
        self.assertEqual(failure.exception.code, 124)
        self.assertTrue(runner.cleanup_failed)

    def test_zombie_only_group_is_quiescent_and_foreign_members_are_ignored(self):
        snapshot = Mock(returncode=0, stdout='54321 Z\n11111 S\n')
        with patch.object(MODULE.subprocess, 'run', return_value=snapshot):
            self.assertFalse(MODULE.owned_group_has_live_members(54321))

    def test_live_descendant_is_detected_even_with_zombie_leader(self):
        snapshot = Mock(returncode=0, stdout='54321 Z\n54321 S\n')
        with patch.object(MODULE.subprocess, 'run', return_value=snapshot):
            self.assertTrue(MODULE.owned_group_has_live_members(54321))

    def test_invalid_group_snapshot_fails_closed(self):
        snapshot = Mock(returncode=0, stdout='unverifiable\n')
        with patch.object(MODULE.subprocess, 'run', return_value=snapshot), \
             self.assertRaises(MODULE.Failure):
            MODULE.owned_group_has_live_members(54321)

    def test_failed_probe_remains_failure_after_kill_and_valid_quiescent_snapshot(self):
        for primary in (0, 7):
            runner = MODULE.AndroidVisualRunner('/controlled')
            child = Mock(pid=54321, returncode=primary)
            child.communicate.return_value = ('fixture', None)
            with self.subTest(primary=primary), \
                 patch.object(MODULE.subprocess, 'Popen', return_value=child), \
                 patch.object(MODULE.subprocess, 'run', side_effect=[
                     Mock(returncode=0, stdout='malformed\n'),
                     Mock(returncode=0, stdout='54321 Z\n11111 S\n')]), \
                 patch.object(MODULE.os, 'killpg') as kill, \
                 self.assertRaises(MODULE.Failure) as failure:
                runner.command(['controlled'], 3, check=False)
            self.assertEqual(failure.exception.code, primary or 1)
            self.assertTrue(runner.cleanup_failed)
            self.assertEqual([item.args for item in kill.call_args_list],
                [(54321, signal.SIGTERM), (54321, signal.SIGKILL)])
            child.wait.assert_called_once_with(timeout=1)

    def test_already_observed_quiescence_never_sends_a_late_group_signal(self):
        child = Mock(pid=54321)
        child._cmc_owned_group_drained = True
        with patch.object(MODULE.os, 'killpg') as kill, \
             patch.object(MODULE, 'owned_group_has_live_members') as probe:
            MODULE.stop_owned_process(child)
        kill.assert_not_called()
        probe.assert_not_called()
        child.wait.assert_called_once_with(timeout=1)

    def test_group_probe_timeout_is_failure_and_preserves_primary_exit(self):
        runner = MODULE.AndroidVisualRunner('/fake')
        child = Mock(pid=54321)
        child.communicate.side_effect = MODULE.Failure('signal', 143, 'interrotto')
        with patch.object(MODULE.subprocess, 'Popen', return_value=child), \
             patch.object(MODULE.subprocess, 'run', side_effect=subprocess.TimeoutExpired('ps', 2)), \
             patch.object(MODULE.os, 'killpg'), \
             self.assertRaises(MODULE.Failure) as failure:
            runner.command(['fake'], None, capture=False)
        self.assertEqual(failure.exception.code, 143)
        self.assertTrue(runner.cleanup_failed)

    def test_group_probe_timeout_during_emulator_cleanup_still_deletes_and_receipts(self):
        with tempfile.TemporaryDirectory() as directory:
            runner = MODULE.AndroidVisualRunner(directory)
            runner.emulator = Mock(pid=54321)
            runner.owned_directory = Path(directory) / 'owned'
            runner.owned_directory.mkdir()
            with patch.object(runner, 'execute', side_effect=MODULE.Failure('capture', 7, 'fake')), \
                 patch.object(MODULE.subprocess, 'run', side_effect=subprocess.TimeoutExpired('ps', 2)), \
                 patch.object(MODULE.os, 'killpg'):
                self.assertEqual(runner.run(), 7)
            receipt = json.loads((Path(directory) /
                'build/task054/android-visual-receipt.json').read_text())
            self.assertEqual(receipt['cleanup'], 'FAIL')
            self.assertFalse(runner.owned_directory.exists())

    def test_deferred_signal_during_cleanup_keeps_receipt_and_independent_owned_delete(self):
        for primary in (0, 7):
            with self.subTest(primary=primary), tempfile.TemporaryDirectory() as directory:
                runner = MODULE.AndroidVisualRunner(directory)
                runner.phase = 'capture'
                runner.emulator = Mock(pid=54321)
                runner.log = Mock()
                runner.owned_directory = Path(directory) / 'owned'
                avd = runner.owned_directory / 'avd' / (runner.avd_name + '.avd')
                avd.mkdir(parents=True)
                runner.avdmanager = Path('/controlled/avdmanager')
                deferred = MODULE.Failure('signal', 143, 'differito dopo quiescenza')
                deferred.owned_cleanup_quiescent = True
                execution = MODULE.Failure('capture', primary, 'fixture') if primary else None
                with patch.object(runner, 'execute', side_effect=execution), \
                     patch.object(MODULE, 'stop_owned_process', side_effect=deferred), \
                     patch.object(runner, 'command', return_value=(0, '')) as delete:
                    self.assertEqual(runner.run(), primary or 143)
                delete.assert_called_once_with([str(runner.avdmanager), 'delete', 'avd',
                    '-n', runner.avd_name], 20)
                runner.log.close.assert_called_once()
                self.assertFalse(runner.owned_directory.exists())
                receipt = json.loads((Path(directory) /
                    'build/task054/android-visual-receipt.json').read_text())
                self.assertEqual(receipt['exit_code'], primary or 143)
                self.assertEqual(receipt['cleanup'], 'PASS')

    def test_check_false_nonzero_is_preserved_when_signal_arrives_during_cleanup(self):
        runner = MODULE.AndroidVisualRunner('/controlled')
        child = Mock(pid=54321, returncode=7)
        child.communicate.return_value = ('unready', None)
        deferred = MODULE.Failure('signal', 143, 'differito dopo quiescenza')
        deferred.owned_cleanup_quiescent = True
        with patch.object(MODULE.subprocess, 'Popen', return_value=child), \
             patch.object(MODULE, 'stop_owned_process', side_effect=deferred), \
             self.assertRaises(MODULE.Failure) as failure:
            runner.command(['controlled'], 3, check=False)
        self.assertEqual(failure.exception.code, 7)
        self.assertFalse(runner.cleanup_failed)

    def test_kill_cannot_claim_success_with_remaining_live_group(self):
        child = Mock(pid=54321)
        with patch.object(MODULE.os, 'killpg') as kill, \
             patch.object(MODULE, 'owned_group_has_live_members', return_value=True), \
             patch.object(MODULE.time, 'monotonic', side_effect=[0, 6, 6, 12]), \
             self.assertRaises(MODULE.Failure):
            MODULE.stop_owned_process(child)
        self.assertEqual([call.args for call in kill.call_args_list],
            [(54321, signal.SIGTERM), (54321, signal.SIGKILL)])
        child.wait.assert_not_called()

    def test_kvm_unavailable_stops_before_mutating_resources(self):
        with tempfile.TemporaryDirectory() as directory:
            runner = MODULE.AndroidVisualRunner(directory)
            with patch.object(MODULE.platform, 'system', return_value='Linux'), \
                 patch.object(MODULE.platform, 'machine', return_value='x86_64'), \
                 patch.object(runner, 'command', return_value=(0, 'a' * 40)), \
                 patch.object(MODULE.os, 'access', return_value=False), \
                 patch.object(MODULE.subprocess, 'Popen') as process:
                self.assertEqual(runner.run(), 2)
            process.assert_not_called()
            self.assertIsNone(runner.owned_directory)
            receipt = json.loads((Path(directory) /
                'build/task054/android-visual-receipt.json').read_text())
            self.assertEqual(receipt['revision'], 'a' * 40)


if __name__ == '__main__':
    unittest.main()
