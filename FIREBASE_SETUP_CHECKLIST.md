# Setting up a brand-new Firebase project for automated deploy

This is for whenever a new app (this one or a future one) needs a fresh
Firebase project wired up so GitHub Actions can deploy to it automatically
- hosting, Cloud Functions, Firestore rules/indexes, Storage rules, all of
it. None of the steps below are code. They're one-time clicks and
permission grants on the Google Cloud / Firebase side, and the CLI simply
can't do them for you on a project that's never been deployed to before.

This was written after actually doing it for `catholicsa-dev`, the
staging project for this app (2026-12-22). Everything here really
happened, in this order, each one only showing up as the next deploy
attempt failed.

## Before you start

Expect several failed GitHub Actions runs in a row while you work through
this - that's normal, not a sign the code is broken. Each step below only
reveals itself once the deploy actually tries to do that specific thing.
Four to six retries is typical for a project's very first deploy.

## 1. Create the project and register the app

- Create the Firebase project in the console (or `firebase projects:create`).
- Generate the app's own client config:
  `flutterfire configure --project=<new-project-id> --out=lib/firebase_options_<name>.dart`

**Watch out:** `flutterfire configure` can silently rewrite two files it
has no business touching - `android/app/google-services.json` (pointed at
the *new* project, which would break the Android build of whichever
project it wasn't meant for) and `firebase.json` (collapsed down to a
near-empty stub, which would break every future deploy of any kind).
Always run `git status` / `git diff` straight after and discard those two
if they changed:
```
git checkout -- android/app/google-services.json firebase.json
```

## 2. Create the deploy service account + GitHub secret

Create (or reuse) a service account for GitHub Actions to deploy as, and
store its key as a GitHub secret (e.g. `FIREBASE_SERVICE_ACCOUNT_DEV`).
Never let the key itself pass through chat, a commit, or anywhere other
than straight from the downloaded file into `gh secret set ... < file`,
then delete the local copy.

## 3. Grant IAM roles to that service account

Console: **IAM & Admin → IAM** for the new project → find the service
account → edit → add roles. Grant all three up front rather than
discovering them one deploy failure at a time:

- **Editor** - covers enabling every API the first deploy needs one at a
  time (storage, firestore, cloudfunctions, cloudbuild, artifactregistry,
  firebaseextensions, cloudscheduler, run, eventarc, pubsub,
  secretmanager). Chasing the narrower `serviceusage.*` permissions
  individually isn't worth it - Editor is simpler and this is a
  deploy-only service account, not a human login.
- **Cloud Functions Admin** - needed the moment you have any public HTTPS
  function (a webhook, a payment callback). Without it:
  `Missing required permission ... cloudfunctions.functions.setIamPolicy`.
- **Secret Manager Admin** - needed the moment any function declares
  `functions.runWith({ secrets: [...] })`. Without it, Firebase can't grant
  that function's own service account read access to the secret:
  `Permission 'secretmanager.secrets.setIamPolicy' denied`.

## 4. Manually "turn on" Storage and Firestore, once

A brand-new project doesn't have these created yet, and the CLI can't do
it on your behalf. One click each, in the console:

- Storage: `https://console.firebase.google.com/project/<id>/storage` →
  **Get started**.
- Firestore: `https://console.firebase.google.com/project/<id>/firestore` →
  **Create database** → Native mode.

## 5. Create any secrets your functions actually read

If a function reads a secret via `functions.runWith({ secrets: [...] })`,
that secret needs a value in Secret Manager *before* the first deploy, or
the whole deploy batch (not just that one function) refuses to deploy at
all with `Secret ... not found or has no versions`.

```
firebase functions:secrets:set SECRET_NAME --project <new-project-id>
```

If it's a self-generated encryption key (not a third-party API key),
generate a fresh one for this project - never copy a key across
environments. For this app, `CHAT_LOCATION_KEY` is exactly this case; see
`CHAT.md` section 8 for the exact one-liner that generates and sets it.

## 6. Make sure the deploy command passes `--force`

On a brand-new project, the very first functions deploy can't set up an
artifact-registry cleanup policy for the container images it just built
(purely cosmetic - it just means old images won't auto-delete, a few cents
a month). Without `--force`, that turns an otherwise fully-successful
deploy into a failed job. This repo's `.github/workflows/deploy.yml`
already has `--force` on its `firebase deploy` step - if you're copying
this pattern to a new repo, make sure that flag comes along.

## 7. Re-run the deploy after each fix

Each of steps 3-6 only surfaces once the previous one is cleared. The
practical loop, every time a run fails:

```
gh run view <run-id> --log-failed
```

Read the actual error text (it almost always names the exact missing
permission or the exact console page to visit), fix that one thing, then:

```
gh run rerun <run-id> --failed
gh run watch <run-id>
```

Once all of 3-6 are in place, a fresh project's deploy goes green in one
pass.
