#!/usr/bin/env bash
# The app stage: the development servers and the app tests. Sourced by
# scripts/check.sh after scripts/hooks/_lib.sh, never executed directly.

# Two builders may run the app stage at once, so the port is a variable.
devserver_port() { printf '%s' "${DEVSERVER_PORT:-8791}"; }
devserver_url() { printf 'http://127.0.0.1:%s' "$(devserver_port)"; }
devserver_catalog_url() { printf '%s/v1/catalog.json' "$(devserver_url)"; }

# The server's own output stays after the stage, so a failed run can be read.
devserver_log() { printf '.build/devserver-%s.log' "$(devserver_port)"; }

# The second simulator's server (DESTINATION_2) runs on the next port: `with_second_server <function>`.
with_second_server() { DEVSERVER_PORT=$(($(devserver_port) + 1)) "$@"; }

_DEVSERVER_PIDS=()

# Starts the development server in the calling shell. Run inside $(...), it
# would hold the capture's pipe open and the capture would never end.
# Ready means this process printed its "Serving" line, which comes after the
# bind: a port that answers may be another builder's server.
devserver_start() {
  local port deadline pid
  port=$(devserver_port)
  if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
    printf 'Port %s is already in use. See what holds it: lsof -nP -iTCP:%s -sTCP:LISTEN\n' "$port" "$port" >&2
    printf 'Stop it, or set DEVSERVER_PORT to another free port (DESTINATION_2 uses the next one too), for example: DEVSERVER_PORT=%s scripts/check.sh app.\n' "$((port + 1))" >&2
    return 1
  fi
  mkdir -p .build || return 1
  # Emptied here: the redirection below can run after the wait has begun to read
  # a "Serving" line left by the previous run.
  : >"$(devserver_log)"
  python3 -B Tools/devserver/devserver.py --scenario one-live --port "$port" \
    </dev/null >"$(devserver_log)" 2>&1 &
  pid=$!
  _DEVSERVER_PIDS+=("$pid")
  deadline=$((SECONDS + 5))
  until grep -q '^Serving ' "$(devserver_log)"; do
    if ! kill -0 "$pid" 2>/dev/null || ((SECONDS >= deadline)); then
      printf 'The development server did not start on port %s (DEVSERVER_PORT). Its output, kept in %s:\n' "$port" "$(devserver_log)" >&2
      cat "$(devserver_log)" >&2
      devserver_stop
      return 1
    fi
    sleep 0.2
  done
  curl -sf --max-time 2 -o /dev/null "$(devserver_catalog_url)" || {
    printf 'The development server on port %s (DEVSERVER_PORT) does not serve %s.\n' "$port" "$(devserver_catalog_url)" >&2
    devserver_stop
    return 1
  }
}

# Stops background jobs together: TERM to all, a wait of up to 5 s, then KILL.
# They take TERM, never the INT a background job of a script ignores.
stop_jobs() {
  local pid i alive
  for pid in "$@"; do kill -TERM "$pid" 2>/dev/null; done
  for ((i = 0; i < 25; i++)); do
    alive=0
    for pid in "$@"; do ! kill -0 "$pid" 2>/dev/null || alive=1; done
    ((alive)) || break
    sleep 0.2
  done
  for pid in "$@"; do
    ! kill -0 "$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null
  done
  return 0
}

# Safe to call twice and from a trap; stops every server started, so the first
# one stops when the second does not start.
devserver_stop() {
  local pids=("${_DEVSERVER_PIDS[@]}")
  _DEVSERVER_PIDS=()
  stop_jobs "${pids[@]}"
}

# Seconds each app test may run, and the most a test may be given, so that a
# test that never ends fails the stage instead of holding it for hours.
APP_TEST_ALLOWANCE=120
APP_TEST_MAXIMUM=180
APP_TEST_LIMITS=(-test-timeouts-enabled YES -default-test-execution-time-allowance "$APP_TEST_ALLOWANCE" -maximum-test-execution-time-allowance "$APP_TEST_MAXIMUM")

# Prints on stderr the tests of a result bundle that ended with the given result
# (Failed or Skipped), each with its failure messages below it. A test past its
# time allowance fails with a message that says so.
tests_with_result() {
  xcrun xcresulttool get test-results tests --path "$1" | python3 -B -I -c 'import json, sys
want = sys.argv[1]
def messages(nodes):
    for node in nodes:
        if node.get("nodeType") == "Failure Message":
            print("    " + node["name"], file=sys.stderr)
        messages(node.get("children", []))
def walk(nodes):
    for node in nodes:
        children = node.get("children", [])
        if node.get("nodeType") == "Test Case" and node.get("result") == want:
            print("  " + node.get("nodeIdentifier", node["name"]), file=sys.stderr)
            messages(children)
        walk(children)
walk(json.load(sys.stdin)["testNodes"])' "$2"
}

