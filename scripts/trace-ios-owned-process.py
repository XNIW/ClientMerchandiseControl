#!/usr/bin/env python3
"""Misure monotonic del trasporto esistente, senza nuovi timeout o segnali.

L'osservazione poll al timeout può effettuare il reap del leader già uscito;
questo limite è esplicito nella trace. Non stampa argv o output dei comandi.
"""
import contextlib
import datetime
import errno
import hashlib
import json
import marshal
import math
import os
import re
import runpy
import selectors
import signal
from pathlib import Path
import subprocess
import sys
import time
import threading
import types


_TIMEOUT_METHODS = ('communicate', '_communicate', '_check_timeout', 'wait', '_wait')
_PROFILE = runpy.run_path(str(Path(__file__).with_name('ios-owned-simulator-profile.py')))
# Exact types: an owner Failure or another custom cancellation must propagate.
_DIAGNOSTIC_ERRORS = frozenset((OSError, FileNotFoundError, PermissionError,
    IsADirectoryError, NotADirectoryError, InterruptedError, ValueError, TypeError,
    AttributeError, OverflowError, RuntimeError, RecursionError, MemoryError,
    UnicodeError, UnicodeEncodeError, UnicodeDecodeError))


def timeout_runtime(original_popen):
    """Pin osservati, non qualifica offline; nessun comando o output arbitrario."""
    version = tuple(sys.version_info)
    if (len(version) != 5 or any(type(version[i]) is not int or not 0 <= version[i] <= 10000
                               for i in (0, 1, 2, 4)) or
            version[3] not in ('alpha', 'beta', 'candidate', 'final')):
        raise ValueError('runtime shape')
    with open(subprocess.__file__, 'rb') as source:
        module_bytes = source.read(256 * 1024 + 1)
    if len(module_bytes) > 256 * 1024:
        raise ValueError('source cap')
    used, originals, methods = len(module_bytes), [], []
    for name in _TIMEOUT_METHODS:
        method = getattr(original_popen, name, None)
        code = getattr(method, '__code__', None)
        if code is None:
            methods.append({'method_id': name, 'present': False})
            continue
        if type(code) is not types.CodeType:
            raise ValueError('code shape')
        encoded = marshal.dumps(code)
        used += len(encoded)
        if len(encoded) > 256 * 1024 or used > 1024 * 1024:
            raise ValueError('code cap')
        digest = hashlib.sha256(encoded).hexdigest()
        originals.append((code, name, digest))
        methods.append({'method_id': name, 'present': True, 'code_sha256': digest})
    executable = sys.executable
    if type(executable) is not str or len(executable) > 4096:
        raise ValueError('executable shape')
    normalized = os.path.normpath(executable)
    approved = normalized.startswith(('/usr/', '/bin/', '/opt/homebrew/',
        '/opt/hostedtoolcache/', '/Library/Frameworks/Python.framework/', '/Library/Developer/'))
    if approved and re.fullmatch(r'/[A-Za-z0-9_./+\-]{1,255}', normalized):
        executable_pin = {'kind': 'system_path', 'path': normalized}
    else:
        executable_pin = {'kind': 'path_digest',
                          'sha256': hashlib.sha256(executable.encode()).hexdigest()}
    clock = time.get_clock_info('monotonic')
    if (type(clock.resolution) not in (int, float) or not math.isfinite(clock.resolution) or
            not 0 < clock.resolution <= 1 or type(clock.monotonic) is not bool or
            type(clock.adjustable) is not bool):
        raise ValueError('clock shape')
    implementation = {'mach_absolute_time()': 'mach_absolute_time',
        'clock_gettime(CLOCK_MONOTONIC)': 'clock_gettime_monotonic',
        'clock_gettime(CLOCK_MONOTONIC_RAW)': 'clock_gettime_monotonic_raw',
        'QueryPerformanceCounter()': 'query_performance_counter'}.get(clock.implementation, 'other')
    metadata = {'schema_version': 1, 'collection_status': 'PASS', 'qualification': 'UNKNOWN',
        'implementation': 'cpython' if sys.implementation.name == 'cpython' else 'other',
        'version': list(version), 'executable': executable_pin,
        'module_sha256': hashlib.sha256(module_bytes).hexdigest(), 'methods': methods,
        'clock': {'implementation': implementation, 'monotonic': clock.monotonic,
                  'adjustable': clock.adjustable, 'resolution_seconds': clock.resolution}}
    if len(json.dumps(metadata, allow_nan=False).encode()) > 4096:
        raise ValueError('runtime payload cap')
    return metadata, tuple(originals)


def timeout_coordinates(error, originals, ignored):
    """Solo coordinate originali; i due wrapper locali si attraversano senza export."""
    def blocked(reason):
        return {'status': 'BLOCKED', 'reason': reason, 'classification': 'UNKNOWN',
                'coordinates': []}

    if not originals:
        return blocked('runtimeUnavailable')
    if type(originals) is not tuple or len(originals) > 5 or type(ignored) is not tuple or len(ignored) > 2:
        return blocked('invalidPins')
    for item in originals:
        if (type(item) is not tuple or len(item) != 3 or type(item[0]) is not types.CodeType or
                item[1] not in _TIMEOUT_METHODS or type(item[2]) is not str or
                re.fullmatch(r'[0-9a-f]{64}', item[2]) is None):
            return blocked('invalidPins')
    if any(type(code) is not types.CodeType for code in ignored):
        return blocked('invalidPins')
    coordinates = []
    cursor = error.__traceback__
    try:
        for _ in range(16):
            if cursor is None:
                break
            if type(cursor) is not types.TracebackType:
                return blocked('foreignFrame')
            code = cursor.tb_frame.f_code
            original = next((item for item in originals if code is item[0]), None)
            if original is not None:
                if len(coordinates) == 5:
                    return blocked('coordinateCap')
                if (type(cursor.tb_lasti) is not int or not 0 <= cursor.tb_lasti <= 2147483647 or
                        type(cursor.tb_lineno) is not int or not 0 < cursor.tb_lineno <= 2147483647):
                    return blocked('invalidCoordinate')
                coordinates.append({'method_id': original[1], 'code_sha256': original[2],
                    'instruction_offset': cursor.tb_lasti, 'line': cursor.tb_lineno})
            elif not any(code is wrapper for wrapper in ignored):
                return blocked('foreignFrame')
            cursor = cursor.tb_next
        if cursor is not None:
            return blocked('frameCap')
    finally:
        del cursor
    if not coordinates:
        return blocked('noOriginalFrame')
    result = {'status': 'PASS', 'classification': 'UNKNOWN', 'coordinates': coordinates}
    if len(json.dumps(result, allow_nan=False).encode()) > 2048:
        return blocked('payloadCap')
    return result


