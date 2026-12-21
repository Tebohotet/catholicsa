import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firestore_service.dart';

/// The public card for each person: publicProfiles/{uid}.
///
/// 2026-12-21, privacy fix: users/{uid} used to be readable by anyone (even signed out), which exposed
/// every member's email, push tokens and roles. users/{uid} is now owner-and-Super-Admin only, and the
/// only things other people may see about someone live here: their name (plus a lower-case copy for
/// search), photo, and favourite churches only if they chose to make those public. The rules refuse
/// any other field.
///
/// Kept in step from the owner's own app: once per session at start-up ([startPublicProfileSync]),
/// and whenever the favourites mirror or a Super Admin's edit changes what should show. Not a server
/// trigger on users/{uid}: that document is written every ~20 s by presence (lastSeen), so a trigger
/// would fire constantly for nothing.
extension PublicProfileService on FirestoreService {
  FirebaseFirestore get _fs => FirebaseFirestore.instance;

  /// Rebuilds publicProfiles/{uid} from users/{uid}. Writes only when something changed.
  Future<void> syncPublicProfile(String uid) async {
    final user = (await _fs.collection('users').doc(uid).get()).data();
    if (user == null) return;
    final name = ((user['displayName'] as String?) ?? '').trim();
    final shareFavourites = user['favouritesPublic'] == true;
    final card = <String, dynamic>{
      'displayName': name.isEmpty ? 'Member' : (name.length > 60 ? name.substring(0, 60) : name),
      'photoUrl': user['photoUrl'] is String ? user['photoUrl'] : null,
      'favouritesPublic': shareFavourites,
      'publicFavouriteChurches': shareFavourites
          ? List<Map<String, dynamic>>.from(
              (user['publicFavouriteChurches'] as List?)?.map((e) => Map<String, dynamic>.from(e as Map)) ?? [],
            ).take(50).toList()
          : <Map<String, dynamic>>[],
    };
    card['searchName'] = (card['displayName'] as String).toLowerCase();

    final ref = _fs.collection('publicProfiles').doc(uid);
    final current = (await ref.get()).data();
    if (current != null &&
        current['displayName'] == card['displayName'] &&
        current['photoUrl'] == card['photoUrl'] &&
        current['favouritesPublic'] == card['favouritesPublic'] &&
        _sameList(current['publicFavouriteChurches'], card['publicFavouriteChurches'])) {
      return;
    }
    await ref.set({...card, 'updatedAt': FieldValue.serverTimestamp()});
  }

  Future<Map<String, dynamic>?> getPublicProfile(String uid) async =>
      (await _fs.collection('publicProfiles').doc(uid).get()).data();

  bool _sameList(Object? a, Object? b) {
    if (a is! List || b is! List || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x is! Map || y is! Map || x['parishId'] != y['parishId'] || x['churchId'] != y['churchId'] ||
          x['churchName'] != y['churchName']) {
        return false;
      }
    }
    return true;
  }
}

/// Call once in main.dart: keeps the signed-in person's public card current, once per sign-in.
void startPublicProfileSync() {
  String? done;
  FirebaseAuth.instance.authStateChanges().listen((user) {
    if (user == null || user.uid == done) return;
    done = user.uid;
    FirestoreService().syncPublicProfile(user.uid).catchError((_) {
      done = null; // try again next time auth changes; never block the app on this
    });
  });
}
