# Favorites First and the Season's Total Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Favorites leads Home's tabs while there are favorites; season chips show the episode count.

**Architecture:** `Theme.homeCategories(hasFavorites, hideAll)` orders the tabs; `Home.qml` learns `hasFavorites` from `library.gridCounts`.

**Tech Stack:** Qt 6 Quick, Qt Quick Test.

**Spec:** `docs/superpowers/specs/2026-12-04-favorites-first-and-season-total-design.md`

## Global Constraints

- Whole pixels, `qsTr()`, compact QML; `DESIGN.md` and `CHANGELOG.md` in the same commit; never commit `.claude/settings.json`; no push.

## Review Focus

- Removing the last favorite while on the Favorites tab, and with All hidden.
- A restart with the remembered tab "favorites" and no favorites.

---

### Task 1: Favorites first, hidden when empty

**Files:** `qml/Theme.qml`, `qml/Home.qml`, `qml/LibraryGrid.qml`, `qml/Settings.qml`, `src/core/AppSettings.h`, `tests/qml/tst_theme.qml`, `DESIGN.md`, `CHANGELOG.md`.

- [ ] Tests: `homeCategories(true, false)` is `["favorites","all","movies","shows","other"]`; run, expect failure.
- [ ] Implement; `Home.hasFavorites` from `library.gridCounts({favorites: {}}).favorites > 0`, read before the tabs are used.
- [ ] Remove the setting, its row and the now unreachable "No favorites yet" state.
- [ ] Verify in the app: no favorites, mark one, unmark it on its tab. Commit.

### Task 2: The season chip's total

**Files:** `qml/Details.qml`, `DESIGN.md`, `CHANGELOG.md`.

- [ ] The chip's count is the number of episodes. Verify on a series page. Commit, `./build.sh install`.
