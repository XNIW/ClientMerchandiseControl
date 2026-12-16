#!/usr/bin/env python3
"""Run the full app-shell fixture on an owned Simulator, without VM discovery."""

import argparse
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import signal
import stat
import tempfile
import time


JOURNAL = runpy.run_path(str(Path(__file__).with_name('run-address-journal-ios.py')))
Failure = JOURNAL['Failure']
OwnerFailure = JOURNAL['IOS'].Failure
PACKAGE = JOURNAL['ANDROID'].PACKAGE
TARGET = 'integration_test/app_shell_smoke_native_ios_test.dart'
API_VERSION = 'app-shell-smoke-native-ios.v1'
CHECKS = frozenset({
    'coldLaunch', 'navigation', 'backAndTabState', 'lightDark', 'textScale200',
    'portraitLandscape', 'semantics', 'developmentNetworkingDisabled',
    'noFakeCommercialData', 'processAlive',
})


def read_receipt(path, container):
    resolved = path.resolve(strict=True)
    if resolved != path or container not in resolved.parents:
        raise ValueError('ricevuta fuori dal container proprio')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, 'rb') as raw:
        details = os.fstat(raw.fileno())
        if not stat.S_ISREG(details.st_mode) or not 0 < details.st_size <= 4096:
            raise ValueError('ricevuta non regolare o oltre il limite')
        data = raw.read(4097)
        if len(data) != details.st_size:
            raise ValueError('ricevuta cambiata durante la lettura')
        return json.loads(data)


def validate_receipt(receipt, phase, run_id, process_id):
    identity = dict(apiVersion=API_VERSION, phase=phase, runId=run_id,
                    processId=process_id)
    if (not isinstance(receipt, dict) or type(receipt.get('processId')) is not int or
            any(receipt.get(key) != value for key, value in identity.items())):
        raise ValueError('identità della ricevuta nativa non valida')
    if phase == 'engine' and receipt == dict(identity, status='PASS'):
        return receipt
    checks = receipt.get('checks')
    gate = receipt.get('gateMask')
    if (phase == 'terminal' and type(gate) is int and gate == 0 and
            isinstance(checks, dict) and checks.keys() == CHECKS and
            all(value == 'PASS' for value in checks.values()) and
            receipt == dict(identity, status='PASS', gateMask=0, checks=checks)):
        return receipt
    if (phase == 'terminal' and type(gate) is int and 0 < gate <= 31 and
            receipt == dict(identity, status='FAIL', gateMask=gate)):
        raise Failure('smoke-terminal', 1, f'fixture nativa FAIL (gateMask={gate})')
    raise ValueError('ricevuta nativa incompleta o non qualificata')


