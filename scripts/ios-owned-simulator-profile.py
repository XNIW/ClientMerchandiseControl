"""Allowlisted identities for the owned Simulator descriptor and observers."""

DEFAULT_DEVICE = 'com.apple.CoreSimulator.SimDeviceType.iPhone-17'
CI_PROFILE = 'ios-26.2-iphone-16e'
CI_DEVICE = 'com.apple.CoreSimulator.SimDeviceType.iPhone-16e'
CI_RUNTIME = 'com.apple.CoreSimulator.SimRuntime.iOS-26-2'
CI_RUNTIME_VERSION = '26.2'


def descriptor_profile_matches(record):
    if 'simulatorProfile' not in record:
        return record.get('deviceType') == DEFAULT_DEVICE
    return (record['simulatorProfile'] == CI_PROFILE and
            record.get('deviceType') == CI_DEVICE and
            record.get('runtime') == CI_RUNTIME and
            record.get('runtimeVersion') == CI_RUNTIME_VERSION)
