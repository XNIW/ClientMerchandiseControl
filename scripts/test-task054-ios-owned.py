#!/usr/bin/env python3
"""Regressioni lifecycle/processi: nessun boot, build o dispositivo reale."""
import importlib.util
import contextlib
import io
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

SPEC = importlib.util.spec_from_file_location('ios_owned',
    Path(__file__).with_name('run-task054-ios-owned.py'))
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)
DEVICE = '11111111-1111-4111-8111-111111111111'
FOREIGN = '22222222-2222-4222-8222-222222222222'
RUNTIME = 'com.apple.CoreSimulator.SimRuntime.iOS-26-1'


class Fixture:
    def __init__(self, directory, fail=None, signal_at_create=None, unknown_create=False):
        self.path = Path(directory) / 'owned.json'
        self.calls = []
        self.fail = fail
        self.signal_at_create = signal_at_create
        self.unknown_create = unknown_create
        self.exists = False
        self.booted = False
        self.runner = None
        self.record_before_boot = None
        self.owner_environment = {key: os.environ[key] for key in MODULE.OWNER_CONTEXT
                                  if key in os.environ}

    def command(self, runner, arguments, timeout, capture=False):
        self.runner = runner
        self.calls.append((arguments, timeout))
        action = arguments[2] if arguments[0] == 'xcrun' else arguments[0]
        if action == 'create':
            if self.signal_at_create:
                runner.interrupted(self.signal_at_create, None)
            if self.unknown_create:
                raise MODULE.Failure(124, 'timeout create')
            self.exists = True
            return DEVICE
        if action == 'boot':
            self.record_before_boot = json.loads(self.path.read_text())
            if self.fail == 'boot':
                raise MODULE.Failure(7, 'mock boot')
            self.booted = True
        if action == 'delete':
            self.exists = False
        if action == self.fail:
            raise MODULE.Failure(7, 'mock failure')
        if action == 'list' and 'runtimes' in arguments:
            return json.dumps({'runtimes': [
                {'isAvailable': True, 'identifier': RUNTIME, 'version': '26.1'},
                {'isAvailable': True, 'identifier': 'iOS-27-0', 'version': '27.0'}]})
        if action == 'list' and 'devices' in arguments:
            entries = [{'udid': FOREIGN, 'name': 'Unrelated', 'state': 'Booted',
                        'isAvailable': True}]
            if self.exists:
                entries.append({'udid': DEVICE, 'name': runner.record['name'],
                                'state': 'Booted' if self.booted else 'Shutdown',
                                'isAvailable': True})
            return json.dumps({'devices': {RUNTIME: entries}})
        return '/fake/Developer' if arguments[0] == 'xcode-select' else ''

    def execute(self, action, github_output=None, headless=False, simulator_app=True,
                trace_processes=False):
        def command(runner, *args, **kwargs):
            return self.command(runner, *args, **kwargs)
        args = [action, '--receipt', str(self.path)]
        if action == 'smoke':
            args += ['--device', DEVICE]
        if github_output:
            args += ['--github-output', str(github_output)]
        if headless:
            args += ['--headless']
        if trace_processes:
            args += ['--trace-processes']
        with patch.object(MODULE.IosOwnedRunner, 'command', command), \
             patch.object(MODULE.Path, 'is_dir', return_value=simulator_app), \
             patch.object(MODULE.signal, 'signal'), \
             patch.dict(os.environ, self.owner_environment, clear=True):
            return MODULE.main(args)


class LostCreateOutputFixture(Fixture):
    def __init__(self, directory, change_inventory=None, signal_at_create=None, keep_after_delete=False):
        super().__init__(directory, signal_at_create=signal_at_create)
        self.change_inventory = change_inventory
        self.inventory_reads = 0
        self.cleanup_records = []
        self.keep_after_delete = keep_after_delete

    def command(self, runner, arguments, timeout, capture=False):
        if arguments[:3] == ['xcrun', 'simctl', 'create']:
            self.calls.append((arguments, timeout))
            self.exists = True
            if self.signal_at_create:
                runner.interrupted(self.signal_at_create, None)
            raise MODULE.Failure(124, 'create ha allocato ma non restituisce UUID')
        if arguments[:3] in (['xcrun', 'simctl', 'shutdown'], ['xcrun', 'simctl', 'delete']):
            self.cleanup_records.append(json.loads(self.path.read_text()))
        payload = super().command(runner, arguments, timeout, capture)
        if arguments[:3] == ['xcrun', 'simctl', 'delete'] and self.keep_after_delete:
            self.exists = True
        if arguments[:4] != ['xcrun', 'simctl', 'list', 'devices']:
            return payload
        self.inventory_reads += 1
        devices = json.loads(payload)['devices']
        for item in devices[RUNTIME]:
            if item['udid'] == DEVICE:
                item['deviceTypeIdentifier'] = MODULE.OWNED_DEVICE_TYPE
        if self.change_inventory:
            self.change_inventory(self.inventory_reads, devices, runner.record)
        return json.dumps({'devices': devices})


