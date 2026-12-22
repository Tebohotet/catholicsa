# Chat (efunda_chat)

The app's real-time chat - one-to-one and group chat, moderation, reports, legal hold/export, and a support inbox - comes from the `efunda_chat` package, documented in full in the repo's own **`CHAT.md`**. That file is the authoritative integration guide; this page is a short pointer into it, not a replacement.

## What's in `CHAT.md`

- Sections 1-7: the package's own concepts (chat, groups, moderation, reports, legal hold/export, support inbox).
- **Section 8, "Deploy and test"**: the exact steps for wiring chat functions up in a *new* Firebase project - including generating `CHAT_LOCATION_KEY`, a self-generated Secret Manager encryption key (not a third-party API key).

## `CHAT_LOCATION_KEY` - the one thing to get right

This key encrypts location data at rest. It must be freshly generated per environment:

```
node -e "process.stdout.write(require('crypto').randomBytes(32).toString('base64'))" | firebase functions:secrets:set CHAT_LOCATION_KEY --data-file=- --project <project-id>
```

**Never re-run this against production** (`catholicsa-61b87`) once it already has a value - a new key would make every previously-sealed location unreadable. Each environment gets its own, generated once.

## Regions

Most chat functions run in `africa-south1` (with one, `chatRetention`, in `europe-west1`) - different from the rest of the app's functions, which mostly run in `us-central1`.
