import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Lightweight "where is everyone" tracking for Super Admin -> Users
/// (2026-12-20, item 9 of the project owner's own 11-item list:
/// "last-seen/last-page/online-status tracking"). Deliberately simple,
/// client-reported presence - same honest tradeoff EngagementService's
/// own doc comment already makes for its streak/XP tracking ("not a
/// fraud-proof... economy... not pretending otherwise"): this writes
/// `lastSeen`/`lastPage` onto /users/{uid} whenever a signed-in user
/// navigates anywhere (see HomeNavObserver/_HomeShellState.build in
/// home_screen.dart) plus a periodic heartbeat while the app stays open
/// on one page without navigating (see _HomeShellState's Timer). There is
/// no real presence system here (Firebase Realtime Database's
/// onDisconnect) - someone who just closes the tab or loses their
/// connection keeps showing their last real `lastSeen` rather than an
/// instant "offline" the moment they leave. "Online" is derived purely
/// from how recent `lastSeen` is - see super_admin_users_screen.dart's own
/// `_isOnline` check - nothing else to go stale or need cleaning up here
/// beyond that.
class PresenceService {
  static final _db = FirebaseFirestore.instance;
  static DateTime? _lastWrite;
  static String? _lastPage;

  /// Call on every real navigation and from the periodic heartbeat.
  /// Throttled to once every 20 seconds UNLESS the page itself changed,
  /// so rapid back-to-back navigation (or a tight heartbeat) doesn't spam
  /// Firestore with writes - `lastPage` still updates immediately either
  /// way since that comparison happens first.
  static Future<void> touch(String page) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final now = DateTime.now();
    final pageChanged = page != _lastPage;
    if (!pageChanged && _lastWrite != null && now.difference(_lastWrite!) < const Duration(seconds: 20)) {
      return;
    }
    _lastWrite = now;
    _lastPage = page;
    try {
      await _db.collection('users').doc(uid).set({
        'lastSeen': FieldValue.serverTimestamp(),
        'lastPage': page,
      }, SetOptions(merge: true));
    } catch (_) {
      // Presence tracking must never crash or interrupt real navigation -
      // same "silently no-op" rule LogService.log already documents for
      // itself.
    }
  }

  /// Sets `lastSeen` alone, with no page change - called right after
  /// sign-in (auth_service.dart), alongside the existing fire-and-forget
  /// NotificationService/EngagementService calls there, so a fresh
  /// sign-in shows up immediately rather than waiting for the first
  /// navigation or heartbeat tick to land.
  static Future<void> markActiveNow() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await _db.collection('users').doc(uid).set({'lastSeen': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    } catch (_) {}
  }
}