def operation(arguments):
    if not isinstance(arguments, (list, tuple)):
        return 'subprocess'
    if arguments[:2] == ['xcrun', 'simctl'] and len(arguments) > 2:
        action = arguments[2]
        return 'simctl-' + action if action in (
            'help', 'list', 'create', 'boot', 'bootstatus', 'shutdown', 'delete',
            'listapps', 'install', 'launch', 'terminate', 'get_app_container', 'spawn', 'getenv') else 'simctl'
    return {'ps': 'ps-probe', 'open': 'simulator-open', 'xcode-select': 'developer-path',
            'flutter': 'flutter', 'git': 'revision', 'plutil': 'plist-conversion'}.get(
                arguments[0] if arguments else '', 'subprocess')


def output_metadata(output):
    if output is None:
        return {'bytes': 0, 'json': 'absent'}
    encoded = output.encode() if isinstance(output, str) else output
    result = {'bytes': len(encoded), 'sha256': hashlib.sha256(encoded).hexdigest()}
    try:
        json.loads(encoded)
        result['json'] = 'valid'
    except (ValueError, UnicodeError):
        result['json'] = 'invalid'
    return result


def owned_ps_metadata(output, groups):
    states = {group: [] for group in groups}
    for line in (output or '').splitlines():
        fields = line.split()
        if len(fields) != 2 or not fields[0].isdigit():
            return {'ps_shape': 'invalid', 'owned_groups': []}
        group = int(fields[0])
        if group in states:
            states[group].append(fields[1])
    return {'ps_shape': 'valid', 'owned_groups': [
        {'pgid': group, 'states': rows,
         'state': 'absent' if not rows else
             'zombie_only' if all(row.startswith('Z') for row in rows) else 'live'}
        for group, rows in sorted(states.items())]}


