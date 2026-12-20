#!/usr/bin/env bash
# Runs the CI checks on this machine, in the same image CI uses (ci/Dockerfile), so a pass here is a pass there and a
# CI failure reproduces here. Needs podman (or docker).
#   scripts/ci-local.sh                 lint, then tests (what CI runs)
#   scripts/ci-local.sh --build         (re)build the image from ci/Dockerfile first
#   scripts/ci-local.sh --push          build it, then publish it as the image CI runs in (see below)
#   scripts/ci-local.sh -- <command>    any command in the image, e.g. -- bash
# --push uploads to ghcr.io/<owner>/urban-octo-fiesta-ci:latest and pins its digest in the workflows (commit them). Log in once, with a token that can write packages:
#   gh auth refresh -h github.com -s write:packages && gh auth token | podman login ghcr.io -u <you> --password-stdin
# After the first upload set the package to public (GitHub, Packages, the package, Package settings): it holds only the
# toolchain, and public packages have no storage quota. Do it after any change to ci/Dockerfile or requirements-dev.txt.
# Rootless podman maps the container's root to you, so nothing in the repo ends up owned by root.
# The build runs in volumes, not in build/, so it never mixes with a native build. TIDY_BASE is passed on as CI does.
set -euo pipefail
cd "$(dirname "$0")/.."
engine=$(command -v podman || command -v docker || { echo "ci-local: install podman (sudo pacman -S podman)" >&2; exit 1; })
image=${CI_IMAGE:-kinazala-ci}
if [ "${1:-}" = "--build" ] || [ "${1:-}" = "--push" ]; then
    push=$1
    shift
    "$engine" build -t "$image" -f ci/Dockerfile .
    if [ "$push" = "--push" ]; then
        owner=$(git remote get-url origin | sed -E 's#.*[:/]([^/]+)/[^/]+(\.git)?$#\1#' | tr '[:upper:]' '[:lower:]')
        remote="ghcr.io/$owner/urban-octo-fiesta-ci:latest"
        digestfile=$(mktemp)
        "$engine" tag "$image" "$remote" && "$engine" push --digestfile "$digestfile" "$remote"
        # CI runs the exact image just pushed, by digest: pin it in every workflow, so a change to the image is a reviewed
        # change (commit it), and an overwritten :latest can't break a run.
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
    -v kinazala-ci-build:"$here/build" -v kinazala-ci-ccache:/tmp/.cache/ccache \
    -e "TIDY_BASE=${TIDY_BASE:-}" -e HOME=/tmp \
    "$image" "${cmd[@]}"
