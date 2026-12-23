#!/usr/bin/env bash
# Canonical version: 2026.12.20 (generic)
#
# Shared helpers for the checks. Sourced by scripts/check.sh and
# scripts/hooks/pre-push, never executed directly.
#
# Seeded to: scripts/hooks/_lib.sh
# Activate the pair per clone: git config core.hooksPath scripts/hooks
#
# Contract every check_* helper honours, so the two hooks stay interchangeable:
#   - takes the file list as positional arguments (the *_all variants take none)
#   - returns 0 on a pass, $HOOK_SKIPPED when it did not run, and the tool's own
#     exit status on a failure. Three outcomes, not two: a skip that returned 0
#     would print a pass line, which is the lie the skip notice exists to
#     prevent.
#   - announces a skip caused by a missing tool on stderr. A silent skip is
#     indistinguishable from a passing check, which is how an under-provisioned
#     machine comes to look green. An empty file list is not announced: nothing
#     of a given type in scope is not a gap in the gate.
#   - is driven by `step`, which turns those three outcomes into output and a
#     0/1 status every caller aggregates the same way: `step ... || fail=1`.
#
# Callers cd to the repo root before sourcing, so relative paths resolve.
#
# CUSTOMIZE: this library ships the checks the two templates use. Drop the
# helpers a project has no use for rather than carrying dead code, and add a
# project's own checks here, not inline in one hook, whenever both hooks need
# them.

# Require bash >= 4.4: mapfile, and safe empty-array expansion under `set -u`.
# Sourced, so return rather than exit, which would kill an interactive shell;
# the sourcing hook aborts on the non-zero return. The hooks re-exec under a
# newer bash before they source this, so this fires only for another caller.
if ((BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4))); then
  printf 'error: bash >= 4.4 required, but this is bash %s.\n' "${BASH_VERSION:-unknown}" >&2
  printf 'Install a newer bash: brew install bash\n' >&2
  # shellcheck disable=SC2317  # `exit` runs only when executed rather than sourced
  return 1 2>/dev/null || exit 1
fi

# ---------------------------------------------------------------------------
# Output and step dispatch
# ---------------------------------------------------------------------------

# Colour only when stdout is a terminal: a hook run through a pager, a CI log,
# or an agent harness should not carry escape codes.
if [ -t 1 ]; then
  _HOOK_RED=$'\033[0;31m'
  _HOOK_GREEN=$'\033[0;32m'
  _HOOK_BOLD=$'\033[1m'
  _HOOK_DIM=$'\033[2m'
  _HOOK_RESET=$'\033[0m'
else
  _HOOK_RED=''
  _HOOK_GREEN=''
  _HOOK_BOLD=''
  _HOOK_DIM=''
  _HOOK_RESET=''
fi

banner() { printf '%s%s%s\n' "$_HOOK_BOLD" "$1" "$_HOOK_RESET"; }
pass() { printf '  %s✓%s %s\n' "$_HOOK_GREEN" "$_HOOK_RESET" "$1"; }
step_failed() { printf '  %s✗%s %s\n' "$_HOOK_RED" "$_HOOK_RESET" "$1" >&2; }
note() { printf '  %s-%s %s\n' "$_HOOK_DIM" "$_HOOK_RESET" "$1"; }

# The status meaning "this check did not run": distinct from both 0 and a tool
# failure, so `step` can tell a skip from a pass.
HOOK_SKIPPED=99

# Every announced skip goes through here, so no missing tool skips silently.
# Returns HOOK_SKIPPED, so a check guards with `have foo || skip ... || return`.
skip() {
  printf '  - %s (skipped: %s)\n' "$1" "$2" >&2
  return "$HOOK_SKIPPED"
}

have() { command -v "$1" >/dev/null 2>&1; }

# Run one check and report it. `label` names the pass line, `hint` names the
# command to rerun after a failure. Returns 0 on a pass or a skip, 1 on a
# failure.
step() {
  local label="$1" hint="$2" rc
  shift 2
  "$@"
  rc=$?
  if [ "$rc" -eq 0 ]; then
    pass "$label"
  elif [ "$rc" -ne "$HOOK_SKIPPED" ]; then
    step_failed "$hint"
    return 1
  fi
}