# Prints passed, failed, and skipped from a result bundle, and names the failed
# and skipped tests. `xcodebuild` reports success when tests skip, which they do
# when the server's address is missing, so a skipped test fails the stage.
app_test_results() {
  local bundle=$1 summary counts passed failed skipped
  summary=$(xcrun xcresulttool get test-results summary --path "$bundle" 2>&1) || {
    printf 'app tests: cannot read the result bundle %s:\n%s\n' "$bundle" "$summary" >&2
    return 1
  }
  counts=$(python3 -B -I -c 'import json, sys
s = json.load(sys.stdin)
print(s["passedTests"], s["failedTests"], s["skippedTests"])' <<<"$summary") || {
    printf 'app tests: the result bundle %s has no test counts\n' "$bundle" >&2
    return 1
  }
  read -r passed failed skipped <<<"$counts"
  note "app tests: $passed passed, $failed failed, $skipped skipped"
  if [ $((passed + failed + skipped)) -eq 0 ]; then
    printf 'app tests: the result bundle %s counts no test, so the run ran none\n' "$bundle" >&2
    return 1
  fi
  if [ "$failed" -ne 0 ]; then
    printf 'app tests: %s failed. A test may run %s s (%s s when it asks for more) and fails when it runs longer. Failed:\n' \
      "$failed" "$APP_TEST_ALLOWANCE" "$APP_TEST_MAXIMUM" >&2
    tests_with_result "$bundle" Failed
    printf 'Result bundle: %s\n' "$bundle" >&2
  fi
  if [ "$skipped" -ne 0 ]; then
    printf 'app tests: %s skipped, and a skipped test fails the stage. Tests that need the server skip when TEST_RUNNER_DEVSERVER (%s) is missing or does not reach them; the server'"'"'s output is in %s. Skipped:\n' \
      "$skipped" "${TEST_RUNNER_DEVSERVER:-not set}" "$(devserver_log)" >&2
    tests_with_result "$bundle" Skipped
  fi
  [ "$failed" -eq 0 ] && [ "$skipped" -eq 0 ] || return 1
  app_test_times "$bundle" >"$APP_TEST_TIMES"
}

# DESTINATION names the simulator; a builder sets the one it was given. The
# development server is up (devserver_start): the app reads its catalog, and the
# tests that need it read TEST_RUNNER_DEVSERVER.
check_app_tests() {
  local bundle=.build/app-tests.xcresult rc
  local -x TEST_RUNNER_DEVSERVER TEST_RUNNER_COMMIT_COUNT
  TEST_RUNNER_DEVSERVER=$(devserver_url)
  TEST_RUNNER_COMMIT_COUNT=$(git rev-list --count HEAD)
  rm -rf "$bundle"
  run_captured xcodebuild test -quiet -project AdAstraTV.xcodeproj -scheme AdAstraTV \
    -destination "${DESTINATION:-platform=tvOS Simulator,name=Apple TV 4K (4th generation)}" \
    -derivedDataPath .build/dd -resultBundlePath "$bundle" "${APP_TEST_LIMITS[@]}" \
    "CATALOG_URL=$(devserver_catalog_url)"
  rc=$?
  if [ -d "$bundle" ]; then
    app_test_results "$bundle" || rc=1
  elif [ "$rc" -eq 0 ]; then
    printf 'app tests: xcodebuild left no result bundle at %s, so skipped tests cannot be counted\n' "$bundle" >&2
    rc=1
  fi
  return "$rc"
}

# DESTINATION_2 runs half the tests on a second simulator, against a second server.
# The server's address is a plist value of the build, so the second simulator gets
# a copy of the built products with that value changed in each Info.plist that holds
# it, signed ad hoc again from the inside out. A copy by APFS clone costs no disk.
app_second_products() {
  local from=$1 to=$2 url=$3 file patched=0
  rm -rf "$to"
  /bin/cp -cR "$from" "$to" || return 1
  while IFS= read -r file; do
    /usr/libexec/PlistBuddy -c "Set :CATALOG_URL $url" "$file" || return 1
    patched=$((patched + 1))
  done < <(grep -rl --include=Info.plist CATALOG_URL "$to")
  [ "$patched" -gt 0 ] || { printf 'app tests: no Info.plist of the build holds CATALOG_URL\n' >&2 && return 1; }
  while IFS= read -r file; do
    run_captured codesign --force --sign - --preserve-metadata=identifier,entitlements,flags "$file" || return 1
  done < <(find "$to" \( -name '*.appex' -o -name '*.xctest' -o -name '*.app' \) | awk '{print length, $0}' | sort -rn | cut -d' ' -f2-)
  if grep -rlaF --include=Info.plist "$(devserver_url)" "$to"; then
    printf 'app tests: the copy for the second simulator still names the first server, %s\n' "$(devserver_url)" >&2
    return 1
  fi
}

