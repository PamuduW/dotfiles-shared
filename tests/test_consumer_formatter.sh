#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# Exercise the consumer's actual setup step, as the workflow runner would.
setup="$(awk '
  /^  consumers:$/ { consumers=1 }
  consumers && /name: Install tooling$/ { tooling=1 }
  tooling && /^        run: \|$/ { body=1; next }
  body && !/^          / { exit }
  body { print substr($0, 11) }
' "$root/.github/workflows/validate.yml")"
[[ -n "$setup" ]]
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
export RUNNER_TEMP="$fixture/runner" GITHUB_PATH="$fixture/github-path"
mkdir -p "$fixture/bin" "$fixture/consumer/.github/scripts" "$RUNNER_TEMP"
export PATH="$fixture/bin:$PATH"
cd "$fixture/consumer"
cat >"$fixture/bin/sudo" <<'SH'
#!/bin/bash
set -eu
case "$*" in
*' install '*' shfmt'*) printf '#!/bin/sh\necho distro\n' >"${0%/*}/shfmt"; chmod +x "${0%/*}/shfmt" ;;
esac
SH
printf '#!/bin/sh\nexit 0\n' >"$fixture/bin/pipx"
chmod +x "$fixture/bin/sudo" "$fixture/bin/pipx"
touch "$GITHUB_PATH"
bash -e -o pipefail -c "$setup"
[[ ! -s "$GITHUB_PATH" && "$(shfmt)" == distro ]]

cat >.github/scripts/fetch-shfmt.sh <<'SH'
set -eu
[[ "${FAIL_VERIFY:-0}" == 0 ]] || exit 19
mkdir -p -- "$1"
printf '#!/bin/sh\necho verified\n' >"$1/shfmt"
chmod +x "$1/shfmt"
SH
status=0
FAIL_VERIFY=1 bash -e -o pipefail -c "$setup" || status=$?
[[ "$status" == 19 && ! -s "$GITHUB_PATH" ]]
bash -e -o pipefail -c "$setup"
[[ "$(PATH="$(<"$GITHUB_PATH"):$PATH" shfmt)" == verified ]]
printf 'ok - legacy consumers use distro shfmt and verified formatter failures stop the gate\n'
