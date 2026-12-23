import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'auth_provider.dart';
import '../services/firestore_service.dart';

/// Text size (2026-12-23, project owner's own ask - "people with eye
/// problems to be able to adjust the size... keep that as their
/// default"). Unlike designTokensProvider/brandingProvider (one-shot at
/// startup, a change only takes effect after a restart - a deliberate,
/// reasonable tradeoff for something structural), this one is live: it
/// loads automatically whenever the signed-in user changes (including at
/// app start, if already signed in), and SettingsScreen's own `set()`
/// call updates it immediately so every screen re-renders right away, in
/// addition to saving to Firestore in the background so it's remembered
/// next time on any device.
///
/// A plain scale factor (1.0 = default), not named sizes - maps straight
/// onto Flutter's TextScaler with no lookup table needed. Resets to 1.0
/// on sign-out, same as any other per-user preference would.
class TextScaleNotifier extends StateNotifier<double> {
  TextScaleNotifier(this._ref) : super(1.0) {
    _ref.listen<AsyncValue<User?>>(authStateProvider, (previous, next) {
      final uid = next.valueOrNull?.uid;
      if (uid != null) {
        _load(uid);
      } else {
        state = 1.0;
      }
    }, fireImmediately: true);
  }

  final Ref _ref;

  Future<void> _load(String uid) async {
    final prefs = await FirestoreService().getUserPreferences(uid);
    state = prefs.textScale;
  }

  /// Called by SettingsScreen - updates immediately (this is what makes
  /// the whole app re-render at the new size right away). Persisting the
  /// choice to Firestore is SettingsScreen's own job via its existing
  /// _save flow, same as every other preference on that screen.
  void set(double value) => state = value;
}

final textScaleProvider = StateNotifierProvider<TextScaleNotifier, double>((ref) {
  return TextScaleNotifier(ref);
});