# Opt-in diagnostico del solo comando readiness, non una prova di readiness.
# sample sospende brevemente il target: il run strumentato non è una replica
# temporale neutra né un AB con run su altri worker/immagini.
class ReadinessObservation:
    THREAD_NAME = 'owned-readiness-observer'
    CAP = 65536
    LIFECYCLE_CAP = 2048
    UUID = re.compile(r'^[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$')

    def __init__(self, process, device, timeout, emit, popen, resource_authorize=None):
        self.process, self.device, self.timeout = process, device, timeout
        self.emit, self.popen = emit, popen
        self.resource_authorize = resource_authorize
        self.stop = threading.Event()
        self.started = datetime.datetime.now(datetime.timezone.utc)
        self.thread = threading.Thread(target=self.run, name=self.THREAD_NAME)
        self.thread.daemon = False
        self.failure = None
        self.cleanup_error = None
        self.thread.start()

    @staticmethod
    def error_metadata(error):
        if error is None:
            return None
        category = ('TimeoutExpired' if isinstance(error, subprocess.TimeoutExpired) else
                    'PermissionError' if isinstance(error, PermissionError) else
                    'ProcessLookupError' if isinstance(error, ProcessLookupError) else
                    'OSError' if isinstance(error, OSError) else
                    'SubprocessError' if isinstance(error, subprocess.SubprocessError) else
                    'ValueError' if isinstance(error, ValueError) else 'other')
        number = getattr(error, 'errno', None)
        return {'type': category, 'errno': number if type(number) is int and 0 <= number <= 4095 else None}

    @staticmethod
    def probe_identity(process_id):
        observed = {'pgid': None, 'sid': None, 'errors': {'pgid': None, 'sid': None}}
        for key, reader in (('pgid', os.getpgid), ('sid', os.getsid)):
            try:
                value = reader(process_id)
                observed[key] = value if type(value) is int and 0 < value <= 2147483647 else None
            except OSError as error:
                observed['errors'][key] = ReadinessObservation.error_metadata(error)
        return observed

    def emit_probe(self, event, probe_operation, **metadata):
        payload = dict(schema_version=1, operation=probe_operation, **metadata)
        if len(json.dumps(payload).encode()) > self.LIFECYCLE_CAP:
            payload = dict(schema_version=1, operation=probe_operation,
                           diagnostic_status='BLOCKED', reason='lifecycleByteCap')
        self.emit(event, **payload)

    def capture(self, arguments, seconds):
        """Un solo comando proprio, output bounded in RAM e reap anche su cancel."""
        if self.stop.is_set():
            return {'status': 'NOT_RUN', 'reason': 'gateCompleted'}, b'', b''
        probe_operation = {'/bin/ps': 'observer-state', '/usr/bin/sample': 'observer-stack',
                           '/usr/bin/log': 'observer-logs'}.get(
            arguments[0] if isinstance(arguments, (list, tuple)) and arguments and
                isinstance(arguments[0], str) else '', 'subprocess')
        spawn_started = time.monotonic_ns()
        try:
            child = self.popen(arguments, start_new_session=True, stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE)
        except (OSError, subprocess.SubprocessError, ValueError) as error:
            self.emit_probe('readiness-probe-spawn-error', probe_operation,
                pid=None, requested_pgid=None, requested_sid=None, observed_spawn_pgid=None,
                observed_spawn_sid=None, error=self.error_metadata(error),
                spawn_started_ns=spawn_started, spawn_finished_ns=time.monotonic_ns())
            raise
        spawn_finished = time.monotonic_ns()
        result, output, errors = {'status': 'PASS'}, bytearray(), bytearray()
        # Budget reader invariato, successivo a Popen; lo spawn ha span separato.
        deadline = time.monotonic() + seconds
        capture_started = time.monotonic_ns()
        observed = self.probe_identity(child.pid)
        process_id = child.pid if type(child.pid) is int and 0 < child.pid <= 2147483647 else None
        identity = {'pid': process_id, 'requested_pgid': process_id, 'requested_sid': process_id,
                    'observed_spawn_pgid': observed['pgid'], 'observed_spawn_sid': observed['sid'],
                    'spawn_identity_errors': observed['errors']}
        before_signal_identity = None
        phases = {'spawn_started': spawn_started, 'spawn_finished': spawn_finished,
                  'capture_started': capture_started, 'spawn_observed': time.monotonic_ns(),
                  'pre_cleanup': None, 'pre_signal_identity_started': None,
                  'pre_signal_identity_finished': None, 'cleanup_error': None, 'post_error_wait': None,
                  'cleanup_finished': None}
        capture_error = cleanup_error = None
        failed_error, failed_operation = None, None
        cleanup_operation = 'not-started'
        after_error = {'attempted': False, 'timeout_seconds': .25, 'reaped': False,
                       'exit_code': None, 'error': None}
        try:
            with selectors.DefaultSelector() as selected:
                selected.register(child.stdout, selectors.EVENT_READ, output)
                selected.register(child.stderr, selectors.EVENT_READ, errors)
                while selected.get_map():
                    if self.stop.is_set() or time.monotonic() >= deadline:
                        result = {'status': 'NOT_RUN' if self.stop.is_set() else 'BLOCKED',
                                  'reason': 'gateCompleted' if self.stop.is_set() else 'observerBudget'}
                        break
                    for key, _ in selected.select(min(.05, max(0, deadline - time.monotonic()))):
                        data = os.read(key.fileobj.fileno(), 4096)
                        if not data:
                            selected.unregister(key.fileobj)
                        elif len(output) + len(errors) + len(data) > self.CAP:
                            result = {'status': 'BLOCKED', 'reason': 'byteCap'}
                            break
                        else:
                            key.data.extend(data)
                    if result['status'] != 'PASS':
                        break
        except (OSError, subprocess.SubprocessError, ValueError) as error:
            capture_error = error
            raise
        finally:
            phases['pre_cleanup'] = time.monotonic_ns()
            capture_metadata = {'status': 'BLOCKED' if capture_error is not None else result['status'],
                'reason': 'observerReadError' if capture_error is not None else result.get('reason'),
                'error': self.error_metadata(capture_error)}
            # Segnali solo al gruppo creato da questo observer, mai al target.
            # Anche un leader già terminato può avere discendenti nel gruppo.
            try:
                # EOF non equivale a processo gia uscito. Consentire l'exit
                # naturale bounded prima di segnalare un normale successo.
                if result['status'] == 'PASS':
                    try:
                        cleanup_operation = 'natural-wait'
                        child.wait(timeout=.5)
                    except subprocess.TimeoutExpired:
                        pass
                cleanup_operation = 'leader-poll'
                if child.poll() is None:
                    phases['pre_signal_identity_started'] = time.monotonic_ns()
                    before_signal_identity = self.probe_identity(child.pid)
                    phases['pre_signal_identity_finished'] = time.monotonic_ns()
                    try:
                        cleanup_operation = 'signal-term'
                        os.killpg(child.pid, signal.SIGTERM)
                    except ProcessLookupError:
                        pass
                    except PermissionError as error:
                        if error.errno != errno.EPERM:
                            raise
                        failed_error, failed_operation = error, cleanup_operation
                        phases['cleanup_error'] = time.monotonic_ns()
                        after_error['attempted'] = True
                        try:
                            code = child.wait(timeout=.25)
                            after_error['reaped'] = True
                            after_error['exit_code'] = code if type(code) is int and -255 <= code <= 255 else None
                        except (OSError, subprocess.SubprocessError) as wait_error:
                            after_error['error'] = self.error_metadata(wait_error)
                        finally:
                            phases['post_error_wait'] = time.monotonic_ns()
                        # Reap del leader non qualifica il gruppo né cancella EPERM.
                        # Nessun altro segnale/probe dopo il rifiuto del primo TERM.
                        raise
                    try:
                        cleanup_operation = 'term-wait'
                        child.wait(timeout=.25)
                    except subprocess.TimeoutExpired:
                        try:
                            cleanup_operation = 'signal-kill'
                            os.killpg(child.pid, signal.SIGKILL)
                        except ProcessLookupError:
                            pass
                        cleanup_operation = 'kill-wait'
                        child.wait(timeout=.5)
                # Il leader reaped non prova assenza di figli nel suo gruppo.
                group_absent = False
                try:
                    cleanup_operation = 'group-final-kill'
                    os.killpg(child.pid, signal.SIGKILL)
                except ProcessLookupError as error:
                    group_absent = error.errno == errno.ESRCH
                cleanup_operation = 'leader-final-wait'
                child.wait(timeout=.5)
                # ESRCH prova assenza dell'intero gruppo; il wait resta obbligatorio.
                # Negli altri casi ps verifica ancora il solo gruppo proprio.
                if not group_absent:
                    cleanup_operation = 'group-probe-spawn'
                    probe = self.popen(['/bin/ps', '-g', str(child.pid), '-o', 'pgid=,stat='],
                                       start_new_session=True, stdout=subprocess.PIPE,
                                       stderr=subprocess.PIPE)
                    try:
                        cleanup_operation = 'group-probe-communicate'
                        states, probe_errors = probe.communicate(timeout=.5)
                        cleanup_operation = 'group-probe-validate'
                        fields = [line.split() for line in states.splitlines()]
                        if (len(states) > self.CAP or probe_errors or probe.returncode not in (0, 1) or any(
                                len(row) != 2 or not row[0].isdigit() or int(row[0]) != child.pid or
                                not row[1].startswith(b'Z') for row in fields)):
                            raise OSError(errno.EBUSY, 'owned observer group not quiescent')
                    except (OSError, subprocess.SubprocessError) as error:
                        # Il finally esegue altre operazioni: ricordare la fase
                        # solo finché si propaga questo stesso oggetto errore.
                        failed_error, failed_operation = error, cleanup_operation
                        raise
                    finally:
                        # ps non deve lasciare un leader irrisolto su timeout.
                        cleanup_operation = 'group-probe-poll'
                        if probe.poll() is None:
                            try:
                                cleanup_operation = 'group-probe-kill'
                                os.killpg(probe.pid, signal.SIGKILL)
                            except ProcessLookupError:
                                pass
                            cleanup_operation = 'group-probe-wait'
                            probe.wait(timeout=.5)
                        cleanup_operation = 'group-probe-close'
                        probe.stdout.close()
                        probe.stderr.close()
            except (OSError, subprocess.SubprocessError) as error:
                cleanup_error = error
                if failed_error is not error:
                    failed_error, failed_operation = error, cleanup_operation
                phases['cleanup_error'] = phases['cleanup_error'] or time.monotonic_ns()
                self.cleanup_error = error
                raise
            finally:
                try:
                    cleanup_operation = 'child-stdout-close'
                    child.stdout.close()
                    cleanup_operation = 'child-stderr-close'
                    child.stderr.close()
                except (OSError, subprocess.SubprocessError) as error:
                    # Conservare la propagazione/flag V1, descrivendo il nuovo
                    # errore se il close esterno sostituisce quello del try.
                    cleanup_error = error
                    if failed_error is not error:
                        failed_error, failed_operation = error, cleanup_operation
                    phases['cleanup_error'] = time.monotonic_ns()
                    raise
                finally:
                    # Una sola ricevuta bounded: mai argv/output/messaggi/stack.
                    # Descrive il try di cleanup; non certifica cleanup globale.
                    phases['cleanup_finished'] = time.monotonic_ns()
                    self.emit_probe('readiness-probe-lifecycle', probe_operation, **identity,
                        capture=capture_metadata, cleanup={'last_operation': cleanup_operation,
                            'failed_operation': failed_operation,
                            'error': self.error_metadata(cleanup_error), 'post_error_wait': after_error,
                            'pre_signal_identity': before_signal_identity},
                        phase_ns=phases, duration_ns={
                            'spawn': spawn_finished - spawn_started,
                            'capture': phases['pre_cleanup'] - capture_started,
                            'cleanup': phases['cleanup_finished'] - phases['pre_cleanup']})
        result['exitCode'] = child.returncode
        result['bytes'] = len(output) + len(errors)
        private = bytes(output) + bytes(errors)
        result['permissionRefused'] = any(token in private.lower() for token in (
            b'operation not permitted', b'permission denied', b'not authorized',
            b'you do not have permission', b'permission to sample'))
        if child.returncode and result['status'] == 'PASS':
            result['status'] = 'BLOCKED'
            result['reason'] = 'observerExit'
        return result, bytes(output), bytes(errors)

    def state(self):
        result, output, _ = self.capture(
            ['/bin/ps', '-p', str(self.process.pid), '-o', 'pid=,ppid=,pgid=,uid=,stat=,lstart='], 1)
        fields = output.decode('utf-8', errors='replace').split()
        expected = [self.process.pid, os.getpid(), self.process.pid, os.geteuid()]
        if (result['status'] != 'PASS' or len(fields) != 10 or
                not all(value.isdigit() for value in fields[:4]) or
                [int(value) for value in fields[:4]] != expected or
                not re.fullmatch(r'[A-Za-z+<>]{1,12}', fields[4])):
            return result, None
        try:
            datetime.datetime.strptime(' '.join(fields[5:]), '%a %b %d %H:%M:%S %Y')
        except ValueError:
            return result, None
        return result, {'pid': expected[0], 'ppid': expected[1], 'pgid': expected[2],
                        'uidMatches': True, 'state': fields[4],
                        'startIdentitySha256': hashlib.sha256(' '.join(fields[5:]).encode()).hexdigest()}

    @staticmethod
    def frames(output, pid):
        text = output.decode('utf-8', errors='replace')
        if not re.search(r'^Process:\s+(?:xcrun|simctl) \[' + str(pid) + r'\]\s*$', text, re.M):
            return {'qualified': False, 'frames': []}
        frames = []
        for line in text.splitlines():
            matched = re.match(r'^[ |+!:]*\d+\s+(.+?) \(in ([A-Za-z0-9_.+-]+)\)', line)
            if not matched:
                continue
            symbol, image = matched.groups()
            if (not re.fullmatch(r'(?:simctl|CoreSimulator|CoreFoundation|Foundation|dyld|SimulatorKit|'
                                 r'lib(?:system_[A-Za-z0-9_]+|dispatch|xpc|objc\.A)\.dylib)', image) or
                    not re.fullmatch(r'(?:[-+]\[[A-Za-z_][A-Za-z0-9_ :]{0,158}\]|'
                                     r'[A-Za-z_][A-Za-z0-9_.$:<>]{0,159})', symbol)):
                continue
            entry = {'image': image, 'symbol': symbol}
            if entry not in frames and len(frames) < 48:
                frames.append(entry)
        return {'qualified': True, 'frames': frames, 'limit': 48}

    @classmethod
    def logs(cls, output, device):
        rows, rejected = [], 0
        tokens = ('launchctl', 'launchd', 'spawn', 'boot', 'booted', 'connection',
                  'error', 'timeout', 'failed', 'simdevice', 'coresimulatorservice',
                  'mach', 'port', 'bootstrap', 'unavailable', 'busy')
        for line in output.splitlines():
            try:
                value = json.loads(line)
                if not isinstance(value, dict):
                    raise ValueError('non-object log row')
            except (ValueError, UnicodeError):
                rejected += 1
                continue
            message, subsystem = value.get('eventMessage'), value.get('subsystem')
            if (not isinstance(message, str) or device.lower() not in message.lower() or
                    not isinstance(subsystem, str) or not re.fullmatch(
                        r'com\.apple\.CoreSimulator(?:\.[A-Za-z0-9_.-]{1,80})?', subsystem)):
                rejected += 1
                continue
            if len(rows) >= 64:
                continue
            row = {'subsystem': subsystem, 'uuidMatches': True,
                   'messageBytes': len(message.encode()),
                   'messageSha256': hashlib.sha256(message.encode()).hexdigest(),
                   'tokens': [token for token in tokens if re.search(
                       r'\b' + token + r'\b', message, re.I)]}
            timestamp = value.get('timestamp')
            if isinstance(timestamp, str) and re.fullmatch(r'[0-9T:.+ Z-]{10,40}', timestamp):
                row['timestamp'] = timestamp
            # category e messageType non vengono copiati senza allowlist.
            if value.get('messageType') in ('Default', 'Info', 'Debug', 'Error', 'Fault'):
                row['messageType'] = value['messageType']
            rows.append(row)
        return {'rows': rows, 'rejected': rejected, 'rowLimit': 64}

    def coresimulator_logs(self, live=False):
        if live:
            # Finestra live nominale, diversa dallo storico show. Il timeout
            # interno non garantisce startup/flush/cleanup entro capture3s.
            predicate = ('subsystem BEGINSWITH "com.apple.CoreSimulator" AND '
                         'eventMessage CONTAINS[c] "' + self.device + '"')
            meta, logs, _ = self.capture(
                ['/usr/bin/log', 'stream', '--style', 'ndjson', '--predicate', predicate,
                 '--level', 'debug', '--timeout', '1'], 3)
            safe = self.logs(logs, self.device) if (
                meta['status'] == 'PASS' and not meta.get('permissionRefused')) else None
            self.emit('readiness-owned-coresimulator', probe=meta, logs=safe,
                      queryMode='live', nominalWindowSeconds=1)
            return meta
        end = datetime.datetime.now(datetime.timezone.utc)
        predicate = ('subsystem BEGINSWITH "com.apple.CoreSimulator" AND '
                     'eventMessage CONTAINS[c] "' + self.device + '"')
        meta, logs, _ = self.capture(
            ['/usr/bin/log', 'show', '--style', 'ndjson', '--predicate', predicate,
             '--start', self.started.strftime('%Y-%m-%d %H:%M:%S%z'),
             '--end', end.strftime('%Y-%m-%d %H:%M:%S%z'), '--info', '--debug', '--no-pager'], 3)
        self.emit('readiness-owned-coresimulator', probe=meta,
                  logs=self.logs(logs, self.device) if meta['status'] == 'PASS' else None)
        return meta

    def run(self):
        try:
            # Un milestone diagnostico al primo terzo del budget del comando esistente:
            # nessun ritardo/retry della readiness. Diciotto secondi riservati alle
            # probe+reap; se il gate torna prima, nessun comando osservativo.
            if self.timeout < 28 or self.stop.wait(self.timeout / 3):
                self.emit('readiness-observation-skipped', reason='gateCompletedOrShortBudget')
                return
            resource_authorize = getattr(self, 'resource_authorize', None)
            resource_first = resource_authorize is not None
            if resource_first:
                # Solo evidenza UUID correlata: nessuna identità HOST/guest o
                # risposta specifica è deducibile da token o assenza di log.
                if self.stop.is_set() or self.process.returncode is not None:
                    self.emit('readiness-observation-skipped', reason='gateCompleted')
                    return
                try:
                    authorized = callable(resource_authorize) and resource_authorize() is True
                except Exception:
                    self.emit('readiness-resource-authorization', status='NOT_RUN', reason='callbackError')
                    return
                if not authorized:
                    self.emit('readiness-resource-authorization', status='NOT_RUN', reason='ownershipChanged')
                    return
                if self.stop.is_set() or self.process.returncode is not None:
                    self.emit('readiness-observation-skipped', reason='gateCompleted')
                    return
                self.emit('readiness-resource-authorization', status='PASS', scope='ownedUUID')
                meta = self.coresimulator_logs(live=True)
                if (meta['status'] != 'PASS' or meta.get('permissionRefused') or
                        self.stop.is_set() or self.process.returncode is not None):
                    return
            before_meta, before = self.state()
            self.emit('readiness-owned-state', phase='before', probe=before_meta, state=before)
            if before is None or self.stop.is_set() or self.process.returncode is not None:
                return
            sample_meta, sample, _ = self.capture(
                ['/usr/bin/sample', str(self.process.pid), '1', '10', '-file', '/dev/stdout'], 3)
            if sample_meta['status'] != 'PASS' or sample_meta.get('permissionRefused'):
                self.emit('readiness-owned-stack', probe=sample_meta, identityStable=False,
                          sample={'qualified': False, 'frames': []})
                return  # Nessuna alternativa o altra probe dopo un rifiuto privacy.
            after_meta, after = self.state()
            stable = bool(after and after['startIdentitySha256'] == before['startIdentitySha256'])
            self.emit('readiness-owned-state', phase='after', probe=after_meta, state=after)
            self.emit('readiness-owned-stack', probe=sample_meta, identityStable=stable,
                      sample=self.frames(sample, self.process.pid) if stable and
                      sample_meta['status'] == 'PASS' else {'qualified': False, 'frames': []})
            if not stable or self.stop.is_set() or self.process.returncode is not None:
                return
            if not resource_first:
                self.coresimulator_logs()
        except (OSError, subprocess.SubprocessError, ValueError) as error:
            self.failure = error
            self.emit('readiness-observation-error', error_type=type(error).__name__,
                      errno=error.errno if isinstance(error, OSError) else None)

    def close(self):
        self.stop.set()
        self.thread.join(timeout=2.5)
        if self.thread.is_alive():
            raise OSError(errno.ETIMEDOUT, 'owned observer cleanup unresolved')
        if self.cleanup_error is not None:
            # La raccolta può essere BLOCKED; reap non verificato resta errore.
            raise OSError(errno.ETIMEDOUT, 'owned observer process reap unresolved')
        self.emit('readiness-observation-end', observerQuiescent=True)


