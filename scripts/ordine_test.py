#!/usr/bin/env python3
"""Pilota TEST su installazione dedicata. L'host osserva, non scrive sul DB."""
import argparse
import contextlib
import datetime as dt
import fcntl
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import runpy
import subprocess as sp
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
GATE = ROOT / 'scripts/check-backend-compatibility.py'
PROJECT = 'jpgoimipbothfgkokyvm'
SERVICE = 'cmc_task054_test_readonly'
APP = 'com.xniw.clientmerchandisecontrol'
INPUT = 'task054-staging.json'
BASELINE = [0] * 11
QUOTED = [0] * 10 + [1]
ACCEPTED = [1] * 9 + [0, 1]


def require(condition, step):
    if not condition:
        raise RuntimeError(step)


class Failure(Exception):
    """Un requisito esercitato ha prodotto un esito negativo."""


def verify(condition, step):
    if not condition:
        raise Failure(step)


def private(path):
    stat = path.lstat()
    require(not path.is_symlink() and path.is_file() and stat.st_uid == os.getuid()
            and stat.st_mode & 0o777 == 0o600 and stat.st_size <= 16384, 'file privato 0600')
    return json.loads(path.read_bytes())


def new_receipt(path, *, binary=False):
    # La ricevuta nasce privata anche quando il runner viene importato.
    return open(path, 'xb' if binary else 'x',
                opener=lambda name, flags: os.open(name, flags, 0o600))


def check_case(m, slug):
    case, name = m['case'], m['namespace']
    require(re.fullmatch('cmc054r-[0-9]{14}-(double|before|timeout|cut|delivery)-(android|ios)', name)
            and name.split('-')[2] == case and m['shop'] == name + '-s' == slug
            and m['secondShop'] == name + '-t' and m['stage'] == 'staging'
            and m['project'] == PROJECT and m['owner'] != m['ownerB'], 'ambiente o perimetro')
    delivery = case == 'delivery'
    ids = {'shopId', 'owner', 'ownerB', 'slot', 'publication', 'promotion'}
    ids.update({'address', 'zone'} if delivery else {'pickup'})
    amounts = {'unitPrice', 'subtotal', 'expectedTotal', 'catalogVersion'}
    require(set(m) == ids | amounts | {'namespace', 'stage', 'project', 'case', 'shop', 'secondShop',
                                       'query', 'mode', 'expiresAt'}, 'campi manifest')
    require(all(str(uuid.UUID(m[k])) == m[k] for k in ids), 'identificativi')
    require(all(type(m[k]) is int and m[k] > 0 for k in amounts)
            and m['unitPrice'] * 2 == m['subtotal'] <= m['expectedTotal']
            and (delivery or m['expectedTotal'] == m['subtotal'])
            and m['mode'] == ('delivery' if delivery else 'pickup')
            and isinstance(m['query'], str) and m['query'].replace('\ufeff', '').strip()
            # Dart usa String.length in unità UTF-16 sulla query originale.
            and len(m['query'].encode('utf-16-le')) <= 80 * 2, 'fixture')
    stamp = name.split('-')[1]
    require(isinstance(m['expiresAt'], str) and re.fullmatch(
        r'[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]{1,6})?(?:Z|\+00:00)',
        m['expiresAt']), 'scadenza UTC')
    try:
        start = dt.datetime.strptime(stamp, '%Y%m%d%H%M%S').replace(tzinfo=dt.timezone.utc)
        until = dt.datetime.fromisoformat(m['expiresAt'].replace('Z', '+00:00'))
    except ValueError as exc:
        raise RuntimeError('data UTC non valida') from exc
    require(start.strftime('%Y%m%d%H%M%S') == stamp and
            start <= dt.datetime.now(dt.timezone.utc) < until <= start + dt.timedelta(hours=1),
            'finestra scaduta o incoerente')


