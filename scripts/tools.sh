#!/usr/bin/env bash
# The one place that holds the versions and checksums of the tools the checks run.
#
#   scripts/tools.sh install            download, verify, and unpack every pinned tool
#   scripts/tools.sh run <tool> [args]  run a pinned tool
#
# The tools sit in one folder under ~/Library/Caches/ad-astra-tv/, shared by every
# checkout. The folder's name is a hash of this file and scripts/tools/package-lock.json,
# so changing a pin names a new folder and the tools are missing until installed.
# scripts/check.sh sources this file for tools_dir and tools_ready.
#
# Keep the syntax parseable by bash 3.2: the guard at the bottom hands a run on an older
# bash to a newer one before anything executes.

SWIFTFORMAT_VERSION=0.64.8
SWIFTLINT_VERSION=0.65.1
SHELLCHECK_VERSION=v0.12.0
SHFMT_VERSION=v3.15.0
ACTIONLINT_VERSION=v1.7.12

# name|download URL|SHA-256|archive kind (zip, tar, bin)|path of the tool inside the archive
TOOL_TABLE=(
  "swiftformat|https://github.com/nicklockwood/SwiftFormat/releases/download/${SWIFTFORMAT_VERSION}/swiftformat.zip|0e72c4bbd35c795723fcb1d9baf672eecac1a9569fed1bd8afc2f79f0c0ce67b|zip|swiftformat"
  "swiftlint|https://github.com/realm/SwiftLint/releases/download/${SWIFTLINT_VERSION}/portable_swiftlint.zip|c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0|zip|swiftlint"
  "shellcheck|https://github.com/koalaman/shellcheck/releases/download/${SHELLCHECK_VERSION}/shellcheck-${SHELLCHECK_VERSION}.darwin.aarch64.tar.gz|c014f7e5f766d68c9ce6f2cd322f8c2b7e531dc7ad7f008b30ec76b6d606a307|tar|shellcheck-${SHELLCHECK_VERSION}/shellcheck"
  "shfmt|https://github.com/mvdan/sh/releases/download/${SHFMT_VERSION}/shfmt_${SHFMT_VERSION}_darwin_arm64|f47c095e05b61181986ae2043ff5025b6b7232ac194a75f519ab3f8e364653a9|bin|shfmt"
  "actionlint|https://github.com/rhysd/actionlint/releases/download/${ACTIONLINT_VERSION}/actionlint_${ACTIONLINT_VERSION#v}_darwin_arm64.tar.gz|aba9ced2dee8d27fecca3dc7feb1a7f9a52caefa1eb46f3271ea66b6e0e6953f|tar|actionlint"
)

# markdownlint-cli2 comes from npm and is pinned by scripts/tools/package-lock.json.
NPM_TOOLS=(markdownlint-cli2)

tools_scripts_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P; }

tools_dir() {
  local here hash
  here=$(tools_scripts_dir)
  hash=$(cat "$here/tools.sh" "$here/tools/package-lock.json" | shasum -a 256 | cut -c1-16)
  printf '%s/Library/Caches/ad-astra-tv/tools-%s\n' "$HOME" "$hash"
}

tool_names() {
  local entry
  for entry in "${TOOL_TABLE[@]}"; do printf '%s\n' "${entry%%|*}"; done
  printf '%s\n' "${NPM_TOOLS[@]}"
}

tools_ready() {
  local dir name
  dir=$(tools_dir)
  while IFS= read -r name; do
    [ -x "$dir/bin/$name" ] || return 1
  done < <(tool_names)
}

tools_error() {
  printf 'pinned tools are not installed; run scripts/tools.sh install\n' >&2
}

fetch_verified() {
  local name=$1 url=$2 sha=$3 file=$4 actual
  curl -fsSL -A '' -o "$file" "$url" || {
    printf 'tools: download of %s failed: %s\n' "$name" "$url" >&2
    return 1
  }
  actual=$(shasum -a 256 "$file" | cut -d' ' -f1)
  if [ "$actual" != "$sha" ]; then
    printf 'tools: wrong checksum for %s\n  expected %s\n  got      %s\n' "$name" "$sha" "$actual" >&2
    return 1
  fi
}

unpack_tool() {
  local kind=$1 file=$2 member=$3 name=$4 work=$5 out=$6
  mkdir -p "$work"
  case "$kind" in
    zip) unzip -q "$file" "$member" -d "$work" || return 1 ;;
    tar) tar -xzf "$file" -C "$work" "$member" || return 1 ;;
    bin) cp "$file" "$work/$member" || return 1 ;;
  esac
  cp "$work/$member" "$out/$name"
  chmod +x "$out/$name"
}

