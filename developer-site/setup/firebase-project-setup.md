# New Firebase project checklist

Also kept as `FIREBASE_SETUP_CHECKLIST.md` in the repo root, so it's available right where the setup work actually happens - this page is the same content, kept here too for anyone who starts from the docs site first.

This is for whenever a new app (this one or a future one) needs a fresh Firebase project wired up so GitHub Actions can deploy to it automatically - hosting, Cloud Functions, Firestore rules/indexes, Storage rules, all of it. None of the steps below are code. They're one-time clicks and permission grants on the Google Cloud / Firebase side, and the CLI simply can't do them for you on a project that's never been deployed to before.

Written after actually doing it for `catholicsa-dev`, this app's staging project (2026-12-22). Everything here really happened, in this order, each one only showing up as the next deploy attempt failed.

## Before you start

Expect several failed GitHub Actions runs in a row while you work through this - that's normal, not a sign the code is broken. Each step below only reveals itself once the deploy actually tries to do that specific thing. Four to six retries is typical for a project's very first deploy.

## 1. Create the project and register the app

- Create the Firebase project in the console (or `firebase projects:create`).
- Generate the app's own client config:
  `flutterfire configure --project=<new-project-id> --out=lib/firebase_options_<name>.dart`

**Watch out:** `flutterfire configure` can silently rewrite two files it has no business touching - `android/app/google-services.json` (pointed at the *new* project) and `firebase.json` (collapsed down to a near-empty stub). Always run `git status`/`git diff` straight after and discard those two if they changed:

```
git checkout -- android/app/google-services.json firebase.json
```

## 2. Create the deploy service account + GitHub secret

Create (or reuse) a service account for GitHub Actions to deploy as, and store its key as a GitHub secret. Never let the key itself pass through chat, a commit, or anywhere other than straight from the downloaded file into `gh secret set ... < file`, then delete the local copy.

## 3. Grant IAM roles to that service account

Console: **IAM & Admin → IAM** for the new project → find the service account → edit → add roles. Grant all three up front:

- **Editor** - covers enabling every API the first deploy needs one at a time (storage, firestore, cloudfunctions, cloudbuild, artifactregistry, firebaseextensions, cloudscheduler, run, eventarc, pubsub, secretmanager).
- **Cloud Functions Admin** - needed the moment there's any public HTTPS function. Without it: `Missing required permission ... cloudfunctions.functions.setIamPolicy`.
- **Secret Manager Admin** - needed the moment any function declares `functions.runWith({ secrets: [...] })`. Without it: `Permission 'secretmanager.secrets.setIamPolicy' denied`.

## 4. Manually "turn on" Storage and Firestore, once

A brand-new project doesn't have these created yet, and the CLI can't do it on your behalf:

- Storage: `https://console.firebase.google.com/project/<id>/storage` → **Get started**.
- Firestore: `https://console.firebase.google.com/project/<id>/firestore` → **Create database** → Native mode.

## 5. Create any secrets your functions actually read

```
firebase functions:secrets:set SECRET_NAME --project <new-project-id>
```

If it's a self-generated encryption key, generate a fresh one per project - never copy a key across environments (see [Chat](/integrations/chat) for `CHAT_LOCATION_KEY` as a worked example).

## 6. Make sure the deploy command passes `--force`

On a brand-new project, the very first functions deploy can't set up an artifact-registry cleanup policy for the container images it just built. Without `--force`, that turns an otherwise fully-successful deploy into a failed job.

## 7. Re-run the deploy after each fix

```
gh run view <run-id> --log-failed
gh run rerun <run-id> --failed
gh run watch <run-id>
```

Read the actual error text (it almost always names the exact missing permission or the exact console page to visit), fix that one thing, repeat. Once steps 3-6 are all in place, a fresh project's deploy goes green in one pass.