def readiness_owner(record, arguments):
    """Rifiuta prima di qualsiasi probe UUID/context che non siano propri."""
    if not isinstance(record, dict):
        return None
    device, nonce = record.get('device'), record.get('nonce')
    context = {key: os.environ.get(key) for key in (
        'GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT', 'GITHUB_JOB', 'GITHUB_SHA')}
    if (not isinstance(device, str) or not ReadinessObservation.UUID.fullmatch(device) or
            not isinstance(nonce, str) or not re.fullmatch(r'[0-9a-f]{32}', nonce) or
            arguments != ['xcrun', 'simctl', 'spawn', device, 'launchctl', 'managerpid'] or
            record.get('name') != 'CMC-Task054-Owned-' + nonce or
            record.get('readinessMethod') != 'owned-descriptor-launchd' or
            not _PROFILE['descriptor_profile_matches'](record) or
            not isinstance(record.get('runtime'), str) or not re.fullmatch(
                r'com\.apple\.CoreSimulator\.SimRuntime\.iOS-26-[0-9]+(?:-[0-9]+)?', record['runtime']) or
            record.get('creationStarted') is not True or record.get('bootstatusCompleted') is not True or
            record.get('cleanup') != 'NOT_RUN' or record.get('processCleanupFailed') or
            record.get('ownerContext') != context or any(not value for value in context.values())):
        return None
    return device


