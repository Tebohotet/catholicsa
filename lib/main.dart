import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:efunda_maps/efunda_maps.dart';
import 'package:efunda_chat/efunda_chat.dart';
import 'package:go_router/go_router.dart';
import 'firebase_options.dart' as prod_firebase_options;
import 'firebase_options_dev.dart' as dev_firebase_options;
import 'config/app_environment.dart';
import 'services/log_service.dart';
import 'services/public_profile_service.dart' show startPublicProfileSync;
import 'theme/app_theme.dart';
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

    // Web has offline persistence OFF by default (mobile already has it ON
    // by default, so this is a no-op there but harmless to set explicitly).
    // Matters here specifically because data cost is a real constraint for
    // our users - once something's been read once, it's cached locally and
    // doesn't need a fresh network round-trip every time the app reopens.
    //
    // 2026-12-25, project owner's own report ("If I have two tabs open I
    // don't see my admin functions... can't I have a way to check if two
    // tabs are open... so I don't just lose admin rights") - root cause:
    // plain `Settings(persistenceEnabled: true)` on Flutter Web enables
    // SINGLE-TAB IndexedDB persistence. Firestore's web SDK hands that
    // local cache lock to whichever tab claims it first; every other tab
    // of the same site that tries to enable it too gets refused the lock
    // (this is a documented Firestore Web behaviour, not specific to this
    // app) - that tab is left without a working local cache, so its own
    // reads (including the users/{uid} lookup isSuperAdminOrDeveloper/
    // canManageParish depend on - see auth_service.dart) can come back
    // empty or stale instead of the real admin flags, which looks exactly
    // like "admin functions missing, but only sometimes, with two tabs
    // open". The fix is Firestore's own multi-tab mode: every tab shares
    // ONE cache instead of fighting over a single-tab lock. This is the
    // one Firestore setting that's genuinely web-only (unlike the rest of
    // this block, which is simply a no-op elsewhere) - mobile already has
    // real persistence on by default and has no "tabs" to synchronize, so
    // it keeps the plain Settings() path below.
    //
    // Placed here, immediately after Firebase.initializeApp and before
    // EfundaChat.init/ChatAlerts.start/startPublicProfileSync below -
    // enablePersistence() must run before ANYTHING else touches Firestore
    // or it throws; none of those three do an immediate read (chat init
    // only registers callbacks, startPublicProfileSync only subscribes to
    // an auth-state stream - see that function's own doc comment), but
    // this is the one Firestore call in this whole file where getting the
    // order wrong would actually break app startup, not just this fix, so
    // it goes first rather than relying on that being true forever.
    //
    // There's no way to verify this live from here (no browser/multi-tab
    // environment in this session, and admin sign-in is off-limits per
    // the project's own rule) - please retest with two tabs open side by
    // side and let me know if admin functions now stay visible in both.
    // 2026-12-27, project owner's own report: Chat going to a white screen
    // on mobile that needed a reload to recover. Root cause this points at:
    // everything below this comment down to runApp() ran as one unguarded
    // chain - if ANY single call in it threw (enablePersistence() is a real
    // candidate: it's well known to reject on some browsers/reload timings,
    // e.g. when IndexedDB is still finishing tearing down from the page
    // being reloaded a moment before), the exception unwound straight out
    // of main() before runApp() ever ran - runZonedGuarded's handler below
    // would log it, but nothing would be on screen to show for it: a truly
    // blank page, not even this app's own error UI, because Flutter never
    // got as far as building a first frame. Each step most likely to fail
    // now gets its own try/catch instead, so one failing (persistence,
    // chat, profile sync) degrades that ONE feature instead of taking the
    // whole app down with it - runApp() below is now reached regardless.
    // Flagged as the strongest lead found by reading the code, not
    // something reproduced live from here (no browser in this session) -
    // please retest the exact repro (reload Chat on mobile) and say
    // whether it still goes blank.
    try {
      if (kIsWeb) {
        await FirebaseFirestore.instance.enablePersistence(
          const PersistenceSettings(synchronizeTabs: true),
        );
      } else {
        FirebaseFirestore.instance.settings = const Settings(
          persistenceEnabled: true,
          cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
        );
      }
    } catch (error, stack) {
      // Degrades to "no offline cache this session" rather than "no app".
      LogService.error('Firestore persistence setup failed', source: 'main', error: error, stack: stack);
    }

    // Shared chat (efunda_chat). Must match functions/chat.js: region, root, location rule, consent version.
    //
    // 2026-12-25: efunda_chat 0.2.0 (look-0.2 branch, see pubspec.yaml) adds a
    // real theme + routing hook instead of each app hand-theming/hand-routing
    // around it. `theme:` is this app's own stone/paper/brass look, taken
    // from theme/app_theme.dart (the same colours every other screen uses) -
    // the package itself auto-darkens brass-on-paper for the 4.5:1 text
    // contrast it needs (plain brass measures 2.75:1 there), so the raw
    // AppColors.brass is passed as-is and the package adjusts it, not this
    // app. `onNavigate:` lets the package's own internal links (its "get
    // help"/"more" menu, a release link, etc.) open through this app's own
    // go_router instead of a bare Navigator.push, so they get a real address
    // and back button like every other page - see openChatPage below. This
    // doesn't change any of this app's OWN existing `context.push('/chat/$id')`
    // call sites; those still work exactly as before.
    try {
      EfundaChat.init(const ChatConfig(
        app: 'catholicsa',
        location: LocationRule.optional,
        features: ChatFeatures(photos: true, voice: true, video: true, files: true),
        isStaff: isChatStaff,
        theme: ChatTheme(
          primary: AppColors.stone,
          onPrimary: Colors.white,
          background: AppColors.paper,
          text: AppColors.ink,
          headingFont: appSerif,
          header: ChatHeaderStyle(background: AppColors.stone, foreground: Colors.white),
          // Their messages on white: the default (the page's own shade) was almost the same as the paper behind it.
          style: ChatStyle(accent: AppColors.brass, theirBubble: Colors.white, theirText: AppColors.ink),
          // 2026-12-26, project owner's own report ("does not use the space it has allocated"): the same width as
          // the rest of CatholicSA (CenteredContent, and the header above), not the package's narrower 720.
          maxContentWidth: 1200,
        ),
        onNavigate: openChatPage,
      ));
    } catch (error, stack) {
      LogService.error('EfundaChat.init failed', source: 'main', error: error, stack: stack);
    }
    try {
      // Chat alerts: a tapped chat notification opens that chat; a message arriving while the app is
      // open plays the alert sound and shows a banner with "Open".
      ChatAlerts.start(messenger: rootScaffoldMessengerKey, open: (id) => appRouter.push('/chat/$id'));
    } catch (error, stack) {
      LogService.error('ChatAlerts.start failed', source: 'main', error: error, stack: stack);
    }
    try {
      // Keeps the signed-in person's public card (publicProfiles/{uid}: name, photo) current.
      startPublicProfileSync();
    } catch (error, stack) {
      LogService.error('startPublicProfileSync failed', source: 'main', error: error, stack: stack);
    }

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

/// How efunda_chat's own internal links (its "get help"/"more" menu, a release link, a notification
/// tap) open a chat address - through this app's own go_router, same as every other page, instead of a
/// bare Navigator.push with no address bar entry. The app must register ChatRoutes.paths as real routes
/// too (see app.dart) or a path this opens would 404. Mirrors the README's own go_router example.
Future<Object?>? openChatPage(BuildContext context, String path, {bool replace = false}) {
  if (replace) {
    context.pushReplacement(path);
    return null;
  }
  return context.push(path);
}
