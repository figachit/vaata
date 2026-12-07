#!/usr/bin/env bash
# Fail unless every non-merge commit in <range> is a Conventional Commit.
# Hotfixes reach main as merge commits, so each of their commits counts for the release.
#   check-commits.sh <range>          the commits in a range (CI, hotfixes)
#   check-commits.sh --message <file> one commit message (the commit-msg hook, lefthook.yml)
set -euo pipefail
pattern='^(feat|fix|perf|revert|docs|refactor|test|build|ci|chore|style)(\([^)]*\))?!?: [^A-Z ].*$'
if [[ ${1:-} == --message ]]; then
  # The first line that isn't a comment. Merges and fixups made by git itself pass.
  subject=$(grep -v '^#' "${2:?usage: check-commits.sh --message <file>}" | grep -m 1 . || true)
  [[ $subject =~ $pattern || $subject =~ ^(Merge |fixup! |squash! |amend! |Revert \") ]] && exit 0
  echo "Not a Conventional Commit: '$subject'. Use <type>(<scope>): <description>, e.g. fix(player): keep the position" >&2
  exit 1
fi
subjects=$(git log --no-merges --format=%s "${1:?usage: check-commits.sh <range>}")
bad=0
while IFS= read -r subject; do
  [[ -z $subject || $subject =~ $pattern ]] && continue
  echo "::error::Not a Conventional Commit: $subject"
  bad=1
done <<<"$subjects"
exit "$bad"