# Checks that share no resource run together, so the slowest one sets the
# wall-clock instead of the sum. Each buffers its own output and status;
# step_wait replays them in the order they were queued, so the report reads the
# same as a serial run whatever order they finished in.
#
# Never queue two checks that contend for the same lock. Every cargo step takes
# the build lock, so queueing them wins nothing and only hides the contention.
# Anything asserting on wall-clock (a startup-latency budget, a timing test)
# must run alone, before the queue, for the same reason.
_HOOK_BG_DIR=''
_HOOK_BG_LABEL=()
_HOOK_BG_HINT=()

_hook_bg_cleanup() {
  [ -n "$_HOOK_BG_DIR" ] && rm -rf "$_HOOK_BG_DIR"
  _HOOK_BG_DIR=''
  _HOOK_BG_LABEL=()
  _HOOK_BG_HINT=()
  return 0
}

# step_bg <label> <hint> <command>...: queue a check. Same contract as `step`.
step_bg() {
  local label="$1" hint="$2" slot
  shift 2
  if [ -z "$_HOOK_BG_DIR" ]; then
    _HOOK_BG_DIR="$(mktemp -d)"
    # step_wait cleans up on the happy path; the trap covers an early exit.
    trap '_hook_bg_cleanup' EXIT
  fi
  slot="${#_HOOK_BG_LABEL[@]}"
  _HOOK_BG_LABEL+=("$label")
  _HOOK_BG_HINT+=("$hint")
  {
    "$@" >"$_HOOK_BG_DIR/$slot.out" 2>&1
    printf '%s' "$?" >"$_HOOK_BG_DIR/$slot.rc"
  } &
}

# Wait for every queued check and report them in queue order. Returns 1 if any
# failed, 0 when all passed or skipped, matching `step`.
step_wait() {
  local rc=0 i status
  [ -n "$_HOOK_BG_DIR" ] || return 0
  wait
  for i in "${!_HOOK_BG_LABEL[@]}"; do
    status="$(cat "$_HOOK_BG_DIR/$i.rc" 2>/dev/null || true)"
    if [ -s "$_HOOK_BG_DIR/$i.out" ]; then
      cat "$_HOOK_BG_DIR/$i.out" >&2
    fi
    if [ "$status" = "0" ]; then
      pass "${_HOOK_BG_LABEL[$i]}"
    elif [ "$status" != "$HOOK_SKIPPED" ]; then
      step_failed "${_HOOK_BG_HINT[$i]}"
      rc=1
    fi
  done
  _hook_bg_cleanup
  return "$rc"
}

# ---------------------------------------------------------------------------
# Git environment
# ---------------------------------------------------------------------------

# without_git_repo_env <command>...: run a command, or a function from this
# library, in a subshell without git's repository variables.
#
# Git exports GIT_DIR into a hook started from a linked worktree, and
# GIT_INDEX_FILE into pre-commit. A tool that runs git in another directory
# under them (a test that builds a scratch repository, cargo-deny's advisory
# fetch, a build reading --show-toplevel) acts on this repository instead: it
# commits onto the branch, resets it, or resolves the wrong top level.
# Pre-push clears them at its top, because git starts a hook at the worktree
# root and discovery finds the same repository. Pre-commit keeps them and wraps
# such a tool here, because its staged set has to come from the temporary index
# of `commit -a` and `commit <paths>`.
without_git_repo_env() (
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY \
    GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_PREFIX GIT_NAMESPACE
  "$@"
)

# ---------------------------------------------------------------------------
# Push scope
# ---------------------------------------------------------------------------

