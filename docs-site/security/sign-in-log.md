# The sign-in log

Reached from **Super Admin hub → Security → Sign-in events**. This page exists so a break-in attempt is easy to spot, and so there's a real record to check if something looks wrong.

## What it shows

Every sign-in, every failed sign-in, and every sign-out, with:

- Who it was (or blank, if the attempt didn't get far enough to know)
- Their IP address
- When it happened

A red warning banner appears on its own if the same IP address or email fails to sign in **5 or more times within an hour** - a simple, visible way to catch a brute-force attempt, not a claim of a full intrusion-detection system.

## Why it can't be cleared

This log can't be cleared or deleted by anyone, not even a Super Admin. That's deliberate: a log meant to catch a break-in attempt has to stay tamper-proof, including from whoever's account might be the one that's compromised.

## Its one honest limit

This only sees sign-in attempts made through the app itself. Someone who attacks Firebase Auth's sign-in system directly, bypassing the app's own UI, would not show up here. Worth knowing before relying on this as the only line of defence.

## Related

See also [Active sessions](/security/active-sessions) for who's using the app right now, not just the history of past sign-ins.