def counts_sql(m, quote=None, consumed=False):
    # Interpolare esclusivamente UUID e interi canonici di check_case.
    check_case(m, m['shop'])
    shop = m['shopId']
    if quote:
        require(str(uuid.UUID(quote)) == quote, 'preventivo')
    addr = ("fulfillment_snapshot#>>'{address,addressId}'='" + m['address']
            + "' and fulfillment_snapshot#>>'{deliveryZone,id}'='" + m['zone'] + "'"
            if m['case'] == 'delivery' else
            "fulfillment_snapshot#>>'{pickupPoint,id}'='" + m['pickup'] + "'")
    payment = 'cash_on_delivery' if m['case'] == 'delivery' else 'pay_at_pickup'
    checks = [
        ('customer_orders', f"user_id='{m['owner']}' and status='confirmed' and slot_id='{m['slot']}' "
         f"and subtotal_clp={m['subtotal']} and total_clp={m['expectedTotal']} and currency_code='CLP' and {addr}"),
        ('customer_order_items', f"quantity=2 and unit_price_clp={m['unitPrice']} and publication_id='{m['publication']}'"),
        ('customer_checkout_quotes', "status='consumed'"),
        ('customer_reservation_holds', f"status='consumed' and user_id='{m['owner']}' and quantity=2 "
         f"and publication_id='{m['publication']}' and id in (select hold_id from public.customer_order_items where shop_id='{shop}')"),
        ('customer_order_status_events', "status='confirmed'"),
        ('customer_order_outbox', "payload->>'eventType'='customer_order.confirmed.v1' and payload->>'fiscalStatus'='not_created'"),
        ('customer_order_payments', f"status='due_at_fulfillment' and method='{payment}' and amount_clp={m['expectedTotal']}"),
        ('customer_payment_attempts', "attempt_number=1 and status='ready_for_fulfillment'"),
        ('customer_payment_events', "event_type='payment_due'"),
        ('pos_sales', 'true'),
    ]
    # Ogni shop è nuovo. Anche una seconda riga con un altro stato fa fallire la prova.
    fields = []
    for table, predicate in checks:
        count = "count(*) filter (where " + predicate + ")"
        if table != 'customer_checkout_quotes':
            count = f"case when count(*)={count} then count(*) else -1 end"
        fields.append(f"(select {count} from public.{table} where shop_id='{shop}')")
    # Stessa definizione di capacità del contratto, senza EXECUTE su app_private.
    fields.append(f"(select count(*) from public.customer_orders where shop_id='{shop}' and slot_id='{m['slot']}' "
                  "and status in ('confirmed','accepted','preparing','ready','out_for_delivery')) + (select count(*) from public.customer_checkout_quotes "
                  f"where shop_id='{shop}' and slot_id='{m['slot']}' and status in ('quoted','requires_review','confirmed') and expires_at>statement_timestamp())")
    scope = f"(select count(*) from public.customer_checkout_quotes where shop_id='{shop}')={int(bool(quote))}"
    if quote:
        place = (f"address_id='{m['address']}' and delivery_zone_id='{m['zone']}'" if m['case'] == 'delivery'
                 else f"pickup_point_id='{m['pickup']}' and address_id is null")
        status = "status='consumed'" if consumed else "status='confirmed' and expires_at>statement_timestamp()"
        scope += f""" and exists(select from public.customer_checkout_quotes where shop_id='{shop}'
          and id='{quote}' and user_id='{m['owner']}' and slot_id='{m['slot']}' and {place} and {status}
          and currency_code='CLP' and subtotal_clp={m['subtotal']} and total_clp={m['expectedTotal']}
          and jsonb_array_length(items_snapshot)=1 and items_snapshot#>>'{{0,quantity}}'='2'
          and items_snapshot#>>'{{0,publicationId}}'='{m['publication']}'
          and items_snapshot#>>'{{0,promotionId}}'='{m['promotion']}'
          and items_snapshot#>>'{{0,unitPriceClp}}'='{m['unitPrice']}')"""
        if consumed:
            scope += f" and exists(select from public.customer_orders where shop_id='{shop}' and quote_id='{quote}')"
    relations = [table for table, _ in checks] + ['storefront_settings', 'storefront_fulfillment_slots']
    tables = ','.join(f"'public.{table}'::regclass" for table in relations)
    # Stessa connessione e stesso snapshot dei contatori. SELECT da solo
    # non basta se una policy rende invisibili righe del negozio di prova.
    return f"""begin read only;
set local statement_timeout='4s';
select json_build_object('visible', current_user='supabase_read_only_user'
 and session_user=current_user and (select bool_and(has_table_privilege(t,'SELECT')
 and not row_security_active(t)) from unnest(array[{tables}]) as relations(t)),
 'scope',({scope}),'counts',json_build_array({','.join(fields)}),
 'order',(select id from public.customer_orders where shop_id='{shop}' and user_id='{m['owner']}'))
from public.storefront_settings where shop_id='{shop}' and public_slug='{m['shop']}'
and exists(select from public.storefront_settings where public_slug='{m['secondShop']}')
and exists(select from public.storefront_fulfillment_slots where shop_id='{shop}' and id='{m['slot']}');
rollback;"""