# push_only_deletes: true when every ref line git hands pre-push on stdin,
# `<local ref> <local sha> <remote ref> <remote sha>`, deletes a remote ref.
# A delete carries an all-zero local sha (40 zeros, or 64 in a SHA-256
# repository) and delivers no commit for any check to read.
#
# False, so the checks run, when stdin is a terminal (the hook run by hand),
# when it carries no ref lines, and when it stays open for
# HOOK_STDIN_WAIT_SECONDS (default 5) with no next line. Git writes its lines
# and closes stdin at once, so a real push never waits.
#
# Stdin can be read only once, so every line read is left in HOOK_PUSH_REFS
# for a later step that needs the refs too.
push_only_deletes() {
  local wait_s="${HOOK_STDIN_WAIT_SECONDS:-5}" line local_ref local_sha rc deletes=0 others=0
  HOOK_PUSH_REFS=''
  [ -t 0 ] && return 1
  while :; do
    rc=0
    IFS= read -r -t "$wait_s" line || rc=$?
    # At end of input read returns 1 but still fills line with a last line
    # that has no newline, which counts like any other.
    [ "$rc" -eq 0 ] || { [ "$rc" -le 128 ] && [ -n "$line" ]; } || break
    HOOK_PUSH_REFS+="$line"$'\n'
    read -r local_ref local_sha _ <<<"$line"
    [ -n "$local_ref" ] || continue
    if [[ "$local_sha" =~ ^0+$ ]]; then
      deletes=$((deletes + 1))
    else
      others=$((others + 1))
    fi
  done
  # read returns above 128 on a timeout and 1 at end of input.
  [ "$rc" -le 128 ] && [ "$deletes" -gt 0 ] && [ "$others" -eq 0 ]
}

# push_only_known_commits REMOTE: true when every ref line push_only_deletes
# kept in HOOK_PUSH_REFS deletes or names a commit a REMOTE remote-tracking
# branch already reaches, as a tag or a new branch at a pushed commit does, and
# at least one line names a commit. rev-list peels an annotated tag to its
# commit. False, so the checks run, with no REMOTE (the hook run by hand) and
# with no line that names a commit. A push to a URL instead of a remote name
# matches no remote-tracking branch, so every commit it carries counts as new.
push_only_known_commits() {
  local remote="${1:-}" local_sha known=0
  [ -n "$remote" ] || return 1
  while read -r _ local_sha _; do
    [ -n "${local_sha:-}" ] || continue
    [[ "$local_sha" =~ ^0+$ ]] && continue
    brings_new_commits "$remote" "$local_sha" && return 1
    known=$((known + 1))
  done <<<"${HOOK_PUSH_REFS:-}"
  [ "$known" -gt 0 ]
}

# brings_new_commits REMOTE SHA: true when SHA reaches a commit no REMOTE
# remote-tracking branch reaches, and when git cannot read SHA.
brings_new_commits() {
  local out
  out=$(git rev-list -n 1 "$2" --not --remotes="$1" 2>/dev/null) || return 0
  [ -n "$out" ]
}

# pushed_paths [REMOTE]: prints each path the pushed commits change, one per
# line, from the ref lines push_only_deletes keeps in HOOK_PUSH_REFS. A delete
# carries no content, and with REMOTE neither does a ref that brings it no new
# commit, so a tag pushed beside a branch leaves the scope to the branch. A ref
# the remote has compares remote..local; a new ref prints what new_ref_paths
# finds. Returns 1, so the caller checks everything, when there are no ref
# lines (the hook run by hand), when new_ref_paths finds nothing to read a new
# ref against, or when a range cannot be read.
pushed_paths() {
  local remote="${1:-}" local_sha remote_sha files out=''
  [ -n "${HOOK_PUSH_REFS:-}" ] || return 1
  while read -r _ local_sha _ remote_sha; do
    [ -n "${local_sha:-}" ] || continue
    [[ "$local_sha" =~ ^0+$ ]] && continue
    if [ -n "$remote" ] && ! brings_new_commits "$remote" "$local_sha"; then
      continue
    fi
    if [[ "${remote_sha:-}" =~ ^0+$ ]]; then
      files=$(new_ref_paths "$remote" "$local_sha") || return 1
    else
      files=$(git diff --name-only --no-renames "$remote_sha..$local_sha" 2>/dev/null) || return 1
    fi
    out+="$files"$'\n'
  done <<<"$HOOK_PUSH_REFS"
  printf '%s' "$out" | grep -v '^$' | sort -u
  return 0
}

