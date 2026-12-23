#!/usr/bin/env bash
# The checks that gate a commit and a push: the hooks call this script and name
# no tool themselves.
#
#   scripts/check.sh [lint|core|app]    one stage, or all three with no argument
#
#   lint  SwiftFormat, SwiftLint, shellcheck, shfmt, actionlint, markdownlint,
#         plist and JSON validity, core-env guard. Needs the pinned tools
#         (scripts/tools.sh install). Reads the files of the tree it runs in.
#   core  the selected Xcode is the one in .xcode-version, then `swift test` for
#         the package.
#   app   `xcodebuild test` of AdAstraTV: builds every target, runs the app and
#         UI tests on the simulator named by $DESTINATION.
#
# Every failing check of a stage is reported, then the stage exits 1.
#
# Requires bash >= 4.4 (mapfile, and empty-array expansion under `set -u`). The
# guard re-execs under Homebrew's bash when `#!/usr/bin/env bash` found an older
# one, such as the macOS /bin/bash 3.2, and otherwise stops with the install hint.
if ((BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4))); then
  for b in /opt/homebrew/bin/bash /usr/local/bin/bash; do
    [ -x "$b" ] && exec "$b" "$0" "$@"
  done
  echo "ERROR: needs bash >= 4.4 (running $BASH_VERSION); install it with: brew install bash" >&2
  exit 1
fi

set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
# shellcheck source=scripts/hooks/_lib.sh disable=SC1091
. ./scripts/hooks/_lib.sh || exit 1
# shellcheck source=scripts/tools.sh disable=SC1091
. ./scripts/tools.sh || exit 1

stage_lint() {
  local fail=0
  if ! tools_ready; then
    tools_error
    return 1
  fi
  PATH="$(tools_dir)/bin:$PATH"
  export PATH

  banner "lint"
  step_bg "swiftformat" "scripts/tools.sh run swiftformat . (applies the format)" check_swiftformat_all
  step_bg "swiftlint" "scripts/tools.sh run swiftlint lint --strict" check_swiftlint_all
  step_bg "shellcheck" "scripts/tools.sh run shellcheck --severity=warning <file>" check_shell_all
  step_bg "shfmt" "scripts/tools.sh run shfmt -i 2 -ci -bn -d <file>" check_shfmt_all
  step_bg "actionlint" "scripts/tools.sh run actionlint" check_actionlint_all
  step_bg "markdownlint" "scripts/tools.sh run markdownlint-cli2 <file>" check_markdown_tracked
  step_bg "plist" "plutil -lint <file>" check_plists
  step_bg "json" "python3 -B -m json.tool <file>" check_json
  step_bg "core-env guard" "scripts/hooks/core-env-guard.sh" check_core_env_all
  step_wait || fail=1
  return "$fail"
}

stage_core() {
  local fail=0
  banner "core"
  step "xcode $(tr -d '[:space:]' <.xcode-version 2>/dev/null)" "xcodebuild -version" check_xcode_pin || fail=1
  step "package tests" "swift test --package-path Packages/AdAstraCore" check_package_tests || fail=1
  return "$fail"
}

stage_app() {
  local fail=0
  banner "app"
  step "app tests" "scripts/check.sh app (DESTINATION names the simulator)" check_app_tests || fail=1
  return "$fail"
}

usage() {
  echo "usage: scripts/check.sh [lint|core|app]" >&2
  exit 2
}

[ "$#" -le 1 ] || usage
case "${1:-}" in
  "") stages=(lint core app) ;;
  lint | core | app) stages=("$1") ;;
  *) usage ;;
esac

status=0
for stage in "${stages[@]}"; do
  "stage_$stage" || status=1
done

[ "$status" -eq 0 ] || {
  echo "checks failed: rerun the command each failing line names (checks: scripts/check.sh)." >&2
  exit 1
}