class IosOwnedTest(unittest.TestCase):
    def test_headless_prepare_without_gui_keeps_owned_lifecycle_and_cleanup(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare', headless=True, simulator_app=False), 0)
            record = json.loads(fixture.path.read_text())
            self.assertEqual(record['launchMode'], 'headless')
            self.assertTrue(record['ready'])
            self.assertEqual(fixture.record_before_boot['device'], DEVICE)
            self.assertFalse(any(c[0] == 'open' for c, _ in fixture.calls))
            self.assertIn((['xcrun', 'simctl', 'bootstatus', DEVICE, '-b'], 300), fixture.calls)
            self.assertEqual(fixture.execute('cleanup'), 0)
            mutations = [c for c, _ in fixture.calls if c[:2] == ['xcrun', 'simctl']
                         and c[2] in ('boot', 'shutdown', 'delete')]
            self.assertTrue(mutations)
            self.assertTrue(all(c[3] == DEVICE for c in mutations))
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'PASS')

    def test_gui_prepare_without_simulator_app_stops_before_creation(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare', simulator_app=False), 2)
            record = json.loads(fixture.path.read_text())
            self.assertFalse(record['creationStarted'])
            self.assertIsNone(record['device'])
            self.assertFalse(any('create' in c or 'boot' in c or 'open' in c
                                 for c, _ in fixture.calls))
            self.assertEqual(record['cleanup'], 'PASS')

    def test_headless_boot_failure_preserves_failure_and_cleans_only_owned_device(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory, fail='boot')
            self.assertEqual(fixture.execute('prepare', headless=True, simulator_app=False), 7)
            record = json.loads(fixture.path.read_text())
            self.assertFalse(record.get('ready', False))
            self.assertEqual(record['cleanup'], 'PASS')
            self.assertFalse(any(c[0] == 'open' or FOREIGN in c for c, _ in fixture.calls))
            self.assertIn((['xcrun', 'simctl', 'delete', DEVICE], 30), fixture.calls)

    def test_prepare_owns_once_persists_before_boot_and_exports_after_ready(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            output = Path(directory) / 'github-output'
            self.assertEqual(fixture.execute('prepare', output), 0)
            record = json.loads(fixture.path.read_text())
            self.assertEqual(record['device'], DEVICE)
            self.assertTrue(record['ready'])
            self.assertEqual(fixture.record_before_boot['device'], DEVICE)
            self.assertFalse(fixture.record_before_boot.get('ready', False))
            self.assertEqual(fixture.path.stat().st_mode & 0o777, 0o600)
            self.assertEqual(output.read_text(), 'device_id=' + DEVICE + '\n')
            self.assertEqual(sum('create' in c for c, _ in fixture.calls), 1)
            self.assertEqual(sum('bootstatus' in c for c, _ in fixture.calls), 1)
            self.assertIn((['xcrun', 'simctl', 'bootstatus', DEVICE, '-b'], 300), fixture.calls)
            self.assertFalse(any('shutdown' in c or 'delete' in c for c, _ in fixture.calls))

    def test_prepare_existing_receipt_cannot_mutate_or_cleanup_it(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            fixture.path.write_text('preserved unrelated state')
            self.assertEqual(fixture.execute('prepare'), 2)
            self.assertEqual(fixture.path.read_text(), 'preserved unrelated state')
            self.assertEqual(fixture.calls, [])

    def test_boot_failure_cleans_only_owned_device_and_preserves_primary(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory, fail='boot')
            self.assertEqual(fixture.execute('prepare'), 7)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'PASS')
            actions = [c for c, _ in fixture.calls if 'shutdown' in c or 'delete' in c]
            self.assertEqual(actions, [['xcrun', 'simctl', 'delete', DEVICE]])

    def test_output_failure_still_cleans_owned_creation(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare', Path(directory)/'missing'/'output'), 2)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'PASS')
            self.assertFalse(fixture.exists)

    def test_unknown_create_outcome_is_blocked_without_guessing_device(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory, unknown_create=True)
            self.assertEqual(fixture.execute('prepare'), 124)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'BLOCKED')
            self.assertFalse(any('delete' in c or 'shutdown' in c for c, _ in fixture.calls))

    def test_create_timeout_recovers_only_a_durable_exact_owned_tuple(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = LostCreateOutputFixture(directory)
            self.assertEqual(fixture.execute('prepare', headless=True), 124)
            receipt = json.loads(fixture.path.read_text())
            self.assertEqual(receipt['cleanup'], 'PASS')
            self.assertEqual(receipt['device'], DEVICE)
            self.assertTrue(receipt['recoveredFromInventory'])
            self.assertTrue(receipt['createCommandQuiesced'])
            self.assertFalse(any('boot' in argv for argv, _ in fixture.calls))
            self.assertEqual([argv[2] for argv, _ in fixture.calls if argv[2] in (
                'shutdown', 'delete')], ['delete'])
            self.assertEqual(fixture.inventory_reads, 3)
            self.assertTrue(all(mark['device'] == DEVICE and mark['recoveredFromInventory']
                                for mark in fixture.cleanup_records))
            self.assertFalse(fixture.exists)

    def test_interrupted_create_preserves_signal_and_recovers_exact_owned_tuple(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = LostCreateOutputFixture(directory, signal_at_create=signal.SIGTERM)
            self.assertEqual(fixture.execute('prepare', headless=True), 143)
            receipt = json.loads(fixture.path.read_text())
            self.assertEqual(receipt['cleanup'], 'PASS')
            self.assertTrue(receipt['recoveredFromInventory'])
            self.assertFalse(any('boot' in argv for argv, _ in fixture.calls))

    def test_recovery_rejects_duplicate_wrong_runtime_type_or_uuid(self):
        for scenario in ('duplicate-name', 'duplicate-uuid', 'cross-runtime-name', 'cross-runtime-uuid',
                         'runtime', 'type', 'malformed-uuid'):
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                def change(_, rows, record):
                    entry = next(row for row in rows[RUNTIME] if row['udid'] == DEVICE)
                    if scenario == 'duplicate-name':
                        rows[RUNTIME][0]['name'] = record['name']
                    elif scenario == 'duplicate-uuid':
                        rows[RUNTIME][0]['udid'] = DEVICE.lower()
                    elif scenario == 'cross-runtime-name':
                        rows['com.apple.CoreSimulator.SimRuntime.iOS-26-2'] = [
                            dict(entry, udid='aa371a83-ba54-439a-ac63-2491930baa05')]
                    elif scenario == 'cross-runtime-uuid':
                        rows['com.apple.CoreSimulator.SimRuntime.iOS-26-2'] = [dict(entry, name='Unrelated')]
                    elif scenario == 'runtime':
                        rows[RUNTIME].remove(entry)
                        rows['com.apple.CoreSimulator.SimRuntime.iOS-26-2'] = [entry]
                    elif scenario == 'type':
                        entry['deviceTypeIdentifier'] = 'com.apple.CoreSimulator.SimDeviceType.iPhone-16e'
                    else:
                        entry['udid'] = 'not-a-uuid'

                fixture = LostCreateOutputFixture(directory, change)
                self.assertEqual(fixture.execute('prepare', headless=True), 124)
                receipt = json.loads(fixture.path.read_text())
                self.assertIsNone(receipt['device'])
                self.assertEqual(receipt['cleanup'], 'FAIL')
                self.assertEqual(fixture.cleanup_records, [])

    def test_incomplete_inventory_cannot_admit_an_otherwise_matching_device(self):
        with tempfile.TemporaryDirectory() as directory:
            def change(_, rows, __):
                rows['com.apple.CoreSimulator.SimRuntime.iOS-26-2'] = None

            fixture = LostCreateOutputFixture(directory, change)
            self.assertEqual(fixture.execute('prepare', headless=True), 124)
            receipt = json.loads(fixture.path.read_text())
            self.assertIsNone(receipt['device'])
            self.assertEqual(receipt['cleanup'], 'FAIL')
            self.assertEqual(fixture.cleanup_records, [])

    def test_create_group_cleanup_fault_blocks_recovery_without_inventory(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = LostCreateOutputFixture(directory)
            command = fixture.command

            def unverified_command(runner, arguments, timeout, capture=False):
                if arguments[:3] == ['xcrun', 'simctl', 'create']:
                    runner.process_cleanup_failed = True
                return command(runner, arguments, timeout, capture)

            with patch.object(fixture, 'command', unverified_command):
                self.assertEqual(fixture.execute('prepare', headless=True), 124)
            receipt = json.loads(fixture.path.read_text())
            self.assertIsNone(receipt['device'])
            self.assertTrue(receipt['processCleanupFailed'])
            self.assertNotIn('createCommandQuiesced', receipt)
            self.assertEqual(receipt['cleanupAttempts'][-1]['resourceCleanup'], 'BLOCKED')
            self.assertEqual(fixture.inventory_reads, 0)
            self.assertEqual(fixture.cleanup_records, [])

    def test_create_quiescence_persistence_failure_preserves_primary_without_adoption(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = LostCreateOutputFixture(directory)
            persist = MODULE.IosOwnedRunner.persist

            def fail_quiescence_persist(runner, *args, **kwargs):
                if runner.record.get('createCommandQuiesced'):
                    raise OSError('fixture unable to persist create quiescence')
                return persist(runner, *args, **kwargs)

            with patch.object(MODULE.IosOwnedRunner, 'persist', fail_quiescence_persist):
                self.assertEqual(fixture.execute('prepare', headless=True), 124)
            receipt = json.loads(fixture.path.read_text())
            self.assertIsNone(receipt['device'])
            self.assertNotIn('createCommandQuiesced', receipt)
            self.assertEqual(receipt['cleanup'], 'BLOCKED')
            self.assertEqual(fixture.inventory_reads, 0)

    def test_followup_can_adopt_unknown_uuid_only_for_matching_hosted_job_with_quiescence(self):
        hosted = dict(GITHUB_RUN_ID='150', GITHUB_RUN_ATTEMPT='1', GITHUB_JOB='ios-build', GITHUB_SHA='a'*40)
        for scenario in ('local', 'partial', 'invalid', 'no-proof', 'unknown-cleanup', 'hosted'):
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                def hide_on_first_read(read, rows, _):
                    if read == 1:
                        rows[RUNTIME] = [row for row in rows[RUNTIME] if row['udid'] != DEVICE]

                fixture = LostCreateOutputFixture(directory, hide_on_first_read)
                fixture.owner_environment = {} if scenario == 'local' else dict(hosted)
                if scenario == 'partial':
                    fixture.owner_environment.pop('GITHUB_JOB')
                if scenario == 'invalid':
                    fixture.owner_environment['GITHUB_RUN_ATTEMPT'] = '0'
                self.assertEqual(fixture.execute('prepare', headless=True), 124)
                receipt = json.loads(fixture.path.read_text())
                self.assertTrue(receipt['createCommandQuiesced'])
                self.assertIsNone(receipt['device'])
                self.assertEqual(receipt['cleanup'], 'BLOCKED')
                if scenario == 'no-proof':
                    receipt.pop('createCommandQuiesced')
                if scenario == 'unknown-cleanup':
                    receipt.pop('processCleanupFailed')
                fixture.path.write_text(json.dumps(receipt))
                fixture.calls.clear()
                self.assertEqual(fixture.execute('cleanup'), 0 if scenario == 'hosted' else 1)
                if scenario == 'hosted':
                    self.assertEqual([argv[2] for argv, _ in fixture.calls],
                                     ['list', 'list', 'delete', 'list'])
                    self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'PASS')
                else:
                    self.assertEqual(fixture.calls, [])

    def test_recovery_persists_identity_before_any_device_mutation(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = LostCreateOutputFixture(directory)
            persist = MODULE.IosOwnedRunner.persist

            def fail_recovered_persist(runner, *args, **kwargs):
                if runner.record.get('recoveredFromInventory') and runner.record['cleanup'] == 'NOT_RUN':
                    raise OSError('fixture unable to persist recovered identity')
                return persist(runner, *args, **kwargs)

            with patch.object(MODULE.IosOwnedRunner, 'persist', fail_recovered_persist):
                self.assertEqual(fixture.execute('prepare', headless=True), 124)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'FAIL')
            self.assertEqual(fixture.inventory_reads, 1)
            self.assertEqual(fixture.cleanup_records, [])

    def test_recovered_uuid_or_name_changed_before_mutation_stops_cleanup(self):
        for key, changed in (('name', 'Unrelated'), ('udid', FOREIGN)):
            with self.subTest(key=key), tempfile.TemporaryDirectory() as directory:
                def change(read, rows, _):
                    if read == 2:
                        next(row for row in rows[RUNTIME] if row['udid'] == DEVICE)[key] = changed

                fixture = LostCreateOutputFixture(directory, change)
                self.assertEqual(fixture.execute('prepare', headless=True), 124)
                receipt = json.loads(fixture.path.read_text())
                self.assertEqual(receipt['device'], DEVICE)
                self.assertEqual(receipt['cleanup'], 'FAIL')
                self.assertEqual(fixture.cleanup_records, [])

    def test_only_shutdown_devices_can_be_recovered_and_deleted(self):
        for inventory_read in (1, 2):
            for state in ('Booted', 'Booting', 'Creating', None):
                with self.subTest(read=inventory_read, state=state), tempfile.TemporaryDirectory() as directory:
                    def change(read, rows, _):
                        if read == inventory_read:
                            next(row for row in rows[RUNTIME] if row['udid'] == DEVICE)['state'] = state

                    fixture = LostCreateOutputFixture(directory, change)
                    self.assertEqual(fixture.execute('prepare', headless=True), 124)
                    receipt = json.loads(fixture.path.read_text())
                    self.assertEqual(receipt['cleanup'], 'FAIL')
                    expected = None if inventory_read == 1 else DEVICE
                    self.assertEqual(receipt['device'], expected)
                    self.assertEqual(fixture.cleanup_records, [])

    def test_recovered_device_must_read_absent_after_delete(self):
        with tempfile.TemporaryDirectory() as directory:
            def change(read, rows, record):
                if read == 3:
                    rows[RUNTIME].append(dict(udid=DEVICE, name=record['name'], state='Shutdown',
                                              deviceTypeIdentifier=MODULE.OWNED_DEVICE_TYPE))

            fixture = LostCreateOutputFixture(directory, change)
            self.assertEqual(fixture.execute('prepare', headless=True), 124)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'FAIL')
            self.assertEqual(len(fixture.cleanup_records), 1)

    def test_malformed_row_cannot_prove_recovered_device_absent_after_delete(self):
        for field, corrupt in (('name', ''), ('name', None), ('udid', 'bad'), ('udid', None)):
            with self.subTest(field=field, value=corrupt), tempfile.TemporaryDirectory() as directory:
                def change(read, rows, _):
                    if read == 3:
                        entry = next(row for row in rows[RUNTIME] if row['udid'] == DEVICE)
                        entry.update(name='unreadable-original-name', udid='aa371a83-ba54-439a-ac63-2491930baa05')
                        entry[field] = corrupt

                fixture = LostCreateOutputFixture(directory, change, keep_after_delete=True)
                self.assertEqual(fixture.execute('prepare', headless=True), 124)
                self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'FAIL')
                self.assertEqual(len(fixture.cleanup_records), 1)

    def test_inventory_must_include_exact_expected_runtime_to_prove_absence(self):
        for unrelated_runtime_present in (False, True):
            with self.subTest(unrelated_runtime_present=unrelated_runtime_present), \
                    tempfile.TemporaryDirectory() as directory:
                def change(read, rows, _):
                    if read == 3:
                        foreign = rows.pop(RUNTIME)[:1]
                        if unrelated_runtime_present:
                            rows['com.apple.CoreSimulator.SimRuntime.iOS-26-2'] = foreign

                fixture = LostCreateOutputFixture(directory, change, keep_after_delete=True)
                self.assertEqual(fixture.execute('prepare', headless=True), 124)
                self.assertTrue(fixture.exists)
                self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'FAIL')
                self.assertEqual(len(fixture.cleanup_records), 1)

    def test_empty_expected_runtime_bucket_proves_absence_after_delete(self):
        with tempfile.TemporaryDirectory() as directory:
            def change(read, rows, _):
                if read == 3:
                    rows[RUNTIME] = []

            fixture = LostCreateOutputFixture(directory, change)
            self.assertEqual(fixture.execute('prepare', headless=True), 124)
            self.assertFalse(fixture.exists)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'PASS')
            self.assertEqual(len(fixture.cleanup_records), 1)

    def test_untyped_legacy_receipt_cannot_recover_a_device_from_inventory(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory, unknown_create=True)
            self.assertEqual(fixture.execute('prepare', headless=True), 124)
            receipt = json.loads(fixture.path.read_text())
            receipt.pop('deviceType')
            fixture.path.write_text(json.dumps(receipt))
            fixture.calls.clear()
            self.assertEqual(fixture.execute('cleanup'), 1)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'BLOCKED')
            self.assertEqual(fixture.calls, [])

    def test_unknown_uuid_recovery_refuses_foreign_context_or_invalid_creation_flag(self):
        for field in ('ownerContext', 'creationStarted'):
            with self.subTest(field=field), tempfile.TemporaryDirectory() as directory:
                fixture = Fixture(directory, unknown_create=True)
                self.assertEqual(fixture.execute('prepare', headless=True), 124)
                receipt = json.loads(fixture.path.read_text())
                if field == 'ownerContext':
                    receipt[field]['GITHUB_JOB'] = 'another-job'
                else:
                    receipt[field] = 'true'
                fixture.path.write_text(json.dumps(receipt))
                fixture.calls.clear()
                self.assertEqual(fixture.execute('cleanup'), 1)
                self.assertEqual(json.loads(fixture.path.read_text())['cleanup'],
                                 'BLOCKED' if field == 'ownerContext' else 'FAIL')
                self.assertEqual(fixture.calls, [])

    def test_signal_during_create_records_returned_uuid_then_cleans(self):
        for signum in (signal.SIGTERM, signal.SIGINT):
            with self.subTest(signum=signum), tempfile.TemporaryDirectory() as directory:
                fixture = Fixture(directory, signal_at_create=signum)
                self.assertEqual(fixture.execute('prepare'), 128+signum)
                self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'PASS')
                self.assertFalse(any('boot' in c for c, _ in fixture.calls))

    def test_cleanup_is_idempotent_only_after_absence_readback(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            fixture.calls.clear()
            self.assertEqual(fixture.execute('cleanup'), 0)
            self.assertEqual(fixture.execute('cleanup'), 0)
            self.assertEqual(sum('delete' in c for c, _ in fixture.calls), 1)
            self.assertEqual(sum('shutdown' in c for c, _ in fixture.calls), 1)
            self.assertGreaterEqual(sum('list' in c for c, _ in fixture.calls), 3)

    def test_cleanup_without_receipt_is_failure_and_performs_no_command(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('cleanup'), 1)
            self.assertEqual(fixture.calls, [])

    def test_cleanup_writable_or_symlink_receipt_is_rejected(self):
        for mode in ('public', 'symlink'):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as directory:
                fixture = Fixture(directory)
                self.assertEqual(fixture.execute('prepare'), 0)
                if mode == 'public':
                    fixture.path.chmod(0o644)
                else:
                    actual = fixture.path.with_name('actual.json')
                    fixture.path.rename(actual)
                    fixture.path.symlink_to(actual)
                fixture.calls.clear()
                self.assertEqual(fixture.execute('cleanup'), 1)
                self.assertEqual(fixture.calls, [])

    def test_receipt_from_another_run_cannot_cleanup_a_device(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            record = json.loads(fixture.path.read_text())
            record['ownerContext']['GITHUB_RUN_ID'] = 'another-run'
            fixture.path.write_text(json.dumps(record))
            before = fixture.path.read_bytes()
            fixture.calls.clear()
            self.assertEqual(fixture.execute('cleanup'), 1)
            self.assertEqual(fixture.calls, [])
            self.assertEqual(fixture.path.read_bytes(), before)

    def test_cleanup_mismatched_name_or_runtime_never_mutates_device(self):
        contexts = ({}, {'GITHUB_RUN_ID': '123456789', 'GITHUB_RUN_ATTEMPT': '2',
                         'GITHUB_JOB': 'ios-build', 'GITHUB_SHA': '65487aee'})
        for context in contexts:
            for key in ('name', 'runtime'):
                with self.subTest(key=key, context=context), \
                     patch.dict(os.environ, context, clear=True), \
                     tempfile.TemporaryDirectory() as directory:
                    fixture = Fixture(directory)
                    self.assertEqual(fixture.execute('prepare'), 0)
                    runner = MODULE.IosOwnedRunner(fixture.path)
                    runner.load()
                    self.assertEqual(runner.record['ownerContext'],
                                     {name: context.get(name) for name in MODULE.OWNER_CONTEXT})
                    entry = {'udid': DEVICE, 'name': runner.record['name']}
                    runtime = runner.record['runtime']
                    if key == 'name': entry['name'] = 'Someone else'
                    else: runtime = 'foreign-runtime'
                    with patch.object(runner, 'device_record', return_value=(entry, runtime)), \
                         patch.object(runner, 'command') as command, \
                         self.assertRaises(MODULE.Failure) as failure:
                        runner.cleanup()
                    self.assertIn('ownership simulatore non coincide', str(failure.exception))
                    command.assert_not_called()

    def test_delete_failure_cannot_claim_cleanup_pass(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            fixture.fail = 'delete'
            self.assertEqual(fixture.execute('cleanup'), 1)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'FAIL')

    def test_shutdown_failure_still_deletes_and_fails_cleanup(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            fixture.fail = 'shutdown'
            self.assertEqual(fixture.execute('cleanup'), 1)
            self.assertFalse(fixture.exists)

    def test_already_shutdown_device_is_deleted_without_spurious_shutdown_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            fixture.booted = False
            fixture.fail = 'shutdown'
            fixture.calls.clear()
            self.assertEqual(fixture.execute('cleanup'), 0)
            self.assertFalse(any('shutdown' in c for c, _ in fixture.calls))
            self.assertFalse(fixture.exists)

    def test_process_cleanup_failure_survives_successful_device_delete_and_reopen(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            runner = fixture.runner
            runner.process_cleanup_failed = True
            with patch.object(runner, 'command',
                side_effect=lambda *args, **kwargs: fixture.command(runner, *args, **kwargs)):
                self.assertFalse(runner.cleanup())
            record = json.loads(fixture.path.read_text())
            self.assertEqual(record['cleanup'], 'FAIL')
            self.assertTrue(record['processCleanupFailed'])
            self.assertFalse(fixture.exists)
            self.assertEqual(fixture.execute('cleanup'), 1)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'FAIL')

    def test_prepare_timeout_and_inventory_failure_survive_next_cleanup_process(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            original = fixture.command
            state = {'bootTimedOut': False, 'initialCleanupFailed': False}
            def command(runner, arguments, timeout, capture=False):
                if arguments[:3] == ['xcrun', 'simctl', 'bootstatus']:
                    state['bootTimedOut'] = True
                    runner.process_cleanup_failed = True
                    raise MODULE.Failure(124, 'bootstatus primario')
                if arguments[:4] == ['xcrun', 'simctl', 'list', 'devices'] and \
                        state['bootTimedOut'] and not state['initialCleanupFailed']:
                    state['initialCleanupFailed'] = True
                    raise MODULE.Failure(124, 'inventory cleanup fallita')
                return original(runner, arguments, timeout, capture)
            fixture.command = command
            self.assertEqual(fixture.execute('prepare'), 124)
            initial = json.loads(fixture.path.read_text())
            self.assertTrue(initial['processCleanupFailed'])
            self.assertEqual(initial['cleanup'], 'FAIL')
            self.assertEqual(initial['cleanupAttempts'][0]['resourceCleanup'], 'FAIL')
            self.assertTrue(fixture.exists)
            self.assertEqual(fixture.execute('cleanup'), 1)
            final = json.loads(fixture.path.read_text())
            self.assertFalse(fixture.exists)
            self.assertTrue(final['processCleanupFailed'])
            self.assertEqual(final['cleanup'], 'FAIL')
            self.assertEqual([a['attempt'] for a in final['cleanupAttempts']], [1, 2])
            self.assertEqual([a['result'] for a in final['cleanupAttempts']], ['FAIL', 'FAIL'])
            self.assertEqual([a['resourceCleanup'] for a in final['cleanupAttempts']], ['FAIL', 'PASS'])

    def test_failed_cleanup_query_remains_failed_after_later_resource_success(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            original = fixture.command
            def command(runner, arguments, timeout, capture=False):
                if arguments[:4] == ['xcrun', 'simctl', 'list', 'devices']:
                    raise MODULE.Failure(7, 'query cleanup fallita')
                return original(runner, arguments, timeout, capture)
            fixture.command = command
            fixture.calls.clear()
            self.assertEqual(fixture.execute('cleanup'), 1)
            self.assertEqual(fixture.calls, [])
            initial = json.loads(fixture.path.read_text())
            self.assertEqual(initial['cleanup'], 'FAIL')
            self.assertFalse(initial['processCleanupFailed'])
            fixture.command = original
            self.assertEqual(fixture.execute('cleanup'), 1)
            final = json.loads(fixture.path.read_text())
            self.assertFalse(fixture.exists)
            self.assertEqual(final['cleanup'], 'FAIL')
            self.assertFalse(final['processCleanupFailed'])
            self.assertEqual(final['cleanupAttempts'][1]['resourceCleanup'], 'PASS')

    def test_identity_failure_records_attempt_without_mutating_another_device(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            runner = MODULE.IosOwnedRunner(fixture.path)
            entry = {'udid': DEVICE, 'name': 'Unrelated owner'}
            with patch.object(runner, 'device_record', return_value=(entry, RUNTIME)), \
                 patch.object(runner, 'command') as command, \
                 self.assertRaises(MODULE.Failure) as failure:
                runner.cleanup()
            self.assertIn('ownership simulatore non coincide', str(failure.exception))
            command.assert_not_called()
            initial = json.loads(fixture.path.read_text())
            self.assertEqual(initial['cleanup'], 'FAIL')
            self.assertEqual(initial['cleanupAttempts'][0]['resourceCleanup'], 'FAIL')
            self.assertEqual(fixture.execute('cleanup'), 1)
            self.assertFalse(fixture.exists)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanupAttempts'][1]['resourceCleanup'], 'PASS')

    def test_final_receipt_write_failure_keeps_primary_query_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            runner = MODULE.IosOwnedRunner(fixture.path)
            runner.load()
            persist = runner.persist
            writes = []
            def failing_final_write():
                writes.append(True)
                if len(writes) == 2:
                    raise OSError('scrittura fixture non disponibile')
                persist()
            with patch.object(runner, 'persist', side_effect=failing_final_write), \
                 patch.object(runner, 'check_device', side_effect=MODULE.Failure(7, 'query primaria')), \
                 self.assertRaises(MODULE.Failure) as failure:
                runner.cleanup()
            self.assertEqual(failure.exception.code, 7)
            self.assertEqual(str(failure.exception), 'query primaria')
            initial = json.loads(fixture.path.read_text())
            self.assertEqual(initial['cleanup'], 'NOT_RUN')
            self.assertEqual(initial['cleanupAttempts'][0]['result'], 'NOT_RUN')
            self.assertFalse(initial['processCleanupFailed'])
            # Nuovo processo: la risorsa rimossa non completa il tentativo storico.
            self.assertEqual(fixture.execute('cleanup'), 1)
            final = json.loads(fixture.path.read_text())
            self.assertFalse(fixture.exists)
            self.assertEqual(final['cleanup'], 'BLOCKED')
            self.assertFalse(final['processCleanupFailed'])
            self.assertEqual(final['cleanupAttempts'][0]['result'], 'NOT_RUN')
            self.assertEqual(final['cleanupAttempts'][1]['resourceCleanup'], 'PASS')
            self.assertEqual(final['cleanupAttempts'][1]['result'], 'BLOCKED')

    def test_borrowed_smoke_runs_exact_test_with_900_without_lifecycle_mutation(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            fixture.calls.clear()
            self.assertEqual(fixture.execute('smoke'), 0)
            self.assertEqual(fixture.calls[-1], (MODULE.SMOKE+['-d', DEVICE], 900))
            self.assertFalse(any('boot' in c or 'delete' in c or 'shutdown' in c
                                 for c, _ in fixture.calls))
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'NOT_RUN')

    def test_borrowed_not_booted_stops_before_flutter(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            fixture.booted = False
            fixture.calls.clear()
            self.assertEqual(fixture.execute('smoke'), 2)
            self.assertFalse(any(c[0] == 'flutter' for c, _ in fixture.calls))

    def test_non_uuid_is_rejected_before_any_device_query(self):
        runner = MODULE.IosOwnedRunner()
        with patch.object(runner, 'command') as command, self.assertRaises(MODULE.Failure):
            runner.smoke('booted')
        command.assert_not_called()

    def test_booted_unrelated_device_is_not_accepted_as_borrowed_smoke_target(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            runner = MODULE.IosOwnedRunner(fixture.path)
            with patch.object(runner, 'command') as command, self.assertRaises(MODULE.Failure):
                runner.smoke(FOREIGN)
            command.assert_not_called()

    def test_borrowed_smoke_requires_receipt_before_any_resource_command(self):
        runner = MODULE.IosOwnedRunner()
        with patch.object(runner, 'command') as command, self.assertRaises(MODULE.Failure):
            runner.smoke(DEVICE)
        command.assert_not_called()

    def test_borrowed_smoke_process_cleanup_failure_persists_primary_and_reopen_fail(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            command_before_failure = fixture.command
            def command(runner, arguments, timeout, capture=False):
                if arguments[0] == 'flutter':
                    runner.process_cleanup_failed = True
                    raise MODULE.Failure(7, 'smoke primario')
                return command_before_failure(runner, arguments, timeout, capture)
            fixture.command = command
            fixture.calls.clear()
            self.assertEqual(fixture.execute('smoke'), 7)
            self.assertTrue(json.loads(fixture.path.read_text())['processCleanupFailed'])
            self.assertTrue(fixture.exists)  # Cleanup device resta nello step separato.
            self.assertFalse(any('delete' in c or 'shutdown' in c for c, _ in fixture.calls))
            self.assertEqual(fixture.execute('cleanup'), 1)
            self.assertFalse(fixture.exists)
            self.assertEqual(json.loads(fixture.path.read_text())['cleanup'], 'FAIL')

    def test_borrowed_smoke_rejects_receipt_from_another_owner_before_query(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            self.assertEqual(fixture.execute('prepare'), 0)
            record = json.loads(fixture.path.read_text())
            record['ownerContext']['GITHUB_RUN_ID'] = 'another-run'
            fixture.path.write_text(json.dumps(record))
            fixture.calls.clear()
            self.assertEqual(fixture.execute('smoke'), 2)
            self.assertEqual(fixture.calls, [])

    def test_probe_failure_after_normal_command_still_stops_only_owned_group(self):
        secret = 'FOREIGN_ARGUMENT_OR_SECRET_SENTINEL'
        cases = [(subprocess.TimeoutExpired(secret, 2, output=secret, stderr=secret),
                  {'errorType': 'TimeoutExpired', 'timeoutSeconds': 2}),
                 (OSError(5, secret, secret), {'errorType': 'OSError', 'errno': 5}),
                 (Mock(returncode=9, stdout=secret, stderr=secret),
                  {'reason': 'exitStatus', 'exitCode': 9, 'rowCount': 1}),
                 (Mock(returncode=0, stdout='54321 S\n'+secret+' args payload\n', stderr=secret),
                  {'reason': 'shape', 'rowCount': 2, 'fieldCount': 3, 'numericPgid': False})]
        for reply, expected in cases:
            with self.subTest(expected=expected):
                runner = MODULE.IosOwnedRunner()
                process = Mock(pid=54321, returncode=0)
                process.communicate.return_value = ('', None)
                result = {'side_effect': reply} if isinstance(reply, Exception) else {'return_value': reply}
                output = io.StringIO()
                with patch.object(MODULE.subprocess, 'Popen', return_value=process), \
                     patch.object(MODULE.os, 'killpg') as probe, \
                     patch.object(MODULE.subprocess, 'run', **result), \
                     patch.object(MODULE, 'stop_owned_process') as stop, \
                     contextlib.redirect_stdout(output), \
                     self.assertRaises(MODULE.Failure) as failure:
                    runner.command(['fake'], 900)
                self.assertEqual(failure.exception.code, 1)
                self.assertTrue(runner.process_cleanup_failed)
                stop.assert_called_once_with(process)
                probe.assert_called_once_with(54321, 0)
                events = [json.loads(line.removeprefix('DIAGNOSTIC: '))
                          for line in output.getvalue().splitlines() if line.startswith('DIAGNOSTIC: ')]
                self.assertEqual(events[0], dict(operation='psProbe', ownedPgid=54321, **expected))
                self.assertEqual(events[1]['operation'], 'commandProbe')
                self.assertNotIn(secret, output.getvalue())

    def test_timeout_keeps_124_if_process_cleanup_probe_fails(self):
        runner = MODULE.IosOwnedRunner()
        process = Mock(pid=54321)
        process.communicate.side_effect = subprocess.TimeoutExpired('fake', 900)
        output = io.StringIO()
        with patch.object(MODULE.subprocess, 'Popen', return_value=process), \
             patch.object(MODULE, 'stop_owned_process', side_effect=MODULE.Failure(1, 'SECRET_SENTINEL')), \
             contextlib.redirect_stdout(output), \
             self.assertRaises(MODULE.Failure) as failure:
            runner.command(['fake'], 900)
        self.assertEqual(failure.exception.code, 124)
        self.assertTrue(runner.process_cleanup_failed)
        events = [json.loads(line.removeprefix('DIAGNOSTIC: '))
                  for line in output.getvalue().splitlines() if line.startswith('DIAGNOSTIC: ')]
        self.assertEqual(events, [dict(operation='commandCleanup', ownedPgid=54321,
                                       errorType='Failure', failureCode=1)])
        self.assertNotIn('SECRET_SENTINEL', output.getvalue())

    def test_interrupt_keeps_primary_and_stops_only_owned_group(self):
        for signum in (signal.SIGTERM, signal.SIGINT):
            with self.subTest(signum=signum):
                runner = MODULE.IosOwnedRunner()
                process = Mock(pid=54321)
                process.communicate.side_effect = MODULE.Failure(128+signum, 'interrupted')
                with patch.object(MODULE.subprocess, 'Popen', return_value=process), \
                     patch.object(MODULE, 'stop_owned_process') as stop, \
                     self.assertRaises(MODULE.Failure) as failure:
                    runner.command(['fake'], 900)
                self.assertEqual(failure.exception.code, 128+signum)
                stop.assert_called_once_with(process)

    def test_probe_error_still_sends_kill_and_remains_failure(self):
        process = Mock(pid=54321)
        with patch.object(MODULE.os, 'killpg') as kill, \
             patch.object(MODULE, 'group_has_live_members', side_effect=MODULE.Failure(1, 'probe')), \
             self.assertRaises(MODULE.Failure):
            MODULE.stop_owned_process(process)
        self.assertEqual([c.args for c in kill.call_args_list],
                         [(54321, signal.SIGTERM), (54321, signal.SIGKILL)])

    def test_live_group_after_kill_is_not_pass(self):
        process = Mock(pid=54321)
        output = io.StringIO()
        with patch.object(MODULE.os, 'killpg'), \
             patch.object(MODULE, 'group_has_live_members', return_value=True), \
             patch.object(MODULE.time, 'monotonic', side_effect=[0,6,6,12]), \
             contextlib.redirect_stdout(output), \
             self.assertRaises(MODULE.Failure):
            MODULE.stop_owned_process(process)
        process.wait.assert_not_called()
        event = json.loads(output.getvalue().strip().removeprefix('DIAGNOSTIC: '))
        self.assertEqual(event, dict(operation='ownedGroupVerification', ownedPgid=54321,
                                    reason='liveMembersAfterKill'))

    def test_zombie_group_and_foreign_group_are_quiescent(self):
        result = Mock(returncode=0, stdout='54321 Z\n123 S\n')
        with patch.object(MODULE.os, 'killpg') as probe, \
             patch.object(MODULE.subprocess, 'run', return_value=result) as ps:
            self.assertFalse(MODULE.group_has_live_members(54321))
        probe.assert_called_once_with(54321, 0)
        self.assertEqual(ps.call_args.kwargs['timeout'], 2)

    def test_real_absent_owned_group_bypasses_ps_timeout(self):
        process = subprocess.Popen([sys.executable, '-c', 'pass'], start_new_session=True)
        process.wait(timeout=2)
        with self.assertRaises(ProcessLookupError):
            os.killpg(process.pid, 0)
        with patch.object(MODULE.subprocess, 'run',
                          side_effect=subprocess.TimeoutExpired(['ps'], 2)) as ps:
            self.assertFalse(MODULE.group_has_live_members(process.pid))
        ps.assert_not_called()

    def test_real_successful_command_does_not_require_ps_after_group_exit(self):
        runner = MODULE.IosOwnedRunner()
        with patch.object(MODULE.subprocess, 'run',
                          side_effect=subprocess.TimeoutExpired(['ps'], 2)) as ps:
            self.assertEqual(runner.command([sys.executable, '-c', 'pass'], 5), '')
        ps.assert_not_called()
        self.assertFalse(runner.process_cleanup_failed)

    def test_kernel_probe_rejects_nonpositive_or_noninteger_groups_without_syscall(self):
        for group in (0, -1, -54321, True, None, 1.0, 'SECRET_SENTINEL'):
            with self.subTest(group_type=type(group).__name__):
                output = io.StringIO()
                with patch.object(MODULE.os, 'killpg') as probe, \
                     patch.object(MODULE.subprocess, 'run') as ps, \
                     contextlib.redirect_stdout(output), \
                     self.assertRaises(MODULE.Failure) as failure:
                    MODULE.group_has_live_members(group)
                self.assertEqual(failure.exception.code, 1)
                probe.assert_not_called()
                ps.assert_not_called()
                self.assertNotIn('SECRET_SENTINEL', output.getvalue())

    def test_kernel_permission_requires_ps_verification_of_live_or_zombie_members(self):
        for rows, alive in [('54321 S\n123 Z\n', True),
                            ('54321 Z\n123 S\n', False), ('123 S\n', False)]:
            with self.subTest(alive=alive, owned_row=rows.startswith('54321')):
                output = io.StringIO()
                error = PermissionError(1, 'SECRET_SENTINEL', 'SECRET_FILENAME')
                with patch.object(MODULE.os, 'killpg', side_effect=error) as probe, \
                     patch.object(MODULE.subprocess, 'run',
                                  return_value=Mock(returncode=0, stdout=rows)) as ps, \
                     contextlib.redirect_stdout(output):
                    self.assertEqual(MODULE.group_has_live_members(54321), alive)
                probe.assert_called_once_with(54321, 0)
                self.assertEqual(ps.call_args.args[0], ['ps', '-axo', 'pgid=,stat='])
                self.assertEqual(ps.call_args.kwargs['timeout'], 2)
                event = json.loads(output.getvalue().strip().removeprefix('DIAGNOSTIC: '))
                self.assertEqual(event, dict(operation='kernelGroupProbe', ownedPgid=54321,
                                            errorType='PermissionError', errno=1))
                self.assertNotIn('SECRET', output.getvalue())

    def test_kernel_permission_does_not_bypass_ps_failures_or_strict_parser(self):
        for result, error, raised in [
                (None, subprocess.TimeoutExpired(['SECRET_SENTINEL'], 2), subprocess.TimeoutExpired),
                (None, OSError(5, 'SECRET_SENTINEL'), OSError),
                (Mock(returncode=9, stdout='SECRET_SENTINEL'), None, MODULE.Failure),
                (Mock(returncode=0, stdout='54321 Z\nSECRET_SENTINEL\n'), None, MODULE.Failure)]:
            with self.subTest(error_type=raised.__name__, exit_status=getattr(result, 'returncode', None)):
                output = io.StringIO()
                with patch.object(MODULE.os, 'killpg',
                                  side_effect=PermissionError(1, 'SECRET_SENTINEL')) as probe, \
                     patch.object(MODULE.subprocess, 'run', return_value=result, side_effect=error) as ps, \
                     contextlib.redirect_stdout(output), \
                     self.assertRaises(raised):
                    MODULE.group_has_live_members(54321)
                probe.assert_called_once_with(54321, 0)
                self.assertEqual(ps.call_args.kwargs['timeout'], 2)
                self.assertNotIn('SECRET', output.getvalue())

    def test_kernel_other_os_error_fails_closed_without_ps(self):
        output = io.StringIO()
        error = OSError(5, 'SECRET_SENTINEL', 'SECRET_FILENAME')
        with patch.object(MODULE.os, 'killpg', side_effect=error) as probe, \
             patch.object(MODULE.subprocess, 'run') as ps, \
             contextlib.redirect_stdout(output), \
             self.assertRaises(OSError) as failure:
            MODULE.group_has_live_members(54321)
        self.assertIs(failure.exception, error)
        probe.assert_called_once_with(54321, 0)
        ps.assert_not_called()
        event = json.loads(output.getvalue().strip().removeprefix('DIAGNOSTIC: '))
        self.assertEqual(event, dict(operation='kernelGroupProbe', ownedPgid=54321,
                                    errorType='OSError', errno=5))
        self.assertNotIn('SECRET', output.getvalue())

    def test_permission_fallback_ps_failure_remains_sticky_after_kernel_absence(self):
        process = Mock(pid=54321)
        error = subprocess.TimeoutExpired(['SECRET_SENTINEL'], 2)
        output = io.StringIO()
        with patch.object(MODULE.os, 'killpg', side_effect=[
                None, PermissionError(1, 'SECRET_SENTINEL'), None, ProcessLookupError(3, 'absent')]) as probe, \
             patch.object(MODULE.subprocess, 'run', side_effect=error) as ps, \
             contextlib.redirect_stdout(output), \
             self.assertRaises(subprocess.TimeoutExpired) as failure:
            MODULE.stop_owned_process(process)
        self.assertIs(failure.exception, error)
        self.assertEqual([call.args for call in probe.call_args_list],
                         [(54321, signal.SIGTERM), (54321, 0),
                          (54321, signal.SIGKILL), (54321, 0)])
        self.assertEqual(ps.call_args.kwargs['timeout'], 2)
        process.wait.assert_called_once_with(timeout=2)
        self.assertNotIn('SECRET', output.getvalue())

    def test_real_live_group_remains_live_after_zero_signal_probe(self):
        process = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(60)'],
            start_new_session=True, stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            real_killpg = os.killpg
            with patch.object(MODULE.os, 'killpg', wraps=real_killpg) as probe:
                self.assertTrue(MODULE.group_has_live_members(process.pid))
            probe.assert_called_once_with(process.pid, 0)
            self.assertIsNone(process.poll())
        finally:
            MODULE.stop_owned_process(process)

    def test_real_present_group_keeps_ps_timeout_fail_closed(self):
        process = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(60)'],
            start_new_session=True, stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            with patch.object(MODULE.subprocess, 'run',
                              side_effect=subprocess.TimeoutExpired(['ps'], 2)) as ps, \
                 self.assertRaises(subprocess.TimeoutExpired):
                MODULE.group_has_live_members(process.pid)
            self.assertEqual(ps.call_args.kwargs['timeout'], 2)
            self.assertIsNone(process.poll())
        finally:
            MODULE.stop_owned_process(process)

    def test_real_unreaped_zombie_group_is_quiescent(self):
        process = subprocess.Popen([sys.executable, '-c', 'pass'],
            start_new_session=True, stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            deadline = time.monotonic() + 3
            state = ''
            while time.monotonic() < deadline:
                state = subprocess.run(['ps', '-p', str(process.pid), '-o', 'stat='],
                    capture_output=True, text=True, timeout=2).stdout.strip()
                if state.startswith('Z'):
                    break
                time.sleep(.01)
            self.assertTrue(state.startswith('Z'), state)
            self.assertFalse(MODULE.group_has_live_members(process.pid))
        finally:
            process.wait(timeout=2)

    def test_shell_entrypoint_exec_routes_standalone_and_borrowed_arguments(self):
        script = Path(__file__).with_name('test-ios-shell-smoke.sh')
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            executable = directory/'python3'
            executable.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "$CMC_TEST_SMOKE_ARGS"\n')
            executable.chmod(0o700)
            output = directory/'args'
            environment = dict(os.environ, PATH=str(directory)+os.pathsep+os.environ['PATH'],
                               CMC_TEST_SMOKE_ARGS=str(output))
            for arguments in ([], ['--device', DEVICE],
                              ['--device', DEVICE, '--receipt', str(directory/'receipt.json')]):
                result = subprocess.run(['bash',str(script)]+arguments,env=environment,
                                        capture_output=True,text=True,timeout=2)
                self.assertEqual(result.returncode,0,result.stderr)
                expected = [str(script.with_name('run-task054-ios-owned.py')), 'smoke']+arguments
                self.assertEqual(output.read_text().splitlines(),expected)
            output.unlink()
            result = subprocess.run(['bash',str(script),'--ios'],env=environment,
                                    capture_output=True,text=True,timeout=2)
            self.assertEqual(result.returncode,2)
            self.assertFalse(output.exists())

    def test_normal_command_exit_still_stops_real_orphan_descendant(self):
        with tempfile.TemporaryDirectory() as directory:
            ready=Path(directory)/'child.pid'
            child=('import os,signal,time; from pathlib import Path; '
                   'signal.signal(signal.SIGTERM, signal.SIG_IGN); '
                   f'Path({str(ready)!r}).write_text(str(os.getpid())); time.sleep(60)')
            leader=('import subprocess,sys,time; from pathlib import Path; '
                    f'subprocess.Popen([sys.executable,"-c",{child!r}]); '
                    f'p=Path({str(ready)!r}); '
                    'deadline=time.monotonic()+2\n'
                    'while not p.exists() and time.monotonic()<deadline: time.sleep(.01)\n')
            runner=MODULE.IosOwnedRunner()
            try:
                runner.command([sys.executable,'-c',leader],5)
                self.assertTrue(ready.exists())
                state=subprocess.run(['ps','-p',ready.read_text(),'-o','stat='],
                    capture_output=True,text=True,timeout=2).stdout.strip()
                self.assertTrue(not state or state.startswith('Z'),state)
                self.assertFalse(runner.process_cleanup_failed)
            finally:
                if ready.exists():
                    try: os.kill(int(ready.read_text()),signal.SIGKILL)
                    except ProcessLookupError: pass

    def test_real_leader_exit_does_not_leave_term_ignoring_child(self):
        with tempfile.TemporaryDirectory() as directory:
            ready = Path(directory)/'child.pid'
            child = ('import os,signal,time; from pathlib import Path; '
                     'signal.signal(signal.SIGTERM, signal.SIG_IGN); '
                     f'Path({str(ready)!r}).write_text(str(os.getpid())); time.sleep(60)')
            leader = ('import subprocess,sys,time; '
                      f'subprocess.Popen([sys.executable,"-c",{child!r}]); time.sleep(60)')
            process = subprocess.Popen([sys.executable,'-c',leader],start_new_session=True,
                stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            try:
                deadline=time.monotonic()+3
                while not ready.exists() and time.monotonic()<deadline: time.sleep(.01)
                self.assertTrue(ready.exists())
                MODULE.stop_owned_process(process)
                state=subprocess.run(['ps','-p',ready.read_text(),'-o','stat='],
                    capture_output=True,text=True,timeout=2).stdout.strip()
                self.assertTrue(not state or state.startswith('Z'),state)
            finally:
                try: os.killpg(process.pid,signal.SIGKILL)
                except ProcessLookupError: pass
                process.wait(timeout=2)

    def test_real_signal_during_term_wait_defers_repeats_until_owned_group_quiescent(self):
        for primary_code, first_signal in ((0, signal.SIGTERM), (0, signal.SIGINT),
                                           (7, signal.SIGTERM), (7, signal.SIGINT)):
            with self.subTest(primary_code=primary_code, first_signal=first_signal), \
                 tempfile.TemporaryDirectory() as directory:
                ready = Path(directory)/'child.pid'
                child = ('import os,signal,time; from pathlib import Path; '
                         'signal.signal(signal.SIGTERM, signal.SIG_IGN); '
                         f'Path({str(ready)!r}).write_text(str(os.getpid())); time.sleep(60)')
                leader = ('import subprocess,sys,time; from pathlib import Path; '
                          f'subprocess.Popen([sys.executable,"-c",{child!r}]); '
                          f'p=Path({str(ready)!r}); deadline=time.monotonic()+2\n'
                          'while not p.exists() and time.monotonic()<deadline: time.sleep(.01)\n'
                          f'raise SystemExit({primary_code})')
                runner = MODULE.IosOwnedRunner()
                previous = {sig: signal.getsignal(sig) for sig in (signal.SIGTERM, signal.SIGINT)}
                real_killpg = os.killpg
                def kill_and_interrupt(group, signum):
                    real_killpg(group, signum)
                    if signum == signal.SIGTERM:
                        os.kill(os.getpid(), first_signal)
                        repeated_signal = signal.SIGINT if first_signal == signal.SIGTERM else signal.SIGTERM
                        os.kill(os.getpid(), repeated_signal)
                try:
                    for sig in previous: signal.signal(sig, runner.interrupted)
                    with patch.object(MODULE.os, 'killpg', side_effect=kill_and_interrupt), \
                         self.assertRaises(MODULE.Failure) as failure:
                        runner.command([sys.executable, '-c', leader], 5)
                    self.assertEqual(failure.exception.code, primary_code or 128+first_signal)
                    self.assertEqual(runner.process_cleanup_signal, first_signal)
                    self.assertFalse(runner.process_cleanup_failed)
                    state = subprocess.run(['ps', '-p', ready.read_text(), '-o', 'stat='],
                        capture_output=True, text=True, timeout=2).stdout.strip()
                    self.assertTrue(not state or state.startswith('Z'), state)
                finally:
                    for sig, handler in previous.items(): signal.signal(sig, handler)
                    if ready.exists():
                        try: os.kill(int(ready.read_text()), signal.SIGKILL)
                        except ProcessLookupError: pass

    def test_real_command_timeout_and_signal_close_own_child_group(self):
        for reason in ('timeout','TERM','INT'):
            with self.subTest(reason=reason), tempfile.TemporaryDirectory() as directory:
                ready=Path(directory)/'child.pid'
                child=('import os,signal,time; from pathlib import Path; '
                       'signal.signal(signal.SIGTERM, signal.SIG_IGN); '
                       f'Path({str(ready)!r}).write_text(str(os.getpid())); time.sleep(60)')
                leader=('import subprocess,sys,time; '
                        f'subprocess.Popen([sys.executable,"-c",{child!r}]); time.sleep(60)')
                if reason!='timeout':
                    signum=signal.SIGTERM if reason=='TERM' else signal.SIGINT
                    leader=('import os,signal,subprocess,sys,time; '
                            f'subprocess.Popen([sys.executable,"-c",{child!r}]); '
                            f'time.sleep(.3); os.kill(os.getppid(),{int(signum)}); time.sleep(60)')
                runner=MODULE.IosOwnedRunner()
                previous={sig:signal.getsignal(sig) for sig in (signal.SIGTERM,signal.SIGINT)}
                try:
                    for sig in previous: signal.signal(sig,runner.interrupted)
                    with self.assertRaises(MODULE.Failure) as failure:
                        runner.command([sys.executable,'-c',leader],.5 if reason=='timeout' else 5)
                    self.assertEqual(failure.exception.code,124 if reason=='timeout' else 128+signum)
                    self.assertTrue(ready.exists())
                    state=subprocess.run(['ps','-p',ready.read_text(),'-o','stat='],
                        capture_output=True,text=True,timeout=2).stdout.strip()
                    self.assertTrue(not state or state.startswith('Z'),state)
                    self.assertFalse(runner.process_cleanup_failed)
                finally:
                    for sig,handler in previous.items(): signal.signal(sig,handler)
                    if ready.exists():
                        try: os.kill(int(ready.read_text()),signal.SIGKILL)
                        except ProcessLookupError: pass


class PassivePrepareTraceTest(unittest.TestCase):
    def execute(self, fixture, fault=None):
        calls = []
        @contextlib.contextmanager
        def trace(path, **kwargs):
            calls.append((Path(path), kwargs))
            if fault == 'enter':
                raise OSError('SECRET_TRACE_ENTER')
            with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), 'w') as saved:
                saved.write('{"sequence": 1, "event": "trace-start"}\n')
            yield
            if fault == 'exit':
                raise OSError('SECRET_TRACE_EXIT')
        fake = SimpleNamespace(trace_processes=trace)
        spec = SimpleNamespace(loader=Mock())
        with patch.object(MODULE.importlib.util, 'spec_from_file_location', return_value=spec), \
             patch.object(MODULE.importlib.util, 'module_from_spec', return_value=fake), \
             contextlib.redirect_stdout(io.StringIO()) as output:
            code = fixture.execute('prepare', headless=True, simulator_app=False, trace_processes=True)
        self.assertNotIn('SECRET_TRACE', output.getvalue())
        return code, calls

    def test_passive_flag_keeps_original_headless_recipe_and_budgets(self):
        with tempfile.TemporaryDirectory() as baseline, tempfile.TemporaryDirectory() as measured:
            first, second = Fixture(baseline), Fixture(measured)
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(first.execute('prepare', headless=True, simulator_app=False), 0)
            code, trace = self.execute(second)
            self.assertEqual(code, 0)
            def normalized(calls):
                return [([arg if not arg.startswith('CMC-Task054-Owned-') else '<owned-name>'
                          for arg in args], timeout) for args, timeout in calls]
            self.assertEqual(normalized(first.calls), normalized(second.calls))
            self.assertIn((['xcrun', 'simctl', 'list', 'runtimes', '--json'], 30), second.calls)
            self.assertIn((['xcrun', 'simctl', 'bootstatus', DEVICE, '-b'], 300), second.calls)
            self.assertEqual(trace, [(second.path.with_suffix('.processes.jsonl'), {
                'readiness_record': None, 'readiness_cleanup_failed': None,
                'bootstatus_record': None, 'bootstatus_destination': None})])
            self.assertFalse(any(args[0] == 'open' for args, _ in second.calls))
            self.assertTrue(json.loads(second.path.read_text())['ready'])

    def test_trace_enter_failure_stops_before_any_owned_command(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            code, _ = self.execute(fixture, fault='enter')
            self.assertEqual(code, 2)
            self.assertEqual(fixture.calls, [])
            self.assertFalse(fixture.path.exists())

    def test_trace_exit_failure_cleans_own_resource_after_prepare_pass(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            code, _ = self.execute(fixture, fault='exit')
            self.assertEqual(code, 2)
            result = json.loads(fixture.path.read_text())
            self.assertEqual(result['processTraceEvidence'],
                             {'result': 'FAIL', 'errorType': 'OSError', 'phase': 'exit'})
            self.assertEqual(result['cleanup'], 'PASS')
            self.assertFalse(fixture.exists)
            self.assertTrue(all(args[3] == DEVICE for args, _ in fixture.calls
                if args[:3] in (['xcrun', 'simctl', 'shutdown'], ['xcrun', 'simctl', 'delete'])))

    def test_prepare_timeout_stays_primary_when_trace_exit_also_fails(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture(directory)
            original = fixture.command
            def command(runner, args, timeout, capture=False):
                if args == ['xcrun', 'simctl', 'list', 'runtimes', '--json']:
                    raise MODULE.Failure(124, 'mock runtime timeout')
                return original(runner, args, timeout, capture)
            fixture.command = command
            code, _ = self.execute(fixture, fault='exit')
            self.assertEqual(code, 124)
            result = json.loads(fixture.path.read_text())
            self.assertIsNone(result['device'])
            self.assertFalse(result['creationStarted'])
            self.assertEqual(result['cleanup'], 'PASS')
            self.assertEqual(result['processTraceEvidence']['phase'], 'exit')


class OwnedKillEpermReapTest(unittest.TestCase):
    """Solo mock: KILL EPERM deve conservare errore e tentare il wait proprio."""

    def scenario(self, outcome=0, *, term_error=False, error_number=1):
        process = Mock(pid=5246, returncode=None, stdout=Mock())
        process.wait.side_effect = outcome if isinstance(outcome, BaseException) else None
        process.wait.return_value = outcome if not isinstance(outcome, BaseException) else None
        signal_error = PermissionError(error_number, 'SECRET_SIGNAL_MESSAGE', 'SECRET_FILENAME')
        probe_error = subprocess.TimeoutExpired('SECRET_PROBE_ARGV', 2)
        order = []
        def signal_group(group, sig):
            order.append(('signal', group, int(sig)))
            if term_error or sig == signal.SIGKILL:
                raise signal_error
        def group_probe(group):
            order.append(('probe', group))
            raise probe_error
        def wait(*, timeout):
            order.append(('wait', timeout))
            if isinstance(outcome, BaseException):
                raise outcome
            return outcome
        process.wait.side_effect = wait
        with patch.object(MODULE.os, 'killpg', side_effect=signal_group) as kill, \
             patch.object(MODULE, 'group_has_live_members', side_effect=group_probe) as probe, \
             patch.object(MODULE.time, 'sleep') as sleep, \
             patch.object(MODULE, 'process_diagnostic') as diagnostic:
            with self.assertRaises(PermissionError) as caught:
                MODULE.stop_owned_process(process)
        self.assertIs(caught.exception, signal_error)
        process.poll.assert_not_called()
        process.communicate.assert_not_called()
        sleep.assert_not_called()
        diagnostic.assert_not_called()
        return process, kill, probe, order

    def test_kill_eperm_attempts_same_bounded_wait_for_zero_nonzero_and_signal_exit(self):
        for code in (0, 2, -15):
            with self.subTest(exit_code=code):
                process, kill, probe, order = self.scenario(code)
                process.wait.assert_called_once_with(timeout=2)
                probe.assert_called_once_with(5246)
                self.assertEqual(order, [('signal', 5246, int(signal.SIGTERM)), ('probe', 5246),
                    ('signal', 5246, int(signal.SIGKILL)), ('wait', 2)])
                self.assertEqual([call.args for call in kill.call_args_list],
                    [(5246, signal.SIGTERM), (5246, signal.SIGKILL)])

    def test_wait_failure_never_masks_original_kill_eperm_or_retries(self):
        for error in (subprocess.TimeoutExpired('SECRET_WAIT_ARGV', 2),
                OSError(5, 'SECRET_WAIT_MESSAGE'), subprocess.SubprocessError('SECRET_WAIT_MESSAGE'),
                MODULE.Failure(9, 'SECRET_WAIT_MESSAGE')):
            with self.subTest(error_type=type(error).__name__):
                process, kill, probe, order = self.scenario(error)
                process.wait.assert_called_once_with(timeout=2)
                self.assertEqual(order[-1], ('wait', 2))
                self.assertEqual(kill.call_count, 2)
                self.assertEqual(probe.call_count, 1)

    def test_term_eperm_and_other_kill_errno_keep_existing_no_wait_branch(self):
        for term_error, number in ((True, 1), (False, 13)):
            with self.subTest(term_error=term_error, errno=number):
                process, kill, probe, order = self.scenario(term_error=term_error, error_number=number)
                process.wait.assert_not_called()
                self.assertEqual(kill.call_count, 1 if term_error else 2)
                self.assertEqual(probe.call_count, 0 if term_error else 1)

    def test_command_keeps_primary_124_sticky_cleanup_failure_and_sanitized_diagnostics(self):
        runner = MODULE.IosOwnedRunner()
        process = Mock(pid=5246, returncode=None)
        process.communicate.side_effect = subprocess.TimeoutExpired(
            'SECRET_READINESS_ARGV', 26.1, output='SECRET_PARTIAL_OUTPUT')
        process.wait.return_value = 0
        original = PermissionError(1, 'SECRET_SIGNAL_MESSAGE', 'SECRET_FILENAME')
        output = io.StringIO()
        with patch.object(MODULE.subprocess, 'Popen', return_value=process) as popen, \
             patch.object(MODULE.os, 'killpg', side_effect=[None, original]) as kill, \
             patch.object(MODULE, 'group_has_live_members', side_effect=subprocess.TimeoutExpired(
                 'SECRET_PROBE_ARGV', 2)) as probe, \
             contextlib.redirect_stdout(output):
            with self.assertRaises(MODULE.Failure) as caught:
                runner.command(['owned-fixture'], 26.1, capture=True)
        self.assertEqual(caught.exception.code, 124)
        self.assertTrue(runner.process_cleanup_failed)
        process.wait.assert_called_once_with(timeout=2)
        process.communicate.assert_called_once_with(timeout=26.1)
        self.assertEqual(kill.call_count, 2)
        probe.assert_called_once_with(5246)
        popen.assert_called_once_with(['owned-fixture'], start_new_session=True,
            stdout=subprocess.PIPE, text=True)
        events = [json.loads(line.removeprefix('DIAGNOSTIC: '))
            for line in output.getvalue().splitlines() if line.startswith('DIAGNOSTIC: ')]
        self.assertEqual(events, [{'operation': 'commandCleanup', 'ownedPgid': 5246,
            'errorType': 'PermissionError', 'errno': 1}])
        self.assertNotIn('SECRET_', output.getvalue())


if __name__ == '__main__':
    unittest.main()
