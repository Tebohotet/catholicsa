# Branch & PR workflow

## The rule

Always work on a branch, always open a PR. Never push to `main` directly.

```
git checkout main
git pull
git checkout -b <short-descriptive-branch-name>
# ... make changes ...
git add <files>
git commit -m "..."
git push -u origin <branch-name>
gh pr create --base main --title "..." --body "..."
```

## Two deploy branches

- `main` → production (`catholicsa-61b87`).
- `develop` → staging (`catholicsa-dev`).

A fix that needs to reach both (most infra/workflow changes do) goes: branch from `main` → PR → merge to `main` → then merge `main` into `develop` and push, so staging picks it up too. See [Environments](/overview/environments).

## Line endings

This repo keeps `PROGRESS.md` and `PROJECT_STATUS.md` with CRLF line endings specifically (see [Status files](/contributing/status-files)). `.github/workflows/*.yml` and most other files use whatever `core.autocrlf` on your machine normalizes to - don't fight that, just let git handle it (a `warning: LF will be replaced by CRLF` message on commit is expected, not an error).

## A real gotcha worth knowing

Workflow files (`.github/workflows/*.yml`) can't be written by automated tooling that doesn't have real repo-write credentials, for security reasons (they run with repo secrets). If you're using an AI coding assistant and it can't write one of these files directly, that's expected - it'll give you the exact text or a `sed` command to apply yourself instead.
