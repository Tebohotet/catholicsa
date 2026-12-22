# Status files (PROGRESS.md / PROJECT_STATUS.md)

Two files at the repo root, kept with CRLF line endings, updated after every meaningful batch of shipped work:

- **`PROGRESS.md`** - the project owner's own testing checklist. Plain English, "what to test," organized as dated rounds.
- **`PROJECT_STATUS.md`** - working memory for the automated Claude GitHub Actions bot (`.github/workflows/claude-daily-coding.yml`) and for anyone picking up the project cold. More technical: what changed, which files, why, what's still open. The bot reads this file at the start of every run, works the next unchecked item under "Next up," and updates this file as it goes.

## The PR-id convention

Starting 2026-12-22: tag each dated round's heading in both files with its PR number once merged, e.g. `## [PR #40] 2026-12-22 - ...`. This gives every round a stable ID the in-app Developer Hub can reference and link straight back to the PR. Applied going forward only - older rounds weren't retrofitted.

## The Developer Hub

The in-app "Developer Hub" (Super Admin hub → Developer Hub) shows this same history, plus a live card pulled from GitHub (latest build status, open PRs, a flag for any the daily bot says it's stuck on) and a place for the project owner's own priority notes. See `assets/devlog.json` and `lib/services/dev_log_service.dart` for how it's wired up.