# Prints the tests of the build, one `target/class/method()` per line. A class
# without tests lists as `target/class` and is left out.
app_all_tests() {
  rm -f .build/enumerated.json
  run_captured xcodebuild test-without-building -enumerate-tests -test-enumeration-style flat \
    -test-enumeration-format json -test-enumeration-output-path .build/enumerated.json \
    -xctestrun "$1" -destination "$2" -derivedDataPath .build/dd >&2 || return 1
  python3 -B -I -c 'import json, sys
for test in json.load(open(sys.argv[1]))["values"][0]["enabledTests"]:
    if test["identifier"].count("/") == 2:
        print(test["identifier"])' .build/enumerated.json | sort
}

# The seconds each test took in the last run that passed, `target/class/method() seconds` per line.
APP_TEST_TIMES=.build/app-test-times.txt

# Reads the test list on stdin and prints the classes the first simulator runs,
# one `target/class` per line (a unit-test target whole, in one piece): the two
# sides get the same load by the seconds in $APP_TEST_TIMES. A test missing there
# counts as the average of its kind. With no times at all a UI test counts 1 and
# a unit test 1/75, about the ratio of the time they take.
app_first_side() {
  python3 -B -I -c 'import collections, os, sys
def is_ui(test):
    return test.split("/")[0].endswith("UITests")
seconds = {}
if os.path.exists(sys.argv[1]):
    for line in open(sys.argv[1]):
        test, taken = line.rsplit(" ", 1)
        seconds[test] = float(taken)
average = {True: 1, False: 1 / 75}
if seconds:
    ui = [taken for test, taken in seconds.items() if is_ui(test)]
    unit = [taken for test, taken in seconds.items() if not is_ui(test)]
    average = {True: sum(ui) / max(len(ui), 1), False: sum(unit) / max(len(unit), 1)}
cost = collections.Counter()
for test in sys.stdin.read().splitlines():
    target, name, _ = test.split("/")
    cost[target + "/" + name if is_ui(test) else target] += seconds.get(test, average[is_ui(test)])
load, first = [0, 0], []
for item, weight in sorted(cost.items(), key=lambda pair: (-pair[1], pair[0])):
    side = 0 if load[0] <= load[1] else 1
    load[side] += weight
    if side == 0:
        first.append(item)
print("\n".join(sorted(first)))
print("app tests: planned load %.0f and %.0f" % tuple(load), file=sys.stderr)' "$APP_TEST_TIMES"
}

# The tests a result bundle holds, one `target/class/method() seconds` per line.
app_test_times() {
  xcrun xcresulttool get test-results tests --path "$1" | python3 -B -I -c 'import json, sys
def walk(nodes, target=""):
    for node in nodes:
        if node.get("nodeType", "").endswith("test bundle"):
            target = node["name"]
        if node.get("nodeType") == "Test Case":
            print("%s/%s %.3f" % (target, node["nodeIdentifier"], node.get("durationInSeconds", 0)))
        walk(node.get("children", []), target)
walk(json.load(sys.stdin)["testNodes"])'
}

# The tests a result bundle holds, one `target/class/method()` per line.
app_ran_tests() {
  app_test_times "$1" | sed 's/ [^ ]*$//' | sort
}

# app_check_coverage <all> <ran 1> <ran 2>: files of test names. Every test of the
# build ran once, no other test ran, and each side ran some.
app_check_coverage() {
  local rc=0 side out
  for side in "$2" "$3"; do
    [ -s "$side" ] || { printf 'app tests: %s lists no test, so that side ran none\n' "$side" >&2 && rc=1; }
  done
  out=$(sort "$2" "$3" | uniq -d)
  [ -z "$out" ] || { rc=1 && printf 'app tests: ran twice:\n%s\n' "$out" | head -12 >&2; }
  out=$(comm -23 <(sort -u "$1") <(sort -u "$2" "$3"))
  [ -z "$out" ] || { rc=1 && printf 'app tests: ran on neither side:\n%s\n' "$out" | head -12 >&2; }
  out=$(comm -13 <(sort -u "$1") <(sort -u "$2" "$3"))
  [ -z "$out" ] || { rc=1 && printf 'app tests: ran, but not in the list of the build:\n%s\n' "$out" | head -12 >&2; }
  return "$rc"
}