def command(args, step, *, payload=None, timeout=30):
    result = sp.run(args, input=payload, capture_output=True, timeout=timeout)
    require(result.returncode == 0, step)
    return result.stdout.strip()


@contextlib.contextmanager
def snapshot(path, folder):
    private(path)
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        frozen = Path(temp) / 'config.json'
        with frozen.open('xb') as f:
            os.fchmod(f.fileno(), 0o600)
            f.write(path.read_bytes())
        cfg = private(frozen)
        require(cfg['APP_ENV'] == 'staging' and cfg['SUPABASE_URL'] == f'https://{PROJECT}.supabase.co', 'origine TEST')
        yield frozen


def preflight(config, folder):
    cfg = private(config)
    checksum = hashlib.sha256(config.read_bytes()).hexdigest()
    config_hash = command(['dart', 'tool/check_ios_runtime_config.dart', '--config', config, '--test'],
                          'attestazione configurazione').decode()
    require(re.fullmatch('[a-f0-9]{64}', config_hash), 'hash configurazione')
    env = os.environ
    kind = env.get('CMC_BACKEND_CONNECTION_TYPE', 'direct')
    endpoint = env.get('CMC_BACKEND_ENDPOINT_METADATA')
    meta = json.loads(Path(endpoint).read_bytes()) if endpoint else None
    require(env.get('CMC_BACKEND_PGSERVICE') == SERVICE, 'servizio readonly')
    gate = runpy.run_path(str(GATE))
    target_connection = gate['target_connection'](SERVICE, cfg, kind, meta)
    expected_target = gate['connection_target'](cfg, kind, meta)
    revision = client_revision()
    manifest_bytes = gate['MANIFEST'].read_bytes()
    manifest_hash = hashlib.sha256(manifest_bytes).hexdigest()
    manifest = json.loads(manifest_bytes)
    sources_hash = gate['client_sources_digest']()
    for mode in ('connection-only', 'live'):
        target = folder / (str(time.time_ns()) + '-' + mode + '.json')
        started = dt.datetime.now(dt.timezone.utc)
        output = command(['python3', '-B', GATE, '--' + mode, '--app-config', config, '--receipt', target],
                         mode, timeout=40)
        finished = dt.datetime.now(dt.timezone.utc)
        receipt = private(target)
        # Vincolare il file all'unica risposta di questa invocazione, senza riportarla nei log.
        prefix = b'BACKEND_LIVE_RECEIPT '
        emitted = [line[len(prefix):] for line in output.splitlines() if line.startswith(prefix)]
        require(emitted == [json.dumps(receipt, sort_keys=True).encode()], 'emissione ' + mode)
        first = dt.datetime.fromisoformat(receipt['started_at_utc'])
        last = dt.datetime.fromisoformat(receipt['checked_at_utc'])
        gate['validate_live_timing'](receipt['server_observed_at'], first, last, receipt['duration_ms'])
        require(receipt['project_ref'] == PROJECT and receipt['result'] == 'PASS'
                and receipt['client_commit'] == revision and receipt['manifest_sha256'] == manifest_hash
                and started <= first <= last <= finished
                and receipt['endpoint_metadata_sha256'] == gate['endpoint_digest'](meta)
                and receipt['client_sources_sha256'] == sources_hash
                and receipt['consumer_sources'] == manifest['consumer_sources']
                and receipt['rpcs'] == len(manifest['rpcs']) and receipt['reusable_for_upload'] is False
                and type(receipt['source_dirty']) is bool and receipt['freshness_policy'] == gate['FRESHNESS_POLICY']
                and receipt['scope'] == ('live_schema' if mode == 'live' else 'live_connection_identity')
                and receipt['schema_version'] == 2 and receipt['errors'] == []
                and not gate['connection_errors'](receipt)
                and receipt['connection'] == expected_target and receipt['config_sha256'] == checksum
                and receipt['environment'] == 'staging' and receipt['connection_result'] == 'PASS'
                and receipt['schema_result'] == ('PASS' if mode == 'live' else 'NOT_RUN'), 'ricevuta ' + mode)
    return config_hash, target_connection, {'client': revision, 'sources': sources_hash, 'contract': manifest_hash}


def observe(folder, m, connection, phase, expected, order=None, quote=None):
    raw = command(['psql', '-XAtqw', '-v', 'ON_ERROR_STOP=1', connection],
                  'lettura indipendente', payload=counts_sql(m, quote, order is not None).encode(), timeout=7)
    require(raw, 'negozio o fascia non visibili')
    result = json.loads(raw)
    require(result.get('visible') is True, 'osservatore o visibilità RLS dei contatori')
    with new_receipt(folder / (phase + '.json'), binary=True) as handle:
        handle.write(raw)
    verify(matches_observation(result, expected, order), 'conteggi ' + phase)
    print(phase, result['counts'], flush=True)


