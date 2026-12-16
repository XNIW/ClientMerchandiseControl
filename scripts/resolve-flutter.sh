#!/usr/bin/env bash
set -euo pipefail

cmc_expected_flutter_version="3.44.8"
cmc_expected_flutter_revision="058e0af2c2b57e369d905a03ac9748b0ebf543c6"
cmc_flutter_executable=""

if [[ -n "${FLUTTER_ROOT:-}" ]]; then
  cmc_flutter_executable="${FLUTTER_ROOT%/}/bin/flutter"
  if [[ ! -x "${cmc_flutter_executable}" ]]; then
    printf 'FLUTTER_ROOT non contiene un eseguibile Flutter valido: %s\n' \
      "${cmc_flutter_executable}" >&2
    return 127 2>/dev/null || exit 127
  fi
elif command -v flutter >/dev/null 2>&1; then
  cmc_flutter_executable="$(command -v flutter)"
else
  cmc_fallback_root="${HOME}/develop/flutter"
  cmc_flutter_executable="${cmc_fallback_root}/bin/flutter"
  if [[ ! -x "${cmc_flutter_executable}" ]]; then
    printf 'Flutter non trovato in FLUTTER_ROOT, PATH o %s.\n' \
      "${cmc_fallback_root}" >&2
    return 127 2>/dev/null || exit 127
  fi
fi

cmc_flutter_metadata="$("${cmc_flutter_executable}" --version --machine)"
cmc_actual_flutter_version="$(
  printf '%s\n' "${cmc_flutter_metadata}" |
    sed -nE 's/^[[:space:]]*"frameworkVersion":[[:space:]]*"([^"]+)".*/\1/p'
)"
cmc_actual_flutter_revision="$(
  printf '%s\n' "${cmc_flutter_metadata}" |
    sed -nE 's/^[[:space:]]*"frameworkRevision":[[:space:]]*"([^"]+)".*/\1/p'
)"
cmc_resolved_flutter_root="$(
  printf '%s\n' "${cmc_flutter_metadata}" |
    sed -nE 's/^[[:space:]]*"flutterRoot":[[:space:]]*"([^"]+)".*/\1/p'
)"

if [[ -z "${cmc_actual_flutter_version}" ||
  -z "${cmc_actual_flutter_revision}" ||
  -z "${cmc_resolved_flutter_root}" ]]; then
  printf 'Impossibile leggere versione, revisione o root di Flutter.\n' >&2
  return 1 2>/dev/null || exit 1
fi

if [[ "${cmc_actual_flutter_version}" != "${cmc_expected_flutter_version}" ]]; then
  printf 'Versione Flutter non ammessa: attesa %s, trovata %s.\n' \
    "${cmc_expected_flutter_version}" "${cmc_actual_flutter_version}" >&2
  return 1 2>/dev/null || exit 1
fi

if [[ "${cmc_actual_flutter_revision}" != "${cmc_expected_flutter_revision}" ]]; then
  printf 'Revisione Flutter non ammessa: attesa %s, trovata %s.\n' \
    "${cmc_expected_flutter_revision}" "${cmc_actual_flutter_revision}" >&2
  return 1 2>/dev/null || exit 1
fi

export FLUTTER_ROOT="${cmc_resolved_flutter_root}"
export PATH="${FLUTTER_ROOT}/bin:${PATH}"

printf 'Flutter %s (%s) verificato.\n' \
  "${cmc_actual_flutter_version}" "${cmc_actual_flutter_revision}"

if [[ "${1:-}" == "--android-ndk" ]]; then
  cmc_android_sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
  cmc_sdkmanager="${cmc_android_sdk}/cmdline-tools/latest/bin/sdkmanager"
  cmc_flutter_extension="${FLUTTER_ROOT}/packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt"
  cmc_ndk_version="$(sed -nE 's/^[[:space:]]*val ndkVersion: String = "([0-9]+\.[0-9]+\.[0-9]+)"$/\1/p' "${cmc_flutter_extension}")"
  if [[ -z "${cmc_android_sdk}" || ! -x "${cmc_sdkmanager}" ||
    ! "${cmc_ndk_version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    printf 'SDK Android o versione NDK di Flutter non verificabile.\n' >&2
    exit 1
  fi

  cmc_ndk_directory="${cmc_android_sdk}/ndk/${cmc_ndk_version}"
  cmc_has_ndk() {
    local installed_version compiler
    [[ -f "${cmc_ndk_directory}/source.properties" ]] || return 1
    installed_version="$(sed -nE 's/^Pkg\.Revision[[:space:]]*=[[:space:]]*([^[:space:]]+)[[:space:]]*$/\1/p' \
      "${cmc_ndk_directory}/source.properties")"
    [[ "${installed_version}" == "${cmc_ndk_version}" ]] || return 1
    for compiler in "${cmc_ndk_directory}"/toolchains/llvm/prebuilt/*/bin/clang; do
      [[ ! -x "${compiler}" ]] || return 0
    done
    return 1
  }

  if ! cmc_has_ndk; then
    cmc_ndk_log="$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/cmc-ndk-install.XXXXXXXX")"
    trap 'rm -f -- "${cmc_ndk_log}"' EXIT
    for cmc_attempt in 1 2; do
      cmc_install_status=0
      LC_ALL=C timeout --kill-after=5s 180s "${cmc_sdkmanager}" \
        "--sdk_root=${cmc_android_sdk}" --install "ndk;${cmc_ndk_version}" \
        >"${cmc_ndk_log}" 2>&1 || cmc_install_status=$?
      cat "${cmc_ndk_log}"
      if [[ "${cmc_install_status}" == 0 ]] && cmc_has_ndk; then
        break
      fi
      if [[ "${cmc_attempt}" == 2 || "${cmc_install_status}" -ge 124 ]] ||
        ! grep -qiE 'Premature EOF|Unexpected end of (file|stream)|Connection reset|Read timed out' "${cmc_ndk_log}"; then
        printf 'NDK %s non installato o non verificabile.\n' "${cmc_ndk_version}" >&2
        exit "$((cmc_install_status == 0 ? 1 : cmc_install_status))"
      fi
      printf 'Download NDK interrotto. Una sola ripetizione del pacchetto %s.\n' "${cmc_ndk_version}"
    done
  fi
  printf 'NDK Android %s verificato.\n' "${cmc_ndk_version}"
fi