install_npm_tools() {
  local tmp=$1 here name node_bin
  here=$(tools_scripts_dir)
  node_bin=$(command -v node)
  mkdir -p "$tmp/npm"
  cp "$here/tools/package.json" "$here/tools/package-lock.json" "$tmp/npm/"
  (cd "$tmp/npm" && npm ci --ignore-scripts --no-audit --no-fund --loglevel=error) || return 1
  for name in "${NPM_TOOLS[@]}"; do
    printf '#!/bin/sh\nexec "%s" "$(dirname "$0")/../npm/node_modules/.bin/%s" "$@"\n' "$node_bin" "$name" >"$tmp/bin/$name"
    chmod +x "$tmp/bin/$name"
  done
}

install_tools() {
  local dir tmp entry name url sha kind member file
  dir=$(tools_dir)
  if tools_ready; then
    printf 'pinned tools already installed: %s\n' "$dir"
    return 0
  fi
  if [ "$(uname -m)" != arm64 ]; then
    printf 'tools: the pinned downloads are for Apple silicon, and this machine is %s\n' "$(uname -m)" >&2
    return 1
  fi
  if ! command -v npm >/dev/null 2>&1 || ! command -v node >/dev/null 2>&1; then
    printf 'tools: node and npm are needed for markdownlint-cli2; install them with: brew install node\n' >&2
    return 1
  fi
  mkdir -p "$(dirname "$dir")"
  tmp=$(mktemp -d "$dir.tmp.XXXXXX") || return 1
  # shellcheck disable=SC2064  # $tmp is fixed here on purpose
  trap "rm -rf '$tmp'" EXIT
  mkdir -p "$tmp/bin" "$tmp/downloads"
  for entry in "${TOOL_TABLE[@]}"; do
    IFS='|' read -r name url sha kind member <<<"$entry"
    file="$tmp/downloads/${url##*/}"
    fetch_verified "$name" "$url" "$sha" "$file" || return 1
    unpack_tool "$kind" "$file" "$member" "$name" "$tmp/unpacked/$name" "$tmp/bin" || return 1
  done
  install_npm_tools "$tmp" || return 1
  rm -rf "$tmp/downloads" "$tmp/unpacked"
  # rename(2) fails when $dir exists and is not empty, where mv would move $tmp inside it.
  if perl -e 'rename($ARGV[0], $ARGV[1]) or exit 1' "$tmp" "$dir" 2>/dev/null; then
    printf 'pinned tools installed: %s\n' "$dir"
  elif tools_ready; then
    printf 'pinned tools already installed: %s\n' "$dir"
  else
    printf 'tools: could not publish %s\n' "$dir" >&2
    return 1
  fi
}

run_tool() {
  local tool=${1:-} dir
  shift || true
  [ -n "$tool" ] || {
    printf 'usage: scripts/tools.sh run <tool> [arguments]\n' >&2
    return 2
  }
  tools_ready || {
    tools_error
    return 1
  }
  dir=$(tools_dir)
  if ! grep -qx -- "$tool" <<<"$(tool_names)"; then
    printf 'tools: unknown tool %s; pinned tools: %s\n' "$tool" "$(tool_names | tr '\n' ' ')" >&2
    return 2
  fi
  "$dir/bin/$tool" "$@"
}

hooks_path_note() {
  local value
  value=$(git -C "$(tools_scripts_dir)" config core.hooksPath 2>/dev/null)
  [[ "$value" == *scripts/hooks ]] && return 0
  printf 'note: the git hooks are not on yet; run: git config core.hooksPath scripts/hooks\n'
}

tools_main() {
  case "${1:-}" in
    install) install_tools && hooks_path_note ;;
    -h | --help) printf 'usage: scripts/tools.sh install | run <tool> [arguments]\n' ;;
    run)
      shift
      run_tool "$@"
      ;;
    *)
      printf 'usage: scripts/tools.sh install | run <tool> [arguments]\n' >&2
      return 2
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  if ((BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4))); then
    for b in /opt/homebrew/bin/bash /usr/local/bin/bash; do
      [ -x "$b" ] && exec "$b" "$0" "$@"
    done
    echo "ERROR: needs bash >= 4.4 (running $BASH_VERSION); install it with: brew install bash" >&2
    exit 1
  fi
  set -uo pipefail
  tools_main "$@"
fi