def matches_observation(data, counts, order):
    # In Python 1 == True e 0 == False. I contatori SQL sono interi, mai booleani.
    return (isinstance(data, dict) and set(data) == {'visible', 'scope', 'counts', 'order'}
            and data['visible'] is True and data['scope'] is True
            and data['order'] == order and data['counts'] == counts
            and all(type(value) is int for value in data['counts']))


class Device:
    def __init__(self, ios, device, contents):
        self.ios, self.device, self.contents = ios, device, contents
        if ios:
            require(re.fullmatch('[A-F0-9-]{36}', device), 'simulatore')
            devices = json.loads(self.call('list', 'devices', 'available', '-j'))['devices']
            require(any(v['udid'] == device and v['state'] == 'Booted' and v['name'].startswith('CMC054-TEST-')
                        for group in devices.values() for v in group), 'simulatore dedicato')
        else:
            require(re.fullmatch('emulator-[0-9]{4,5}', device) and
                    self.call('emu', 'avd', 'name').splitlines()[0] == b'CMC054TEST', 'AVD dedicato')

    def call(self, *args, **kwargs):
        tool = ['xcrun', 'simctl'] if self.ios else ['adb', '-s', self.device]
        return command(tool + list(args), 'dispositivo', **kwargs)

    def exists(self):
        if self.ios:
            apps = self.call('listapps', self.device)
            return APP in plistlib.loads(command(['plutil', '-convert', 'xml1', '-o', '-', '--', '-'],
                                                'app installate', payload=apps))
        packages = self.call('shell', 'pm', 'list', 'packages').splitlines()
        require(b'package:android' in packages, 'elenco app')
        return ('package:' + APP).encode() in packages

    def folder(self):
        return Path(self.call('get_app_container', self.device, APP, 'data').decode()) / 'Library/Application Support'

    def read(self, name):
        require(re.fullmatch('[a-z0-9][a-z0-9.-]*', name), 'nome')
        if self.ios:
            f = self.folder() / name
            try:
                f.lstat()
            except FileNotFoundError:
                return b''
            require(not f.is_symlink() and f.is_file(), 'file di controllo iOS')
            raw = f.read_bytes()
            require(raw, 'marker iOS incompleto')
            return raw
        # exec-out può restituire la diagnostica di cat su stdout con exit 0.
        raw = self.call('shell', '-T', 'run-as', APP, 'sh', '-c',
                        f"'cd files || exit 1; if [ -e {name} ]; then "
                        f"printf present: && cat {name}; else printf missing; fi'")
        if raw == b'missing':
            return b''
        require(raw.startswith(b'present:') and len(raw) > 8, 'lettura file di controllo')
        return raw[8:]

    def write(self, name, data):
        require(re.fullmatch('[a-z0-9][a-z0-9.-]*', name), 'nome')
        if self.ios:
            self.folder().mkdir(parents=True, exist_ok=True)
            with (self.folder() / name).open('xb') as f:
                f.write(data)
        else:
            self.call('shell', '-T', 'run-as', APP, 'sh', '-c',
                      "'umask 077; set -C; cat >files/" + name + "'", payload=data)
        require(self.read(name) == data, 'lettura file di controllo')

    def install(self, artifact):
        require(not self.exists(), 'installazione preesistente')
        if self.ios:
            self.call('install', self.device, artifact)
        else:
            self.call('install', artifact)
            self.call('shell', 'run-as', APP, 'mkdir', '-p', 'files')
        self.write(INPUT, self.contents)

    def owned(self):
        require(self.read(INPUT) == self.contents, 'installazione estranea')

    def start(self):
        self.owned()
        if self.ios:
            return int(self.call('launch', self.device, APP).split(b':')[-1])
        self.call('shell', 'am', 'start', '-W', '-n', APP + '/.MainActivity')
        return int(self.call('shell', 'pidof', APP))

    def stop(self, pid):
        self.owned()
        if self.ios:
            exe = self.call('get_app_container', self.device, APP, 'app')
            require(exe and exe in command(['ps', '-p', str(pid), '-o', 'command='], 'PID'), 'PID estraneo')
            self.call('terminate', self.device, APP)
            require(sp.run(['ps', '-p', str(pid)], stdout=sp.DEVNULL).returncode == 1, 'PID ancora vivo')
        else:
            require(self.call('shell', 'pidof', APP) == str(pid).encode(), 'PID estraneo')
            self.call('shell', 'am', 'force-stop', APP)
            result = sp.run(['adb', '-s', self.device, 'shell', 'pidof', APP], capture_output=True, timeout=5)
            require(result.returncode == 1 and not result.stdout.strip() and not result.stderr.strip(),
                    'assenza PID non dimostrata')
            self.owned()

    def stop_failed(self, pid):
        self.owned()
        if self.ios:
            result = sp.run(['ps', '-p', str(pid)], capture_output=True, timeout=5)
        else:
            result = sp.run(['adb', '-s', self.device, 'shell', 'pidof', APP],
                            capture_output=True, timeout=5)
        if result.returncode == 0:
            self.stop(pid)
        else:
            require(result.returncode == 1 and not result.stderr.strip()
                    and (self.ios or not result.stdout.strip()), 'controllo PID fallito')

    def cleanup(self, folder):
        if self.exists():
            self.owned()
            name = json.loads(self.contents)['namespace']
            require(re.fullmatch('cmc054r-[0-9]{14}-(double|before|timeout|cut|delivery)-(android|ios)', name),
                    'namespace')
            try:
                marker = json.loads(self.read(name + '.pass'))
            except ValueError:
                marker = None
            require(isinstance(marker, dict) and set(marker) == {'pid'}
                    and type(marker['pid']) is int and marker['pid'] > 0,
                    'pulizia sospesa, verificare revoche e journal')
            # La revoca sul dispositivo da sola non prova l'esito del viaggio.
            # Non ripetere login o preflight su un caso già scaduto.
            require(not any(self.read(name + suffix) for suffix in ('.fail', '.extra', '.retry-revocations')),
                    'marker contraddittori')
            require(not any((folder / f'revocation-{tag}.json').exists() for tag in ('pending', 'process')),
                    'revoca pendente')
            inputs = private(folder / 'inputs.json')
            bundle = private(folder / 'bundle.json')
            require(inputs['manifest'] == hashlib.sha256(self.contents).hexdigest()
                    and bundle['inputs'] == inputs and re.fullmatch('[a-f0-9]{64}', bundle['sha256']),
                    'manifest o bundle del caso non verificato')
            manifest = json.loads(self.contents)
            journey = verify_receipts(folder, manifest)
            self.check_order_markers(manifest, marker['pid'], folder, journey)
            checks = list(folder.glob('verify-*.json'))
            require(checks and all(re.fullmatch(r'verify-[0-9]+\.json', p.name) for p in checks),
                    'verifica indipendente richiesta')
            last = max(checks, key=lambda p: int(p.stem.split('-')[1]))
            verify(matches_observation(private(last), ACCEPTED, journey['order']),
                   'ultima verifica indipendente')
            self.owned()
            if self.ios:
                self.call('uninstall', self.device, APP)
            else:
                self.call('uninstall', APP)
        require(not self.exists(), 'app residua')

    def check_order_markers(self, manifest, final_pid, folder, journey):
        # Prima di eliminare il journal confrontare i file del dispositivo
        # con le ricevute dell'host. Non riportare i parametri nei log.
        name, case = manifest['namespace'], manifest['case']

        def read_marker(key, expected_pid):
            try:
                data = json.loads(self.read(name + '.' + key))
            except ValueError:
                raise Failure('marker nativo incompleto') from None
            verify(isinstance(data, dict) and type(data.get('pid')) is int
                   and data['pid'] == expected_pid, 'PID marker ' + key)
            return data

        first_pid = final_pid
        upper = 10000
        if case in ('cut', 'delivery'):
            restart = read_restart(folder)
            verify(restart['second'] == final_pid, 'PID finale')
            first_pid = restart['first']
            upper = restart['upperBoundMs']
            killed = read_marker('killed', first_pid)
            verify(type(killed.get('upperBoundMs')) is int and killed['upperBoundMs'] == upper,
                   'durata riavvio')
            read_marker('offline', final_pid)
        else:
            verify(case in ('before', 'double', 'timeout')
                   and not self.read(name + '.killed') and not self.read(name + '.offline'),
                   'riavvio inatteso')

        before = read_marker('before', first_pid)
        commit = read_marker('commit', first_pid)
        # In before il primo tentativo si ferma prima della trasmissione.
        attempts = 2 if case == 'before' else 1
        verify(isinstance(before.get('params'), dict)
               and before['params'].get('p_quote_id') == journey['quote']
               and commit.get('id') == journey['order']
               and type(commit.get('attempts')) is int and commit['attempts'] == attempts
               and type(commit.get('elapsedMs')) is int
               and 0 <= commit['elapsedMs'] < upper, 'marker ordine')