class BootstatusObservation(ReadinessObservation):
    """Stesse probe bounded; autorizzazione bootstrap ricontrollata prima di ogni probe."""
    THREAD_NAME = 'owned-bootstatus-observer'

    def __init__(self, process, device, timeout, emit, popen, authorize):
        self.authorize = authorize
        super().__init__(process, device, timeout, emit, popen)

    def capture(self, arguments, seconds):
        if not self.authorize():
            self.emit('readiness-observation-skipped', reason='ownershipChanged')
            return {'status': 'NOT_RUN', 'reason': 'ownershipChanged'}, b'', b''
        return super().capture(arguments, seconds)


def bootstatus_owner(record, arguments):
    """Solo UUID appena creato e verificato; nessun requisito bootstatusCompleted."""
    if not isinstance(record, dict):
        return None
    device, nonce, version = record.get('device'), record.get('nonce'), record.get('runtimeVersion')
    context = {key: os.environ.get(key) for key in (
        'GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT', 'GITHUB_JOB', 'GITHUB_SHA')}
    if (not isinstance(device, str) or not ReadinessObservation.UUID.fullmatch(device) or
            not isinstance(nonce, str) or not re.fullmatch(r'[0-9a-f]{32}', nonce) or
            arguments != ['xcrun', 'simctl', 'bootstatus', device, '-b'] or
            record.get('name') != 'CMC-Task054-Owned-' + nonce or
            record.get('readinessMethod') != 'owned-descriptor-launchd' or
            not _PROFILE['descriptor_profile_matches'](record) or
            not isinstance(version, str) or not re.fullmatch(r'26\.[0-9]+(?:\.[0-9]+)?', version) or
            record.get('runtime') != 'com.apple.CoreSimulator.SimRuntime.iOS-' + version.replace('.', '-') or
            record.get('creationStarted') is not True or
            ('bootstatusCompleted' in record and record['bootstatusCompleted'] is not False) or
            ('ready' in record and record['ready'] is not False) or record.get('cleanup') != 'NOT_RUN' or
            record.get('processCleanupFailed', False) is not False or record.get('ownerContext') != context or
            any(not value for value in context.values())):
        return None
    expected = {key: record[key] for key in (
        'device', 'name', 'nonce', 'runtime', 'deviceType', 'ownerContext')}
    expected.update(kind='owned-created-boot-command.v1', createExitCode=0,
                    inventoryIdentityMatched=True, bootCommandExitCode=0)
    proof = record.get('bootstatusObservationOwnership')
    if (proof != expected or not isinstance(proof, dict) or any(
            type(proof[key]) is not type(value) for key, value in expected.items())):
        return None
    return device


