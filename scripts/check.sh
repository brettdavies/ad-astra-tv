#!/usr/bin/env bash
# The checks behind the hooks and a merge: the hooks call this script and name no
# tool themselves. The pre-commit hook runs lint, the pre-push hook runs lint,
# core and, when what the app is built from changed, build, and app is run by
# hand, once before a merge.
#
#   scripts/check.sh [lint|core|build|app]    one stage, or lint, core and app
#                                             with no argument
#
#   lint  SwiftFormat, SwiftLint, shellcheck, shfmt, actionlint, markdownlint,
#         plist and JSON validity, core-env guard. Needs the pinned tools
#         (scripts/tools.sh install). Reads the files of the tree it runs in.
#   core  the selected Xcode is the one in .xcode-version, then, together, `swift
#         test` for the package and the development server's own tests.
#   build `xcodebuild build-for-testing` of AdAstraTV, its tests included, for
#         any tvOS simulator, which starts none. app builds the same, so it is not
#         part of a run of all.
#   app   starts Tools/devserver/devserver.py on port $DEVSERVER_PORT (8791 by
#         default), then `xcodebuild test` of AdAstraTV against it: builds every
#         target, runs the app and UI tests on the simulator named by
#         $DESTINATION. A skipped test fails the stage. The server stops when
#         the stage ends, however it ends. With $DESTINATION_2 set too, one
#         build, a second server on the next port, and half the tests (a split by
#         class, by the time each test took in the last run that passed) on each
#         simulator at once; the stage fails when a test of the build did not run
#         exactly once.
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
# shellcheck source=scripts/hooks/_app.sh disable=SC1091
. ./scripts/hooks/_app.sh || exit 1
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
  step_bg "swiftformat" "swiftformat failed (apply the format: scripts/tools.sh run swiftformat .)" check_swiftformat_all
  step_bg "swiftlint" "swiftlint failed (rerun: scripts/check.sh lint)" check_swiftlint_all
  step_bg "shellcheck" "shellcheck failed (rerun: scripts/check.sh lint)" check_shell_all
  step_bg "shfmt" "shfmt failed (apply the layout: scripts/tools.sh run shfmt -i 2 -ci -bn -w scripts)" check_shfmt_all
  step_bg "actionlint" "actionlint failed (rerun: scripts/check.sh lint)" check_actionlint_all
  step_bg "markdownlint" "markdownlint failed (rerun: scripts/check.sh lint)" check_markdown_tracked
  step_bg "plist" "plist check failed (rerun: scripts/check.sh lint)" check_plists
  step_bg "json" "json check failed (rerun: scripts/check.sh lint)" check_json
  step_bg "core-env guard" "core-env guard failed (rerun: scripts/check.sh lint)" check_core_env_all
  step_wait || fail=1
  return "$fail"
}

stage_core() {
  local fail=0
  banner "core"
  step "xcode $(tr -d '[:space:]' <.xcode-version 2>/dev/null)" "Xcode check failed (rerun: scripts/check.sh core)" check_xcode_pin || fail=1
  step_bg "package tests" "package tests failed (rerun: swift test --package-path Packages/AdAstraCore)" check_package_tests
  step_bg "server tests" "server tests failed (rerun: python3 -B -m unittest discover -s Tools/devserver)" check_devserver_tests
  step_wait || fail=1
  return "$fail"
}

stage_build() {
  banner "build"
  step "app build" "app build failed (rerun: scripts/check.sh build)" check_app_build
}

stage_app() {
  local fail=0 tests=check_app_tests
  banner "app"
  # Set here, after any step_bg of an earlier stage replaced the EXIT trap. The
  # server ignores the INT of a Ctrl-C, so a signal exits, and the exit stops it.
  trap 'trap "" INT TERM; app_stop_sides; devserver_stop' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  [ -z "${DESTINATION_2:-}" ] || tests=check_app_tests_split
  if step "development server at $(devserver_catalog_url)" "development server did not start (rerun: scripts/check.sh app; DEVSERVER_PORT names a free port)" devserver_start \
    && { [ -z "${DESTINATION_2:-}" ] || step "second development server at $(with_second_server devserver_catalog_url)" "second development server did not start (rerun: scripts/check.sh app; DEVSERVER_PORT and the next port must be free)" with_second_server devserver_start; }; then
    step "app tests" "app tests failed (rerun: scripts/check.sh app; DESTINATION names the simulator, DESTINATION_2 a second one, DEVSERVER_PORT the server's port; the server's output is in $(devserver_log))" "$tests" || fail=1
  else
    fail=1
  fi
  devserver_stop
  return "$fail"
}

usage() {
  echo "usage: scripts/check.sh [lint|core|build|app]" >&2
  exit 2
}

[ "$#" -le 1 ] || usage
case "${1:-}" in
  -h | --help)
    echo "usage: scripts/check.sh [lint|core|build|app]   (no argument runs lint, core and app, one after another)"
    echo "environment: DESTINATION names the simulator, and DESTINATION_2 a second one to run half the tests on; DEVSERVER_PORT (8791 by default) is the port of the development server the app stage starts, and the next port serves the second simulator"
    exit 0
    ;;
  "") stages=(lint core app) ;;
  lint | core | build | app) stages=("$1") ;;
  *) usage ;;
esac

status=0
for stage in "${stages[@]}"; do
  "stage_$stage" || status=1
done

[ "$status" -eq 0 ] || exit 1
