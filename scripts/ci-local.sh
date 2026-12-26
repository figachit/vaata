#!/usr/bin/env bash
# The CI checks in the image CI uses (ci/Dockerfile). Needs podman or docker.
# scripts/ci-local.sh                 lint, then tests
# scripts/ci-local.sh --build         build the image first
# scripts/ci-local.sh --push          build it, publish it for CI and pin its digest in the workflows
# scripts/ci-local.sh -- <command>    any command in the image
#
# Log in once before --push:
# gh auth refresh -h github.com -s write:packages && gh auth token | podman login ghcr.io -u <you> --password-stdin
set -euo pipefail
cd "$(dirname "$0")/.."
engine=$(command -v podman || command -v docker || { echo "ci-local: install podman (sudo pacman -S podman)" >&2; exit 1; })
image=${CI_IMAGE:-vaata-ci}
if [ "${1:-}" = "--build" ] || [ "${1:-}" = "--push" ]; then
    push=$1
    shift
    "$engine" build -t "$image" -f ci/Dockerfile .
    if [ "$push" = "--push" ]; then
        owner=$(git remote get-url origin | sed -E 's#.*[:/]([^/]+)/[^/]+(\.git)?$#\1#' | tr '[:upper:]' '[:lower:]')
        remote="ghcr.io/$owner/vaata-ci:latest"
        digestfile=$(mktemp)
        "$engine" tag "$image" "$remote" && "$engine" push --digestfile "$digestfile" "$remote"
        # By digest, so an overwritten :latest can't break a run.
        sed -i -E "s#container: ghcr\.io/[^[:space:]]+#container: ${remote%:latest}@$(cat "$digestfile")#" .github/workflows/*.yml
        rm -f "$digestfile"
        git diff --stat -- .github/workflows
        exit
    fi
elif ! "$engine" image exists "$image" 2>/dev/null && ! "$engine" image inspect "$image" >/dev/null 2>&1; then
    echo "ci-local: no image '$image'; run scripts/ci-local.sh --build first (or set CI_IMAGE to one you pulled)" >&2
    exit 1
fi
[ "${1:-}" = "--" ] && shift && cmd=("$@") || cmd=(bash -c "scripts/lint.sh && scripts/test.sh")
here=$PWD
exec "$engine" run --rm -t \
    -v "$here:$here:Z" -w "$here" \
    -v vaata-ci-build:"$here/build" -v vaata-ci-ccache:/tmp/.cache/ccache \
    -e "TIDY_BASE=${TIDY_BASE:-}" -e HOME=/tmp \
    "$image" "${cmd[@]}"
