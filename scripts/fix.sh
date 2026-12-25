#!/opt/homebrew/bin/bash
# Fixes what the lint tools can fix, in the files this branch changed. Run from the clone's root, then git add.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
base=$(git merge-base HEAD origin/main) || exit 1
mapfile -t files < <({
  git diff --name-only --diff-filter=d "$base"
  git ls-files --others --exclude-standard
} | sort -u)
swift=() shell=() md=()
for f in "${files[@]}"; do
  [ -f "$f" ] || continue
  case $f in
    CHANGELOG.md) ;;
    *.swift) swift+=("$f") ;;
    *.md) md+=("$f") ;;
    *.sh | scripts/hooks/*) shell+=("$f") ;;
  esac
done
t=scripts/tools.sh
if [ "${#swift[@]}" -gt 0 ]; then
  $t run swiftlint lint --fix --no-cache --quiet --force-exclude --config .swiftlint.yml "${swift[@]}"
  $t run swiftformat --quiet --cache ignore --config .swiftformat "${swift[@]}"
fi
if [ "${#shell[@]}" -gt 0 ]; then
  $t run shellcheck -f diff --severity=warning "${shell[@]}" 2>/dev/null | git apply --allow-empty
  $t run shfmt -i 2 -ci -bn -w "${shell[@]}"
fi
if [ "${#md[@]}" -gt 0 ]; then
  $t run markdownlint-cli2 --fix "${md[@]}" >/dev/null 2>&1
  $t run markdownlint-cli2 --fix "${md[@]}" >/dev/null 2>&1
fi
exec scripts/check.sh lint