def read_restart(folder):
    restart = private(folder / 'restart.json')
    verify(isinstance(restart, dict) and set(restart) == {'first', 'second', 'upperBoundMs'}
           and all(type(value) is int and value > 0 for value in restart.values())
           and restart['first'] != restart['second'] and restart['upperBoundMs'] < 10000, 'processi')
    return restart


def time_bound(commit, released):
    elapsed = commit['elapsedMs']
    verify(type(elapsed) is int and elapsed >= 0, 'tempo dispositivo')
    upper = 2 + elapsed + int((time.monotonic() - released) * 1000)
    verify(upper < 10000, 'risposta trattenuta troppo a lungo')
    return upper


def exercise(device, folder, m, connection):
    name = m['namespace'] + '.'

    def wait(key, seconds):
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            for marker in ('fail', 'extra', key):
                raw = device.read(name + marker)
                if raw.startswith(b'{') or raw == b'invio inatteso':
                    verify(marker == key, 'errore Client')
                    result = json.loads(raw)
                    verify(type(result['pid']) is int and result['pid'] == pid and pid > 0, 'processo errato')
                    return result
            time.sleep(0.12)
        raise Failure('timeout ' + key)

    pid = device.start()
    before = wait('before', 320)
    quote = before['params']['p_quote_id']
    verify(quote and before['params']['p_payment_method'] == (
        'cash_on_delivery' if m['case'] == 'delivery' else 'pay_at_pickup'), 'richiesta')
    observe(folder, m, connection, 'before', QUOTED, quote=quote)
    released = time.monotonic()
    device.write(name + 'allow-before', b'ok')
    commit = wait('commit', 40)
    order = commit['id']
    verify(str(uuid.UUID(order)) == order, 'ricevuta')
    observe(folder, m, connection, 'commit', ACCEPTED, order, quote)
    if m['case'] in ('cut', 'delivery'):
        device.stop(pid)
        bound = time_bound(commit, released)
        verify(type(commit['attempts']) is int and commit['attempts'] == 1, 'invio ripetuto')
        device.write(name + 'killed', json.dumps({'pid': pid, 'upperBoundMs': bound}).encode())
        old, pid = pid, device.start()
        verify(old != pid, 'riavvio')
        with new_receipt(folder / 'restart.json') as out:
            json.dump({'first': old, 'second': pid, 'upperBoundMs': bound}, out)
        wait('offline', 60)
        observe(folder, m, connection, 'offline', ACCEPTED, order, quote)
        device.write(name + 'allow-offline', b'ok')
    else:
        device.write(name + 'allow-commit', b'ok')
        time_bound(commit, released)
    wait('pass', 620)
    observe(folder, m, connection, 'end', ACCEPTED, order, quote)
    with new_receipt(folder / 'journey.json') as out:
        json.dump({'quote': quote, 'order': order, 'namespace': m['namespace']}, out)
    print('PASS UI e contatori. Verifica Admin e dismissione della fixture separate.')


