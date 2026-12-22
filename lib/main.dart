import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:efunda_maps/efunda_maps.dart';
import 'package:efunda_chat/efunda_chat.dart';
import 'firebase_options.dart' as prod_firebase_options;
import 'firebase_options_dev.dart' as dev_firebase_options;
import 'config/app_environment.dart';
import 'services/log_service.dart';
import 'services/public_profile_service.dart' show startPublicProfileSync;
import 'app.dart';

Future<void> main() async {
  // Everything (including runApp itself) runs inside this guarded zone -
  // the project owner's own ask: "I normally use Console.WriteLine in
  // C#... Lets have that in our coding so that we just go to the logs and
  // see if all went well." This is the automatic net: three different
  // handlers because Flutter/Dart has three different kinds of "uncaught"
  // - a widget build/layout error (FlutterError.onError), an error from
  // native/platform code or an async gap Flutter's own zone doesn't see
  // (PlatformDispatcher.onError), and anything else truly uncaught
  // anywhere in the zone (runZonedGuarded's own handler). All three just
  // call LogService - see that file for where this actually ends up
  // (Firestore, readable from the new Super Admin -> Logs screen).
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    // Maps (map pictures and church directions) from Geoapify, shared with Ilapha through efunda_maps.
    // Build with --dart-define=GEOAPIFY_KEY=... ; without it the free OpenStreetMap services are used (development only).
    GeoMaps.configure(apiKey: const String.fromEnvironment('GEOAPIFY_KEY'), userAgent: 'co.za.catholicsa');
    // Staging builds (--dart-define=APP_ENV=staging) talk to the fully
    // separate catholicsa-dev project instead - see config/app_environment.dart.
    await Firebase.initializeApp(
      options: AppEnvironment.isStaging
          ? dev_firebase_options.DefaultFirebaseOptions.currentPlatform
          : prod_firebase_options.DefaultFirebaseOptions.currentPlatform,
    );
    // Shared chat (efunda_chat). Must match functions/chat.js: region, root, location rule, consent version.
    EfundaChat.init(const ChatConfig(
      app: 'catholicsa',
      location: LocationRule.optional,
      features: ChatFeatures(photos: true, voice: true, video: true, files: true),
      isStaff: isChatStaff,
    ));
    // Chat alerts: a tapped chat notification opens that chat; a message arriving while the app is
    // open plays the alert sound and shows a banner with "Open".
    ChatAlerts.start(messenger: rootScaffoldMessengerKey, open: (id) => appRouter.push('/chat/$id'));
    // Keeps the signed-in person's public card (publicProfiles/{uid}: name, photo) current.
    startPublicProfileSync();

    // Web has offline persistence OFF by default (mobile already has it ON
    // by default, so this is a no-op there but harmless to set explicitly).
    // Matters here specifically because data cost is a real constraint for
    // our users - once something's been read once, it's cached locally and
    // doesn't need a fresh network round-trip every time the app reopens.
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );

    FlutterError.onError = (details) {
      FlutterError.presentError(details); // still prints to the browser/IDE console as before
      // LogService.error's own `stack` parameter is a real StackTrace?,
      // not a String - it converts internally for storage (see
      // log_service.dart). Pre-converting with .toString() here, like
      // the first version of this file did, is a type mismatch flutter
      // analyze correctly fails the build on.
      LogService.error(details.exceptionAsString(), source: 'FlutterError', stack: details.stack);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      LogService.error('Uncaught platform error', source: 'PlatformDispatcher', error: error, stack: stack);
      return true; // tells Flutter this was handled, not that it's being ignored
    };

    // ProviderScope must wrap everything, including the MaterialApp itself -
    // it's what makes ref.watch()/ref.read() work anywhere below it.
    runApp(const ProviderScope(child: CatholicSAApp()));
  }, (error, stack) {
    LogService.error('Uncaught zone error', source: 'runZonedGuarded', error: error, stack: stack);
  });
}

/// Chat staff (moderate every chat, see all reports): Super Admins and Developers - the same people
/// functions/chat.js treats as moderators. Only the person's own users/{uid} is read.
Future<bool> isChatStaff() async {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return false;
  final d = (await FirebaseFirestore.instance.collection('users').doc(uid).get()).data();
  return d?['isSuperAdmin'] == true || d?['isDeveloper'] == true;
}
