# Contributing

Thanks for helping. This page says where to send changes and what is checked.

## Branches

- `main` is released code. It is always releasable. Only two kinds of pull request go into it: a release
  (`next` into `main`) and a hotfix.
- `next` is work for the next version. **Open your pull request against `next`.**

GitHub's default is `main`, so check the "base" branch when you open a pull request.

## Sending a change

1. Branch from `next` (on a fork, if you don't have write access).
2. Set up the tools once: `pip install -r requirements-dev.txt && lefthook install`, in a Python virtual
   environment (the commands are in [README.md](README.md#set-up-a-development-machine)). The hooks format
   your C++ on commit and refuse a push with unformatted code or a dependency CI doesn't install.
3. Build and check: `cmake --preset ci && cmake --build --preset ci`, then `BUILD=build/ci scripts/check.sh`.
   Fix everything it reports. `CLAUDE.md`, Build and test, lists the presets and the Flatpak SDK loop.
   Newer Qt, clang-tidy or clazy than CI's (a rolling distribution) report findings in code you didn't touch. You
   don't have to fix those: the CI result on your pull request decides.
4. Open the pull request against `next` as a **draft**. A draft is not checked. Mark it ready when it should
   be checked.
5. Keep it small and on one topic. Say what you checked and what you could not (the template asks).

A user-facing change adds a line to `CHANGELOG.md` under `[Unreleased]`. New logic needs a test (`tests/`, Qt Test; Qt Quick Tests for QML helpers). Conventions (QML style, `tr()` for
user text, database migrations, watch state must survive rescans) are in `CLAUDE.md`.

## What CI checks

- **Every pull request:** the docs standard (`node acceptance/test-repo-standard.mjs`, or `scripts/check.sh docs`):
  README, CHANGELOG, CONVENTIONS and LICENSE keep a fixed shape. A change to docs only runs just this.
- **A pull request into `next`:** build with warnings as errors and the sanitizers, all tests, qmllint,
  clang-format, and clang-tidy and clazy on the changed files. The QML is not compiled to C++ here, to keep it fast.
  The coverage number is in the run summary. It never fails a run.
- **A pull request into `main`** (a release or a hotfix): the same, plus the QML-to-C++ compile the shipped app
  uses.
- GitHub may hold a first-time contributor's run until a maintainer approves it (a repository setting).

## Releases (maintainers)

1. Open a pull request from `next` into `main`, titled "Release x.y". Let all checks pass.
2. Merge it with a merge commit (not squash), so the history of `next` stays.
3. Tag the release on `main` (`v1.0.0-alpha.2`, `v1.0.0-beta.1`, then `v1.0.0`). Raise `KINAZALA_VERSION_STRING` in `CMakeLists.txt` and the release line in the metainfo file in the pull request. `./build.sh` writes the installer (`kinazala.flatpak`).

## Hotfixes (maintainers)

1. Branch from `main`, fix, and open a pull request into `main`.
2. After it is merged, merge `main` back into `next`, so `next` has the fix.
