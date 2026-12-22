# Architecture

CatholicSA is a Flutter app (web is the primary target; also builds for Android/iOS) backed entirely by Firebase.

## Frontend

- **Flutter**, with [Riverpod](https://riverpod.dev) (`ProviderScope`) for state management.
- **[go_router](https://pub.dev/packages/go_router)** for navigation. The 4 bottom-nav tabs (Map, Browse, Readings, Hymns), the Hymns PDF viewer, and church/parish share-links are real URL-backed routes. Screens pushed *on top of* a tab (church/parish detail via Browse, Admin Panel, Account, Messages/Chat, and most other screens) still use plain in-memory Navigator pushes - `GoRouter.optionURLReflectsImperativeAPIs = true` makes the address bar follow these too (see `lib/app.dart`), but a refresh on one of these drops back to that tab's root rather than the exact pushed screen. Converting every one of those to its own route is a known, deliberately deferred future pass.

## Backend

Everything else is Firebase, in one project per environment:

- **Firestore** - the primary database. `firestore.rules` is the single source of truth for access control; most writes that need elevated trust go through Cloud Functions using the Admin SDK instead (which bypasses rules), not relaxed client-side rules.
- **Firebase Auth** - email/password and Google sign-in.
- **Cloud Storage** - photos and other uploaded files.
- **Cloud Functions** (Node 22) - callable functions (`onCall`) for anything needing elevated trust or a third-party API key, HTTPS functions for public webhooks (e.g. the PayFast notify callback), and Firestore-triggered functions for things like notifications. Most run in `us-central1`; the chat functions (`efunda_chat` package) run in `africa-south1`/`europe-west1`.
- **Firebase Hosting** - serves the built Flutter web app, and (separately) these two docs sites.

## Two environments, one codebase

See [Environments](/overview/environments) for how production and staging are kept completely separate, and [New Firebase project checklist](/setup/firebase-project-setup) for what a brand-new Firebase project needs before its first deploy will go green.
