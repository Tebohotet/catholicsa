# Geoapify (routing)

[Geoapify](https://www.geoapify.com) provides real walking/cycling routing and time estimates (replacing the free OSRM demo server's rougher "(estimated)" fallback).

## How it's wired in

`lib/main.dart` reads `GEOAPIFY_KEY` via `--dart-define`. The GitHub Actions workflow passes this through from a repository secret of the same name. Until that secret exists in a given repo's GitHub settings, the workflow's secret reference resolves to empty, `--dart-define=GEOAPIFY_KEY=""` is the same as not passing it at all, and the app keeps working exactly as before (free OSRM demo server, with the "(estimated)" fallback for walk/cycle times) - nothing breaks either way.

## Adding the key

Settings → Secrets and variables → Actions → New repository secret, name `GEOAPIFY_KEY`, value a free Geoapify API key. Real routing kicks in automatically on the next deploy - no code change needed.