# new_ref_paths REMOTE SHA: prints what each commit SHA reaches changes, for
# the commits no REMOTE remote-tracking branch reaches, or none HOOK_PUSH_BASE
# reaches when it is set, so a hotfix branch cut from a squash-merged main is
# read by its own commits alone. A merge prints what it changes on its first
# parent: two known lines merged make a tree no check has read.
# Returns 1 with no REMOTE, with a REMOTE that has no remote-tracking branch (a
# push to a URL, a first push), and with a HOOK_PUSH_BASE that names no commit.
new_ref_paths() {
  local remote=$1 sha=$2 base="${HOOK_PUSH_BASE:-}" known
  if [ -n "$base" ]; then
    git rev-parse --verify --quiet "$base^{commit}" >/dev/null || return 1
    known=("$base")
  else
    [ -n "$remote" ] || return 1
    [ -n "$(git for-each-ref --count=1 "refs/remotes/$remote/")" ] || return 1
    known=(--remotes="$remote")
  fi
  git log --format= --name-only --no-renames --diff-merges=first-parent "$sha" --not "${known[@]}" 2>/dev/null
}

# needs_cargo: true when the paths in $1 (one per line) can change what cargo
# builds, tests, documents or packages, by the repo's scripts/cargo-inputs.sh
# (vendored from the rust-tool-release skill, the classifier CI's change-scope
# job runs). Without the classifier, or when it fails, the answer is true, so
# the cargo steps run.
needs_cargo() {
  local inputs
  [ -f scripts/cargo-inputs.sh ] || return 0
  inputs=$(bash scripts/cargo-inputs.sh <<<"$1") || return 0
  [ -n "$inputs" ]
}

# ---------------------------------------------------------------------------
# File selection
# ---------------------------------------------------------------------------

# Tracked paths matching the given pathspecs that still exist on disk. A file
# deleted from the working tree but not yet committed stays in the index, so
# `git ls-files` still lists it, and the linter would fail trying to open it.
tracked() {
  local f
  while IFS= read -r f; do
    [ -e "$f" ] && printf '%s\n' "$f"
  done < <(git ls-files -- "$@")
}

# ---------------------------------------------------------------------------
# Rust
# ---------------------------------------------------------------------------

# Both preconditions every cargo step shares: the toolchain is installed and
# this is a cargo workspace. Checked by file rather than by letting cargo fail,
# so a non-Rust repo that seeded the pair reports a skip instead of an error.
cargo_ready() {
  have cargo || skip "$1" "cargo not installed" || return
  [ -f Cargo.toml ] || skip "$1" "no Cargo.toml in the repo root" || return
}

# Format check, run when a staged .rs file is passed. Through `cargo fmt`, not
# rustfmt per file: cargo formats each workspace member under its own edition
# and rustfmt.toml, and never reaches a .rs file no target builds, such as a
# test fixture. rustfmt alone parses every file under one edition, so an
# edition-2024 let chain fails it. Like CI's fmt job, it checks the whole
# working tree, not only the staged files.
check_rustfmt() {
  [ "$#" -gt 0 ] || return "$HOOK_SKIPPED"
  check_cargo_fmt
}

# Whole-crate format check, the pre-push mirror of check_rustfmt.
check_cargo_fmt() {
  cargo_ready "fmt" || return
  cargo fmt -- --check
}

# Warnings-as-errors, CI's RUSTFLAGS=-Dwarnings passed as a clippy argument.
# Cargo keys every unit, dependencies included, on RUSTFLAGS, so setting it here
# would check every dependency again under flags no other local build uses.
# Arguments are cargo's and go ahead of the `--`.
check_clippy() {
  cargo_ready "clippy" || return
  cargo clippy --quiet "$@" -- -D warnings 2>&1
}

check_tests() {
  cargo_ready "test" || return
  cargo test --quiet "$@" 2>&1
}

# Doc-comment breakage (broken intra-doc links, missing code-fence markers)
# that would render badly on docs.rs.
check_doc() {
  cargo_ready "doc" || return
  RUSTDOCFLAGS="-D warnings" cargo doc --no-deps --quiet 2>&1
}

