# Map (Find a Church)

Version **0.0.0.1** - this page documents the Map tab (`lib/screens/map_screen.dart`) as it stands today. Tagged 0.0.0.1 because this is the first real documentation pass for it and the screen is still actively evolving - treat anything here as "true as of this write-up," not a permanent contract.

## Map engine

Free, no billing: [flutter_map](https://pub.dev/packages/flutter_map) + the shared `efunda_maps` package (Geoapify tiles/routing, OpenStreetMap data) - **not** `google_maps_flutter`. Confirmed deliberately with the project owner (2026-12-25) before restyling this screen's look: the real Google Maps SDK would need a Google Cloud billing account and a recurring per-request cost, and the free engine already does everything this screen needs. See [Geoapify (routing)](/integrations/geoapify) for how the optional `GEOAPIFY_KEY` secret upgrades routing quality without any code change.

## Two screen modes

`_mapSectionVisible` (`_mapVisible && _locationGranted != false`) switches between two different layouts:

- **Map visible** - the map fills the whole tab, edge to edge. A floating frosted-glass search bar and quick-action chips ("Use my location" / "Show all" / "Can I make it?") sit on top of it, along with a floating daily-verse card and the feasibility banner whenever either has something to show. Tapping a pin opens a small, centered bottom sheet (capped at 420px wide - see "Known limitations" below) with the church's photo (if it has one), its next service, and Get Directions / More Info. With nothing selected, a horizontal strip of small result cards runs along the bottom instead, one per currently visible church.
- **Map hidden** - either toggled off manually, or forced off automatically whenever location permission is denied (there's genuinely nothing useful to show on a map with no "you are here"). Falls back to the original solid header plus a plain scrollable list of every church, each expandable into its own full weekly timeline.

## Search

One `_searchController` / `_searchQuery` filters `_visibleChurches` (case-insensitive substring match on name or address) and feeds all three places that read from it at once: the map's own pins, the scrollable church list, and the bottom result carousel - so none of them can ever disagree with each other about what's currently "found". Typing something also swaps the floating chrome's quick-action chips for a short dropdown of matching churches.

## Known crash-guards - do not remove without re-reading why they exist

- **`_mapReady` / `_pendingMove` / `_safeMove`** - `FlutterMap` only enters the widget tree once `_churches` has loaded, but `_useMyLocation()` can resolve first if location permission is already granted (a cached GPS fix can come back in milliseconds). Calling `MapController.move()` before the map has ever rendered is a real, confirmed crash - historically the single most common entry on the project's own Logs page. Any camera move that isn't already gated some other way should go through `_safeMove`.
- **`CameraFit.bounds` zero-area guard** - fitting the camera to a single point, or several points that land on the exact same spot, divides by a zero-span bounds and throws `Unsupported operation: Infinity or NaN toInt`. Every bounds-fit in this file (`_showAll`, `_fitSelectedChurchView`) checks for that first and centers directly instead.
- **Stale-route guard** - switching the selected church straight to a different one (without deselecting first) leaves `_routePoints` holding the *previous* church's polyline for however long the new route takes to fetch. `_fitSelectedChurchView`'s `useRoute` parameter is `false` for the immediate camera fit and only `true` once `_refreshRoute()` has actually resolved for the newly-selected church - using the stale route for the immediate fit would jump the camera toward the wrong church for a frame.

## What admin-entered data controls here

See [GPS location & photos](https://docs.catholicsa.co.za/admin/gps-and-photos) and [Mass times & events](https://docs.catholicsa.co.za/admin/mass-times-and-events) for the admin-facing side of this. In short: no real GPS yet (still `(0,0)`) or `isActive: false` means a church never appears here at all; `buildingType` sets the pin/icon color; the optional `photoUrl` shows in the bottom sheet and carousel card when set; a `venueType: 'venue'` only shows while it has an upcoming service, unlike a permanent church which always shows.

## Known limitations (v0.0.0.1)

- No marker clustering - churches that sit very close together will visually overlap at low zoom levels.
- The bottom carousel and search dropdown are plain scrollable/filtered lists, not a virtualized or paginated search - fine at the current number of churches, would need revisiting at much larger scale.
- Walk/cycle travel times are straight-line-plus-typical-speed estimates unless a `GEOAPIFY_KEY` secret is configured; driving times are real either way via the free OSRM demo server.
- No turn-by-turn navigation directly on this screen - "Get Directions" opens the shared `MapPopupDialog` (also used by `church_detail_screen.dart`), which has its own Drive/Walk/Cycle switcher and a "Navigate" button into `efunda_maps`' `TurnByTurnScreen`. That screen doesn't yet accept a travel mode, so live navigation always routes by driving regardless of which mode was selected in the dialog first.
- Built and tested primarily for Flutter Web - the on-screen zoom +/- buttons exist because pinch-zoom isn't available via mouse. Touch gestures on the Android/iOS builds aren't separately tuned.