@contextlib.contextmanager
def exclusive_trace_stream(path):
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    transferred = False
    try:
        with os.fdopen(descriptor, 'w', buffering=1) as stream:
            transferred = True
            yield stream
    finally:
        if not transferred:
            try:
                os.close(descriptor)
            except OSError as error:
                if error.errno != errno.EBADF:
                    raise


@contextlib.contextmanager
def trace_processes(destination, readiness_record=None, readiness_cleanup_failed=None,
                    bootstatus_record=None, bootstatus_destination=None):
    path = Path(destination)
    if bootstatus_destination is not None and not callable(bootstatus_record):
        raise ValueError('bootstatus trace senza owner callback')
    if callable(bootstatus_record) and callable(readiness_record) and bootstatus_destination is None:
        raise ValueError('bootstatus e readiness richiedono trace distinte')
    if bootstatus_destination is not None and Path(bootstatus_destination).absolute() == path.absolute():
        raise ValueError('trace bootstatus e readiness non possono coincidere')
    # Nessuna operazione se la trace non è acquisibile esclusivamente.
    original_popen, original_killpg = subprocess.Popen, os.killpg
    origin = time.monotonic_ns()
    trace_error = None
    owned_groups = set()
    readiness_consumed = False
    bootstatus_consumed = False
    group_emitters = {}

    with contextlib.ExitStack() as opened:
        stream = opened.enter_context(exclusive_trace_stream(path))
        boot_stream = stream
        if bootstatus_destination is not None:
            boot_stream = opened.enter_context(exclusive_trace_stream(bootstatus_destination))

        def emitter(target, kind):
            counter = 0
            write_lock = threading.Lock()

            def write(event, **metadata):
                nonlocal counter, trace_error
                with write_lock:
                    counter += 1
                    row = dict(sequence=counter, monotonic_ns=time.monotonic_ns(),
                               elapsed_ns=time.monotonic_ns() - origin, event=event, **metadata)
                    try:
                        target.write(json.dumps(row, sort_keys=True) + '\n')
                    except OSError as error:
                        error.trace_kind = kind
                        trace_error = trace_error or error
            return write

        emit = emitter(stream, 'readiness' if callable(readiness_record) else
                       'bootstatus' if callable(bootstatus_record) else 'process')
        boot_emit = emitter(boot_stream, 'bootstatus') if boot_stream is not stream else emit

        def boot_observation_emit(event, **metadata):
            boot_emit(event.replace('readiness-', 'bootstatus-', 1), **metadata)

        def boot_popen(*args, **kwargs):
            child = original_popen(*args, **kwargs)
            group_emitters[child.pid] = boot_emit
            return child

        class MeasuredPopen(original_popen):
            def __init__(self, arguments, *args, **kwargs):
                self.trace_arguments = arguments
                boot_device = bootstatus_owner(bootstatus_record(), arguments) if (
                    callable(bootstatus_record) and kwargs.get('start_new_session') is True) else None
                self.trace_emit = boot_emit if boot_device is not None else emit
                self.trace_operation = operation(arguments)
                self.trace_owned = kwargs.get('start_new_session') is True
                self.trace_spawn_ns = time.monotonic_ns()
                self.trace_emit('spawn-start', operation=self.trace_operation, owned_session=self.trace_owned)
                popen_started = time.monotonic_ns()
                try:
                    super().__init__(arguments, *args, **kwargs)
                except BaseException as error:
                    popen_completed = time.monotonic_ns()
                    self.trace_emit('spawn-error', operation=self.trace_operation,
                         duration_ns=time.monotonic_ns() - self.trace_spawn_ns,
                         popen_started_ns=popen_started, popen_completed_ns=popen_completed,
                         popen_duration_ns=popen_completed - popen_started,
                         error_type=type(error).__name__)
                    raise
                popen_completed = time.monotonic_ns()
                try:
                    observed_group = os.getpgid(self.pid)
                except OSError:
                    observed_group = None
                if self.trace_owned:
                    owned_groups.add(self.pid)
                    group_emitters[self.pid] = self.trace_emit
                self.trace_emit('spawn-end', **self.identity(),
                     duration_ns=time.monotonic_ns() - self.trace_spawn_ns,
                     popen_started_ns=popen_started, popen_completed_ns=popen_completed,
                     popen_duration_ns=popen_completed - popen_started,
                     returncode_after_spawn=self.returncode, pipe_state=self.pipe_state(),
                     observed_pgid=observed_group,
                     owned_pgid_confirmed=self.trace_owned and observed_group == self.pid)

            def identity(self):
                return dict(operation=self.trace_operation, pid=self.pid,
                            owned_pgid=self.pid if self.trace_owned else None,
                            pid_scope='host_subprocess_leader', guest_pid_observed=False,
                            host_command='xcrun-simctl' if isinstance(self.trace_arguments, (list, tuple)) and
                                tuple(self.trace_arguments[:2]) == ('xcrun', 'simctl') else 'other-host-process')

            def pipe_state(self):
                # Stato dei soli oggetti stream locali: open non prova un holder
                # ereditato, dati disponibili o assenza di EOF nel kernel.
                return {name: 'not_exposed' if getattr(self, name, None) is None else
                        'closed' if getattr(self, name).closed else 'open'
                        for name in ('stdin', 'stdout', 'stderr')}

            def communicate(self, *args, **kwargs):
                nonlocal readiness_consumed, bootstatus_consumed
                observer = None
                observer_emit = emit
                primary = None
                timeout = kwargs.get('timeout', args[1] if len(args) > 1 else None)
                device = readiness_owner(readiness_record(), self.trace_arguments) if (
                    callable(readiness_record) and not readiness_consumed and self.trace_owned) else None
                boot_device = bootstatus_owner(bootstatus_record(), self.trace_arguments) if (
                    callable(bootstatus_record) and not bootstatus_consumed and self.trace_owned) else None
                try:
                    if boot_device is not None and type(timeout) in (int, float) and timeout == 300:
                        try:
                            group = os.getpgid(self.pid)
                        except ProcessLookupError:
                            group = None
                        if group == self.pid:
                            bootstatus_consumed = True
                            boot_emit('bootstatus-observation-start', pid=self.pid,
                                      device_uuid=boot_device, command_budget_seconds=timeout,
                                      trigger_seconds=timeout / 3)
                            observer_emit = boot_observation_emit
                            observer = BootstatusObservation(self, boot_device, timeout,
                                boot_observation_emit, boot_popen,
                                authorize=lambda: bootstatus_owner(
                                    bootstatus_record(), self.trace_arguments) == boot_device)
                    elif device is not None and type(timeout) in (int, float) and 0 < timeout <= 30:
                        try:
                            group = os.getpgid(self.pid)
                        except ProcessLookupError:
                            group = None
                        if group == self.pid:
                            readiness_consumed = True
                            observer = ReadinessObservation(
                                self, device, timeout, emit, original_popen,
                                resource_authorize=lambda: readiness_owner(
                                    readiness_record(), self.trace_arguments) == device)
                    return self.measured_communicate(*args, **kwargs)
                except BaseException as error:
                    primary = error
                    raise
                finally:
                    if observer is not None:
                        try:
                            observer.close()
                        except BaseException as error:
                            observer_emit('readiness-observation-cleanup', status='FAIL',
                                 error_type=type(error).__name__,
                                 errno=error.errno if isinstance(error, OSError) else None,
                                 primary_preserved=primary is not None)
                            if callable(readiness_cleanup_failed):
                                try:
                                    readiness_cleanup_failed()
                                except BaseException as mark_error:
                                    observer_emit('readiness-observation-cleanup-flag', status='FAIL',
                                         error_type=type(mark_error).__name__)
                            if primary is None:
                                raise


            def measured_communicate(self, *args, **kwargs):
                start = time.monotonic_ns()
                timeout = kwargs.get('timeout', args[1] if len(args) > 1 else None)
                self.trace_emit('communicate-start', **self.identity(), timeout_seconds=timeout,
                     known_returncode=self.returncode, pipe_state=self.pipe_state())
                try:
                    result = super().communicate(*args, **kwargs)
                except subprocess.TimeoutExpired as error:
                    try:
                        catch_enter = time.monotonic_ns()
                        if type(catch_enter) is not int or not 0 <= catch_enter < 2 ** 63:
                            raise ValueError('clock sample shape')
                        catch_clock_status = 'PASS'
                    except Exception as diagnostic_error:
                        if type(diagnostic_error) not in _DIAGNOSTIC_ERRORS:
                            raise
                        catch_enter, catch_clock_status = None, 'BLOCKED'
                    before = self.returncode
                    pipes_before_poll = self.pipe_state()
                    # Discrimina leader vivo/uscito; poll può fare reap del leader.
                    observed = super().poll()
                    try:
                        timeout_origin = timeout_coordinates(error, original_codes,
                            (MeasuredPopen.measured_communicate.__code__, MeasuredPopen.wait.__code__))
                    except Exception as diagnostic_error:
                        if type(diagnostic_error) not in _DIAGNOSTIC_ERRORS:
                            raise
                        timeout_origin = {'status': 'BLOCKED', 'reason': 'diagnosticError',
                                          'classification': 'UNKNOWN', 'coordinates': []}
                    self.trace_emit('communicate-timeout', **self.identity(),
                         catch_enter_monotonic_ns=catch_enter, catch_clock_status=catch_clock_status,
                         timeout_origin=timeout_origin,
                         duration_ns=time.monotonic_ns() - start,
                         timeout_seconds=timeout, returncode_before_poll=before,
                         returncode_after_poll=observed, observer_poll_may_reap=True,
                         pipe_state_before_poll=pipes_before_poll,
                         pipe_state_after_poll=self.pipe_state(),
                         leader_state='alive' if observed is None else 'terminated',
                         inherited_pipe='possible' if observed is not None and
                             any(pipe is not None and not pipe.closed for pipe in
                                 (self.stdout, self.stderr)) else 'not_demonstrated',
                         output_complete=False, stdout=output_metadata(error.output),
                         stderr=output_metadata(error.stderr))
                    raise
                except BaseException as error:
                    self.trace_emit('communicate-error', **self.identity(),
                         duration_ns=time.monotonic_ns() - start,
                         error_type=type(error).__name__)
                    raise
                metadata = owned_ps_metadata(result[0], owned_groups) if (
                    self.trace_operation == 'ps-probe') else {}
                self.trace_emit('communicate-end', **self.identity(), **metadata,
                     duration_ns=time.monotonic_ns() - start, exit_code=self.returncode,
                     pipe_state=self.pipe_state(),
                     output_complete=True, stdout=output_metadata(result[0]),
                     stderr=output_metadata(result[1]))
                return result

            def wait(self, *args, **kwargs):
                start = time.monotonic_ns()
                timeout = kwargs.get('timeout', args[0] if args else None)
                self.trace_emit('wait-start', **self.identity(), timeout_seconds=timeout)
                try:
                    result = super().wait(*args, **kwargs)
                except BaseException as error:
                    self.trace_emit('wait-error', **self.identity(),
                         duration_ns=time.monotonic_ns() - start,
                         error_type=type(error).__name__)
                    raise
                self.trace_emit('wait-end', **self.identity(), duration_ns=time.monotonic_ns() - start,
                     exit_code=result, reaped=True)
                return result

            def send_signal(self, signum):
                self.trace_emit('leader-signal-start', **self.identity(), signal=int(signum))
                try:
                    return super().send_signal(signum)
                finally:
                    self.trace_emit('leader-signal-end', **self.identity(), signal=int(signum),
                         known_exit_code=self.returncode)

        def killpg(group, signum):
            signal_emit = group_emitters.get(group, emit)
            start = time.monotonic_ns()
            signal_emit('group-signal-start', owned_pgid=group, signal=int(signum))
            try:
                result = original_killpg(group, signum)
            except OSError as error:
                signal_emit('group-signal-error', owned_pgid=group, signal=int(signum),
                     duration_ns=time.monotonic_ns() - start,
                     error_type=type(error).__name__, errno=error.errno)
                raise
            signal_emit('group-signal-end', owned_pgid=group, signal=int(signum),
                 duration_ns=time.monotonic_ns() - start)
            return result

        try:
            runtime, original_codes = timeout_runtime(original_popen)
        except Exception as diagnostic_error:
            if type(diagnostic_error) not in _DIAGNOSTIC_ERRORS:
                raise
            runtime = {'schema_version': 1, 'collection_status': 'BLOCKED',
                       'qualification': 'UNKNOWN', 'reason': 'diagnosticError'}
            original_codes = ()
        emit('trace-start', schema_version=1, observer_poll_may_reap_at_timeout=True,
             timeout_runtime=runtime)
        if boot_emit is not emit:
            boot_emit('trace-start', schema_version=1, observer_poll_may_reap_at_timeout=True,
                      timeout_runtime=runtime)
        subprocess.Popen, os.killpg = MeasuredPopen, killpg
        try:
            yield emit
        finally:
            subprocess.Popen, os.killpg = original_popen, original_killpg
            emit('trace-end')
            if boot_emit is not emit:
                boot_emit('trace-end')
            if trace_error is not None:
                raise trace_error
