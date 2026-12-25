# Hymns

Version **0.0.0.1**

The Hymns tab is a browsable, searchable hymnal - 214 Catholic hymns from CMAA (Church Music Association of America), each backed by real PDF sheet music, with instrumental audio and/or lyrics text where available. A real route (`/hymns`, tab index 3), with `/hymns/pdf?url=...&title=...` as its own separate URL for the PDF viewer specifically so refreshing the page while looking at a hymn's sheet music keeps you right there instead of resetting to the app's landing page.

## This is not the same thing as a church's "Song Book"

Two separate, intentionally distinct systems share the word "song," and they are not a duplicate waiting to be merged:

- **Hymns tab** - this page. One national hymnal (`hymns` collection), the same 214 CMAA hymns for every church in the country.
- **Song Book** (`SongBookDialog`, `lib/screens/church_detail/song_book_dialog.dart`) - a per-church, number-based lookup (`FirestoreService().getSongByNumber(parishId, churchId, number)`), reached from the "Song Book — look up by number" icon on a church's own page. A specific parish's own songbook numbering is its own data, separate from the national hymnal above.

Worth knowing before assuming one of these is redundant with the other and trying to fold it in - they serve genuinely different needs.

## Reuse: what Hymns deliberately does NOT reinvent

This screen is a good example of pulling from the app's existing shared mechanisms rather than building its own version of something that already exists elsewhere:

- **Header chrome** - `PageHeaderRegistrar`, `CenteredContent`, `AppLogo`, `ProfileMenuButton(embedded: true)`, and `FullScreenToggleButton` (wired to the same `fullScreenRailsHiddenForTab` signal Map/Readings use) are the exact same shared pieces every other tab root uses. Nothing about Hymns' own header is hand-rolled.
- **The "Browse all hymns" picker** is explicitly the same searchable-modal-bottom-sheet pattern as the Bible screen's own book picker - one UI idea, applied to a second dataset, not rebuilt from scratch.
- **`PdfViewerScreen`** (`lib/screens/pdf_viewer_screen.dart`) is one shared, in-app PDF viewer (Syncfusion-based, chosen specifically because it supports Flutter Web, unlike `flutter_pdfview`) reused across three unrelated features by its own doc comment: hymn source PDFs, the Hymns admin "View original PDF" button, and the donation/marketplace "View Proof (PDF)" buttons on the Admin Panel. PDF rendering exists exactly once in this codebase.
- **`HymnPlayerService.instance`** is a single, app-wide singleton audio player (a `ChangeNotifier`), not a private player owned by whichever dialog happens to be open. This was a deliberate fix, not the original design: before this service existed, closing the lyrics/audio dialog (or pushing "View PDF" on top of it) left a hymn playing in the background with no way to control it. Now the dialog and a persistent mini-player bar (`HomeScreen`'s own `bottomNavigationBar`) both read and write the same shared state - pausing keeps the track loaded and visible in the mini-player; only an explicit `stop()` clears it.
- **`isRealSuperAdminProvider`** gates the Hymns edit icon - the identical provider [Readings](/features/readings) uses for its own "Edit this page" button. No separate "can this person edit Hymns" check exists.
- **`first_run_tips.dart`** (`showFirstRunTips`/`TipStep`) is the same small, per-screen coach-mark mechanism the Map screen uses for its own onboarding tour - deliberately replacing an older, app-wide 4-slide onboarding carousel the project owner asked removed in favor of these smaller, screen-local tips.
- **The conditional-export platform pattern** - `hymn_conversion_service.dart` is a one-line conditional export (`hymn_conversion_service_stub.dart` normally, `hymn_conversion_service_io.dart` when `dart.library.io` is available). The PDF→Audio pipeline needs real native binaries (Audiveris for optical music recognition, FluidSynth plus a soundfont for MIDI/WAV synthesis) that simply don't exist in a browser - this pattern keeps that code out of the web build's compile path entirely, rather than guarding it with runtime `kIsWeb` checks that still have to compile on web. Worth reusing this exact pattern for any future feature that needs a native-only capability but still has to build for Flutter Web.

## Editing

Two different surfaces, both gated to Super Admin/Developer only (`isRealSuperAdminProvider`) - there's no parish-admin role here, the same as Readings/Bible/Feast Calendar, since this is national content, not parish-specific:

- **Inline, on the Hymns tab itself** - a lightweight "Edit Hymn" dialog: rename, and a "Hide from Hymns list" toggle. A hidden hymn stays saved and still visible to an editor (so there's something to un-hide) but disappears for everyone else.
- **`HymnsAdminSection`** (reached via Super Admin → System → Hymns) - the much larger admin tool, presumably where new hymns are uploaded and actually run through the PDF→Audio conversion pipeline. Not opened field-by-field for this pass - confirmed to exist and to be the real upload/conversion workflow via the shared doc comments cited above, not independently traced step by step here.

## What a regular user never sees, on purpose

The original hymn PDF is never handed to a regular user, even when they tap into the audio player dialog - audio (if generated) or lyrics text take priority, and `pdfUrl` is only ever passed through when `isAdmin` is already true at the call site. This is a deliberate content-protection choice, not an oversight, so it shouldn't get removed by someone assuming it's a bug.

## Known limitations (v0.0.0.1)

- `HymnsAdminSection` and the exact conversion pipeline (`hymn_conversion_service_io.dart`) weren't traced in depth for this pass - the upload → Audiveris → MusicXML → MIDI → FluidSynth → stored WAV path is confirmed to exist, not independently re-verified end to end here.
- As above, the Hymns tab and a church's own Song Book are separate systems by design - flagging this explicitly since the similar naming is exactly the kind of thing that invites an accidental future merge.

## See also

- [Readings](/features/readings) - the same `isRealSuperAdminProvider` edit gate, and the same header/full-screen machinery.
- [Browse](/features/browse) - the same Super Admin/Developer role tier.