def retry_revocations(device, folder, m):
    with (folder / 'revocation.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        _retry_revocations(device, folder, m)


def _retry_revocations(device, folder, m):
    device.owned()
    prefix = m['namespace'] + '.'
    original = device.read(prefix + 'fail')
    require(original and not device.read(prefix + 'pass'), 'richiesto esito negativo originale')
    previous = json.loads(original)['pid']
    require(type(previous) is int and previous > 0, 'PID originale')
    # Un nuovo tentativo è ammesso soltanto dopo un errore esplicito.
    history = sorted(folder.glob('retry-*.json'))
    if history:
        last = private(history[-1])
        require(last['status'] == 'fail', 'revoca già conclusa')
        previous = last['pid']
    pending = folder / 'revocation-pending.json'
    launched = folder / 'revocation-process.json'
    if pending.exists():
        # Dopo un'interruzione si osserva soltanto il tentativo già iniziato.
        nonce = private(pending)['nonce']
        require(re.fullmatch('[0-9a-f]{32}', nonce) and launched.exists(),
                'avvio incerto, preservare installazione')
        process = private(launched)
        require(process['nonce'] == nonce, 'processo non corrispondente')
        pid = process['pid']
    else:
        require(not launched.exists() and not device.read(prefix + 'retry-revocations'),
                'richiesta ancora in attesa')
        device.stop_failed(previous)
        nonce = uuid.uuid4().hex
        require(not device.read(prefix + 'revocation-pass-' + nonce), 'risposta precedente')
        with pending.open('x') as out:
            os.fchmod(out.fileno(), 0o600)
            json.dump({'nonce': nonce}, out)
            out.flush()
            os.fsync(out.fileno())
        device.write(prefix + 'retry-revocations', nonce.encode())
        pid = device.start()
        with launched.open('x') as out:
            os.fchmod(out.fileno(), 0o600)
            json.dump({'nonce': nonce, 'pid': pid}, out)
    require(type(pid) is int and pid > 0 and pid != previous, 'nuovo processo richiesto')
    end = time.monotonic() + 180
    while time.monotonic() < end:
        for state in ('fail', 'pass'):
            raw = device.read(prefix + 'revocation-' + state + '-' + nonce)
            if not raw:
                continue
            other = 'fail' if state == 'pass' else 'pass'
            require(json.loads(raw)['pid'] == pid and not device.read(prefix + 'revocation-' + other + '-' + nonce)
                    and device.read(prefix + 'fail') == original
                    and not device.read(prefix + 'pass'), 'esito revoca non valido')
            with (folder / f'retry-{time.time_ns()}.json').open('x') as out:
                os.fchmod(out.fileno(), 0o600)
                json.dump({'status': state, 'pid': pid, 'nonce': nonce}, out)
            launched.unlink()
            pending.unlink()
            require(state == 'pass', 'revoca ancora in sospeso')
            print('PASS coda locale svuotata. Viaggio FAIL, verifica server e journal separati.')
            return
        time.sleep(0.25)
    raise RuntimeError('esito revoca incerto, preservare installazione')


def client_revision():
    revision = command(['git', 'rev-parse', 'HEAD'], 'revisione Client').decode()
    require(re.fullmatch('[a-f0-9]{40}', revision), 'revisione Client')
    return revision


def bind_inputs(action, folder, contents, config, attested=None):
    binding = {
        'manifest': hashlib.sha256(contents).hexdigest(),
        'config': hashlib.sha256(config.read_bytes()).hexdigest(),
        'client': client_revision(),
    }
    path = folder / 'inputs.json'
    if action == 'retry-revocations':
        # La revoca usa l'installazione esistente, senza ricompilare il target.
        original = private(path)
        require(all(original[k] == v for k, v in binding.items()), 'input della revoca cambiati')
        return original
    gate = runpy.run_path(str(GATE))
    binding['sources'] = gate['client_sources_digest']()
    binding['contract'] = hashlib.sha256(gate['MANIFEST'].read_bytes()).hexdigest()
    support = ROOT / 'integration_test/support'
    files = [ROOT / 'pubspec.lock', ROOT / 'integration_test/customer_order_staging_test.dart']
    files.extend(support / (name + '.dart') for name in (
        'order_journey', 'native_ios_semantics', 'staging_cart_port', 'staging_order_manifest',
        'staging_session', 'store_readiness'))
    binding['pilot'] = {str(f.relative_to(ROOT)): hashlib.sha256(f.read_bytes()).hexdigest() for f in files}
    if attested is not None:
        require(all(binding[k] == v for k, v in attested.items()), 'sorgenti cambiate durante il preflight')
    if action == 'prepare':
        require(not any((folder / f'{name}.json').exists()
                        for name in ('baseline', 'start', 'journey', 'bundle')), 'directory già usata')
        # Se la lettura readonly è fallita prima della baseline, riprendere
        # soltanto gli stessi input. L'apertura esclusiva preserva il primo.
        if not path.exists():
            with path.open('x') as out:
                os.fchmod(out.fileno(), 0o600)
                json.dump(binding, out)
    require(private(path) == binding, 'manifest, configurazione, sorgenti o revisione cambiati')
    return binding


def bundle_digest(artifact):
    path = Path(artifact)
    digest = hashlib.sha256()
    files = sorted(path.rglob('*')) if path.is_dir() else [path]
    require(files and not path.is_symlink(), 'bundle TEST')
    for file in files:
        require(not file.is_symlink(), 'collegamento nel bundle TEST')
        if file.is_dir():
            continue
        digest.update(file.relative_to(path.parent).as_posix().encode() + b'\0')
        digest.update(file.stat().st_size.to_bytes(8, 'big'))
        with file.open('rb') as source:
            for block in iter(lambda: source.read(1024 * 1024), b''):
                digest.update(block)
    return digest.hexdigest()


def verify_receipts(folder, m):
    journey = private(folder / 'journey.json')
    order = journey['order']
    verify(journey['namespace'] == m['namespace'] and order and journey['quote'], 'identità')
    expected = dict(baseline=BASELINE, start=BASELINE, before=QUOTED, commit=ACCEPTED, end=ACCEPTED)
    if m['case'] in ('cut', 'delivery'):
        expected['offline'] = ACCEPTED
        read_restart(folder)
    for phase, counts in expected.items():
        verify(matches_observation(private(folder / (phase + '.json')), counts,
                                   order if counts == ACCEPTED else None), 'ricevuta ' + phase)
    return journey


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['prepare', 'run', 'verify', 'retry-revocations', 'cleanup'])
    parser.add_argument('--config', type=Path, default=Path('config/app_config.task054-auth.local.json'))
    parser.add_argument('--manifest', type=Path, required=True)
    args = parser.parse_args()
    require(Path.cwd() == ROOT, 'radice del Client')
    m = private(args.manifest)
    folder = args.manifest.resolve().parent
    require(not any((p / '.git').exists() for p in (folder, *folder.parents))
            and folder.stat().st_mode & 0o777 == 0o700
            and folder.stat().st_uid == os.getuid(), 'directory esterna privata')
    contents = json.dumps(m, separators=(',', ':'), ensure_ascii=False).encode()
    ios = m['namespace'].endswith('-ios')
    device = None
    if args.action in ('run', 'retry-revocations', 'cleanup'):
        device = Device(ios, os.environ.get('CMC_SIM_ID' if ios else 'CMC_ANDROID_SERIAL', ''), contents)
    if args.action == 'cleanup':
        device.cleanup(folder)
        print('PASS installazione rimossa. Audit e dati server non modificati.')
        return
    with snapshot(args.config, folder) as config:
        run(args.action, config, folder, m, ios, contents, device)


