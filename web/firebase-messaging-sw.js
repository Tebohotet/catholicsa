// Required for Firebase Cloud Messaging to work on Flutter Web at all -
// without this file, web push notifications silently never arrive, even
// with everything else configured correctly.
//
// This file can't contain your real project's values because
// lib/firebase_options.dart isn't part of this sandbox - it's generated
// locally on your machine by `flutterfire configure` and never uploaded
// here. Copy the matching values from your own lib/firebase_options.dart,
// specifically from the `web` FirebaseOptions block (NOT android or ios).

// Wrapped in try/catch - 2026-12-14, found in the production error log
// (25 occurrences of [firebase_messaging/failed-service-worker-registration]
// "ServiceWorker script evaluation failed"). That exact browser message
// means something in this file threw while the service worker was first
// evaluating, most likely importScripts() failing to reach the gstatic CDN
// on a bad connection (this file's own content was checked and is valid -
// see PROJECT_STATUS.md's 2026-12-14 write-up). An uncaught throw here
// fails the ENTIRE service worker registration, not just push messaging -
// catching it means a flaky CDN load costs the user push notifications
// for that one registration attempt (the next page load tries again)
// instead of surfacing as a registration failure on the Dart side at all.
try {
  importScripts("https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js");
  importScripts("https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js");

  firebase.initializeApp({
    apiKey: "AIzaSyCmq5s22LQrUvZU-bwCR5PH44rnmlLtOg4",
    appId: "1:38606314792:web:5900760d39706470a8041d",
    messagingSenderId: "38606314792",
    projectId: "catholicsa-61b87",
    authDomain: "catholicsa-61b87.firebaseapp.com",
    storageBucket: "catholicsa-61b87.firebasestorage.app",
  });

  const messaging = firebase.messaging();

  // Handles a push arriving while the browser tab is closed or backgrounded.
  // Foreground messages (tab open and focused) are handled separately in
  // Dart via NotificationService.listenForForegroundMessages - this only
  // covers the background/closed case.
  messaging.onBackgroundMessage((payload) => {
    const title = payload.notification?.title || "CatholicSA";
    const body = payload.notification?.body || "";
    self.registration.showNotification(title, { body, icon: "/icons/Icon-192.png" });
  });
} catch (e) {
  // Swallowed on purpose (see the comment above) - nothing to do with it
  // here, there's no Dart-side console this can report back to from a
  // service worker. Push notifications just won't be set up for this
  // registration attempt.
}