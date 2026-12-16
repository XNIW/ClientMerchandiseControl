"""Scoped app-service admission using the TASK-054 owned descriptor contract."""

import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import stat

from ios_shell_smoke import SmokeFailure


class Failure(SmokeFailure):
    def __init__(self, code, reason):
        super().__init__(reason, code)


UUID = re.compile(r'^[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$')
PREFIX = 'CMC-Task054-Owned-'
OWNER_CONTEXT = ('GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT', 'GITHUB_JOB', 'GITHUB_SHA')
APP_SERVICES_KIND = 'owned-descriptor-app-services.v2'
READINESS_BUDGET = 30


def owned_descriptor_observation(record, devices_root=None):
    """Metadata del solo UUID creato, non attestazione readiness o schema nativo."""
    device = record.get('device', '')
    if (not isinstance(device, str) or not UUID.fullmatch(device) or
            record.get('creationStarted') is not True or
            record.get('bootstatusCompleted') is not True or
            record.get('cleanup') != 'NOT_RUN' or
            record.get('processCleanupFailed') or
            record.get('ownerContext') != {key: os.environ.get(key) for key in OWNER_CONTEXT} or
            not re.fullmatch(r'[0-9a-f]{32}', record.get('nonce', '')) or
            record.get('name') != PREFIX + record['nonce']):
        raise Failure(2, 'descriptor observation senza ownership/bootstatus')
    # Parametro interno solo per test filesystem sintetici; CLI senza override.
    base = Path(devices_root) if devices_root is not None else (
        Path.home() / 'Library/Developer/CoreSimulator/Devices')
    owner = os.geteuid()
    base_before = base.lstat()
    if not stat.S_ISDIR(base_before.st_mode) or base_before.st_uid != owner:
        raise Failure(2, 'directory descriptor non propria/regolare')
    fds = []
    try:
        # Openat ancorato a FD propri: O_NOFOLLOW sul solo file finale non
        # impedisce una sostituzione symlink della directory UUID intermedia.
        base_fd = os.open(base, os.O_RDONLY | os.O_NOFOLLOW | os.O_DIRECTORY)
        fds.append(base_fd)
        base_opened = os.fstat(base_fd)
        if (base_opened.st_dev, base_opened.st_ino, base_opened.st_uid) != (
                base_before.st_dev, base_before.st_ino, owner):
            raise Failure(2, 'directory base cambiata prima della lettura')
        device_before = os.stat(device, dir_fd=base_fd, follow_symlinks=False)
        if not stat.S_ISDIR(device_before.st_mode) or device_before.st_uid != owner:
            raise Failure(2, 'directory UUID non propria/regolare')
        device_fd = os.open(device, os.O_RDONLY | os.O_NOFOLLOW | os.O_DIRECTORY,
                            dir_fd=base_fd)
        fds.append(device_fd)
        device_opened = os.fstat(device_fd)
        if (device_opened.st_dev, device_opened.st_ino, device_opened.st_uid) != (
                device_before.st_dev, device_before.st_ino, owner):
            raise Failure(2, 'directory UUID cambiata prima della lettura')
        before = os.stat('device.plist', dir_fd=device_fd, follow_symlinks=False)
        if not stat.S_ISREG(before.st_mode) or before.st_uid != owner or before.st_size > 65536:
            raise Failure(2, 'descriptor non proprio/regolare/bounded')
        # O_NONBLOCK evita attese su FIFO/device sostituiti tra stat e open;
        # fstat sotto mantiene accettabile soltanto il file regolare bounded.
        descriptor = os.open('device.plist', os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK,
                             dir_fd=device_fd)
        fds.append(descriptor)
        opened = os.fstat(descriptor)
        if (not stat.S_ISREG(opened.st_mode) or opened.st_size > 65536 or
                (opened.st_dev, opened.st_ino, opened.st_uid) != (
                    before.st_dev, before.st_ino, owner)):
            raise Failure(2, 'descriptor sostituito prima della lettura')
        data = os.read(descriptor, 65537)
        if len(data) > 65536:
            raise Failure(2, 'descriptor oltre il limite')
        after = os.stat('device.plist', dir_fd=device_fd, follow_symlinks=False)
        device_after = os.stat(device, dir_fd=base_fd, follow_symlinks=False)
        base_after = base.lstat()
        if (not stat.S_ISDIR(base_after.st_mode) or
                not stat.S_ISDIR(device_after.st_mode) or
                not stat.S_ISREG(after.st_mode) or
                (base_after.st_dev, base_after.st_ino, base_after.st_uid) != (
                    base_opened.st_dev, base_opened.st_ino, owner) or
                (device_after.st_dev, device_after.st_ino, device_after.st_uid) != (
                    device_opened.st_dev, device_opened.st_ino, owner) or
                (after.st_dev, after.st_ino, after.st_size, after.st_mtime_ns) != (
                    opened.st_dev, opened.st_ino, opened.st_size, opened.st_mtime_ns)):
            raise Failure(2, 'descriptor/namespace cambiato durante la lettura')
    finally:
        for descriptor in reversed(fds):
            os.close(descriptor)
    try:
        payload = plistlib.loads(data)
    except Failure:
        raise
    except Exception:
        # ExpatError XML e gli altri errori parser non sono tutti ValueError.
        # Normalizzare in Failure mantiene il cleanup del UUID già creato.
        raise Failure(2, 'descriptor plist non decodificabile') from None
    if not isinstance(payload, dict) or len(payload) > 128 or any(
            not isinstance(key, str) or not re.fullmatch(r'[A-Za-z][A-Za-z0-9_]{0,63}', key)
            for key in payload):
        raise Failure(2, 'schema descriptor non bounded/oggetto')
    selected = {}
    expected = {'UDID': device, 'name': record['name'], 'runtime': record.get('runtime')}
    for key in ('UDID', 'name', 'runtime', 'deviceType', 'deviceTypeIdentifier', 'state'):
        field = {'present': key in payload}
        if key in payload:
            value = payload[key]
            field['type'] = type(value).__name__
            if key in expected:
                field['matchesExpected'] = value == expected[key]
            if (key == 'UDID' and isinstance(value, str) and value == device or
                    key == 'name' and isinstance(value, str) and value == record['name'] or
                    key in ('runtime', 'deviceType', 'deviceTypeIdentifier') and
                    isinstance(value, str) and re.fullmatch(
                        r'com\.apple\.CoreSimulator\.Sim(?:Runtime|DeviceType)\.[A-Za-z0-9._-]{1,100}', value) or
                    key == 'state' and type(value) is int and 0 <= value <= 16 or
                    key == 'state' and value in ('Booted', 'Shutdown', 'Booting', 'Creating')):
                field['value'] = value
        selected[key] = field
    return {
        'kind': 'owned-device-descriptor-observation.v1',
        'descriptorRead': 'PASS', 'readiness': 'NOT_RUN', 'nativeApp': 'NOT_RUN',
        'fileBytes': len(data), 'fileSha256': hashlib.sha256(data).hexdigest(),
        'fileOwnerMatches': True, 'fileIdentityStable': True, 'symlinkRejected': True,
        'topLevelKeys': sorted(payload), 'fields': selected,
    }


