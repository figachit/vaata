#!/usr/bin/env bash
# Applies branch, Actions and ruleset settings to a GitHub repo. Safe to re-run.
set -euo pipefail

repo=${1:-}
flag=${2:-}
if ! [[ $repo =~ ^[^/]+/[^/]+$ ]] || [[ -n $flag && $flag != --template ]]; then
  echo "usage: setup-repo.sh OWNER/REPO [--template]" >&2
  exit 1
fi
gh api "repos/$repo" --silent || { echo "cannot reach $repo" >&2; exit 1; }

sha() { gh api "repos/$repo/git/ref/heads/$1" --jq .object.sha 2>/dev/null; }

for pair in "main next" "next main"; do
  read -r want from <<<"$pair"
  if ! sha "$want" >/dev/null; then
    source_sha=$(sha "$from") || { echo "neither main nor next exists in $repo" >&2; exit 1; }
    gh api -X POST "repos/$repo/git/refs" -f "ref=refs/heads/$want" -f "sha=$source_sha" --silent
  fi
done

# A template copy made with "Include all branches" has unrelated branches that cannot be merged.
gh api "repos/$repo/compare/main...next" --silent || {
  echo "main and next have no common history (or the comparison failed). Delete one of them and re-run." >&2
  exit 1
}

gh api -X PATCH "repos/$repo" --silent \
  -f default_branch=next \
  -F allow_merge_commit=true \
  -F allow_squash_merge=true \
  -F allow_rebase_merge=false \
  -f squash_merge_commit_title=PR_TITLE \
  -f squash_merge_commit_message=PR_BODY \
  -F delete_branch_on_merge=true
if [[ $flag == --template ]]; then
  gh api -X PATCH "repos/$repo" --silent -F is_template=true
fi

gh api -X PUT "repos/$repo/actions/permissions/workflow" --silent \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false
gh api -X PUT "repos/$repo/actions/permissions/fork-pr-contributor-approval" --silent \
  -f approval_policy=all_external_contributors ||
  echo "MANUAL STEP: Settings > Actions > General: require approval for all external contributors"
gh api -X PUT "repos/$repo/private-vulnerability-reporting" --silent ||
  echo "MANUAL STEP: Settings > Code security: enable private vulnerability reporting"
gh api -X POST "repos/$repo/pages" -f build_type=workflow --silent 2>/dev/null ||
  gh api -X PUT "repos/$repo/pages" -f build_type=workflow --silent ||
  echo "MANUAL STEP: Settings > Pages: set the source to GitHub Actions (needs a public repository)"
# Only the default branch may publish otherwise.
if gh api -X PUT "repos/$repo/environments/github-pages" --silent \
  -F "deployment_branch_policy[protected_branches]=false" -F "deployment_branch_policy[custom_branch_policies]=true"; then
  for branch in main next; do
    gh api -X POST "repos/$repo/environments/github-pages/deployment-branch-policies" -f "name=$branch" --silent 2>/dev/null || true # there already
  done
else
  echo "MANUAL STEP: Settings > Environments > github-pages: allow the branches main and next"
fi
gh label create run-full-tests -R "$repo" --force --color 0E8A16 \
  --description "Run the cross-platform test matrix"

ruleset() {
  local branch=$1 methods=$2 checks="" check id method=POST path="repos/$repo/rulesets"
  shift 2
  for check in "$@"; do checks+="${checks:+,}{\"context\":\"$check\"}"; done
  id=$(gh api "repos/$repo/rulesets?includes_parents=false" --jq ".[] | select(.name == \"protect-$branch\") | .id")
  if [[ -n $id ]]; then method=PUT path="$path/$id"; fi
  gh api -X "$method" "$path" --silent --input - <<JSON
{
  "name": "protect-$branch",
  "target": "branch",
  "enforcement": "active",
  "bypass_actors": [],
  "conditions": {"ref_name": {"include": ["refs/heads/$branch"], "exclude": []}},
  "rules": [
    {"type": "deletion"},
    {"type": "non_fast_forward"},
    {"type": "pull_request", "parameters": {
      "required_approving_review_count": 0,
      "dismiss_stale_reviews_on_push": false,
      "require_code_owner_review": false,
      "require_last_push_approval": false,
      "required_review_thread_resolution": true,
      "allowed_merge_methods": $methods
    }},
    {"type": "required_status_checks", "parameters": {
      "strict_required_status_checks_policy": false,
      "required_status_checks": [$checks]
    }}
  ]
}
JSON
}

base=(pr-title checks guard)
# main takes merge commits only: a squashed release PR would release nothing.
ruleset main '["merge"]' "${base[@]}" branch-target full-tests-result
ruleset next '["merge","squash"]' "${base[@]}"
echo "$repo configured"
