#!/usr/bin/env bash
set -euo pipefail
umask 077
# Runner macOS26/Xcode26, target prodotto14.0 invariato. Simulatore creato dalla run.
if [[ $# -ne 0 && ! ( $# -eq 1 && "$1" == "--capture-visual" ) ]]; then
    printf 'USAGE: test-ios-shell-smoke.sh [--capture-visual]\n' >&2
    exit 2
fi
exec python3 scripts/lib/ios_shell_owner.py "$@"
