#!/usr/bin/env bash
# The app stage: the development servers and the app tests. Sourced by
# scripts/check.sh after scripts/hooks/_lib.sh, never executed directly.

# Two builders may run the app stage at once, so the port is a variable.
devserver_port() { printf '%s' "${DEVSERVER_PORT:-8791}"; }
devserver_url() { printf 'http://127.0.0.1:%s' "$(devserver_port)"; }
devserver_catalog_url() { printf '%s/v1/catalog.json' "$(devserver_url)"; }

# The server's own output stays after the stage, so a failed run can be read.
devserver_log() { printf '.build/devserver.log'; }

_DEVSERVER_PID=''

# Starts the development server in the calling shell. Run inside $(...), it
# would hold the capture's pipe open and the capture would never end.
# Ready means this process printed its "Serving" line, which comes after the
# bind: a port that answers may be another builder's server.
devserver_start() {
  local port deadline
  port=$(devserver_port)
  if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
    printf 'DEVSERVER_PORT=%s is already in use. See what holds it: lsof -nP -iTCP:%s -sTCP:LISTEN\n' "$port" "$port" >&2
    printf 'Stop it, or pick another port, for example: DEVSERVER_PORT=%s scripts/check.sh app.\n' "$((port + 1))" >&2
    return 1
  fi
  mkdir -p .build || return 1
  # Emptied here: the redirection below can run after the wait has begun to read
  # a "Serving" line left by the previous run.
  : >"$(devserver_log)"
  python3 -B Tools/devserver/devserver.py --scenario one-live --port "$port" \
    </dev/null >"$(devserver_log)" 2>&1 &
  _DEVSERVER_PID=$!
  deadline=$((SECONDS + 5))
  until grep -q '^Serving ' "$(devserver_log)"; do
    if ! kill -0 "$_DEVSERVER_PID" 2>/dev/null || ((SECONDS >= deadline)); then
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

# Safe to call twice and from a trap. The server takes TERM, never the INT a
# background job of a script ignores.
devserver_stop() {
  local pid=$_DEVSERVER_PID i
  _DEVSERVER_PID=''
  if [ -n "$pid" ]; then
    kill -TERM "$pid" 2>/dev/null
    for ((i = 0; i < 25; i++)); do
      kill -0 "$pid" 2>/dev/null || break
      sleep 0.2
    done
    ! kill -0 "$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null
  fi
  return 0
}

# Seconds each app test may run, and the most a test may be given, so that a
# test that never ends fails the stage instead of holding it for hours.
APP_TEST_ALLOWANCE=120
APP_TEST_MAXIMUM=180

# Prints on stderr the tests of a result bundle that ended with the given result
# (Failed or Skipped), each with its failure messages below it. A test past its
# time allowance fails with a message that says so.
tests_with_result() {
  xcrun xcresulttool get test-results tests --path "$1" | python3 -B -I -c 'import json, sys
want = sys.argv[1]
def walk(nodes):
    for node in nodes:
        children = node.get("children", [])
        if node.get("nodeType") == "Test Case" and node.get("result") == want:
            print("  " + node.get("nodeIdentifier", node["name"]), file=sys.stderr)
            for child in children:
                if child.get("nodeType") == "Failure Message":
                    print("    " + child["name"], file=sys.stderr)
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
  [ "$failed" -eq 0 ] && [ "$skipped" -eq 0 ]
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
    -derivedDataPath .build/dd -resultBundlePath "$bundle" \
    -test-timeouts-enabled YES -default-test-execution-time-allowance "$APP_TEST_ALLOWANCE" \
    -maximum-test-execution-time-allowance "$APP_TEST_MAXIMUM" \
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