# The MSRV a crate promises its consumers. Empty when the manifest declares
# none. Read separately from check_msrv so a caller can name the version in the
# step label.
msrv_version() {
  awk -F\" '/^rust-version *= *"/ {print $2; exit}' Cargo.toml 2>/dev/null || true
}

# Compile against the rust-version declared in Cargo.toml, which equals the
# rust-toolchain.toml pin, and so validate the promise a consumer on that
# version depends on.
check_msrv() {
  local msrv
  cargo_ready "msrv" || return
  msrv=$(msrv_version)
  [ -n "$msrv" ] || skip "msrv" "no rust-version in Cargo.toml" || return
  # Here-string, not a pipe: `grep -q` exits at its first match, and under
  # `pipefail` a producer killed that way makes a matching pipeline non-zero.
  # See github-repo-setup's references/pre-push-hook-steps.md § "A pipeline's
  # exit status is not a verdict". rustup's output is far too small to trip it
  # today; the form is what keeps that true when a check like this is copied
  # somewhere it matters.
  grep -q "^${msrv}" <<<"$(rustup toolchain list 2>/dev/null)" \
    || skip "msrv (${msrv})" "install via \`rustup toolchain install ${msrv}\`" || return
  cargo "+${msrv}" check --quiet 2>&1
}

# Licences and advisories.
check_deny() {
  cargo_ready "deny" || return
  cargo deny --version >/dev/null 2>&1 \
    || skip "deny" "install via \`cargo install cargo-deny\`" || return
  cargo deny check 2>&1
}

# Print the resolved toolchain so a stale machine sees the version at the top of
# the run. Rustup installs the rust-toolchain.toml pin on the first cargo
# invocation, so this is a banner, never a gate.
show_toolchain() {
  pass "toolchain ($(rustc --version 2>/dev/null | awk '{print $2}' || echo unknown))"
}

# ---------------------------------------------------------------------------
# Shell
# ---------------------------------------------------------------------------

# Correctness. severity=warning catches real bugs and leaves info/style noise
# alone; raise it to style once a repo is clean there.
check_shell() {
  [ "$#" -gt 0 ] || return "$HOOK_SKIPPED"
  have shellcheck || skip "shellcheck" "install via \`brew install shellcheck\`" || return
  shellcheck --severity=warning "$@"
}

# Layout. shfmt owns formatting, shellcheck owns correctness. -d reports a diff
# rather than rewriting staged content out from under the commit.
check_shfmt() {
  [ "$#" -gt 0 ] || return "$HOOK_SKIPPED"
  have shfmt || skip "shfmt" "install via \`brew install shfmt\`" || return
  shfmt -i 2 -ci -bn -d "$@"
}

# The tracked shell set: *.sh plus the hooks themselves, which carry no
# extension. The *.sh glob never matches *.bats, which shfmt cannot parse, so
# that exclusion is by file selection rather than by flag.
tracked_shell() {
  tracked '*.sh' 'scripts/hooks/pre-commit' 'scripts/hooks/pre-push' 'scripts/hooks/_lib.sh' | sort -u
}

check_shell_all() {
  local files
  mapfile -t files < <(tracked_shell)
  check_shell "${files[@]}"
}

check_shfmt_all() {
  local files
  mapfile -t files < <(tracked_shell)
  check_shfmt "${files[@]}"
}

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

# No test resets HOME, USER, TMPDIR, an XDG_* directory, a tool home, or the
# whole value of PATH. The guard ignores paths that are not test files and
# reads its allowlist from beside itself. The sweep also fails on allowlist
# entries that no longer match a finding.
check_core_env_all() {
  [ -x scripts/hooks/core-env-guard.sh ] || skip "core-env guard" "scripts/hooks/core-env-guard.sh is not in this checkout" || return
  ./scripts/hooks/core-env-guard.sh
}

# ---------------------------------------------------------------------------
# Workflows and markdown
# ---------------------------------------------------------------------------

