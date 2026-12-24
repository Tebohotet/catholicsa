# Environments (production vs staging)

Two environments, same code, different Firebase project:

| | Production | Staging |
|---|---|---|
| Branch | `main` | `develop` |
| Firebase project | `catholicsa-61b87` | `catholicsa-dev` |
| Deploy secret | `FIREBASE_SERVICE_ACCOUNT` | `FIREBASE_SERVICE_ACCOUNT_DEV` |
| Database/Auth/Storage | Real users, real data | Completely separate - empty until seeded |

Pushing to `main` deploys to production; pushing to `develop` deploys to staging - both automatically, via the same GitHub Actions workflow (`.github/workflows/deploy.yml`).

## How the app knows which one it is

The web build is told which environment it is via `--dart-define=APP_ENV=staging` (only set for the `develop` build). `lib/config/app_environment.dart` reads that flag, and `lib/main.dart` picks between `lib/firebase_options.dart` (production) and `lib/firebase_options_dev.dart` (staging) accordingly - so the staging site talks only to the dev project's Firestore/Auth/Storage, never production's.

## Why a separate project, not just a different database

A separate Firebase project (not just a different Firestore database inside the same project) means a leaked or misused staging credential can never reach production - they're different service accounts with different keys, by construction.

## Setting one up from scratch

See [New Firebase project checklist](/setup/firebase-project-setup) for the one-time IAM/console steps a brand-new Firebase project needs before its first automated deploy will succeed.