def run(action, config, folder, m, ios, contents, device):
    check_case(m, private(config)['STOREFRONT_SHOP_SLUG'])
    if action != 'prepare':
        bind_inputs(action, folder, contents, config)
    if action == 'retry-revocations':
        require(private(folder / 'bundle.json')['inputs'] == private(folder / 'inputs.json'),
                'installazione non attestata')
        retry_revocations(device, folder, m)
        return
    fingerprint, connection, attested = preflight(config, folder)
    binding = bind_inputs(action, folder, contents, config, attested)
    if action == 'verify':
        bundle = private(folder / 'bundle.json')
        require(bundle['inputs'] == binding and re.fullmatch('[a-f0-9]{64}', bundle['sha256']), 'bundle TEST')
        journey = verify_receipts(folder, m)
        observe(folder, m, connection, 'verify-' + str(time.time_ns()), ACCEPTED, journey['order'], journey['quote'])
        return
    if action == 'prepare':
        observe(folder, m, connection, 'baseline', BASELINE)
        return
    require(matches_observation(private(folder / 'baseline.json'), BASELINE, None), 'baseline')
    require(not (folder / 'start.json').exists() and not (folder / 'bundle.json').exists(),
            'run già avviata')
    target = ['ios', '--simulator'] if ios else ['apk']
    command(['flutter', 'build', *target, '--debug', '--no-pub', '-t',
             'integration_test/customer_order_staging_test.dart',
             '--dart-define=INTEGRATION_TEST_SHOULD_REPORT_RESULTS_TO_NATIVE=false',
             '--dart-define-from-file=' + str(config),
             '--dart-define=TEST_CONFIG_SHA256=' + fingerprint,
             '--dart-define=TASK054_CASE_SHA256=' + hashlib.sha256(contents).hexdigest()],
            'build TEST', timeout=1200)
    bind_inputs(action, folder, contents, config)
    artifact = 'build/ios/iphonesimulator/Runner.app' if ios else 'build/app/outputs/flutter-apk/app-debug.apk'
    digest = bundle_digest(artifact)
    observe(folder, m, connection, 'start', BASELINE)
    with new_receipt(folder / 'bundle.json') as out:
        json.dump({'inputs': binding, 'sha256': digest}, out)
    device.install(artifact)
    require(bundle_digest(artifact) == digest, 'bundle cambiato durante installazione')
    exercise(device, folder, m, connection)


if __name__ == '__main__':
    os.umask(0o077)
    try:
        main()
    except Failure as err:
        print('FAIL', err)
        raise SystemExit(1) from None
    except RuntimeError as err:
        print('BLOCKED', err)
        raise SystemExit(2) from None
    except (OSError, KeyError, ValueError, TypeError, AttributeError, sp.SubprocessError):
        print('BLOCKED input, servizio o dispositivo non disponibile')
        raise SystemExit(2) from None