def validate_descriptor_readback(observation, record):
    """Solo campi stringa confermati dalla cattura propria, mai state==3."""
    if (not isinstance(observation, dict) or
            observation.get('kind') != 'owned-device-descriptor-observation.v1' or
            observation.get('descriptorRead') != 'PASS' or
            any(observation.get(key) is not True for key in (
                'fileOwnerMatches', 'fileIdentityStable', 'symlinkRejected')) or
            type(observation.get('fileBytes')) is not int or
            not 0 < observation['fileBytes'] <= 65536 or
            not isinstance(observation.get('fileSha256'), str) or not re.fullmatch(
                r'[0-9a-f]{64}', observation['fileSha256'])):
        raise Failure(2, 'descriptor readback non qualificato')
    expected = {'UDID': record['device'], 'name': record['name'],
                'runtime': record['runtime'], 'deviceType': record['deviceType']}
    fields = observation.get('fields', {})
    if not isinstance(fields, dict):
        raise Failure(2, 'descriptor fields non qualificati')
    for key, wanted in expected.items():
        field = fields.get(key, {})
        if (not isinstance(wanted, str) or not isinstance(field, dict) or
                field.get('present') is not True or not isinstance(field.get('value'), str) or
                field.get('type') != 'str' or field.get('value') != wanted or
                key != 'deviceType' and field.get('matchesExpected') is not True):
            raise Failure(2, 'descriptor non coincide con ownership/runtime/type')


def app_services_attestation(before, after, registry_digest, system_apps):
    if (not isinstance(registry_digest, str) or not re.fullmatch(r'[0-9a-f]{64}', registry_digest) or
            type(system_apps) is not int or not 1 <= system_apps <= 512):
        raise Failure(2, 'registro app del device non qualificato')
    return {
        'kind': APP_SERVICES_KIND,
        'bootstatusExitCode': 0, 'descriptorReadbacksQualified': True,
        'udidMatches': True, 'nameMatches': True, 'runtimeMatches': True,
        'deviceTypeMatches': True,
        'descriptorBeforeSha256': before['fileSha256'],
        'descriptorAfterSha256': after['fileSha256'],
        'appRegistryExitCode': 0, 'appRegistrySha256': registry_digest,
        'registeredSystemApps': system_apps, 'commandBudgetSeconds': READINESS_BUDGET,
        'globalPostBootInventory': 'NOT_RUN',
    }


def observe_app_services(command, device, remaining_budget):
    # La coppia di descriptor verifica lo UUID: il probe reale interroga
    # direttamente il servizio app sullo stesso UUID e non il suo ambiente.
    registry = command(['xcrun', 'simctl', 'listapps', device],
                       remaining_budget(), capture=True)
    payload = registry.encode()
    if not 0 < len(payload) <= 1024 * 1024:
        raise Failure(2, 'registro app vuoto o oltre il limite')
    apps = json.loads(command(['plutil', '-convert', 'json', '-o', '-', '--', '-'],
                              remaining_budget(), capture=True, input_text=registry))
    if not isinstance(apps, dict) or not 1 <= len(apps) <= 512:
        raise Failure(2, 'registro app del device non valido')
    system_apps = sum(isinstance(entry, dict) and entry.get('ApplicationType') == 'System' and
                      entry.get('CFBundleIdentifier') == bundle_id
                      for bundle_id, entry in apps.items())
    return hashlib.sha256(payload).hexdigest(), system_apps
