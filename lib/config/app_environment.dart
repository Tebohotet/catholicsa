/// Which Firebase project this build talks to: production
/// (`catholicsa-61b87`) or staging (`catholicsa-dev` - a fully separate
/// Firebase project, its own Firestore/Auth/Storage, nothing shared with
/// production). Finishes the dev/staging pipeline that
/// `.github/workflows/deploy.yml`'s own comments already describe for the
/// `develop` branch, but that nothing actually read until now.
///
/// Set at BUILD time only, via `--dart-define=APP_ENV=staging` (see that
/// workflow's "Build web" step) - never read or changed at runtime, so
/// there's no code path where a production build could end up pointed at
/// staging, or vice versa, by anything that happens while the app is
/// running.
class AppEnvironment {
  static const String _value = String.fromEnvironment('APP_ENV', defaultValue: 'production');

  static bool get isStaging => _value == 'staging';
  static bool get isProduction => !isStaging;

  /// Short label safe to show in the app itself (e.g. a small badge) so
  /// nobody mistakes a staging build for the real site, or the other way
  /// around.
  static String get label => isStaging ? 'STAGING' : 'production';
}