# actionlint 1.7.12 writes a run: block into shellcheck's stdin before it
# starts shellcheck, so a block larger than the pipe buffer blocks it forever
# (rhysd/actionlint#650, fixed after that release). A Linux pipe holds 64 KiB,
# or 8 KiB once the user exceeds fs.pipe-user-pages-soft, which busy hosts do;
# the issue reports smaller buffers on macOS and Windows. The bound turns that
# hang into a failure that names the cause.
HOOK_ACTIONLINT_TIMEOUT_SECONDS="${HOOK_ACTIONLINT_TIMEOUT_SECONDS:-60}"

check_actionlint() {
  [ "$#" -gt 0 ] || return "$HOOK_SKIPPED"
  have actionlint || skip "actionlint" "install via \`brew install actionlint\`" || return
  # The elapsed-time test below is integer arithmetic, which wraps in 64 bits,
  # and timeout reads 0 as no bound.
  if [[ ! "$HOOK_ACTIONLINT_TIMEOUT_SECONDS" =~ ^[1-9][0-9]{0,5}$ ]]; then
    echo "HOOK_ACTIONLINT_TIMEOUT_SECONDS is '$HOOK_ACTIONLINT_TIMEOUT_SECONDS', not a whole number of seconds from 1 to 999999" >&2
    echo "fix: unset it for the 60s default, or set a whole number of seconds from 1 to 999999" >&2
    return 1
  fi
  local bound=() tool rc=0 started=$SECONDS
  # --foreground keeps actionlint in the hook's process group, so Ctrl-C reaches
  # it. The probe passes over a missing tool and BusyBox's, which has no
  # --foreground.
  for tool in timeout gtimeout; do
    "$tool" --foreground 1 true >/dev/null 2>&1 || continue
    bound=("$tool" --foreground -k 5 "$HOOK_ACTIONLINT_TIMEOUT_SECONDS")
    break
  done
  "${bound[@]}" actionlint "$@" || rc=$?
  # timeout exits 137 for its own -k kill and for any other SIGKILL; only its
  # own comes after the bound.
  if [ "${#bound[@]}" -gt 0 ] && { [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; } \
    && ((SECONDS - started >= HOOK_ACTIONLINT_TIMEOUT_SECONDS)); then
    echo "actionlint did not finish in ${HOOK_ACTIONLINT_TIMEOUT_SECONDS}s. A run: block larger than this host's pipe buffer hangs actionlint 1.7.12 (https://github.com/rhysd/actionlint/issues/650); move the largest run: block into a script under scripts/. If the run is only slow, raise HOOK_ACTIONLINT_TIMEOUT_SECONDS." >&2
  fi
  return "$rc"
}

check_actionlint_all() {
  local files
  mapfile -t files < <(tracked '.github/workflows/*.yml' '.github/workflows/*.yaml')
  check_actionlint "${files[@]}"
}

# Markdown syntax, judged on the staged content in a scratch tree.
# markdownlint-cli2 rewrites every file it reads when any config on the path
# sets `fix: true` (the canonical config does), with or without --fix, and a
# --config base cannot turn that off because a directory config overrides it.
# So the tree holds each passed file's staged blob and every tracked
# markdownlint config at its own relative path with `fix` flipped off: the
# root ignores and any nested config apply exactly as they do in CI, and
# nothing in the checkout is written. `git show :path` reads the index git
# names in GIT_INDEX_FILE, which is the temporary one during `commit -a` and
# `commit <paths>`.
check_markdown() {
  [ "$#" -gt 0 ] || return "$HOOK_SKIPPED"
  have markdownlint-cli2 || skip "markdownlint" "install via \`brew install markdownlint-cli2\`" || return
  local tree f rc=0
  tree="$(mktemp -d)" || return 1
  while IFS= read -r f; do
    mkdir -p "$tree/$(dirname "$f")"
    git show ":$f" | sed -E 's/^([[:space:]]*"?fix"?[[:space:]]*:[[:space:]]*)true/\1false/' >"$tree/$f"
  done < <(git ls-files -- ':(glob)**/.markdownlint*')
  for f in "$@"; do
    mkdir -p "$tree/$(dirname "$f")"
    git show ":$f" >"$tree/$f" || rc=1
  done
  # markdownlint-cli2 prints its progress, the whole file list included, on
  # stdout and each issue on stderr, so only stderr is kept.
  if [ "$rc" -eq 0 ]; then
    (cd "$tree" && markdownlint-cli2 "$@" >/dev/null) || rc=$?
  fi
  rm -rf "$tree"
  return "$rc"
}

# ---------------------------------------------------------------------------
# Swift and project files
# ---------------------------------------------------------------------------

# The Swift tools read the same tracked set in both hooks, with their caches off:
# pre-commit checks a new temporary tree each time, so a cache keyed on the path
# would only grow.
check_swiftformat() {
  [ "$#" -gt 0 ] || return "$HOOK_SKIPPED"
  swiftformat --lint --cache ignore --config .swiftformat "$@" 2>&1
}

check_swiftlint() {
  [ "$#" -gt 0 ] || return "$HOOK_SKIPPED"
  swiftlint lint --strict --no-cache --quiet --force-exclude --config .swiftlint.yml "$@" 2>&1
}

check_swiftformat_all() {
  local files
  mapfile -t files < <(tracked '*.swift')
  check_swiftformat "${files[@]}"
}

check_swiftlint_all() {
  local files
  mapfile -t files < <(tracked '*.swift')
  check_swiftlint "${files[@]}"
}

# CHANGELOG.md is generated; see .markdownlint-cli2.yaml.
check_markdown_tracked() {
  local files
  mapfile -t files < <(tracked '*.md' ':!:CHANGELOG.md')
  check_markdown "${files[@]}"
}

check_plists() {
  local f out rc=0
  while IFS= read -r f; do
    out=$(plutil -lint "$f" 2>&1) || {
      printf '%s\n' "$out"
      rc=1
    }
  done < <(tracked '*.plist' '*.pbxproj')
  return "$rc"
}

# One file at a time: json.tool reads a second path as the file to write, and
# plutil accepts a trailing comma that JSON does not.
check_json() {
  local f out rc=0
  while IFS= read -r f; do
    out=$(python3 -B -I -m json.tool "$f" 2>&1 >/dev/null) || {
      printf '%s: %s\n' "$f" "$out"
      rc=1
    }
  done < <(tracked '*.json')
  return "$rc"
}

# ---------------------------------------------------------------------------
# Xcode, package, and app tests
# ---------------------------------------------------------------------------

# Runs a command and shows its output only when it fails.
run_captured() {
  local out
  out=$("$@" 2>&1) || {
    printf '%s\n' "$out"
    return 1
  }
}

check_xcode_pin() {
  local want out got
  [ -f .xcode-version ] || {
    echo ".xcode-version is missing" >&2
    return 1
  }
  want=$(tr -d '[:space:]' <.xcode-version)
  out=$(xcodebuild -version 2>&1) || {
    printf 'xcodebuild -version failed, so the Xcode version cannot be checked:\n%s\n' "$out"
    return 1
  }
  got=$(awk 'NR == 1 {print $2}' <<<"$out")
  [ "$got" = "$want" ] && return 0
  printf 'Xcode %s is selected, but .xcode-version pins %s.\n' "$got" "$want"
  printf 'Select Xcode %s with xcode-select -s <path to that Xcode>/Contents/Developer, or set DEVELOPER_DIR to that folder for one command, or bump .xcode-version in a PR.\n' "$want"
  return 1
}

check_package_tests() {
  run_captured swift test --package-path Packages/AdAstraCore
}

check_devserver_tests() {
  local out ran
  out=$(python3 -B -m unittest discover -s Tools/devserver 2>&1) || {
    printf '%s\n' "$out"
    return 1
  }
  ran=$(awk '/^Ran /{print $2}' <<<"$out")
  note "server tests: ${ran:-?} passed"
}

# Two builders may push at once, so the port is a variable.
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
    printf 'Stop it, or pick another port, for example: DEVSERVER_PORT=%s git push (or scripts/check.sh app).\n' "$((port + 1))" >&2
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