class IosShellSmokeFileRunner(JOURNAL['IosJournalRunner']):
    fixture_name = 'smoke'

    def __init__(self, repository, owner_receipt, expected_device):
        super().__init__(repository, owner_receipt, expected_device)
        self.output = self.repository / 'build/task054/ios-shell-smoke'
        self.deadline = None
        self.logs = ()

    def command(self, arguments, timeout, **kwargs):
        if self.deadline is not None:
            remaining = self.deadline - time.monotonic()
            if remaining <= 0:
                raise Failure(self.phase, 124, 'budget globale smoke esaurito')
            timeout = min(timeout, remaining)
        return super().command(arguments, timeout, **kwargs)

    def await_receipt(self, phase, process_id, timeout):
        self.phase = 'smoke-' + phase
        path = self.data / 'Library' / 'Application Support' / (
            'task054-ios-smoke-' + self.run_id) / (phase + '.json')
        started = self.phase_started_at if phase == 'engine' and self.install_admission else time.monotonic()
        deadline = min(self.deadline, started + timeout)
        while time.monotonic() < deadline:
            self.attest_pid(process_id)
            try:
                receipt = read_receipt(path, self.data)
            except FileNotFoundError:
                time.sleep(min(0.25, max(0, deadline - time.monotonic())))
                continue
            validated = validate_receipt(receipt, phase, self.run_id, process_id)
            self.attest_pid(process_id)
            return validated
        raise Failure(self.phase, 124, 'ricevuta nativa mancante entro il budget')

    def execute(self):
        self.deadline = time.monotonic() + 900
        self.phase = 'smoke-owner'
        self.check_owner()
        _, self.revision = self.command(['git', 'rev-parse', 'HEAD'], 15)
        if not re.fullmatch(r'[0-9a-f]{40}', self.revision):
            raise Failure(self.phase, 2, 'revision non verificabile')
        self.output.mkdir(parents=True, mode=0o700)
        self.owns_output = True
        self.private = Path(tempfile.mkdtemp(prefix='cmc-ios-smoke-',
                                            dir=self.environment.get('RUNNER_TEMP')))
        self.phase = 'smoke-build'
        admission = [JOURNAL['INSTALL_ADMISSION_DEFINE']] if self.install_admission else []
        self.command(['flutter', 'build', 'ios', '--simulator', '--debug', '--no-pub',
            '--target=' + TARGET, '--dart-define=CMC_NATIVE_SMOKE_RUN_ID=' + self.run_id, *admission], 600)
        app = self.repository / 'build/ios/iphonesimulator/Runner.app'
        self.phase = 'smoke-install'
        self.check_owner()
        self.require_fixture_absent()
        self.simctl(['install', self.serial, str(app)], 60)
        identity = self.identity()
        if identity['bundle_sha256'] != JOURNAL['bundle_digest'](app):
            raise Failure(self.phase, 1, 'bundle installato diverso dalla build smoke')
        self.results['app_identity'] = identity
        process_id, self.logs = self.launch('app')
        self.admit_installed_fixture('app', process_id)
        self.results['engine'] = self.await_receipt('engine', process_id, 30)
        self.results['terminal'] = self.await_receipt('terminal', process_id, 150)
        if self.identity() != identity:
            raise Failure(self.phase, 1, 'bundle/container variati durante smoke')
        self.phase = 'smoke-terminate'
        self.terminate_fixture(process_id)
        self.results['app_process_terminated'] = 'PASS'
        self.phase = 'smoke-uninstall'
        self.simctl(['uninstall', self.serial, PACKAGE])
        self.require_fixture_absent()
        self.results['package_removed'] = 'PASS'

    def run(self):
        code, failed_phase, reason = 0, None, None
        try:
            self.execute()
        except (Failure, OwnerFailure, OSError, ValueError, KeyError) as error:
            code = error.code if isinstance(error, (Failure, OwnerFailure)) else 1
            failed_phase = self.phase
            reason = str(error) if isinstance(error, (Failure, OwnerFailure)) else type(error).__name__
            print(f'FAIL: {failed_phase}: {reason}', flush=True)
        finally:
            try:
                if self.logs:
                    self.log_metadata(self.logs)
            except OSError:
                self.diagnostics['log_metadata'] = 'unavailable'
            try:
                if self.private is not None:
                    shutil.rmtree(self.private)
            except OSError:
                self.private_cleanup_failed = True
            if self.cleanup_failed and self.owner.record is not None:
                self.owner.process_cleanup_failed = True
                try:
                    self.owner.persist()
                except OSError:
                    print('FAIL: custodia cleanup non persistita', flush=True)
        if not code and (self.cleanup_failed or self.private_cleanup_failed):
            code, failed_phase = 1, 'smoke-cleanup'
        if self.owns_output:
            with (self.output / 'runner.json').open('x') as output:
                json.dump(dict(schemaVersion=1, revision=self.revision, device=self.serial,
                    transport='owned_app_support_terminal_sdk', exit_code=code,
                    failed_phase=failed_phase, failure_reason=reason,
                    host_process_cleanup='FAIL' if self.cleanup_failed else 'PASS',
                    private_log_cleanup='FAIL' if self.private_cleanup_failed else 'PASS',
                    simulator_cleanup='NOT_RUN', results=self.results,
                    diagnostics=self.diagnostics), output, indent=2)
                output.write('\n')
        if not code:
            print('PASS: native iOS shell smoke (owned terminal file)', flush=True)
        return code


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--device', required=True)
    parser.add_argument('--owner-receipt', required=True)
    options = parser.parse_args()
    if not JOURNAL['IOS'].UUID.fullmatch(options.device):
        parser.error('UUID iOS non valido')
    for signum in (signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, JOURNAL['ANDROID'].OWNED.interrupted)
    runner = IosShellSmokeFileRunner(Path(__file__).resolve().parent.parent,
                                    options.owner_receipt, options.device)
    raise SystemExit(runner.run())
