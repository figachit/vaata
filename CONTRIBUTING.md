# Contributing

Follow the [Code of Conduct](CODE_OF_CONDUCT.md). Report security problems as [SECURITY.md](SECURITY.md) says, not in a
public issue.

1. Fork the repo and branch from `next`.
2. [Set up your machine](README.md#set-up-a-development-machine). The house rules are in [AGENTS.md](AGENTS.md), the
   look in [DESIGN.md](DESIGN.md).
3. Make one logical change, with a test for new logic.
4. Run `scripts/lint.sh` and `scripts/test.sh`. Newer tools than CI's may report code you didn't touch: CI decides.
5. Open a pull request against `next`. A draft is not checked, so mark it ready when it is.

Don't change version numbers or `CHANGELOG.md`: releases are automated. AI tools are welcome, but you are responsible
for every line. Your work is licensed under the [GPL-3.0-or-later](LICENSE).

## Pull request title

Pull requests are squash-merged. The title becomes the commit, the line in the release notes, and decides the next
version: `<type>(<optional scope>): <description>`, starting lowercase, no period at the end. Example: `feat(player):
remember the audio track`.

| Type | For | Version |
|------|-----|---------|
| `feat` | new feature for users | minor |
| `fix`, `perf` | bug fix, faster | patch |
| `revert` | undoing a change | patch, only without a scope and with `This reverts commit <sha>.` in the description |
| `docs`, `refactor`, `test`, `build`, `ci`, `chore`, `style` | everything else | none |

A breaking change gets a `!` before the colon (`feat(config)!: rename the settings file`) and, at the end of the
description, a paragraph that starts with "BREAKING CHANGE" and a colon and says how to move over.

---

# Maintainer guide

| Pull request | Merge with |
|--------------|------------|
| Topic branch -> `next` | **Squash and merge** |
| Release `next` -> `main` | **Create a merge commit** |
| Hotfix -> `main` | **Create a merge commit** |
| Back-merge `main` -> `next` | **Create a merge commit**, never squash |

The `run-full-tests` label runs all lint and tests on a pull request.

## Releasing

Versions come from the commit titles since the last tag: `1.0.0-alpha.N`, then `1.0.0-beta.N`, then `1.0.0`. Without a
`feat`, `fix`, `perf`, `revert` or breaking change there is nothing to release.

| To release | Do this |
|----------|---------|
| An alpha | `gh workflow run release.yml --ref next` |
| A stable version | Go through the [checks on a Steam Deck](docs/deck-checklist.md). Then a PR `next` -> `main` titled `chore: release X.Y.Z`, with a merge commit |
| An urgent fix (after 1.0.0) | `hotfix/<topic>` from `main`, PR to `main` titled `fix: ...`, with a merge commit. Every commit must be a Conventional Commit |

A release tests, builds, signs and publishes the Flatpak, then offers it to installed copies through GitHub Pages. After
the first stable version, alphas are downloads only.

**If a run fails,** rerun the failed jobs. By hand on `main`: `gh workflow run release.yml --ref main`.

**After a release or hotfix on `main`,** do the [back-merge](#back-merge).

### Signing key

Installed copies only take updates signed with the key they were installed with. **If it is lost or changed, they can
never update again.**

- `packaging/updates.gpg`: the public half.
- `VAATA_SIGNING_KEY`: the secret half, a GitHub secret. The maintainer keeps a backup outside GitHub.

The update address, `https://figachit.github.io/vaata/flatpak/`, must never change either. A release replaces the whole
site, so a website goes into the same `site/` folder in `release.yml`.

### Release tools

`semantic-release` is pinned in `.github/release/package-lock.json`, and Dependabot doesn't update it. Run `npm update
--package-lock-only --ignore-scripts` in `.github/release`, then try an alpha.

## Back-merge

After every release or hotfix on `main`. Without it, `next` doesn't see the stable tag and computes wrong versions.

```bash
gh pr create --base next --head main --title "chore: back-merge main into next" --body "Back-merge after release."
gh pr merge <number> --merge      # after the checks pass, never squash
```

**If it conflicts,** don't resolve on `main`. Use a branch, and merge its pull request with a merge commit:

```bash
git fetch origin
git switch -c sync/main-to-next origin/main
git merge origin/next             # resolve the conflicts, then git commit
git push -u origin HEAD
gh pr create --base next --title "chore: back-merge main into next" --body "Back-merge with conflicts resolved."
```

**If it was skipped or squashed,** do it again with a merge commit before the next alpha.