_APP_SIDE_PIDS=()

app_stop_sides() {
  local pids=("${_APP_SIDE_PIDS[@]}")
  _APP_SIDE_PIDS=()
  stop_jobs "${pids[@]}"
}

# app_start_side <n> <destination> <xctestrun> <xcodebuild option>...: the tests
# of one side, in the background, against the server of that side.
app_start_side() {
  local n=$1 destination=$2 xctestrun=$3 server
  shift 3
  server=$(devserver_url)
  [ "$n" -eq 1 ] || server=$(with_second_server devserver_url)
  rm -rf ".build/app-tests-$n.xcresult"
  TEST_RUNNER_DEVSERVER=$server xcodebuild test-without-building -quiet -xctestrun "$xctestrun" \
    -destination "$destination" -derivedDataPath .build/dd -resultBundlePath ".build/app-tests-$n.xcresult" \
    -parallel-testing-enabled NO "${APP_TEST_LIMITS[@]}" "$@" >".build/app-tests-$n.log" 2>&1 &
  _APP_SIDE_PIDS+=("$!")
}

# DESTINATION and DESTINATION_2 name two simulators; both servers are up. One
# build, then the two halves of the tests side by side.
check_app_tests_split() {
  local products=.build/dd/Build/Products runs rc=0 rc1 rc2 n
  local -x TEST_RUNNER_DEVSERVER TEST_RUNNER_COMMIT_COUNT
  TEST_RUNNER_DEVSERVER=$(devserver_url)
  TEST_RUNNER_COMMIT_COUNT=$(git rev-list --count HEAD)
  if [ -z "${DESTINATION:-}" ] || [ "$DESTINATION" = "${DESTINATION_2:-}" ]; then
    printf 'app tests: DESTINATION_2 needs DESTINATION set to a different simulator (DESTINATION=%s, DESTINATION_2=%s)\n' "${DESTINATION:-}" "${DESTINATION_2:-}" >&2
    return 1
  fi
  rm -f "$products"/*.xctestrun
  run_captured xcodebuild build-for-testing -quiet -project AdAstraTV.xcodeproj -scheme AdAstraTV \
    -destination "$DESTINATION" -derivedDataPath .build/dd "CATALOG_URL=$(devserver_catalog_url)" || return 1
  runs=("$products"/*.xctestrun)
  [ "${#runs[@]}" -eq 1 ] && [ -f "${runs[0]}" ] || { printf 'app tests: the build wrote %s test run files, not one\n' "${#runs[@]}" >&2 && return 1; }
  app_second_products "$products" "$products-2" "$(with_second_server devserver_catalog_url)" || return 1
  app_all_tests "${runs[0]}" "$DESTINATION" >.build/app-tests-all.txt || return 1
  app_first_side <.build/app-tests-all.txt >.build/app-tests-first.txt || return 1
  app_start_side 1 "$DESTINATION" "${runs[0]}" -only-testing "@.build/app-tests-first.txt"
  app_start_side 2 "${DESTINATION_2:-}" "$products-2/${runs[0]##*/}" -skip-testing "@.build/app-tests-first.txt"
  wait "${_APP_SIDE_PIDS[0]}"
  rc1=$?
  wait "${_APP_SIDE_PIDS[1]}"
  rc2=$?
  _APP_SIDE_PIDS=()
  for n in 1 2; do
    [ -d ".build/app-tests-$n.xcresult" ] || {
      printf 'app tests: side %s left no result bundle. The end of its output, in .build/app-tests-%s.log:\n' "$n" "$n" >&2
      tail -n 20 ".build/app-tests-$n.log" >&2
      return 1
    }
    app_ran_tests ".build/app-tests-$n.xcresult" >".build/app-tests-ran-$n.txt"
  done
  rm -rf .build/app-tests.xcresult
  xcrun xcresulttool merge .build/app-tests-1.xcresult .build/app-tests-2.xcresult --output-path .build/app-tests.xcresult >/dev/null || return 1
  app_test_results .build/app-tests.xcresult || rc=1
  app_check_coverage .build/app-tests-all.txt .build/app-tests-ran-1.txt .build/app-tests-ran-2.txt || rc=1
  [ "$rc1" -eq 0 ] && [ "$rc2" -eq 0 ] || { printf 'app tests: the sides exited with status %s and %s (output in .build/app-tests-N.log)\n' "$rc1" "$rc2" >&2 && rc=1; }
  return "$rc"
}
