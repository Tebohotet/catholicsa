import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// The project owner's own ask, 2026-12-22: "I want to view the Current on
/// app as a developer, to see the progress... what we did, for how longs,
/// what is still need to be done... something like ClickUp, but for the
/// app." This is the data layer for that - see developer_hub_screen.dart
/// for the UI.
///
/// Three different sources, kept deliberately separate rather than forced
/// into one:
/// - `assets/devlog.json` - the real "what happened" entries. Bundled with
///   the app (same as assets/bible, assets/hymns) and updated by editing
///   the file and shipping a normal PR - every merge already redeploys the
///   whole app, so there's no extra step. Not stored in Firestore: nobody
///   but a merged PR ever writes an entry, so a Firestore write wouldn't
///   buy anything a commit doesn't already give for free, and it keeps
///   this file reviewable in the PR diff like everything else.
/// - `devNotes/{entryId}` (Firestore, Super Admin/Developer only) - the
///   project owner's OWN priority flag and notes on an entry. Kept
///   separate from the log itself so adding a note never needs a
///   redeploy, and a future redeploy of devlog.json never overwrites one.
/// - `getDevOpsStatus` (Cloud Function) - live status read straight from
///   GitHub: the latest build on `main` (live) and `staging` (dev), and
///   which pull requests are open right now, including a flag for one the
///   daily automated bot (`.github/workflows/claude-daily-coding.yml`) has
///   said it's stuck on. Needs a GITHUB_TOKEN secret set up once - see
///   developer_hub_screen.dart for the exact steps shown when it's missing.
///
/// Honest limit, worth knowing: there's no real "how long this took"
/// number here. Working time isn't tracked anywhere in this project, and
/// a PR's own build time (shown live, from GitHub) is a different, much
/// smaller thing than how long the actual feature took to design and
/// build - so rather than invent a number, each entry's date is the real
/// thing on offer, same as PROGRESS.md/PROJECT_STATUS.md.
class DevLogService {
  static List<Map<String, dynamic>>? _cachedEntries;

  static Future<List<Map<String, dynamic>>> getEntries() async {
    if (_cachedEntries != null) return _cachedEntries!;
    final raw = await rootBundle.loadString('assets/devlog.json');
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    list.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    _cachedEntries = list;
    return list;
  }

  static Future<Map<String, Map<String, dynamic>>> getNotes() async {
    final snap = await FirebaseFirestore.instance.collection('devNotes').get();
    return {for (final d in snap.docs) d.id: d.data()};
  }

  static Future<void> setNote(String entryId, {String? priority, String? note}) {
    return FirebaseFirestore.instance.collection('devNotes').doc(entryId).set({
      if (priority != null) 'priority': priority,
      if (note != null) 'note': note,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': FirebaseAuth.instance.currentUser?.email,
    }, SetOptions(merge: true));
  }

  /// Live from GitHub - deliberately lets errors through rather than
  /// swallowing them like SecurityLogService/PresenceService do. Those are
  /// fire-and-forget background writes that must never block something
  /// real (a sign-in); this is an on-demand refresh the screen itself is
  /// waiting on, so it needs to know when it fails in order to show that
  /// plainly instead of a blank or stale screen.
  static Future<Map<String, dynamic>> getLiveStatus() async {
    final result = await FirebaseFunctions.instance.httpsCallable('getDevOpsStatus').call();
    return Map<String, dynamic>.from(result.data as Map);
  }
}
