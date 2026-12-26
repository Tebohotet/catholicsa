# CatholicSA — Progress & Testing Checklist

This is the honest source of truth for "is this chapter actually done."
Every item below reflects real code that's been bracket-checked and,
where automated tests exist, verified against them - but **manual testing
in the real app is still the only way to know something genuinely works
end to end**, and that hasn't happened yet for most of this. Nothing here
should be read as "confirmed working" until you've personally checked it.

Status key: ✅ Built + has an automated test · 🟡 Built, needs manual testing · ⚠️ Known gap, deliberately deferred

---

## Test This First — foundational, everything else depends on these

Do these in order. If any of these are broken, nothing built on top of
them can be trusted, no matter what its own checklist item says.

1. **Deploy rules and functions**
   ```
   firebase deploy --only firestore:rules,storage,functions
   ```
2. **Run the automated rules tests** - this is real, working proof of the
   security model, not just something I reasoned through by hand:
   ```
   cd firestore-tests && npm install && npm test
   ```
   All tests should pass. If any fail, stop here - fix that before testing
   anything downstream of it.
3. **Run the Flutter test suite**:
   ```
   flutter test
   ```
4. **Bootstrap your own account** (one-time, manual, can't be automated):
   sign in once with the account you'll use for testing, then in Firestore
   Console set `isDeveloper: true` on your own `users/{uid}` doc. Confirm
   the Developer tools appear in Super Admin Panel.
5. **Confirm basic navigation works**: open the app, land on Home, tap
   through Browse → a province → a diocese → a parish → a church, back out
   cleanly each time.

If all five of these pass, the foundation is sound and the checklist
below is meaningful. If any of them don't, everything below is untested
by definition, regardless of what its own status says.

---

## Church Directory

- ✅ Province → Diocese → Parish → Church hierarchy, each level rolling up
  Notices/Prayers/Courses/Gallery/Marketplace from everything beneath it
- 🟡 Church detail page - all 10 sections (Horarium, Confessions, Mass
  Intentions, Devotions, Clergy, Associations, Photos, Finances, Comments,
  Parochial Notice). **Code-level audit complete, zero bugs found**: every
  import resolves, every section's constructor call matches its actual
  declaration, and every write/read path pair was traced end to end
  (confession booking submit → admin list, Mass Intention submit → admin
  list, Associations merge scope, Finance toggle field write → display
  read, Comment reply write → display read, Notices+Events merge). What
  this can't confirm: actual rendering, tap targets, or real-device
  behaviour - that's still a genuine manual click-through, not a
  formality.
- ✅ Offline liturgical calendar (season/week/Sunday cycle/weekday cycle) -
  has real unit tests against known Easter/Advent dates and a full-year
  sweep
- ✅ Daily readings + Bible passage tie-in - genuinely tiny real coverage
  (4 citations, 1 day). **Code-level audit was clean, but real device
  testing found a genuine bug the code review missed**: `AsyncSnapshot.
  hasData` is false whenever a Future resolves to `null` - not just while
  still loading - which is exactly what `getLiturgicalDay` does for any
  unseeded date. That made "still loading" and "loaded, found nothing"
  indistinguishable, so Readings looked permanently stuck for every date
  except the one with real content. Found via a purpose-built diagnostic
  page (`our_item_page.dart`, isolating each async call independently)
  after several turns of me suspecting the wrong things - network, rules,
  an external API, the calendar algorithm. Fixed by checking
  `connectionState` instead of `hasData`. The same exact bug pattern was
  then found and fixed in two more places by deliberately sweeping every
  `hasData` usage in the app rather than assuming this was isolated:
  `bible_screen.dart` and `server_driven_page_screen.dart`. **The honest
  lesson this confirms**: a "zero bugs found" code-level audit is real
  signal, not nothing, but it is not a substitute for actually running
  the app - this is the case where that caveat, attached to every audit
  in this document, turned out to matter in practice, not just as a
  hedge.
- ⚠️ Search only does substring matching after a full collectionGroup
  fetch - fine at current scale, not built to scale further
- 🟡 **Province-level hide/show, added 2026-11-28** - same hide switch
  already used for Church/Parish, now extended one level up. A new eye
  icon on each province row in Super Admin -> Directory -> Provinces
  hides it from Browse for ordinary viewers (admins still see
  everything, same rule as Parish). Not yet tried live.
- 🟡 **Real pre-existing bug fixed, same night: hiding a church or
  parish did not actually hide its notices/prayers/courses/photos/
  marketplace listings from the Diocese/Province/National rollups
  above it** - confirmed by reading every rollup method, none filtered
  by the hide switch at all. Fixed everywhere at once rather than one
  rollup at a time. Not yet tried live.
- 🟡 **Tap-through added to Notices and Prayers**, added 2026-11-28 -
  these were the only two summary types anywhere in the app with no
  tap target; tapping one now opens the church it belongs to, same as
  Courses/Marketplace already did. Not yet tried live.
- 🟡 **Four fixes from your "1stly my url is not working..." report, added
  2026-12-06** - please test all four for real:
  1. **Shared church links** - the Share button and QR code on a church's
     page were missing a `#` in the URL (this app's web links all use
     `catholicsa.co.za/#/...`). Fixed - share a church's link again and
     open it to confirm it lands on that exact church, not the home page.
  2. **Dim the photo** - open Edit Church on one with a photo and you'll
     see a new "Darken photo" slider with a live before/after preview.
     Move it, save, then check the church's own page looks right.
  3. **Wrong location / "Is it possible to check the location entered?"**
     - Add/Edit Church, and the Admin Panel's Church Verification
     section, now both show the church's location on an actual small
     map, with a pin you can tap to move. Please check a few real
     churches (especially any you're unsure about) and correct any that
     are off - there was previously no way to see or fix this at all,
     only to blindly re-tap "I'm here now."
  4. **Add Church / Edit Church no longer looks frozen** while saving a
     photo - the Save button now shows a spinner. Try adding a photo to
     a church and confirm it visibly says it's working instead of
     looking stuck.
  - **Ilapha map reuse - you said "Start now", so folder access to
    `C:\iLapha\elapha-repo` is being requested this round** - the location
    picker (`location_picker_map.dart`) was written with no
    CatholicSA-specific code in it so it can be copied over, but the
    actual cross-repo work (copying the file in, wiring up Ilapha's own
    pickup/destination pins, routing/ETA) is a separate, bigger piece of
    work with its own December deadline and hasn't started yet - this
    round only gets the folder reachable.
- 🟡 **Six fixes/features from your "How do I make the mass times be kept
  Constant..." message, added 2026-12-06** - please test all of these for
  real, this is the biggest batch yet:
  1. **Recurring weekly Mass times with seasons** - open a church in the
     Admin Panel and scroll to the new "Recurring Mass Times" section.
     Add a template (e.g. Sunday, 07:30, no season = all year), then try
     the Summer/Winter case you described: add a second template for the
     same day with a season window (e.g. Sunday 11:00, season 1 May - 31
     Aug) and confirm only one of the two ever shows for a given date.
     Check the church's own Mass Times page and the Map tab both pick it
     up automatically.
  2. **Cancel just one week** - with a recurring template active, go to
     that church's regular service list (not the template list) and add
     a "Cancelled - no Mass this time" entry for one specific upcoming
     date. Confirm that date shows "No Mass" everywhere, but every other
     date still follows the template normally.
  3. **Change just one week** - same idea, but add a normal (non-
     cancelled) entry for one date with a different time. Confirm that
     date shows the new time and every other date is untouched.
  4. **Christmas/New Year's dates** - try adding a service dated several
     months out (the date picker used to stop you well short of
     Christmas). Should now let you pick any date up to just over a year
     out.
  5. **Map popup smaller** - open the Map tab and tap a church pin;
     confirm the popup card is smaller now and the map underneath it is
     still visible.
  6. **Deacon role** - Users screen -> search for a signed-up deacon ->
     Grant Role -> confirm "Deacon" now appears as an option.
- 🟡 **Province/Diocese/Parish shared content, added 2026-12-06 - your own
  example: "Lesotho has prayers in Sesotho, I do not have to add them in
  every church."** New "Manage shared content" areas: inside the Admin
  Panel at the bottom, for a Parish; a new button on a Diocese page and a
  Province page, for those levels. Please test the actual example you
  gave: add a Shared Prayer at a Province level (e.g. Lesotho), then open
  any church under that province and confirm the prayer shows on that
  church's own Prayers list, labelled with where it came from (e.g.
  "Lesotho (Province)") so it's clear it wasn't added there directly.
  Same should work for Notices and Devotions, and at the Diocese level
  too.
- 🟡 **Two fixes from "Link issue... when I click get directions, I get
  out of the app", added 2026-12-06** - please test both:
  1. **Refresh stays on the church now** - open a church any way you
     normally would (Map pin, Browse, a parish's church list, a
     favourite on Account, an Event) and refresh the page. You should
     land back on that exact church, not wherever you started from.
  2. **Get Directions stays in the app** - tap "Get Directions" on a
     church's own page, on the Map tab, or in the "Can I make it today"
     results. It should ask for your location (if it hasn't already) and
     show the route right there on the map - no more being dropped into
     Google/Apple Maps automatically. There's still a small "Open in
     Maps app instead" link for anyone who wants full external
     turn-by-turn, but it's no longer the only option.
- ✅ **A real crash from the "refresh stays on the church" fix above, found from your own screenshots - took four attempts, confirmed fixed 2026-12-06.** Tapping a church from Browse, Account, Events, or really anywhere other than the Map tab's own "More Info" button threw "Page Not Found" / `GoException: no routes for location`, instead of opening the church. The first three attempted fixes each deployed clean and you hit the same crash again straight after each one - so on the fourth, instead of guessing from the code again, I opened the live site myself in a real browser and tested it by hand. That found two things: the logging I'd added in attempt 3 never actually worked (it silently does nothing on a real deployed site - swapped it for a kind that's confirmed to actually show up in the browser's console now), and the true remaining cause: tapping a church from inside the running app was using a particular navigation call that go_router can't resolve from inside this app's tab structure, while the exact same link works fine as a direct URL every time. **Fixed** by using the other, equally normal way to open it instead, which doesn't have that problem - and this time I tested it myself (cold load, and clicking in from Browse) before saying so: both opened cleanly, no errors, back button returned to the right place. **One real trade-off, not hidden**: "back" from a church page opened this way used to take you to whichever tab is currently showing underneath it, not necessarily back to the exact screen you tapped it from - this got fixed properly in the next entry below, so it's no longer an issue.
- 🟡 **Two more things from your next message ("Please add the menu at bottom of the church, map, church, more info, then back, still the make issue"), added 2026-12-06** - please test both:
  1. **Bottom menu (Map/Browse/Readings/Hymns) now shows again at the bottom of a church's page.** It had quietly gone missing as a side effect of the crash fix above and you asked for it back - open any church and check it's there.
  2. **The "blank page after tapping back" bug is fixed.** I reproduced your exact steps myself first (Map tab → tap a church pin → "More Info" → back) and got the same blank white page you saw, so this is a confirmed, real bug, not guessed. Please retest that exact sequence - tapping back should now return you to the Map tab's church list, not go blank.
- 🟡 **St Jude Parish Mass-schedule script, added 2026-12-06** - from the
  real bulletin photos. On your PC, in `lib/seed/`:
  `node seed_st_jude_mass_schedule.js` (same credentials as the existing
  `seed.js` - see its own header if you need a reminder how to set
  those). It checks the 5 churches' ids are real before writing
  anything and tells you plainly if any don't match, so it can't
  silently write data nowhere. Please check, after running it:
  1. Each church's "Recurring Mass Times" in the Admin Panel shows the
     right weekly pattern, including Holy Cross Convent's Wednesday
     09:00 (the asterisked one from the bulletin).
  2. Christmas Eve/Day and New Year's Eve/Day 2026/2027 show up
     correctly on each listed church's Mass Times, overriding the
     regular weekly pattern just for those dates.
  3. ~~Whether Laingville is really off every Tuesday~~ **answered
     2026-12-06: it was just that one week, not a standing day off.**
     Added at 09:00 and already in the script - re-run
     `node seed_st_jude_mass_schedule.js` to write it (safe to re-run,
     won't duplicate anything already there). While confirming this you
     also mentioned Langebaan has a Monday 09:00 Mass too - that one
     wasn't in the original bulletin photos at all, so it's been added
     to the same script. The same re-run picks up both at once. Still
     open: whether using the newer bulletin's times (over an older one
     sent with different times for the same days) was the right call.

## Courses

- ✅ Course + Lesson creation, review workflow (draft → pending → published).
  **Code-level audit complete - found and fixed a real security gap**: the
  UI restricted "Approve & Publish" and "Send Back" to priests, but the
  security rule didn't enforce this at all - any parish admin, including a
  secretary, could have published a course directly via Firestore, bypassing
  the entire review workflow the feature exists for. Fixed the rule so only
  a priest can move a course away from `pendingReview`, while a secretary
  can still freely create, edit, and submit courses for review. Added 6
  tests covering it. Also confirmed: student-facing screens (course list,
  all 4 hierarchy rollups) consistently filter to published-only - traced
  every call site, no gaps found there.
- ✅ Lesson-level verification checkbox
- ✅ Course reviews - enrollment is enforced at the **rules level**, not
  just app code (caught and fixed a real bypass here) - has a test
- ✅ Sort by Latest / Top Rated on the course list screen. **Code-level
  audit complete**: manually traced the Top Rated comparator through
  several null/non-null combinations to confirm it's a valid, transitive
  ordering (Dart's sort requires this to behave correctly, not just "not
  crash"). Found a minor inconsistency in the Latest comparator - it
  returned "equal" for a missing `createdAt` instead of deterministically
  sorting it to one end, unlike the Top Rated branch's correct handling of
  missing ratings. Traced both course-creation paths (the real admin flow
  and the demo seed) and confirmed `createdAt` is always actually written
  today, so this wasn't an active bug - fixed anyway for consistency,
  since the correct pattern was already sitting right next to it. Also
  confirmed sorting re-computes client-side on tap rather than
  re-fetching from Firestore each time.
- ✅ Quiz/assessment feature - multiple choice, drag-and-drop, randomized
  question pools, and real branching (correct/wrong answer leads to a
  specific next question). Gates lesson completion: grading is
  server-authoritative (a Cloud Function, `gradeQuizAttempt`), and the
  answer key lives in a document students can never read through any
  path - both enforced at the rules level with real tests, not just the
  app code. Branching works without exposing the answer key in bulk via
  a second, narrow callable (`checkQuizAnswer`) that returns only
  correct/incorrect for one question at a time.
  **Two real bugs caught mid-build**: drag-and-drop items were
  displaying in their already-correct order, making the question
  trivially pre-solved - fixed by shuffling the display order. And a
  rules test used `getDoc` without it being imported - would have passed
  `node -c` syntax checking but thrown `ReferenceError` the moment the
  test suite actually ran; caught by tracing every identifier against
  the import list before calling it done.
  Honest, stated limitation: branching's live per-question check happens
  client-initiated, so a determined student could in theory pick a
  favourable question subset before final submission - proportionate for
  a parish course quiz, not exam-grade tamper-proof, and said so in the
  code itself rather than glossed over.
- 🟡 **Hide/manage a single course, added 2026-11-28** - the project
  owner's own ask: "Be able to hide, the Course for this page, like
  manage this course if you are an admin." A new "Visible to the
  public" switch on the course detail page, for anyone who can manage
  that course's parish - a separate switch from the existing draft/
  pending-review/published workflow above, so hiding a published
  course doesn't send it back for review. Needed no `firestore.rules`
  change (confirmed: the existing rule already lets any parish admin
  change a course's non-status fields). Not yet tried live.

## Marketplace

- ✅ Listing creation with photo upload, Buy flow, coupons (parish-wide
  and seller-scoped), refund requests. **Code-level audit complete -
  found and fixed a real, currently-active bug**: the security rule
  permitted a buyer to change exactly 3 fields when requesting a refund
  (`refundStatus`, `refundReason`, `refundRequestedAt`), but the Dart
  code also writes a 4th field, `refundAmount`, in the same update. That
  field was never in the rule's allowlist - meaning **every real refund
  request would have been rejected with permission-denied**, silently,
  the first time a real user ever tried to use this feature. Fixed by
  adding `refundAmount` to the allowed fields *and* verifying server-side
  that the submitted amount actually matches the order's own immutable
  `finalAmount`/`refundPercent` - a buyer can't request more than their
  policy entitles them to, not just "some amount was allowed through."
  Also traced and confirmed clean: listing creation's two-step
  create-then-upload-image flow, both coupon scopes writing and being
  checked consistently, the proof-of-payment field match, and the
  seller's fulfillment-update field match. Three tests added for the
  refund fix specifically.
- ✅ Pickup vs Courier fulfillment, self-courier delivery tracking log
  with photo proof at each step. **Code-level audit complete - found and
  fixed two real gaps**, both in the app layer rather than security
  rules (the rules were already correctly permissive for both cases):
  (1) `fulfillmentStatus` was written by admin ("Mark Ready for Pickup",
  "Mark Dispatched") but **never displayed anywhere the buyer could see
  it** - traced every field `my_orders_screen.dart` actually reads and
  confirmed `fulfillmentStatus`, `fulfillmentMethod`, and
  `deliveryAddress` were all absent. The admin's status button had no
  visible effect on the buyer's own order screen. Fixed by adding the
  display, using the exact same status wording already established in
  the admin panel. (2) A self-couriering seller could only post free-text
  log notes - there was no button for them to set the actual
  authoritative status themselves, even though they're the one doing the
  delivery; only the parish admin (uninvolved in a self-courier delivery)
  could. Fixed by adding Mark Dispatched/Mark Delivered to My Sales,
  reusing the existing `updateOrderFulfillmentStatus` method as-is - the
  rule already permitted this, it just had no UI entry point.
- ✅ Product/course/church search
- ⚠️ No real online checkout (PayFast/PayStack/PayPal config exists,
  nothing actually charges a card yet) - deliberate, pending sandbox access
- ⚠️ No escrow - deliberate, pending a real legal answer

## Donations

- ✅ Bank deposit flow, proof of payment upload (image or PDF).
  **Code-level audit complete, zero bugs found**: traced the create rule
  (permissive, only checks `donorId`), the narrow donor-update rule field
  match (`uploadDonationProof` writes exactly the 3 fields the rule
  permits, no more), the storage path against `storage.rules` (exact
  match), and the dialog's ID-threading between `createDonation` and
  `uploadDonationProof` (correctly captured and passed). This is the same
  class of field-mismatch check that caught the real bug in marketplace
  refunds - here it came back genuinely clean.
- ✅ Admin's three-way outcome: Approve / Wrong Bank / Reject.
  **Code-level audit complete - found and fixed two real gaps**: (1) the
  exact status strings the admin buttons write (`approved`, `wrong_bank`,
  `rejected`) were cross-checked against what the notification Cloud
  Function matches on - genuinely clean, exact match, no silent
  notification failures. (2) There was no donor-facing screen at all -
  same shape as the marketplace fulfillment-status gap found earlier: a
  donor got one push notification and then had nowhere in the app to
  ever see their donation history again. Built `MyDonationsScreen`
  (reusing the exact `getMyOrders` pattern) and wired it into Account.
  Also found the "Reject" button fired with no reason captured at all,
  despite the service method's own doc comment promising the donor sees
  why - "Wrong Bank" already prompted for a note, "Reject" didn't. Added
  a matching dialog so both paths actually deliver what the code already
  claimed to.
- ✅ Direct-to-donor push notification on status change

## Hymns & Built-In PDF Reader

- ✅ Hymn library with PDF source scans, server-side OMR conversion
  (PDF → Audiveris → MusicXML → MIDI → FluidSynth) producing real sung
  audio, repeat/D.C./D.S./Fine/To Coda playback logic, admin "View PDF"
  comparison, and per-church Song Book lookup by hymn number. Built
  across earlier sessions, not touched this pass except where noted
  below.
- 🟡 **Built-in PDF viewer** (`lib/screens/pdf_viewer_screen.dart`,
  `syncfusion_flutter_pdfviewer`), added 2026-11-28 - replaces every
  `url_launcher` PDF hand-off (hymn source PDFs, the Hymns admin "View
  original PDF" button, marketplace/donation "View Proof (PDF)"
  buttons) with a real in-app viewer, with an "open externally"
  fallback if Syncfusion's own renderer can't load a given file.
  **The "Couldn't display this PDF here" bug is now actually root-caused
  and fixed in code, 2026-11-28** - it took two passes to get all the
  way there. The project owner's own CORS fix (`gsutil cors set`) really
  did work; checking directly against the live site in this sandbox's
  own browser confirmed plain and ranged file fetches both succeed with
  it on. But one specific request still failed outright: a suffix
  byte-range request ("the last 1024 bytes," exactly how a PDF reader
  first looks for the file's trailer/xref table) - that one fails CORS
  preflight no matter what, on the raw public GCS URL
  (`storage.googleapis.com/<bucket>/<path>`) these hymn PDFs happen to
  be stored under in Firestore, instead of a normal Firebase Storage
  download URL. Tested Firebase's own `/v0/b/<bucket>/o/<path>?alt=media`
  endpoint for the exact same file and it handles that same suffix range
  correctly. Fixed in `pdf_viewer_screen.dart` by rewriting any raw GCS
  URL to that form right before handing it to the viewer - no Firestore
  data migration needed, and it's a no-op for a URL that's already in
  the normal form.
  **Update, same day, after that fix was pushed and deployed (Actions
  confirmed green)**: the live PDF *still* failed, with zero console
  errors - re-tested in a genuinely fresh browser tab and confirmed the
  app really was now requesting the correct URL, no CORS issue, right
  headers, yet Syncfusion's viewer silently refused to render it anyway.
  That ruled out URL format and CORS both. Looked up Syncfusion's own
  guidance for this exact combination (Flutter Web + Firebase Storage)
  and found they don't use `SfPdfViewer.network()` for web at all in
  their own sample - they fetch the bytes themselves and use
  `SfPdfViewer.memory()` instead. Switched to that same approach here: a
  plain `http.get()` (no range requests involved at all) followed by
  `.memory()`. Every network-level precondition has now been tested and
  confirmed working directly against the live file; what's **not yet
  confirmed** is this specific fix's in-app render, since - same as
  before - that needs this newest commit actually deployed first (a
  normal `git push` to `main` is enough; see the corrected CI/CD note
  below).
  **Update, same day, after THAT fix also deployed clean and the PDF
  STILL failed with the exact same generic error and no console output**
  (the project owner's own words: "Still where are my logs, lets see
  where it fails?") - the real, final cause: Syncfusion's Flutter Web PDF
  viewer doesn't parse PDFs itself at all, it renders every page through
  Mozilla's `pdf.js`, which the app's own `web/index.html` has to load as
  a plain `<script>` tag - and that tag was simply never there. So every
  PDF was always going to fail, for every visitor, no matter what the
  CORS/URL/`.memory()` fixes did (those were all still genuinely needed,
  just not the whole story). Fixed by adding the required pdf.js script
  tags to `web/index.html`, pinned to version 2.11.338 specifically
  (there's a known, still-open bug in newer pdf.js versions that breaks
  `SfPdfViewer.memory()` the exact way this app uses it). **Still not yet
  confirmed live** - needs this pushed and deployed like every pass
  before it.
- 🟡 **Persistent mini hymn-player bar**, added 2026-11-28 - a hymn now
  keeps playing, and stays controllable (play/pause, stop), on every
  screen in the app, not just the popup it was started from, including
  while the new PDF viewer is open on top of it. Shared, app-wide
  player (`lib/services/hymn_player_service.dart`) replacing what used
  to be a private player living inside the hymn-audio popup alone.
  **Behavior change worth testing specifically**: closing that popup's
  "Close" button no longer stops the song - it keeps playing in the
  mini-player bar below, the same way minimizing a music app's "now
  playing" screen doesn't quit it. Not yet tried live.

## Readings & Know Your Stuff

- 🟡 **Daily Gospel Acclamation ("Alleluia") now actually gets filled in by
  the USCCB sync**, fixed 2026-12-03 after the project owner relayed a
  remark: "one thing is missing the alleluia." Real bug, not a missing
  feature - the data model, admin editor, and on-screen display for
  `gospelAcclamation` all already existed and worked; the USCCB scrape in
  `functions/index.js` just never looked for USCCB's "Alleluia" heading
  (or "Verse Before the Gospel," its Lent-only alternate wording) at all,
  so this field was never once auto-filled, only ever typed in by hand.
  **To test**: as a Developer/Super Admin, open a day missing its Gospel
  Acclamation and re-run "Sync Citations from USCCB" (safe to re-run on
  already-synced days - it only fills in blanks, never overwrites a real
  entry) - the Alleluia line should now appear between the readings and
  the Gospel. Needs tonight's push deployed first.
- 🟡 **Psalm response ("R.") - now understood, not yet fixed for today.**
  You clarified what you meant, with today's own example: "R. (26a)
  Blessed is he who comes in the name of the Lord." Checked the live
  site directly - today's psalm really does jump straight from the
  verses to the Gospel with no "℟." line. Not a bug: there's already a
  "Psalm Response" field in the admin editor for exactly this, it's just
  empty for today. **To fix today**: Super Admin Panel -> today's date ->
  type `(26a) Blessed is he who comes in the name of the Lord.` into
  "Psalm Response" (leave off the leading "R." - the app adds "℟." for
  you). Open question for you, not done yet: want the USCCB sync to grab
  this automatically going forward, like it now does for the Alleluia?
  Flagging first because, unlike a citation, this line is itself a short
  quote of the actual Lectionary wording - the same copyright concern as
  the "no RSV/NRSV" rule, just one short line instead of a whole reading.
  **Also fixed**, from your screenshot of this exact page ("I want to be
  able to edit it here also"): Psalm Response can now be added/edited
  right on the Readings page itself, in edit mode, the same way Communion
  Antiphon and the others already work - no more need to go to the
  separate Super Admin Panel just for this one field. **To test**: open
  Readings in edit mode on a day with no psalm response yet, confirm a
  tappable "+ Add Psalm Response" shows up under the psalm, and that
  saving it shows the "℟." line for everyone afterward.
- 🟡 **New "Know Your Stuff" section**, built 2026-12-03 at your request
  (the "Hi mr T" message with 3 attached PDFs), placed per your own
  answer - a banner at the top of the Readings tab, above the day's
  readings, opening a new screen with three expandable sections: Basic
  Catholic Prayers, Tour of the Church, and Proper Etiquette in Church
  and at Holy Mass. Content is the real text from your 3 PDFs, with one
  deliberate change worth knowing about: the etiquette handout's intro
  named one specific parish by name ("Our Lady of Fatima Church") - that
  was generalised to "your parish church" since this app serves every
  parish, not just that one. **Now admin-editable, and new topics can be
  added, per your follow-up ask** ("Please make know your stuff editable
  by admin, Remember these can be added") - Super Admin Panel -> Designer
  -> Know Your Stuff, with its own "Seed Default Content" button to copy
  these same 3 topics into Firestore whenever you're ready to start
  editing them there (not required - the screen shows them either way
  until you do). Also added the sign-in/out menu to this screen's header,
  which you caught was missing from your own screenshot. **To test**:
  open Readings, tap the "Know Your Stuff" card near the top, confirm all
  three sections expand and the text reads right on a phone-sized screen;
  separately, as an admin, try adding a 4th topic from the new editor and
  confirm it shows up on the live screen too.

## Notifications (FCM)

- ✅ Notice broadcasts and Mass/Event reminders - **rebuilt as a unified
  broadcast system**, replacing what were two separate mechanisms that
  could drift apart. Every broadcast (notice, reminder, or welcome
  message) resolves its audience live at send time from a scope
  (church/parish/province/lesson/person) rather than a stored list -
  this is what makes "don't remind someone who's lost access" automatic
  rather than a check someone has to remember to add. `reminderSent`
  now lives on the broadcast itself, with a `sourceRef` back to the
  Mass time/event it came from - built so a future "edit this Mass
  time" feature can reset a stale reminder by updating one field on one
  document, not hunting through scattered state. Caught and fixed a
  real bug before it shipped: the old `notifyOnNewNotice`/
  `sendUpcomingReminders` functions were still present alongside the
  new ones when I checked the exports list - deploying as-is would have
  sent every notice and reminder twice. Removed the old functions
  entirely (172 lines) rather than leaving them running in parallel.
  Honest scope: email channel and lesson/parish/province-scoped
  broadcasts are built into the mechanism but nothing triggers them
  yet; admin UI for choosing channels/lead-time per notice still uses
  sensible defaults, not yet an admin choice.
- ✅ Donation status → donor (has a real trigger, needs a live device to
  confirm the push actually arrives)
- ✅ Marketplace order status + refund status → buyer (same - trigger is
  real, needs a live device to confirm delivery)
- ✅ Catechist/Trusted Seller application status → applicant

## Roles & Verification

- ✅ Developer > Super Admin > Priest/Secretary hierarchy - has tests
  covering the exact permission bug caught mid-build (a plain Super Admin
  couldn't have been blocked from granting Developer status without this)
- ✅ Catechist applications, parish-level (priest approves) and
  national-level (Super Admin approves) - has tests
- ✅ Trusted Seller applications (same system, different `type`).
  **Code-level audit complete - found and fixed a real cross-contamination
  bug**: `isCatechistVerified` filtered only by `applicantId` and
  `status`, never by `type` - meaning someone with an approved
  *trusted-seller* application but no catechist application at all would
  have incorrectly shown a "verified catechist" tick on a Course page.
  Root cause: `submitCatechistApplication` never wrote a `type` field at
  all (only `submitTrustedSellerApplication` did), so there was nothing
  to filter on. Fixed both sides - the write now sets `type: 'catechist'`
  explicitly, and the read filters on it. Honest note on why this wasn't
  caught by the existing rules test suite: that suite verifies
  *permission boundaries* (who can write what), not *application query
  correctness* (whether a filter selects the right documents) - a
  genuinely different class of bug that needs a different kind of test
  (Dart-side, against a real or mocked Firestore) that doesn't exist yet
  for this app. Also: existing catechist applications submitted before
  this fix have no `type` field and won't match the new filter - a real,
  low-stakes migration gap given there's no production data yet, worth
  knowing before this ships with real users.
- ✅ Verified tick (`VerifiedName`) on Course catechist names and
  Marketplace seller names
- 🟡 **Deacon added as a grantable role, added 2026-12-06** - see the
  testing note under Church Directory above (item 6 of the big batch);
  it's the same Grant Role flow priests/admins already use, just with a
  new option in the dropdown.

## Admin Tooling

- ✅ Admin Panel - Mass Times, Finances, Devotions, Associations,
  Notices, Events, Song Book, Prayers, Courses, Confession Bookings,
  Mass Intention Requests, Reported Issues, Media approval, Comments,
  Marketplace Listings/Orders, Donations, Catechist Applications.
  **Full audit complete across all 17 sections** - several had already
  been through their own dedicated, deeper audits earlier (Courses
  found the priest-only-publish rules gap; Marketplace found the
  refund-amount field mismatch; Donations found the missing
  donor-facing screen and the Reject-with-no-reason gap; Catechist
  Applications found the type-filtering cross-contamination bug - all
  already fixed). This pass covered what was still genuinely unchecked:
  Devotions/Song Book/Prayers (simple CRUD, confirmed symmetric
  read/write paths), Mass Times/Notices/Events (confirmed consistent,
  correctly open to any parish admin, no UI claiming a restriction the
  rules don't back), Confession Bookings/Mass Intention Requests/
  Reported Issues (confirmed correctly open to any admin, matching what
  these routine triage actions actually need), and Media approval
  specifically checked against the exact bug class that broke Courses -
  **and this one is genuinely correct**: the UI's priest-only gate
  (`canApprove: _role == 'priest'`) is properly backed by the rule
  (`isPriestForParish` required to change status; a secretary can edit
  other fields but not approve/reject) - real confirmation the correct
  pattern exists elsewhere in this codebase, not just a lucky absence
  of the bug.
- ✅ Super Admin Panel - Role assignment, Saints database (generic CRUD
  framework), Marketplace fee, Custom Pages/blocks, Design Tokens,
  Branding, National Catechist review. **Full audit complete - found
  and fixed one real, actively misleading bug**: the "Navigation bar
  position" dropdown offered a "Top" option that saved successfully and
  then did absolutely nothing - `HomeScreen`'s navigation is hardcoded
  to the bottom regardless of this setting, so selecting "Top" gave an
  admin false confidence a change had taken effect. This is worse than
  the feature simply not existing, since it actively implies a
  capability that isn't there. Removed the non-functional option rather
  than leave it silently broken, added an honest note that it's planned
  but not yet built, and hardcoded the loaded value to guard against a
  stored 'top' from before this fix crashing the dropdown. Everything
  else checked out genuinely clean: role assignment only offers the
  exact 'priest'/'secretary' strings the rules check for; Saints/
  Marketplace Fee/Custom Pages all use broad Super-Admin-only rules with
  no field-mismatch risk; Custom Pages' block-type dropdown matches
  `BlockRegistry`'s four known types exactly; Design Tokens and
  Branding's written field names (`accentColor`, `cornerRadius`,
  `appName`) match what `app.dart` actually reads, field for field.
  National Catechist review was already covered by the Catechist
  Applications audit earlier (the type-filtering bug, since fixed).
- ✅ Generic CRUD framework (`GenericAdminCrudSection`) - proven on
  Saints, parish-wide coupons, and seller coupons; explicitly **not**
  force-fit onto Courses/Mass Times/user-submitted-content workflows,
  reasoning documented at the time
- 🟡 **Logs page** (Super Admin -> Logs), added 2026-11-28 - the
  project owner's own ask: "I normally use Console.WriteLine in C#...
  Lets have that in our coding so that we just go to the logs and see
  if all went well." Every crash/error - caught automatically via three
  global handlers wired up in `main.dart`, or logged by hand anywhere
  worth tracking via `LogService.log(...)` - writes to a new `appLogs`
  Firestore collection, readable only by Super Admin, but writable by
  anyone signed in or not (most of this app's real traffic is
  signed-out visitors, and a sign-in requirement would miss exactly the
  errors this exists to catch - a deliberate tradeoff, not an
  oversight). **Update 2026-12-06: copy/paste now works** (see below) -
  still worth breaking something on purpose at some point to confirm it
  shows up here at all.

## Navigation & Header Consistency

- 🟡 **Every page now has the same Hymns/Bible/profile icon row Readings
  already had, added 2026-11-28** - the project owner's own ask: "I need
  the app to be uniform... make it uniform." Covers Browse's own root
  page, Province, Diocese, Parish, Church, and Course pages. Not yet
  tried live.
- 🟡 **Real navigation dead end fixed: tapping "View Hymns" from
  Readings used to push a second copy of the Hymns screen with no back
  button at all** - found from the project owner's own question ("No
  back button on Hymns to reading, or should we remove this?"). Now a
  real tab switch instead, same as tapping the bottom nav directly - no
  back button needed. Hymns' own header got a matching "View Readings"
  icon. Not yet tried live.
- 🟡 **Account/Messages no longer stick around after switching tabs and
  back, added 2026-11-28** - the project owner's own bug report. Normal
  in-page browsing depth (e.g. how far into Browse you'd drilled) is
  untouched; only Account/Messages specifically get closed when you
  switch away from that tab. Not yet tried live.
- 🟡 **Map screen's three buttons now respond to real location
  permission, added 2026-11-28** - granted hides "Use my location"
  (nothing left to ask); denied hides "Hide map"/"Can I make it?" (both
  need a real position to do anything) and leaves only "Use my
  location" so you can still grant it later. **Updated the same
  day**: denying location now also hides the map area itself at the
  bottom of the screen (it used to still show, just with its own
  toggle button hidden) - the project owner's own words: "there is no
  need to show the map at the bottom." Not yet tried live.
- 🟡 **A first-run "look here" tip overlay, added 2026-11-28, now the
  app's only onboarding mechanism.** The project owner's own ask for
  something like a short tooltip/onboarding tour. Shows once per device,
  originally only on the Map screen, pointing out its own three buttons.
  **Updated the same day, two fixes from the project owner's own
  screenshot**: (1) a timing bug where the tour could show a message for
  "Use my location" while the highlight box had already drifted onto a
  different, now-visible button - fixed by waiting for the
  location-permission check to actually finish before ever starting the
  tour, so it only ever points at something genuinely on screen; (2) the
  message card itself made smaller ("does it have to be that big?") -
  tighter text/padding/buttons, capped to a narrow bubble near the
  button instead of a full-width banner. **Extended the same night to
  Browse, Readings, and Hymns too**, after the project owner asked why
  the old 4-slide onboarding carousel was still showing and had it
  removed entirely (see the Onboarding entry below) - Browse now
  highlights its Search icon and the Map/Readings/Hymns quick-jump
  icons; Readings highlights "Jump to a date" and the "View Hymns" icon;
  Hymns highlights "Browse all hymns" and the "View Readings" icon.
  None of the four tours tried live yet.
- 🟡 **Hymns/Readings header no longer stretches apart on a wide
  browser window, added 2026-12-17** - the title and icon row is now
  boxed the same width as the rest of the page, matching your
  screenshot's fix request. Not yet tried live on a real wide window.
- 🟡 **Double bottom bar on a single-province/diocese parish (e.g. "St
  Jude Parish") fixed, added 2026-12-17** - confirmed genuinely broken
  from your own fresh incognito screenshot, not a stale one. Try
  Browse on a province/diocese that only has one of the next thing
  down, all the way to a parish, and check only one bottom bar shows.

## Platform Infrastructure

- ✅ Server-driven UI / Custom Pages (block registry: text, spacer, share
  button, notes list). **The existing widget test's claims were
  independently verified against the real implementation, not just
  trusted at face value** - every assertion genuinely matches:
  `BlockRegistry.build`'s fallback text
  (`'Unknown block type: "$type"'`) matches the test's
  `find.textContaining`, `availableTypes` genuinely returns all four
  real block keys, and a missing `type` key correctly falls through to
  the same graceful-degradation path as an unrecognised one. Also
  checked `NotesListBlock` specifically since it's flagged as "real
  functionality, not a stub" - `getMyNotes`/`addNote`/`deleteNote` all
  exist with matching signatures, and the rule
  (`users/{uid}/notes/{noteId}`) correctly restricts access to the
  note's own owner. `ServerDrivenPageScreen` correctly maps every block
  in a page through the registry. No gaps found.
- ✅ Design tokens (nav position, corner radius, accent colour) applied
  to the real theme, not just stored. Verified beyond field-name
  matching this time - actually traced how each token affects real
  rendering: `accentColor` feeds `ColorScheme.fromSeed`'s secondary
  color and Material3's derived roles (not a full recolor - `primary`
  is explicitly pinned to the app's stone color regardless of accent,
  which is correct, intentional scope). `cornerRadius` applies to
  `CardTheme` and `FilledButtonThemeData` specifically - genuinely
  applied, but honestly doesn't reach the many hand-styled `Container`s
  with their own hardcoded radii throughout the app, which was already
  a disclosed, intentional scope boundary, not new news. Nav position
  audited and fixed last turn (the non-functional "Top" option).
- ✅ Branding (app name) applied to the real app title. Searched for any
  hardcoded "CatholicSA" that should read from branding instead and
  found none - the only two matches are legitimate fallback defaults
  (the edit form's placeholder, and the Firestore default when no
  branding doc exists yet), not bypasses.
- ✅ Dev flags (off/preview/live) with a real Super Admin UI. Verified
  end to end: the admin dropdown's exact three values match what
  `isFeatureVisible` checks, and `FeatureGate` (the actual gating
  widget) correctly wraps it. Honest finding, not a bug: this is a
  generic, freeform staging tool (admin types any key, e.g.
  "shopOnlineCheckout") built ahead of its first real use - nothing in
  the app currently wraps a screen in `FeatureGate` yet, which is
  expected for infrastructure built in advance of the feature it'll
  eventually gate, not a gap to close now.
- ~~Onboarding (4 slides, shown once per device via
  `shared_preferences`)~~ **removed entirely, 2026-11-28** - the project
  owner noticed new visitors were still seeing it and that it never
  actually pointed at the real Map/Browse/Readings/Hymns tabs ("why am I
  still seeing this when we have replaced it with the small ones, and
  why are they not pointing to map, browse, readings and hymns"), and
  asked for it gone: "Remove this carousel entirely." `app.dart`'s `/`
  route now goes straight to `/map`, no onboarding check at all; the
  `OnboardingScreen` file is left in place (unreachable, retired, marked
  as such in its own header comment) rather than deleted, in case any of
  its slide content is wanted again. The first-run-tips coach-marks
  above are now the app's only "here's what this does" guidance.
- ✅ Privacy Policy screen - genuine draft content, explicitly **not**
  legally reviewed, says so in the app itself. Confirmed the actual
  disclaimer text is present and honest ("DRAFT... has not been
  reviewed by an attorney"), and confirmed it's genuinely reachable
  from Settings, not just written and orphaned.

- 🟡 **Three Scripture fixes from your own "what is the gap" question, added 2026-12-06** - please check all three after the next deploy:
  1. **Alleluia was already fixed** (an earlier round) - if you're still not seeing it for a date, just re-run "Sync Citations from USCCB" for that month to backfill it.
  2. **The Psalm Response (R.) now fills in on its own** when you sync citations, instead of staying blank. One honest thing to know: it uses our own free Douay-Rheims wording for the whole verse, not the official shorter Mass refrain you're used to hearing - so it'll usually say something close in meaning but in older English, and sometimes more than just the refrain's own few words. If a specific day's wording doesn't look right to you, you can always just retype it by hand on the Readings page itself, same as before.
  3. **Fixed a handful of real typos in the Douay-Rheims source text** that were making a few Psalm verses go missing (verses getting swallowed into the one before them). Please re-run the Bible sync ("Sync Full Bible" / `syncFullBible`) once this is deployed to pick up the corrected text - nothing to check by hand, it'll just read right once re-synced.
- 🟡 **Christmas & New Year's Mass Times now show on the Parish page itself, added 2026-12-06** - you asked for this directly. Open any parish (not a specific church) and you should see a new section listing Christmas Eve/Day and New Year's Eve/Day Mass times across all its churches, not just when you click into each church one at a time.
- Still waiting on you: **Carols by Candlelight at St Peter the Fisherman** (Laingville) - I've confirmed which church that is, but I need the actual date/time (and whether it's free or has tickets) before adding it, so I don't guess wrong on a real public event.
- Noted, no action needed: the GitHub Action stays off until you've got credit again - confirmed that's the reason, nothing else to fix there.

- 🟡 **Admin Panel now has a real "Share" link, added 2026-12-06** - open any parish's Admin Panel, tap the new share icon next to your profile icon at the top, and "Copy link" gives you a real link you can send to that parish's admin (or to yourself on another device) - it opens straight to that parish (and the right church too, if one was selected). Please test: open the link somewhere else (another tab, or send it to someone) and confirm it lands on the right page. Super Admin's own tool pages (Users, System, Store, etc.) don't have this yet - that's a separate, bigger job, not started.
- **Where to find "Sync Citations from USCCB"**: Account → Super Admin → System → Liturgical Readings, then scroll down - it's the second sync tool on that page (below "Sync Reading Citations"). "Sync Full Bible" is nearby too, under Super Admin → System → Bible.
- 🟡 **This round, 2026-12-06 - your screenshots and questions, one by one:**
  1. **Bad news first: "I can't click on any user, even myself" in Super Admin → Users - found the real cause.** Tapping a user was actually opening their profile page fine, but it immediately hit a permissions error behind the scenes and showed an error screen instead of the profile - looked like nothing happened. One specific Firestore rule was missing (for checking which parishes a user administers), added now. **Important: this one needs an actual Firestore rules deploy, not just the usual app rebuild** - ask whoever runs your deploy to make sure `firestore.rules` goes out too, not only the app itself. Please retest after that: Super Admin → Users → tap anyone, including yourself.
  2. **Logs page "I can not copy and paste" - fixed.** There's now a "Copy all to clipboard" button at the top of Super Admin → Logs, plus a small copy icon on each entry - tap it and paste straight into a message to me. You can also now click-and-drag to select the text directly, which didn't work at all before.
  3. **The three Bible translations you found - I built the cleanup, but can't run it from here.** I can't see or touch your live database directly, so I wrote two small scripts for you to run (same idea as the Mass-schedule one): `node list_bible_translations.js` first (just looks, changes nothing - tells you exactly which one is the real Douay-Rheims and the real ids of the other two), then `node delete_bible_translation.js <id>` once for each of the two you don't want. It shows you what it's about to delete and waits 8 seconds before doing it, so there's time to stop it if something looks wrong.
  4. **The Hymns tab permission error - I tried hard to reproduce it and couldn't.** Checked the code (looks fine) and tested the live page myself (hymn list, playing a hymn, opening the sheet music PDF) - all worked with no error. My best guess is it was a one-off blip, possibly right when other fixes were being deployed, but I can't be certain since I couldn't make it happen again. If you see it again, the new Copy button in Logs (above) means you can actually grab the real error text and send it to me this time, instead of just a photo.
  5. **"Sync Citations from USCCB" failing on every date this month - confirmed, same old problem, not a new one.** This is the exact bot-blocking issue already in this file further up ("USCCB citation sync investigated and abandoned") - their server is refusing the request outright, nothing to fix on our side for it.
  6. Your pasted Alleluia-verse research (Fr. Felix Just's site, USCCB, Universalis) - thank you, but nothing new to do with it right now: the automation built last round already fills in the Alleluia verse and the Psalm Response on its own whenever "Sync Citations from USCCB" runs successfully, using our own free Douay-Rheims text. The only blocker is #5 above.
  7. **Confirmed from your own screenshots - two good pieces of news.** Your Readings page today shows the Psalm Response automation actually working (the "13. For the Lord will give goodness..." text under Responsorial Psalm). And Matthew chapter 1, which you pasted in full, is complete and correct - that settles the open "is Matthew okay" question for good, nothing to fix there.
  8. **One small, optional thing found while checking the above**: the Psalms typo fix now also flags two footnotes (ones that mention "Numbers" chapter/verse inside a Psalms footnote) as if they were duplicate Psalm verses. Nothing wrong with the actual Scripture text - only a line or two of footnote commentary gets trimmed shorter than it should in two spots. I can tighten this further if you want it perfectly clean, but it's not urgent - just say the word.
- 🟡 **This round, 2026-12-06 continued - your "I need the R to show / alleluia / notes / highlights / voice-to-text" message:**
  1. **Bad news first: the missing "℟." (Psalm Response) text and the missing Alleluia are both the SAME root cause as #5 above** - the USCCB sync, not a display bug. The code that fills both of them in already exists and is correct; it just never runs successfully because USCCB blocks it with the 403 error, the same way Project Gutenberg once blocked the Bible download. First thing tried: `lib/seed/sync_usccb_citations.js`, running the same sync from your own computer instead of Google's servers, on the theory USCCB blocks cloud/datacenter IPs specifically. **You ran it (2026-12-06) and it failed 403 on all 31/31 dates, same as from the cloud** - so it's not a cloud-vs-home-IP thing after all. **Second thing you tried - this one actually worked, partly.** `lib/seed/sync_usccb_citations_browser.js` used a real headless Chromium browser instead of a plain request, and this time 13 of your 31 December dates got the Alleluia filled in for real (17 were already fine, only Christmas Day genuinely failed - probably because Christmas has multiple separate Masses with its own different page layout, same kind of thing as the Easter Vigil). **But the "℟." text itself still didn't get filled in anywhere, not even once** - so the Alleluia problem is actually fixed now, but the original "I need the R to show" ask isn't, yet. The part of the code that was supposed to find the refrain's verse number on the page was written and never once actually tested against a real page before today (every earlier attempt got blocked before it could even try) - now that it finally got through, it turns out that part's assumption about the page's format was wrong. Built one more small script, `debug_usccb_psalm_response.js`, that just LOOKS at one day's real page (makes no changes to anything) so the actual fix can be based on what's really there instead of another guess. You ran it and pasted the output - that was enough to see exactly why it was failing (the "R. (8) ..." text just isn't stored next to the citation the way the code assumed, even though it does appear right after it when you actually read the page) and fix both sync scripts for real. **CONFIRMED WORKING - you re-ran `node sync_usccb_citations_browser.js 2026 12` and 15 of your 31 December dates got `psalmResponse` filled in for real this time** (everything else was already complete from the earlier run). The "℟." text should now actually show on those days' Readings pages - worth opening one to double-check it looks right, but the sync itself is doing its job now. Still just the one leftover: Christmas Day (12-25) still said "no reading sections found" - you ran two look-only debug scripts and the second one found the real answer: that page isn't a readings page at all, it's just a short list of links to 4 separate pages, one per Mass (Vigil, Night, Dawn, Day), each a normal full readings page on its own.

**I asked you directly how to handle that, since the app only ever stored one set of readings per day - you chose "store all 4 Masses, build a picker" over the simpler "just use Mass during the Day" option.** Built it: the sync now follows all 4 links and saves every Mass's readings, and the Readings page now shows a row of small tappable buttons (one per Mass) on any day that has more than one - tap one and its own readings show in a little box right there, no need to leave the page. The normal readings shown by default are still filled in too (from the Day Mass, since that's what most people mean by "Christmas readings"), so nothing else on the page changes for every other date. **CONFIRMED WORKING - you re-ran the sync and got a perfectly clean run: 0 failures across all 31 December dates, first time all month.** Christmas Day scraped all 4 Masses successfully and saved them. You also ran `flutter analyze` and it came back clean - 46 notes, all old ones elsewhere in the app (nothing to do with this round's changes), no real errors. That's the compiler's own confirmation the new code is written correctly. **One thing still to check when you get a chance**: open the Readings page for December 25 (once this is deployed and the app's rebuilt) and confirm the 4 small Mass buttons actually show up and each one's readings display right when you tap it - compiling clean isn't the same as looking right on screen, so this is the real last step.

- 🟡 **Bad news first, caught the same day from your GitHub Actions page**: the automatic "build and deploy" pipeline has actually been failing from its very first step, `flutter pub get`, every single time it's run - not because of anything from today's work, but because `pubspec.yaml` had a dependency (`efunda_maps`) pointing at a folder (`C:/eFundaSA/packages/efunda_maps`) that only exists on your own PC. GitHub's own build machine has no such folder, so it's been failing there this whole time. Your actual live site is presumably fine either way (you clearly have some way of getting it deployed), but the automatic safety check that's supposed to run before every deploy hasn't actually been running at all.

  I asked you directly how you wanted this fixed, since efunda_maps is shared with your other apps (not just this one) - you chose to copy it straight into this project instead of pointing somewhere outside it. Done: it now lives at `packages/efunda_maps/` inside this repo, and `pubspec.yaml` points there instead of your PC's folder. One thing to remember going forward: if you ever update the shared efunda_maps package for your other apps, this copy won't update itself - you'd need to copy the changed files over here again. Next push should let the pipeline actually run `flutter pub get` successfully for the first time - worth keeping an eye on the Actions tab to confirm.

- 🟡 **Same CI pipeline, next push (PR #100) - progress, but another real catch.** You (or the Ilapha-side work) moved efunda_maps to its own real GitHub repo and pointed `pubspec.yaml` there with a proper `git:` dependency instead of the copied-in version - better than what I did, since now every app sharing it (Ilapha, CatholicSA, future ones) can just pull the real updates instead of needing files re-copied by hand. `flutter pub get` passed this time. But `flutter analyze` then failed the build - two old, genuinely unused imports in `community_search_service.dart` (`dart:convert` and the `http` package) count as "warnings," and the pipeline only ever ignored the lower-severity "info" notices, not warnings. **Fixed**: removed both - they weren't doing anything, confirmed by checking the whole file.

  One thing worth knowing, not urgent: this same CI run reported 139 small style notices instead of the 46 you saw running `flutter analyze` yourself two days ago - almost all of the extra ones are about a Flutter package being "deprecated" that never showed up on your own machine. That suggests GitHub's build machine is now running a newer version of Flutter than what's on your PC. Nothing broke from it this time (they're just notices), but it's worth knowing your computer and GitHub's pipeline aren't necessarily testing the exact same Flutter version anymore - I can pin GitHub to match your version if you want that, just say so.

  One small cleanup left, not urgent either: the `packages/efunda_maps/` folder I copied in earlier is now unused, since `pubspec.yaml` points to the GitHub repo instead. It's not hurting anything sitting there, but whenever convenient you can remove it with `git rm -r packages/efunda_maps` in a commit.

- 🟡 **New ask, 2026-12-11 - "I need to drive, walk, cycle there, not to depend on another apps... Time and all the details" - built, but needs one manual step from you before it actually works.** The "Get Directions" popup (the one with the small map and "13.6 km straight-line") now has Drive/Walk/Cycle buttons under the distance line. Pick one and it shows real road distance and real travel time for that mode ("X km * Y min to drive/walk/cycle"), not just a straight-line guess like before. The "Open in Maps app instead" link is still there too - not removed, just no longer the only way to get a real time/distance answer.

  **Bad news first: half of this change lives in the shared efunda_maps package (the one used by your Ilapha app too), and I wasn't allowed to write to that folder from here.** An automatic safety check blocked it - most likely because I only ever had permission to read from `C:\eFundaSA\packages\efunda_maps` (to check the Ilapha-side map fix earlier), not to commit changes to it. So instead of pushing it myself, I sent you the two changed files directly in this chat: `models.dart` and `geo_service.dart`.

  **What you need to do, in this order, before this feature actually builds:**
  1. Replace `C:\eFundaSA\packages\efunda_maps\lib\src\models.dart` and `...\geo_service.dart` with the two files I sent you.
  2. Commit and push the efunda_maps repo first.
  3. Then, inside `C:\CatholicSA\catholicsa`, run `flutter pub upgrade efunda_maps` (pubspec.yaml's own comment already tells you to do this after changing efunda_maps).
  4. Then commit and push catholicsa as usual.

  I already pushed catholicsa's own side (the popup screen and the service method change) to the bot's branch - but it won't compile until steps 1-3 above are done, since it uses the Drive/Walk/Cycle option that only exists in the files I sent you. If a CI run happens before then, expect `flutter pub get` or `flutter analyze` to fail - that's expected, not a new bug, it's just this feature waiting on the efunda_maps side.

  **Update: you did steps 1-3 right - the new Drive/Walk/Cycle code compiled fine, no errors about it at all.** But the build still failed, on the exact same two unused-import warnings we already fixed once today (`dart:convert` and `http` in `community_search_service.dart`) - somehow they were back in the file. Removed them again and pushed. Worth keeping an eye on: this might be the same unexplained file-reverting problem flagged at the top of PROJECT_STATUS.md (files going back to older content on their own) - if the exact same already-fixed thing breaks a third time, that's probably it, not a new mistake.

  **Your screenshots confirmed it's working - Drive/Walk/Cycle switches and shows real distance/time for each one ("17.1 km • 18 min to cycle/walk/drive").** Then you asked the obvious next question: "Will it be able to tell to turn left?" Honest answer at the time: no, not from that popup - it only ever showed the route line and a summary, no step-by-step instructions. **Good news: your Ilapha app already has a full working "turn left onto Main Road" live navigation screen, I just hadn't connected it to CatholicSA yet.** Asked you how far to take it - you said build the real thing, reusing what Ilapha already has, not a simpler static list.

  **Built and pushed, same day: a "Navigate" button on the Get Directions popup, next to the refresh button.** Tap it and it opens a full-screen live view that follows your actual GPS position as you move, shows the next turn in big text at the top ("Turn left onto Main Road"), automatically moves to the next instruction as you pass each one, and finds a new route if you go off the road - the exact screen your drivers already use on Ilapha, not a new one built from scratch. One honest limit, worth knowing: that screen currently always gives driving directions, even if you had Walk or Cycle selected in the popup - teaching it the other two modes is a small separate job, not done yet. **Not yet seen live** - needs a push and a real test on your phone/browser to confirm it actually starts and tracks you correctly.

  **Next morning (12th), you caught two more real problems from your own screenshots - both found and fixed, bad news first on both:**

  **"The buttons are not showing the same results."** You were right - the Map tab has always had two different "Get Directions" buttons that look the same but do different things: the one in the church list already opened the full popup (map, distance, Drive/Walk/Cycle, Navigate), but the one on the little card that pops up when you tap a church pin directly was an older, separate button that just zoomed the map - no distance, no time, nothing new. Fixed: both buttons now open the exact same popup.

  **"Why is the time the same even for walking?" - real bug, not a display glitch.** Dug into it and found the actual cause: this app has never had a real Geoapify key set up for the live site (checked the deploy settings directly - it's just not there), so every direction request, no matter which mode you pick, has always gone through a free routing service that honestly only knows how to calculate driving routes. Asking it for walking or cycling was quietly giving back the driving answer with the wrong label on it, instead of telling you it couldn't - that's exactly why all three showed "18 min." **Fixed**: Walk and Cycle now show a clearly-marked "(estimated)" time instead - a straight-line-distance guess at a normal walking/cycling pace, which is honest about what it is rather than a wrong-but-confident number. Drive is unaffected and still gives a real routed time either way.

  **One bigger thing worth your own decision, not something I can fix from here**: that free routing/map service's own rules say it's "for development only" and shouldn't be used for real live traffic - which is exactly what this live site has been doing the whole time, without you knowing. The real fix is a free Geoapify account (free up to 3,000 requests a day) wired into the deploy settings - once that's done, Walk and Cycle will also get real, accurate times automatically, no further changes needed from me. Let me know if you want help setting that account up and wiring in the key.

  **You confirmed Navigate is actually working, 2026-12-12** - your screenshot of the live site showed "Turn sharp left onto Athena Street" with a live route line while navigating, and "Visit: St Helena, 24 km - about 29 min" at the top. That closes out "will it tell me to turn left."

  **You said yes to the Geoapify key.** Good news: the app's own code already knows how to use one (`main.dart` was written to read it from day one) - the only missing piece was telling the build pipeline to actually pass it through. I've made that change to `deploy.yml`, but that file lives in a protected folder I can't write to directly from here, so I've sent it to you as a download instead of pushing it myself. **What's left, all yours**: (1) sign up free at geoapify.com and generate a key (no card needed on the free tier last I checked); (2) add it as a secret in this repo's GitHub settings - Settings → Secrets and variables → Actions → "New repository secret", name it exactly `GEOAPIFY_KEY`, paste the key as the value; (3) save the `deploy.yml` I sent over `.github/workflows/deploy.yml` on your PC, then commit and push like normal. The very next deploy after that picks it up automatically - Drive, Walk, and Cycle all start giving real routed answers instead of the "(estimated)" fallback, no further code change needed. We also talked through locking the key down to just your own domain (Allowed HTTP Referers) since a key baked into a web build is visible to anyone who looks - your call whether you added that.

  **You said "All Done" on the above, 2026-12-12** - I have no way to check GitHub directly from here, so I can't confirm the secret/file/push myself. The real test is on your phone or browser: open Get Directions on a church, pick Walk or Cycle, and check the time no longer says "(estimated)". If it still does, the most likely culprits are the secret name not matching `GEOAPIFY_KEY` exactly, or the `deploy.yml` file not actually being the one I sent.

  **Zoom on the Navigate screen - built, sent to you, 2026-12-12.** `TurnByTurnScreen` now has the same +/- zoom buttons as the Get Directions popup, sitting on the right edge of the screen out of the way of the turn instructions and the bottom summary card. One thing to know: tapping zoom also stops it from automatically re-centring on you for a moment (same as if you'd dragged the map yourself) - otherwise your zoom-out would have silently snapped back within a few seconds. Tap "Recentre" (already there) to go back to following and the normal close-in zoom. **Same story as the Drive/Walk/Cycle files**: I tried writing this straight to `C:\eFundaSA\packages\efunda_maps` and it was blocked again, so I've sent you `turn_by_turn.dart` directly - same 4 steps as before (replace the file, commit+push efunda_maps, `flutter pub upgrade efunda_maps` in catholicsa, commit+push catholicsa).

  **Your 12 Dec screenshot confirmed the Judith fix is working** - the citation still shows but there's no wrong verse text under it anymore, while the Gospel's own preview a bit further down still renders fine. The title still says "Advent" though, as expected - still waiting on you checking the Admin Panel for that one.

  **"My Map is just not talkative" - you brought it back up, 2026-12-13, with real examples ("put on your safety belt," "don't forget to rate," "you will arrive 2 minutes late").** Good news: found the real reason it was silent. It wasn't a missing feature - the voice code was already there and set to on by default - it's a known iPhone Safari rule: the very first thing spoken on a page has to happen the instant you tap something, or the phone blocks it (and every later attempt) for the rest of that visit. Every voice line in Navigate was only ever triggered later, automatically (when your GPS moves, when a route finishes loading) - never directly from a tap - so on an iPhone it was never actually going to be heard, by design of the phone, not a bug in what was built. **Fixed**: tapping "Navigate" now says something the instant you tap it ("Let's go to [church name]. Fasten your seatbelt.") - which both unlocks the phone's voice for the rest of the trip AND gives you that friendly first line you asked for. Once that's said, the existing "Route to [church], 17 kilometres, about 16 minutes" announcement should also be heard right after. **Not yet tested live - please check with your phone's sound on once this is pushed.**

  **Two more things from your examples, not built yet, need your word first:**
  - "Don't forget to rate at the end" - there's no rating feature anywhere in the app for a church visit today, so I can't wire this to anything real. Do you want an actual "how was your trip" prompt built, or was that just flavour for the kind of chatty tone you're picturing?
  - "You will arrive 2 minutes late, the store closes at 2" - this means comparing your live arrival time against a deadline (a Mass time, here) and speaking a warning. The Navigate screen doesn't know about any deadline today - this is a bigger change, and it touches the same shared efunda_maps folder that's already blocked two direct pushes this week. Also worth knowing: the app already has a "Can I make it?" button on the Map tab that does this exact comparison - sounds like you want that same check spoken out loud during navigation, not a brand new one. Say the word and I'll scope it properly.

  **On "the app is not user friendly especially on map, not giving more space more information"** - noted, and since you said to leave this for a designer rather than have me guess at a layout change, I haven't touched anything there. Flagged in the status file for whenever you're ready to look at that with someone.

- 🟡 **"The readings are bad.." - two real, separate problems found, 2026-12-12, one fixed, one still needs your help to pin down.** Checked USCCB's own page directly for 12 December 2026 (the date in your screenshot) against what the app showed:

  **Bad news: the day's title is wrong.** 12 December is actually the Feast of Our Lady of Guadalupe - the app showed a plain "Advent" instead. Good news: the actual Bible readings themselves (Zechariah, Judith, Luke) are the right ones for that feast - nothing wrong with which Scripture is being shown, only the title above it. I traced three different places in the sync code that could be responsible, but couldn't pin down which one without being able to look directly at that date's record in the database myself (no direct database access from where I work). **Could you check one thing for me**: open the Super Admin Panel's Readings editor for 12 December 2026 and tell me what the title/season field actually shows stored there? That'll tell me exactly which of the three places to fix.

  **Also bad news, now fixed: the Judith verse text shown under the Responsorial Psalm was the wrong verse.** It showed "19. Then she brought forth the head of Holofernes..." which has nothing to do with the actual passage being cited. Real cause, confirmed by comparing the two Bibles directly verse-by-verse: Douay-Rheims and the modern translation USCCB uses number the Book of Judith completely differently in places (Douay-Rheims' chapter 13 has 31 verses where the modern one has only 20) - so taking the citation's verse number and looking up "that same number" in Douay-Rheims, like the app already correctly does for Psalms, gives the wrong text entirely for Judith. Rather than guess at the right offset for Judith (and the six other similarly old-numbered books) without being able to test it, I've made the app simply not show that inline preview text for those seven books until each one is actually checked and mapped properly, the same way Psalms already is - the citation itself still shows and you can still tap through to read the chapter, just without a possibly-wrong snippet underneath. **To test**: open Readings for 12 December 2026, confirm the Judith citation line still shows but no (wrong) verse text appears underneath it anymore.

  **"My readings need a serious check" - you flagged two more things, 2026-12-13. One was a real bug, now fixed; the other isn't a bug at all.**

  Bad news first: your own 10 December screenshot ("Psalms 145:1 and 9, 10-11, 12-13ab") showed only "10-11" actually displaying - verses 1, 9, 12 and 13 were all silently missing. Real cause, two things stacked together: the app only ever knew how to split a citation on commas, so "1 and 9" (joined by the word "and," not a comma) matched nothing and got dropped; and the app only ever allowed ONE letter after a verse number, so "13ab" (two letters, same style as Judith's "18bcde" from the fix above) also got dropped instead of just having the letters ignored. **Fixed** - both gaps closed, so this should also quietly fix any other date that happens to use either of these two patterns, not just this one Psalm. **To test**: open Readings for 10 December 2026 and confirm the Responsorial Psalm now shows all of verses 1, 9, 10-11, 12 and 13, not just 10-11.

  **You asked for the Gospel Acclamation to show its text too, and to be tappable like the others - built, 2026-12-13.** It used to be plain text only, by design - unlike First/Second Reading and the Psalm, it never fetched or showed a quoted verse, and you couldn't tap it to open the full chapter either. Now it works exactly like every other reading on the page: tap "Isaiah 61:1 (cited in Luke 4:18)" to open the full chapter, and the quoted verse now shows in its own box right underneath, same as the others. One thing under the hood worth knowing: that "(cited in Luke 4:18)" note is kept on screen exactly as before, it's just no longer confusing the app about which verse to actually fetch. **Not yet tested live** - open today's Readings and tap the Gospel Acclamation citation to check both the tap-through and the new text box underneath.

  **Bonus fix found while building the above, 2026-12-13 - from your own screenshot of "Isaiah 45:6c-8, 18, 21c-25" opened in the Bible, showing only verse 6 lit up instead of 6-8.** Same kind of letter-after-a-verse-number issue as the Psalm 145 fix above ("6c" instead of a plain "6") - fixed the same way. Worth knowing: opening a reading's full chapter has only ever lit up the FIRST group in a citation like this one - "18" and "21c-25" still won't light up even after this fix, that's a bigger, separate job if you want it too (it touches the Psalm-numbering logic as well) - say so if you want it and I'll scope it properly, not assuming you do.

  **Three real things from your live testing right after this week's push, 2026-12-13 - all fixed.**

  Bad news: "The bottom menu is not showing" was real. St Jude's own parish page never got the same bottom-menu fix the church page got a while back - same kind of screen, same gap, just never carried over. Fixed - the bottom menu now shows there too.

  Also bad news: the Bible's "Browse Scripture" screen never had the profile/messages menu OR the bottom menu at all, on any device, whenever it's opened from a parish/church page specifically (like you did) - confirmed never actually built there in the first place, not something that broke. Fixed - both now show, every time you open it.

  And: "the bible must open as genesis 1 if there is none that was open before" - built. A completely fresh account with no Bible reading history yet now opens straight to Genesis chapter 1 instead of a blank "choose a book" screen. If you've already read something before, nothing changes - it still shows your "Continue reading" card like before, you still tap it to jump back in.

  **Not yet tested live** - needs a push, then check: open St Jude's own page, confirm the bottom menu shows; tap into the Bible from there, confirm the bottom menu and profile icon both show; and (on a fresh/new account if you can) confirm the Bible opens to Genesis 1 instead of blank.

  **A fourth real one from the same testing pass: "See Isaiah 40:9-10" showed no verse text underneath it, unlike every other Gospel Acclamation you'd tried.** Real cause: "See" at the start is a genuine, recurring citation style (meaning the verse echoes that passage rather than quoting it directly) - the app's lookup needs a citation to start with the book's own name, so "See Isaiah" matched nothing at all. Fixed - it's cleaned the same way the "(cited in...)" note was, so this and anything like it should now show text properly. **To test**: open Readings for 16 December 2026 and confirm the Gospel Acclamation now shows verse text underneath "See Isaiah 40:9-10".

  **Also from the same pass, not a new bug at the time - you caught the SAME already-known limit again, this time on "Numbers 24:2-7, 15-17a".** Verses 2-7 highlighted correctly; 15-17 didn't, same as the Isaiah 45 example earlier this week - opening a reading's full chapter only ever lit up the first group in a multi-part citation. You then said "Build it properly" - see below, it's done.

  **Full fix built, 2026-12-13 - every group in a citation now highlights, not just the first.** "Numbers 24:2-7, 15-17a" should now light up 2 through 7 AND 15 through 17 together, in one go, same chapter view. Under the hood: pulled the verse-range-reading logic that had been fixed twice separately this week (once in the Readings page's own code, once in the Bible screen's own code) into one shared piece of code, so it only ever needs fixing once from now on. One honest edge case worth knowing: a handful of Psalms (9/10, 113-115, 116, 147) are numbered differently in the old Douay-Rheims text than in the citations the Readings page uses, and very occasionally a single Psalm citation's verses land across two different chapter numbers in Douay-Rheims. Where that happens, this fix highlights every verse that lands in the SAME chapter as the first one cited, and quietly leaves out any verse that would land on the other chapter - showing two chapters at once isn't something this screen can do today. A citation spanning two completely different Bible chapters (like "Isaiah 52:13 to 53:12") still isn't supported here either - that was never supported and still isn't, same as before. **Not yet tested live** - needs a push, then open Numbers 24 (or any other multi-group citation) and confirm every cited group lights up together, not just the first.

  **Bad news first: the "bottom menu not showing" fix from earlier this week caused a new problem - your own screenshot caught it the same day it went live.** Opening the Bible normally from Readings (not through St Jude's page) now showed TWO bottom menus stacked on top of each other, not none. Real cause: the Bible screen is opened from two different kinds of place - from inside Map/Readings/Browse (where the app's own normal bottom menu was ALREADY showing underneath the whole time, working correctly) and from a parish/church page like St Jude's (where nothing was showing at all, which is what that earlier fix was actually for). The fix gave the Bible screen its own bottom menu every single time, which was exactly right for parish/church pages but doubled up everywhere else. **Fixed properly this time**: the Bible screen now only shows its own bottom menu when it genuinely needs one (opened from a parish/church page) - everywhere else, it correctly leaves the app's own bottom menu alone instead of adding a second one. **Not yet tested live** - needs a push, then: open the Bible from Readings and confirm only ONE bottom menu shows; separately, open the Bible from St Jude's own page again and confirm its bottom menu is still there too (that part was right already and should keep working).

  2. **Bible open to any book/chapter (e.g. Genesis 1) - already works today, nothing to build.** Tap the little book icon (next to the bookmark/search icons at the top of the Readings page, or the Bible icon in a few other places) → "Choose a book" → Genesis → pick chapter 1. That's the same screen either way, just without a citation pre-filled in.
  3. **Highlight, note, share, and history - built.** Long-press any verse while reading the Bible to highlight it (4 colours) and/or write a personal note on it - a small note icon shows next to any verse with a note. "My Bible Notes" (new page, same place as "My Bible Bookmarks" in your Account screen) lists everything you've highlighted or noted, tap one to jump back to it. The Bible's browse screen now also shows "Continue reading" (jumps back to the last chapter you had open) and a "Recently read" list, both with a "Clear history" button. The verse search box now remembers your recent searches too (tap one to re-run it, or "Clear" to wipe them). Sharing a single verse works the same way chapter-sharing already did.
  4. **Found and fixed a real bug while building the above: Bible search never actually showed results.** Typing a word and hitting enter silently did nothing - not because of the search itself, but because of exactly where one piece of code was storing its answer (a Flutter-specific mistake: it was being thrown away on the very next screen refresh, before you could ever see it). Fixed as part of this same change - search results should now actually appear.
  5. **"Make notes with the bible verses as they write" - built the per-verse version (#3 above); let me know if you want more than that.** What's live now is: long-press a verse → write a note → find it again later in "My Bible Notes". If what you actually pictured is something bigger - a separate notebook/journal area where you compose a longer piece of writing and pull in several verses as you go, more like a sermon-prep space than a margin note - that's a different, bigger feature I haven't built yet. Just say so and I'll scope it properly.
  6. **Voice-to-text - yes, there's a free option, and it has nothing to do with Firebase.** `speech_to_text` is a free Flutter package that uses the phone's or browser's own built-in speech recognition (the same one Android/iOS/Chrome already have) - no API key, no per-use cost, no Firebase involved at all. One real caveat: since this app mainly runs as a website (catholicsa.co.za), voice input would depend on the visitor's own browser - works well in Chrome, much less reliably in Firefox/Safari. Not built yet - say where you'd want it first (e.g. dictating straight into a Bible note) and I'll wire it in.

- 🟡 **"We should have our dev tool thing working, On every page... pinging and state what has failed" - real bug found and fixed, 2026-12-13.** The bug-icon diagnostics panel you used (the one that shows pass/fail checks) already existed on every screen - your own screenshot caught the real problem exactly: you had the Hymns tab open (the address bar said `/hymns`) but the panel still said "Diagnostics — Readings," showing Readings' old results instead of anything about Hymns. Real cause: only 3 of the app's screens ever told the panel what to test, and only the very first time each was opened - switching tabs never told it again, so it just kept showing whichever tab you'd opened most recently that had ever said anything, with nothing telling you it was stale. **Fixed**: the app now re-tells the panel which screen you're on every single time you switch tabs, not just the first time. As a bonus, Browse and Hymns never had any tests running at all before this - they do now (Browse checks it can load provinces and active parishes; Hymns checks it can load hymns). **To test**: switch between Map, Browse, Readings and Hymns a few times, opening the bug-icon panel after each switch, and confirm the title at the top always matches whichever tab you're actually on. Screens reached by tapping *into* something (Admin Panel, Account, church/parish detail pages, and others) still have no tests wired up at all - a bigger, separate job if you want the whole app covered, not started yet.

## Structural / Code Quality

- ✅ `church_detail_screen.dart` split from ~2,000 lines into 14 files
- ✅ Riverpod - two real uses (auth state, design tokens/branding),
  deliberately not a blanket rewrite
- ✅ Test infrastructure exists for both layers: `flutter test` (Dart) and
  `firestore-tests/` (security rules, via emulator) - **all 32 rules
  tests passing**. The failures along the way were a real bug in
  `@firebase/rules-unit-testing@3.0.4` + `firebase@10.14.1`'s
  interaction with the Firestore SDK ("Firestore has already been
  started" on roughly half the tests, completely unmoved by three
  different structural fixes to the test code and config) - resolved by
  upgrading both packages to `latest` (landed on `firebase@12.17.0`).
  Worth remembering if this recurs after a future `npm install`: it's a
  known class of SDK-version bug, not a rules problem - the emulator's
  own logs showed the rules correctly rejecting every disallowed
  operation throughout, even while the JS test client couldn't complete
  the assertion.

---

## Honest gaps, not forgotten, just not yet built

- Privacy Policy needs actual legal review before being relied on
- POPIA Information Officer still needs to be designated (a real
  organisational step, not a code change)
- Video files open externally, not played in-app (`video_player` package
  not added yet)
- No search-as-you-type or fuzzy matching - exact substring only
- ~~No CI/CD~~ **outdated, corrected 2026-11-28** - `.github/workflows/deploy.yml` already runs `flutter analyze`/`flutter test` on every push to `main`/`develop`, and auto-deploys the web build to Firebase Hosting (production or staging) if both pass. So pushing to `main` after this round's fixes should put them live on its own, no manual `flutter build web`/deploy step needed - just the usual `git push`.
- ~~Firebase Storage bucket's CORS configuration is incomplete~~
  **resolved 2026-11-28** - the project owner's `gsutil cors set` run
  did finish and is confirmed working: re-tested every header the PDF
  viewer and the hymn audio player need, directly against the live
  bucket, and they're all there now. The PDF bug that remained after
  this wasn't CORS at all - see the PDF viewer entry above for the real,
  separate cause (a URL-format issue, now fixed in code).
- 🟡 **No URL-synced routing - Phase 1 fixed, same night, not yet tried
  live.** Was: a browser refresh always reloaded the landing/About Us
  page instead of wherever you actually were. Flagged by the project
  owner directly ("I need refresh to keep in hymns... no start over
  from about us"), who then said "Yes, start it now" when asked about
  the go_router migration this needs. Now: refreshing on any of the 4
  bottom-nav tabs, or on the Hymns tab's PDF viewer, reloads exactly
  that - not About Us. Church share-links/QR codes keep working
  unchanged. **Not done yet**: anything pushed *on top of* a tab
  (Browse -> a parish/church, Admin Panel, Account, Messages, and
  dozens more) still resets to that tab's own root on refresh, not the
  exact screen - a smaller, remaining version of the same limitation,
  left for a future pass. **Caught 2 real compile errors from this
  pass via a pasted `flutter analyze` output** (a missing `go_router`
  import, and an old test still using the renamed `onContinue`
  parameter) - both fixed; everything else in that output was the
  usual harmless deprecation noise. Still needs a real `flutter pub
  get && flutter analyze` + a live test pass before fully trusting
  this - a clean analyze only rules out compile errors, not whether
  navigation actually behaves right on a real device.
- 🟡 **"Every page needs a profile/messages/login-logout icon" - only
  partly swept, added 2026-11-28.** Fixed the two screens the project
  owner's own screenshots showed missing it (Course detail, Parish
  detail) - not a full audit of every remaining screen in the app.
  Earlier sweeps already covered 14+ screens sharing one exact header
  shape (see PROJECT_STATUS.md); if it's still missing somewhere else,
  that's a real, separate gap worth a full pass, not assumed fixed
  everywhere just because it's fixed in a lot of places now.

## Your Logs page, checked properly, 2026-12-14

Bad news first: the push from yesterday (the duplicate bottom menu fix) hasn't actually gone live yet. The CI build is currently failing - more on that below. Nothing in this section is live until that's sorted and you push again.

**You sent your Logs page's full 200-entry export, and three real, different bugs were hiding in it - all three fixed.**

1. **The most common one by far, 75 out of 200: the map crashing with "you need to have the map rendered before using the controller."** This mostly hit people who'd already said yes to location sharing before - your phone's GPS can answer almost instantly on a repeat visit, faster than the church list even finishes loading from the database, and the map was trying to jump to your position before it had actually finished appearing on screen. Fixed - the app now waits for the map to genuinely be ready before moving it, instead of guessing.

2. **Second most common, 71 out of 200: notifications quietly failing to register in the background.** Real cause: the small file the browser needs for push notifications was sitting in the wrong folder in the project the whole time - close enough to right that nobody would have noticed just by looking, but Flutter's build never actually picked it up, so the live site never had it at all. Fixed - it's now in the folder that actually gets built and deployed.

3. **From your own screenshot: the menu said "Log out" even though you were already signed out.** That menu never actually checked whether you were signed in - it just always showed the same three options. Fixed - it now shows "Sign in" instead when nobody's signed in, and tapping it takes you to the same sign-in screen "My Profile" already opens.

**One more real thing in your Logs, not fixed yet - need your help to pin it down.** 7 entries show a broken-image error, and it's the same root cause as #2 above (an image link pointing somewhere that doesn't exist, so the app gets a webpage back instead of a picture) - but unlike the notification file, there's no way to tell from the logs alone WHICH image. If you notice a broken/missing photo anywhere in the app (a hymn cover, a church photo), let me know which page it's on and I can track down the exact link.

**Bad news, the CI build itself: your push from yesterday is still sitting there, not live, because the automatic build failed.** The error log you sent shows 138 warnings, and none of them are in any file touched this week - so this isn't something the recent fixes caused. Best guess: the build pipeline always grabs whatever the LATEST version of Flutter happens to be on the day it runs, rather than a fixed version, so a brand new Flutter release landing somewhere in between pushes could be the real cause, with no code change needed to trigger it. I couldn't check this myself - I tried, but this sandbox isn't allowed to download the Flutter tool from here. **Two things that would help a lot**: open your own terminal and run `flutter --version`, and separately run `flutter analyze` and paste me the WHOLE output (not just what you can see on screen in GitHub - copy the full thing). Either one should point straight at the real fix, which is probably just pinning the build to one specific Flutter version so it can't quietly change again.

## Everything else you asked for, 2026-12-14 - written down, not yet started

You sent a lot in one message, and said yourself it's a disorder right now - fair, and the honest first step is getting it all written down clearly rather than me guessing which bit to start on. Six real, separate asks, none of them started yet:

1. A dashboard showing who's online and which page they're on, tied to the Logs page and to Messaging, so when a crash comes in you can go straight to that page and try to reproduce it - plus making the messaging tool itself reusable on your other apps, not just this one.
2. The "links not working everywhere" issue - this is actually the same known gap already written up elsewhere in this file (only the 4 main tabs and a couple of share-links have real web addresses today; everything you tap INTO from there loses its exact place on a refresh). Not new, just regrouped under this ask.
3. A "page management" screen - one place that lists every page in the app and where it lives, including the diagnostics and Logs pages themselves.
4. A reusable page template, so every new page starts from the same shared header/menu/bottom-bar/diagnostics setup instead of needing a manual sweep later (the exact kind of sweep done three separate times this week already, just for the header icons).
5. Going through every existing page against that same template and reporting what's missing and why.
6. Real handoff documentation - each parish with its own admin, a super-admin role above that, and plain step-by-step instructions with direct links, written for people who aren't very technical, so someone else could genuinely take this app over one day.

All six are real and worth doing. Trying to do all six at once, on top of CI being red and three fresh fixes not yet confirmed live, is exactly the disorder you said you want out of - so I'm asking you directly which one to start with once the build's fixed, rather than spreading thin across all of them.

## CI fixed, "do it all at once" started, 2026-12-14

Good news first for once: the real reason CI was red turned out to be a genuine typo of mine - one line in the Bible screen referencing something that only exists in a different part of the code. Your own `flutter analyze` output caught it exactly. Fixed, pushed, and your GitHub Actions screenshot confirmed `main` is green again.

You said "do it all at once" rather than one thing at a time, and added two more asks on top: the links not working, and the diagnostics page showing the same thing on every page. Here's what's actually built and committed so far, honestly - not all of it yet, just the first real pieces:

- **One single list of every real page in the app**, with whether it has its own link today and whether it has real page-specific checks wired up. This is the foundation the next two items read from.
- **A new "Page Management" screen** - open it the same way you already open the diagnostics bug icon (there's a new icon next to it now). It shows every page on that list, and a "Run All" button that runs every page's checks at once and shows pass/fail for each - exactly what you asked for: "I can just run them all to see what page is failing."
- Map, Browse, Readings, Hymns, and Bible's own diagnostics now all read from that one shared list too, instead of three separate copies of the same checks that could quietly drift apart from each other.

**Not done yet, still to come**: most other pages still don't have their own specific checks (they'll keep showing the generic list on the diagnostics page until wired up one by one); the shared page template (one place to fix the header/footer/bottom bar for every page); and giving every page its own real link. Flagging honestly rather than claiming more than what's actually live.

Your own `flutter analyze` came back clean on all of the above - zero real errors, same as last time you checked, just a few harmless style suggestions.

**9 more pages now have their own real checks**: Know Your Stuff, Events, Shop, My Bible Bookmarks, My Bible Notes, My Donations, My Orders, My Sales, and Account/Sign in. Picked carefully - only checks that just read data, nothing that could change or delete anything by being run. Still around 36 pages left with no specific checks of their own yet - an honest, ongoing list, not rushed to look more finished than it is.

CI stayed green and your `flutter analyze` stayed clean after all of the above too - checked both again, nothing broke.

**First real piece of the shared page template - one shared header, used by 3 pages so far.** Went looking at how the top banner (back arrow, title, profile menu) was built on every page, and found it really was a disorder, same as you said: your Events and Shop pages had NO back button and NO way to open the profile menu at all - a real, visible example of exactly what you were describing. Built one shared piece for that header and switched 3 pages over to it (Events, Shop, Know Your Stuff) - Events and Shop now work properly for the first time, and Know Your Stuff (which was already fine) proves the shared piece works just as well for a page that wasn't broken. About 31 more pages still have their own separate copy of this header, not yet moved over - a real next step, not done in one shot on purpose, since checking every single page by eye isn't something I can do without your own device in front of me.


**Fixed: the "Run All" button that was stuck for an hour.** You were right that something was broken -
it was never actually tracking when the checks finished, so it was always going to say "Running..." no
matter how long you waited, however fast the checks themselves actually ran. Rebuilt how it tracks
progress: you'll now see "Running X of Y... (some seconds)" counting up live, and it correctly switches
back to "Run all" the moment every check is really done. Also added, from your list: a green/red/grey bar
so you can see pass/fail at a glance, a Share button that exports a plain-text report you can send to
developers (same "copy to clipboard" idea as the Logs page), a sort/order menu in the top corner (by app
order, name, which ones have checks, or which ones have a link), and an "open this page" button next to
any page that already has a real link today. You CAN now run the checks in the background while using
other pages - that was the same underlying fix, since the checks no longer live only on that one screen.
Not done yet: the "49 real pages, 49 real links" ask - that's the bigger page-routing project, still
queued, only 9 of 49 pages have a real link today.

**Added: an optional History field for churches, searchable too.** Editing or adding a church now has an
optional "History" box (a few lines of free text). If you fill it in, it shows as its own new section on
the church's own page, and a search for a church now also matches against anything written there - so
searching "founded 1952" or similar would find it, same as searching by name. Left it off the separate
"Add Mass Venue" form on purpose, since venues (school halls etc.) were already deliberately kept simpler
than full churches.

**Added: a "CatholicSA" logo and a "Powered by eFundaSA" credit.** There's no real designed logo yet, so
for now it's your app's name in the same style the About Us screen already used - but it's built as one
shared piece now, so swapping in a real logo picture later (once the designers have one) is a quick,
one-place change instead of hunting through every page. You'll now see it as a small line above the title
on every page that uses the new shared header. Also added "Powered by eFundaSA" - on the About Us screen
and on the map itself, since eFundaSA is what the map pictures, directions, and nearby-church search run
on.

**Noted for the record**: changing the logo or making a major development change needs your OK first -
but a church's own admin can keep editing their own church's photos, hours, history etc. on their own
panel without asking, same as before.


**Moved 10 more pages to the shared header.** My Bible Notes, My Bible Bookmarks, My Donations, My Orders,
My Sales, My Listings, Messages, Payment Settings, and the PDF viewer all now use the same shared header
as Events/Shop/Know Your Stuff - so the logo kicker shows there too now. 13 pages total share one header
now.

Left a few pages alone on purpose, not because they're broken: your Province, Diocese, Parish, and Church
pages already share their OWN nicer header (the gradient one with PROVINCE/DIOCESE/etc labels) - moving
those to the plain header would have made them look worse, not more consistent. The Bible reading screen
and Course pages have a couple of extra bits (a label above the title, a verified-catechist badge) that
don't fit the shared header's shape yet without changing it first - left as-is rather than guessing.

Still not touched: the Admin Panel and Super Admin screens - they're big, internal tools, lower priority
than the pages regular users see, and need a closer look before touching safely.


**17 more pages now have a real, working link (9 -> 26 of your 49 pages).** You can now type, bookmark, or
copy-paste a link straight to: Account, Messages, Know Your Stuff, Events, Search, Settings, My Bible
Bookmarks, My Bible Notes, My Donations, My Listings, My Orders, My Sales, Shop, Privacy Policy, Bible, and
now Province and Diocese pages too (same way Church and Admin links already worked). Reloading on one of
these exact links now keeps you right there.

**Important, so you know exactly what this does and doesn't fix yet**: this is about the LINK existing and
working when you go straight to it - it does NOT yet mean every button inside the app (like tapping
"Account" in the profile menu) updates your browser's address bar when you tap it. That's a separate,
bigger job - rewiring every single button across the app to use the new links instead of the old way of
opening a page - and given that the very first link like this (the church page) took three tries to get
right and only actually got fixed once I opened the real live site and tested it directly, I didn't want to
rush that part blind. I'd rather tell you honestly it's not done than risk breaking something that
currently works.

**Still with no link yet**: the Admin Panel and Super Admin screens, and a handful of pages needing more
than a simple ID to open correctly (Course detail, Lesson editor, Product page, Chat, Priest/User profile,
Payment Settings).

Please check your GitHub Actions run and try a hard refresh on a couple of these new links directly
(e.g. open /account, /shop, /events) particularly carefully this time - this is the first change this
session that touches the app's own routing file, which has bitten us before.

---

2026-12-14 - Fixed: some "broken image" errors in the error log you pasted

While we waited for the PR, I went through the 200-error log you pasted.

Good news first: the map-loading crash (the single biggest category, 84 of the 200 errors) looks fixed
already by today's earlier deploy - only 1 of those 84 happened after that fix went live, so that one
looks solved.

I also found and fixed a smaller bug: 8 "can't load this image" errors, the most recent one just tonight.
Likely cause - the little placeholder photo shown when you're adding a church with no photo yet uses a
free outside image service, and that free service occasionally fails and sends back an error page instead
of a picture, which crashed the image instead of just showing a blank space. I fixed that, plus two
similar spots (the Saint of the Day picture on the Readings tab, and a photo preview on My Sales) so a
failed image now just quietly shows a small icon instead of logging an error.

Still open, not yet fixed: about 66 errors related to notifications setup running in the background (the
"service worker"). I looked into it but couldn't pin down the exact cause yet without being able to open
the live site myself - still on the list for next time.

Nothing new to test here really - this one's about quietly not breaking rather than changing how anything
looks or works.

---

2026-12-14 - Fixed the 3 bugs from your 4 screenshots

Thank you for testing and sending screenshots - that's exactly what makes these fast to find.

**First, the explanation for "logo not showing":** your 4th screenshot (Page Management, "9 have a real URL
today") confirms the live site is still running the OLD version - the PR into `main` hasn't merged yet.
That's why the logo isn't visible - that code simply isn't live yet, nothing wrong with it. Once that PR
merges, it'll show up along with everything else from today.

**Fixed: the double bottom menu bar on Browse.** Found the exact cause - a parish page was adding its own
copy of the bottom menu on top of the one that was already there, specifically when there's only one
church group to show (which looks like your current test data). Fixed so it only shows once.

**Fixed: Messages stuck loading forever when not signed in.** It was trying to load your messages before
checking whether anyone was signed in, so it just spun forever with nothing to show. Now, if you open
Messages without being signed in, it shows a clean "Sign in to see your messages" screen with a Sign In
button instead, and skips showing the profile icon too since there's nothing useful behind it until you're
signed in.

**Fixed: no logo/favicon in the browser tab.** You're right, this had never actually been set - the little
icon in the browser tab (and the app icon if someone adds CatholicSA to their home screen) was still
Flutter's own generic default. I've put in a simple placeholder mark for now (a cross on the app's stone/
brass colours) so the tab, home-screen icon and "add to home screen" prompt all look like CatholicSA
instead of a generic placeholder. This is a plain placeholder, not a real designed logo - easy to swap for
a proper one later whenever you're ready for that.

**One honest note:** the double-bottom-bar bug might also show up the same way when drilling into a parish
from a Diocese page specifically (not just Browse) - I didn't fix that spot yet because I couldn't confirm
it's actually broken without testing it live myself, and this routing area has a track record of needing
real testing to get right. If you spot two bars anywhere else, that's probably it - let me know and I'll
fix that spot too.

Please test once the PR is live: open Browse (should show one bottom bar, not two), open Messages while
signed out (should show a sign-in prompt, not a spinner), and check the browser tab/favicon.

---

2026-12-14 - Had another go at the "notifications setup" errors (the service worker ones I flagged as
still open earlier)

Made two small, safe fixes aimed at the most likely cause: told the hosting config to never cache that one
specific file (service workers are notorious for this - a cached stale copy is a very common real-world
cause of exactly this kind of error), and made the file itself not crash the whole notification setup if
the one outside resource it needs fails to load on a bad connection (it'll just quietly skip setting up
notifications that one time instead).

I can't be fully sure this is THE fix without watching it live - unlike the map crash, which I could prove
was fixed just from the timestamps, this one genuinely needs a live deploy and some real testing to
confirm. Worth watching your Logs page over the next few days after this deploys to see if that error
category drops off the way the map one did.

Also found (didn't touch): there's a leftover duplicate copy of that same file sitting in the wrong folder
in your repo, from early on in the project. It's harmless - not the one actually used - just untidy. Can
clean it up whenever, not urgent.

---

**2026-12-14 - after your PR #17 merge and your "finish up, I did the testing tomorrow" message**

Bad news first: the "icon gone after Messages while logged out" fix is my best guess, not a sure thing.
I found one real cause (the new Sign In button on Messages was leaving two screens stacked instead of one,
which seems to confuse the "where is the floating icon" logic) and fixed that specific thing. But I couldn't
actually click through it live to prove that's the whole story. Please test this exact path tomorrow: sign
out, go to Messages, tap Sign In, sign in, then check the floating profile icon is back on Map/Home. If it's
still missing, tell me and I'll dig further.

The double bottom-nav-bar and admin-icon screenshots you sent - I think those were caught just before or
right as your merge went live (GitHub needs a couple minutes to redeploy after a merge), not new problems.
Both of those were already fixed in the PR you just merged. Worth a quick look tomorrow, but I'd be
surprised if they're still broken.

What I finished tonight:
- 8 more Super Admin pages (Hub, Users, Parishes, Directory, System, Store, Development, Designer) now have
  the same top bar and menu as the rest of the app. 4 of them had no menu at all before - now fixed.
- All 8 Super Admin pages now have real web addresses, so they're reachable directly (your "even admin"
  ask) - but only for people who are actually signed in as a Super Admin or Developer. Everyone else sees a
  plain "you need Super Admin access" message instead of the admin page itself.
- Updated the Diagnostics page list to match.

Still not done, on purpose: the two biggest admin files (Admin Panel and the full Super Admin Panel) are
each huge - too big and too central to risk touching tonight without being able to test live. They're next
on the list for a dedicated session.

One more thing: I can't run the actual git push myself - I don't have a way to type commands into your
computer's terminal, only to save files to it. So everything above is saved to your files, but you'll still
need to run the commands I'm about to give you (same as every other round) to actually get it onto GitHub.

---

**2026-12-17 - bad news first: 2 of my own mistakes, then 3 real fixes, then today's routes audit**

Twice this round, when you pasted a block of git commands, the commit ran straight onto `main` instead of a
branch - my mistake both times, not yours. The command block checked the branch with `git status` partway
through, but bash doesn't stop just because that command told it something was wrong, so everything after it
still ran. First time was the header-gap fix below, second was the double-bottom-bar fix below. Both times
the push itself didn't actually reach GitHub (it was rejected because your `main` was behind), so nothing's
broken - but I gave you a recovery command block both times to move the stray commit onto a proper branch.
**I'm not sure you finished running the second one** - worth checking `git status` says you're on `main`
with nothing stray sitting on it before you trust anything below is actually on GitHub.

While sorting that out, I found something good: 2 real, finished pieces of work from earlier tonight that
were never committed - your Firebase notification crash-guard fix and its cache header. I almost called
those "harmless noise" and skipped them - you caught that by pasting your own VS Code screenshots, and I'm
glad you did. Those are genuinely done and worth committing. I also found 3 other changed files that
reference a text-to-speech plugin (`flutter_tts`) that isn't actually declared in your project - committing
those as-is risks breaking the Windows/Mac build, so I've left those alone on purpose. Your call on those
later, no rush.

**Fixed - the gap in the Hymns/Readings header on a wide browser window** (your screenshot showed the title
and the icons on the right spread far apart with empty space between). The title text had nothing stopping
it from stretching across the whole window on a wide screen - now it's boxed the same width as everything
else on those two pages. Map's header is untouched (different setup, too risky to guess at) and the Parish/
Church page's darker header style is untouched too (that's on purpose, not this bug).

**Fixed - the real double bottom bar you caught on St Jude Parish** (your fresh screenshot after the deploy
proved this one was still genuinely broken, not already fixed like I'd guessed earlier - sorry for the wrong
guess). Browse → one province → one diocese → one parish skips straight through each "only one, don't make
you pick" step, and two of those three skip steps were missing the same fix Parish pages already had, so the
app's own bottom bar showed twice. Fixed both.

**Today - the routes & uniformity audit you asked to do first.** You asked for a lot at once (a messaging
tool you can reuse elsewhere, centred/uniform menus, every page having its own web address, seeing who's
online and on what page, a new admin level above Super Admin, documentation for whoever takes this over,
killing bugs everywhere) and picked this as the first step, so I could tell you the real size of the job
before changing more. Good news: your existing Page Management page (Super Admin → Page Management) was
already tracking this well - 49 real pages, 35 already have a real web address. I checked all 49 by hand
against the real routing code, and it's accurate, not out of date.

For the 14 pages with no address yet, I read each one's own code to find the REAL reason, not a guess, and
now the Page Management page shows that reason when you tap one open:
- 2 of them (Page Management itself, and the Diagnostics page) need no information at all to open - they
  just got missed. Easiest possible fix, whenever you want it done.
- 6 more just need a simple id or two (Course detail, Priest profile, User profile, the server-driven page
  tool, Quiz, and a chat conversation) - same easy fix as the pages that already have addresses.
- 2 need a whole record handed to them, not just an id (Association detail, Product detail) - a small change
  to those two screens first, then they can get an address too.
- 1 (the course list for a church) needs a name along with its ids - same kind of small fix.
- 2 are admin-editing screens I deliberately left without a direct address, on purpose, same as other admin
  sub-pages.
- 1 (Onboarding) isn't just missing an address - it's not used anywhere anymore since you had the old
  carousel removed. Safe to delete once we double check, not done yet.

I also noticed you already have a Logs page (Super Admin → Logs) showing real app errors with a copy button
- but it doesn't show who's online or what page anyone's on. That's the genuinely new part of your messaging/
presence ask, still queued as its own package like you asked.

**Not done yet, on purpose**: I haven't added the easy-win addresses yet, or started the messaging package,
or the new admin level - you asked for the audit first specifically so we'd know the real scope before
changing more, so I stopped there and I'm waiting on you for what's next. The "menu says Log out even when
signed out" bug and centring every page's top menu are also still open, not looked at yet this round.

---

## 2026-12-20 - Your 5-item list, all done

Bad news first, in case it matters to you: I did not go through literally every button in the whole app
hunting for broken links - I fixed every one I could actually find broken (the ones in your screenshots,
plus everything of the same kind once I went looking). Two big admin pages (the old Admin Panel and the old
Super Admin Panel) were left with their old look on purpose, same as before - say the word if you want those
folded in too. And one of your 5 asks had a judgement call baked into it that I want you to look at before I
build anything else on top of it - more below.

1. **Profile and Messages are gone from the menu when you're signed out.** Only "Sign in" shows now. Signed
   in, it's back to all three like before.

2 & 4. **Found and fixed the actual cause of your Hymns/Readings mix-up.** It wasn't the Readings page's own
   "View Hymns" button - that one was already fine. It was your Account page's own "Hymns" shortcut button:
   it was swapping the content without telling the app to update the web address or the highlighted tab,
   which is exactly what your screenshot showed. Fixed that, and then went through the rest of the app
   looking for the same kind of shortcut-button mistake. Found and fixed it on your Account page's Super
   Admin, Messages, Settings, and all 6 "My ..." buttons (Orders, Sales, Listings, Donations, Bible
   Bookmarks, Bible Notes); on the "Browse the Bible" buttons on Map and Readings (and while I was in there,
   fixed a second little bug for free - tapping that button from Map's "verse of the day" card used to take
   you to the Bible page but not actually jump to that day's verse); and on the search icon on Browse, Shop,
   and a parish's own page, which now also remember what you searched for or which parish you searched from
   in the address bar, not just plain "search" like before.

3 & 5. **Every page now uses one matching look for its title and a short description underneath**, same
   idea as Map's "Find a Church" / description pattern you pointed at. Here's the judgement call: Map's own
   title was actually in a smaller, plainer font than the rest of the app already uses everywhere else - so
   rather than shrink every other page down to match Map, I brought Map up to match everyone else instead.
   The look and the pattern (name + short description) is the same either way, just worth you knowing it was
   Map that changed, not the other 20+ other pages. Let me know if that's not what you had in mind. Every
   page that was missing a description now has one, in plain language, same style throughout - Map, Browse,
   Readings, Hymns, Account, and the 21 pages that already shared a common page-header style.

All of this is sitting ready on your computer, not yet committed to git or pushed - same as always, you'll
run your own git commands to put it on a branch and open a PR. I'll give you the commands one at a time
again, not as one block, same reason as last time.
you're signed out" bug and centring every page's top menu are also still open, not looked at yet this round.


## 2026-12-20 (later same day) - What to test: persistent nav bar rebuild

The app's navigation was rebuilt this round so every page has the same
bottom menu bar, not just Map/Browse/Readings/Hymns. Please check once this
is deployed to a preview/live:

- The app should now open straight on the Map tab, not the About Us page.
- Every page you reach (Church, Parish, Account, Settings, My Orders, Super
  Admin, the Bible reading view, etc.) should now show the same bottom menu
  bar as Map/Browse/Readings/Hymns - tap any icon on it from anywhere and it
  should take you straight there.
- From Browse, open a Parish page and tap its back arrow - it should take
  you back to Browse, not an empty page.
- On a Church page, the "< Back to Home" text itself should now be
  clickable, not just the little arrow next to it.
- Please still look for: any page showing the bottom bar TWICE (one on top
  of the other) - that would mean I missed a spot; and the Bible reading
  page / Account / Settings pages not updating the address bar when you
  navigate to them (known gap, not fixed yet this round).

Still queued from your last big list (not done yet): centering the
Readings arrows and Hymns page, Map's header icons matching the rest of the
app, the Super Admin "last seen" tracking for Users, auto-hiding empty
sections, and the Church page icon alignment.


## 2026-12-20 (same day, round 2) - What to test next

More fixes from your list, please check once deployed:

- Map's header should now show the same Hymns/Bible/profile icons as
  Browse/Readings/Hymns.
- Readings page: the Today/date text between the arrows should look
  properly centered now, not nudged to one side.
- A Church page's banner photo should now reach all the way to the edges,
  no visible border/gap around it.
- Tapping "Sign in" or "My Profile"/"Messages" from the menu should now
  change the address bar to /account or /messages.
- Browse -> a Province or Diocese page -> back arrow should behave the
  same as Parish's fixed one now (no more empty-page bug there either).

Still not done: Super Admin "last seen" tracking, auto-hiding empty
sections, and the Church page icon alignment (item 11) - I wasn't able to
tell exactly what looked off there without re-seeing your screenshot, so
if you can point to it again (or re-send that one screenshot) I'll fix it
precisely instead of guessing.


## 2026-12-20 (same day, round 3) - What to test next

- The profile menu (top right icon) should now have an "About Us" entry -
  tap it and it should take you to the same About Us page that used to be
  the app's front door, now reached from the menu instead.
- Parish, Diocese, Province, and the national "South Africa" page (Browse's
  top level): any section with nothing in it (no notices, no prayers, no
  courses, no photos, no marketplace listings) should now be hidden
  completely instead of showing an empty heading - and the Roman numerals
  on whatever IS left should count up cleanly (I, II, III...) with no gaps.
  Easiest way to check: find a parish/diocese/province that genuinely has
  nothing posted in one of those 5 areas and confirm that heading is gone,
  not just empty underneath.
- Please also check a parish/diocese/province that DOES have something in
  every one of those 5 areas, to confirm nothing that should still be
  showing got hidden by mistake.

Still not done: Super Admin "last seen" tracking (item 9), and the Church
page icon alignment (item 11) - still need that original screenshot
re-sent to pin down exactly what's shifted there.


## 2026-12-20 (same day, round 4) - What to test next

Bad news first: this round changes a security rule. Audit log entries
(Super Admin -> Roles -> the audit list, who-granted-what-to-whom) can now
be permanently deleted by a Super Admin - they couldn't be before, by
design. Please think about whether that's really what you want before
this goes live; I asked first and you confirmed you want the full
clear/select/delete tool, but it's worth a second look since it changes
what your audit trail can prove later.

What to test:
- Super Admin -> Users: each person should now show "Online now" (green
  dot) or "Xm/h/d ago" under their email, plus whatever page they were
  last on. Sign in as a test user on one phone/browser and check another
  signed-in session (or wait a couple of minutes) to see it update.
- Super Admin -> Roles (the audit log) and Super Admin -> System -> Logs
  (crash/error logs): both pages should now have a toolbar with Refresh,
  Select, Clear selected, Clear all, Filter by date, and a sort toggle.
  Try selecting a couple of entries and clearing just those, then try
  "Clear all" on a page you don't mind emptying (it asks you to confirm
  first both times).
- The Logs page's existing Copy/Copy all buttons should still work
  exactly as before.

Still not done: item 11 (Church page icon alignment) - still need that
original screenshot re-sent to pin down exactly what's shifted.


## 2026-12-20 (same day, round 5) - What to test next

Real bug fixed, found from your "about us url" report: when you tap About
Us (or Sign in/My Profile/Messages, or anything else from a menu/icon
rather than typing a URL), the page was always correct and the back
button worked, but the address bar silently stayed on whatever it showed
before - so no page reached that way actually had a shareable link, even
though it looked like it did. This affected the whole app, not just About
Us.

Please test:
- Tap About Us from the menu - the address bar should now show
  "...#/about" (it didn't before).
- Tap Sign in/My Profile/Messages the same way - address bar should show
  "...#/account" or "...#/messages".
- Then, on one of those pages, try refreshing the page (F5). It should
  still show something sensible, not a blank/broken page - this is the
  one trade-off of the fix, worth double-checking yourself rather than
  just taking my word for it.


## 2026-12-20 (same day, round 6) - What to test next

The problem: your screenshot of St Peter the Fisherman's church page
showed TWO bottom menu bars stacked on top of each other (Map/Browse/
Readings/Hymns, twice). That's a real bug - a church page still had its
own old copy of that menu bar left over from before the bigger nav
changes earlier today, sitting on top of the one real menu bar every page
now has. It's fixed - that leftover copy is removed.

Please test:
- Open any church's own page (tap into a parish, then a church). You
  should now see the bottom menu bar exactly once, not twice.
- Tap Map/Browse/Readings/Hymns from a church page - should still take
  you to that tab normally.

Still not done: item 11 (Church page icon alignment) - this screenshot
answered a different question (the double menu bar), so I still need a
screenshot of whatever icon looked shifted, to pin that one down
separately.


## 2026-12-20 (same day, round 7) - What to test next

Real bug found from your Logs screen: the marketplace listing images
were crashing the app repeatedly when a listing's photo link was broken
(the Logs screen showed this happening every few minutes). Fixed - a
broken marketplace photo now just shows a plain "image not supported"
icon instead of crashing.

Also done this round, from your big screenshot message:

- Devotions, Finances, Marketplace, and the History section on a
  church's page now hide themselves completely when there's nothing
  there, instead of showing "No devotions listed yet." / "This parish
  has not made finances public." / "Nothing listed for sale at this
  church yet." text. (Comments, Parochial Notice, Clergy, Associations
  and Photos still show as before - those aren't "no data", they're
  normal empty states or static links.)
- Found the real cause of item 11 (Church page icons sitting to the
  left): the icon row at the top of the Church page was squeezed into
  the same narrower centered column as the page's body text, while
  other full-width bars (like the Readings page's date bar you pointed
  to) aren't. Fixed on the Church page - the icon row now uses the
  full screen width like it should.
- Added the search (magnifying glass) icon to the Church page's top
  bar - it was missing there even though Parish and Browse already have
  it.

Please test:
- Open a church with no devotions/finances/marketplace listings/history
  text entered - those sections should no longer show up at all on its
  page (the numbering of the sections that ARE there should still read
  cleanly in order).
- On a wide/maximized browser window, open a church's page - the top
  icon row (back arrow, search, Hymns, Bible, profile) should now
  stretch to the real edges of the window instead of stopping partway
  across.
- Tap the new search icon on a church's page - should take you to
  Search, scoped to that church's own parish.

Still not done (same list as before, from your big message): Copy
Selected on the Logs screen; the same full-width icon-row fix on
Parish/Diocese/Province/Readings; search icon on Diocese/Province;
the "manage this X" admin controls for Province/Diocese/Parish; the
liturgical day title banner on Readings; the admin panel screen URLs
question; and your theory that the double nav bar only showed up in
admin because you could see hidden items - all queued for upcoming
rounds.


## 2026-12-20 (same day, round 8) - What to test next

Bad news first: round 7's "full-width icon row" fix on the Church page
was wrong. I'd taken the Readings page's date-nav bar (the "< Today 20
December 2026 >" row) as the example of how things should look, since it
reached both edges of the window - but you pointed out that row looks
wrong too, and I should have treated IT as the bug, not the model to
copy. Every page should stay centered, the same width as the page
content - only the date-nav row on Readings was the odd one out,
reaching further than everything else on that page.

Fixed properly this time:
- Church's header (back arrow/search/Hymns/Bible/profile icons) is back
  to the same centered width as the rest of the page, same as before
  round 7 - sorry for the back-and-forth on this one.
- Readings' date-nav row (the arrows and the date) is now capped to the
  same centered width as the title row above it, instead of stretching
  to the window's true edges.
- Diocese and Province now also have the search (magnifying glass) icon
  in their header, same as Parish/Church/Browse - this part didn't touch
  how anything looks, just added the missing button.

Please test:
- Open a church's page on a wide/maximized window - the header icons
  should look exactly like they did before round 7 (centered, not
  stretched to the edges).
- Open Readings on a wide/maximized window - the arrows and date row
  should now line up directly under the title/icons row above it, not
  reach past it to the window's edges.
- On a Diocese or Province page, the search icon should now be there
  next to the other header icons.

On your "Our Template" ask: understood - you want one shared, reusable
header (and eventually a full shared page layout) that every page just
plugs into, so a fix in one place fixes every page, instead of me
hand-editing each page's own copy every time. Good news: about a third
of the app's screens already do this, through a widget called
AppPageHeader - Shop, Hymns, Account, and about 20 others all use it
already. Church/Parish/Diocese/Province/Readings are the screens that
still have their own hand-written copy instead of using it, which is
exactly why these fixes keep needing to be redone per page. Migrating
those 5 onto the real shared widget (rather than patching their own
copies again) is the next round - it touches how all 5 pages are built,
so I want to do it as its own careful piece of work and show it to you
before it goes out, not rush it in with everything else.


## 2026-12-20 (same day, round 9) - What to test next

Real bug found from your Hymns screenshot: the search box and hymn list
on the Hymns page reached the true edges of the window on a wide screen,
while the header above them stayed centered - same class of bug as
Readings' date-nav row from round 8. Fixed - the whole Hymns page is now
centered consistently.

Also done this round, from your "add a basics label" ask: Page
Management now shows a "Basics" section on every page - whether its
header/nav is centered (confirmed from actually reading that screen's
code), and who can actually access it. This is a real, honest, ongoing
audit, not a finished one - most pages still say "Not yet audited"
rather than being guessed at, and more will get filled in over time.

One real gap this audit found, flagged clearly in Page Management
itself: the Admin Panel page (reached by its own real link,
/admin/<parish>) doesn't actually check whether the person opening it is
allowed to manage that parish - it shows the full admin screen to anyone
who has or guesses the link. Super Admin's own pages had this exact same
gap until it was fixed 2026-12-14; Admin Panel was missed at the time.
Firestore itself should still refuse any real changes from someone
unauthorized, but the screen itself doesn't check first. Not fixed yet -
flagged as its own piece of work, the same careful way the Super Admin
fix was done.

Also added: audit log entries (Super Admin → Roles) now record which
page the action happened on, not just who did what - answering "without
the url, how will we know where the user went."

Please test:
- Open Hymns on a wide/maximized window - the search box and hymn list
  should now line up directly under the header, not reach past it.
- Open Page Management (from the debug/bug icon) and expand a few
  pages - you should see a new "Basics" box on each one.
- Grant or revoke a Super Admin/Developer/Designer/Auditor role, then
  check the Roles page's own audit log - the new entry should show which
  page it happened on underneath the usual who/what/when.

Still not done (growing list, same as before plus the new Admin Panel
gap): Copy Selected on the Logs screen; the full-width-vs-centered
audit extended to the remaining ~30 pages not yet checked; the
remaining unguarded image loads; the liturgical day title banner; the
"manage this X" admin controls up the hierarchy; description subtitles
for Province/Diocese/Parish; migrating Church/Parish/Diocese/Province/
Readings onto the real shared AppPageHeader widget; and now, a real
access gate on the Admin Panel page.


## 2026-12-20 (same day, round 10) - What to test next

Three real things fixed from your screenshots and notes:

1. On the Church page, the Parochial Notices bell, Prayers, and Courses
   icons now only show when that church actually has something behind
   them - a church with none of those won't show the icon any more, same
   idea as hiding an empty section. Song Book stays always visible since
   it's a number lookup, not a list, so "empty" doesn't really apply to it.

2. Parish pages now look like Church pages: the phone/email/Facebook
   buttons used to be small white pills squeezed into the dark banner at
   the top - they've moved down to their own row below it, styled exactly
   like Church's own row, and a WhatsApp button has been added (the data
   for it already existed, there was just no button). "Get Directions"
   and "I'm here" (check-in) are staying Church-only though - both need
   one single pinned spot, and a parish can cover several churches, so
   there's no one place to send them from a parish page.

3. You can now actually edit a parish's own phone, email, Facebook, and
   WhatsApp - there was no way to do this anywhere in the app before
   (not even from the Admin Panel), only by editing the database
   directly. A new "Edit this parish" button sits next to "Manage this
   parish" for anyone who can manage it. Church's own "Edit this church"
   form also gained Facebook/WhatsApp fields, since those were missing
   there too, data-only before this.

On "I don't see the changes" from the Page Management/Hymns screenshots:
GitHub's own build log shows both of last round's pull requests (#30 and
#31) merged and deployed successfully - I checked the live site myself
just now and the Hymns page is centered correctly, matching that fix. If
Page Management still looks old on your screen, it's very likely your
browser showing a cached copy, the same thing that happened with the
Church page earlier this month - a hard refresh (Ctrl+Shift+R) or an
incognito window should show the current version.

Please test:
- Open a church with no notices/prayers/courses entered and confirm
  those three icons are gone from its icon row; open one that DOES have
  some of each and confirm the icon shows and still works.
- Open a Parish page - the contact buttons should now sit below the dark
  banner, styled like Church's, with a WhatsApp button if the parish has
  one set.
- As an admin, tap "Edit this parish" and change the phone/email/
  Facebook/WhatsApp, save, and confirm it shows up on the page. Do the
  same on "Edit this church" for the two new Facebook/WhatsApp fields
  there.

Still not done (same growing list as before): Copy Selected on the Logs
screen; the full-width-vs-centered Basics audit extended to the ~25
pages not yet checked; the remaining unguarded image loads; the
liturgical day title banner; the "manage this X" admin controls up the
hierarchy; description subtitles for Province/Diocese/Parish; migrating
Church/Parish/Diocese/Province/Readings onto the real shared
AppPageHeader widget; and the Admin Panel access gate flagged last round.


## 2026-12-20 (same day, round 11) - What to test next

One quick fix from your screenshot: the small heart/share/QR/edit icons
on a church page used to hug the left edge of their own area on a wide
monitor (fine on a phone, obviously wrong on a PC) - they're centered now.

The bigger finding this round: "the menu is not stuck on top" is real -
on Church, Parish, Diocese, Province, and Readings specifically, the top
bar (back/search/profile) scrolls away with the rest of the page because
those 5 pages still build their own one-off header instead of using the
shared header every other page already uses (25+ pages, including Shop,
Map, and the Super Admin screens) - which DOES stay in place correctly.
Making all 5 use the real shared header is exactly the "Our Template"
work already being tracked as its own round (so it gets done carefully,
not rushed) - not done in this round, but now clearly understood and
written down (Page Management's new "Menu fixed on top" check below
shows it plainly for each page).

Also done this round, from your Page Management asks:
- Added "Description" and "Menu fixed on top" as two more things tracked
  per page, alongside nav/centering and access roles - same honest "not
  yet checked" default as those two.
- Added tick-boxes to each page so you can select a few and tap "Copy
  Selected" to copy a plain worklist to paste back to me.
- Added a button (top right, grid icon) to copy every page's full audit
  as CSV - paste it into a blank Excel or Google Sheets cell and it
  splits into columns on its own, no file to download or email.

Please test:
- Open St Peter the Fisherman (or any church) on a wide window - the
  small icon row under the contact buttons should now sit centered,
  not pushed to the left.
- Open Page Management, tick 2-3 pages, tap "Copy Selected", and paste
  somewhere to check it reads sensibly.
- Tap the grid icon (top right of Page Management) and paste into Excel
  or Google Sheets - it should land as a proper grid with one column per
  field.

Still not done (same list as before, "menu fixed on top" now folded into
the existing shared-header migration item): Copy Selected on the Logs
screen; the Basics audit extended to the ~25 pages not yet checked; the
remaining unguarded image loads; the liturgical day title banner; the
"manage this X" admin controls up the hierarchy; description subtitles
for Province/Diocese/Parish; the Admin Panel access gate; and migrating
Church/Parish/Diocese/Province/Readings onto the real shared header
(now doing double duty - fixes both the look AND the sticky-top-bar ask
at once, once it's done).


## 2026-12-21 (round 11 correction) - The icon centering fix didn't actually work

Bad news first: you were right, the icons were still left-aligned after
round 11 went live - the fix I made then did nothing, and I should have
checked the live site before telling you it was done.

What went wrong: that same icon row also has the "Report incorrect info"
link pinned to the far right using a flexible spacer. A spacer like that
always grabs every bit of a row's free space for itself first, so there
was never anything left over for "center the icons" to actually do.
Adding the centering setting without dealing with that spacer changed
nothing visible - which is exactly what you saw.

What's fixed now: split that row into three parts instead - empty
flexible space on the left, the icon group sized to just itself in the
middle, and flexible space holding "Report incorrect info" pinned to the
right. Two equal flexible spaces either side of a fixed-size middle is
what actually centers something, no matter what's sitting in the side
spaces.

Please test: open any church page (St Peter the Fisherman is a good one)
on a wide browser window - the heart/share/QR/notices/song book/edit
icon row should now sit centered in the page, and "Report incorrect
info" should still sit at the far right like before.


## [PR #38] 2026-12-22 - Super admin lockout fixed, Admin Panel locked down, 8 new page links added

Bad news first: the Admin Panel had a real gap - anyone who opened it
could see and use every edit control, whether or not they actually
managed that parish. That's fixed now, along with the super admin
lockout you reported.

What's fixed:
- Signing in as Super Admin and opening /super-admin directly (a
  refresh, a bookmark, a link someone sent you) no longer shows "access
  needed" by mistake. That was a timing bug: the page checked whether
  you were signed in before Firebase had finished restoring your
  session, and never checked again after.
- The exact same timing bug, and a real missing check, is now fixed on
  the Admin Panel too - it now only shows the edit controls to someone
  who actually manages that parish, or a Super Admin/Developer. Before
  this, anyone with the link could see and use everything in there.
- Added 8 real links the Page Management list had flagged as missing: a
  chat thread, a priest's profile, a user's public profile, a
  server-driven page, a church's course list and course detail, the
  Page Management screen itself, and the diagnostics page.
- Removed the old onboarding screen - confirmed nothing in the app
  still uses it.
- Added one reusable "Chat about this" button for bookings, orders,
  Mass intentions and the rest, so adding that button to a new page
  from here on is one line, not a new copy of the same code each time.

Please test:
- Sign in as Super Admin, then open /super-admin directly (paste the
  link, or refresh while on it) - it should open straight away, never
  "access needed".
- Open the Admin Panel for a parish you don't manage - it should say
  "Admin access needed" instead of showing that parish's controls.

Still open from the Page Management list: Association detail and
Product detail need a bigger change (loading the thing by its id,
instead of being handed the whole thing up front) - not done this
round. The ~25 pages not yet checked for nav/description/menu-fixed/
access roles are also still open.


## [PR #40] 2026-12-22 (later same day) - New: who's signing in/out and from where; Messages replaced with Chat everywhere

You asked for two things: a proper audit trail (log in to log out,
unidentified visitors too, IP addresses, easy to spot brute force), and
for "Messages" to become "Chat" everywhere without deleting the old
screens. Both are done.

What's new - Security:
- A new "Security" card on the Super Admin hub, with two tabs.
- "Sign-in events": every sign-in, every failed sign-in, and every
  sign-out, with who it was (or blank if we don't know), their IP
  address, and when. A red banner appears on its own if the same IP
  address or email fails to sign in 5+ times within an hour, so a
  brute-force attempt is easy to spot at a glance.
- "Active sessions": everyone in the app right now, including people
  just browsing without an account, and which page each one is on.
  The existing "who's online" tracking only ever watched signed-in
  accounts - this is the part that now also catches an unidentified
  visitor.
- This log can't be cleared or deleted by anyone, not even a Super
  Admin - that's deliberate, since a log meant to catch a break-in
  attempt has to stay tamper-proof.
- Honest limit, so it's not oversold: this only sees sign-in attempts
  made through the app itself. Someone who attacks the sign-in system
  directly, bypassing the app, would not show up here.

What's new - Messages to Chat:
- Every "Messages" button and menu item (Account screen, the profile
  menu) now says "Chat" or "Chats" and opens the real shared chat.
- Any old link to the old one-to-one chat (e.g. one shared or
  bookmarked before Chat existed) still works - it now redirects
  straight into the real chat instead of opening the old inbox.
- Nothing was deleted. The old Messages screens are still in the
  project, just not linked to from anywhere, in case they're still
  needed for moving old conversations across later.

Please test:
- Sign out, then try signing in with a wrong password a few times -
  check Super Admin -> Security -> Sign-in events. You should see each
  failed attempt with your IP address, and the warning banner once
  you've done it 5 times inside an hour.
- Sign in normally - the same screen should show it as a successful
  sign-in.
- While signed in, open Super Admin -> Security -> Active sessions -
  you should see yourself there with the page you're currently on.
- Open the Account screen and the profile menu - "Messages" should now
  read "Chat"/"Chats".
- If you have an old chat link lying around, try it - it should take
  you straight into the real chat, not an old inbox screen.

Still open (same as last round): Association detail and Product
detail need the bigger fetch-by-id change; the ~25 pages not yet
checked for nav/description/menu-fixed/access roles.


## [PR #44] 2026-12-22 (later same day) - Developer Hub: progress log, live GitHub status, and your own notes - right in the app

You asked to see progress the way a developer would, without having to go
check GitHub yourself - what's live, what's still open, and a flag if a
pull request needs your decision. New "Developer Hub" card on the Super
Admin hub, reached the same way as Security or Logs.

What it shows:
- The same dated history as this file, right inside the app.
- A live card straight from GitHub: the latest build on the live app and
  on staging (green or red), and every pull request open right now - with
  a red flag on any one the automated daily bot says it's stuck on and
  needs your decision.
- A note and priority on any entry - your own space to jot "do this
  next" or a reminder. Unlike the Security log, this one is meant to be
  edited by you.

Please test:
- Super Admin hub -> Developer Hub. You should see this same history.
- The live-status card needs one more one-time step (a GitHub access
  token) before it shows real numbers - until then it shows plain
  instructions right there on the card, not a blank or broken screen.

Still open: that GitHub token step, whenever you're ready for it.


## [PR #46] 2026-12-22 (later same day) - A real staging environment, fully separate from live

You asked for a real staging environment, not just a label. catholicsa-dev
is now a completely separate Firebase project - its own database, its own
sign-ins, its own files - so anything tried there can never touch the
live app or a real person's data.

How it works: pushing to the `develop` branch (instead of `main`) builds
and deploys to staging automatically, the same way `main` already deploys
to the live app. Nothing changes about how `main`/the live app works.

Please test: staging starts completely empty - no churches, no accounts
yet - so there's nothing to click through until it's seeded or a test
account is created there. Once there is, open the staging link and
confirm it looks and works like the real app, just clearly separate.

Still open: seeding staging with test data (the existing "Seed Firestore"
button currently only targets the live app), and the two documentation
sites you asked for (docs.catholicsa.co.za, developer.catholicsa.co.za) -
next up.


## 2026-12-22 (later same day) - Every page checked for centering, 32 pages fixed

You asked: "check every page, keep everything centered except for maps, navs, url." Went through
every real screen in the app (the same list from your own Page Management export) and fixed the
ones that weren't actually centered on a wide screen.

Fixed this round (now sits in the middle with space on both sides, like Browse/Readings/Hymns
already did): Association detail, Know Your Stuff, My Bible Bookmarks, My Bible Notes, My
Donations, My Listings, My Orders, My Sales, Product detail, Privacy policy, Server-driven page,
Diagnostics (the bug-icon page), User profile (public), Quiz (question view), Payment gateway
settings, Lesson editor, Messages inbox, every Super Admin page (hub, parishes, directory, users,
store, system, designer, development, and the full Roles panel), Page Management itself, and
Developer Hub.

A real miss found and fixed, not assumed: Bible (the actual verse text was running edge to edge
on a wide screen - it's now capped like everywhere else).

Map: left the map itself untouched, exactly as you asked - but found a second thing on that same
screen that isn't the map: the scrollable list of nearby churches below it was still running full
width. That's now centered too.

Partial, on purpose, not hidden: Search and Page Management only had their results/main list
centered - the filter row and the banner above stayed as they were, to keep this round to a
sensible size. Both are flagged plainly in the app's own Page Management screen (the "Nav /
centered" column), not swept under the rug.

Please test: open a few of the pages above on a wide monitor or a maximised browser window and
confirm the content now sits centered with space on both sides. The map on the Map screen should
still fill the width as before; the church list below it should now be centered too.

Still open (same as last round, plus one addition): Association/Product detail's fetch-by-id
change (so they can get a real URL); Search's filter row and Page Management's banner, left
uncentered on purpose this round; the docs.catholicsa.co.za/developer.catholicsa.co.za custom-domain
DNS check.


## 2026-12-23 - Delete chat fixed (it was the same bug as the permission error), plus devtools and icon fixes

Bad news first: "Delete chat" was silently broken, and that's exactly what caused the
permission-denied error you saw opening a chat. Both are now fixed with one change.

What was actually wrong: Chat's "Delete chat" button has been there and working in the shared chat
package the whole time - it tries to mark the chat as cleared on your side. But the security rules
actually deployed for this app were never updated to allow that specific action, so Firestore
refused it every time, with exactly the error you saw. Fixed by updating the deployed rules (and
adding the matching search index, so a deleted chat actually disappears from your list instead of
quietly staying there).

Also fixed:
- The dev-tool buttons (bug/page-management/developer icons, bottom right) now have a small arrow to
  collapse them out of the way - handy on Chat's screen, where they were sitting right on top of the
  send button on a phone. Tap the small faded circle to bring them back. Note: this resets to
  showing them again each time you restart the app - it doesn't remember you hid them.
- The icons on Chat's own header (help, helpdesk, legal, reports, settings) were practically
  invisible - dark icons on the dark header bar, no colour ever set for them. Now white, matching
  everything else. This was a bug in the one shared page-header widget every page uses, so it's
  fixed everywhere a page adds its own header icons, not just Chat.

Please test: open a chat, use the "..." menu, choose "Delete chat" - it should actually disappear
from your chat list now (it comes back if the other person writes again, by design - nothing is
truly erased, same as other apps' "delete for me"). On your phone, try collapsing the dev-tool
buttons with the small arrow before using Chat, and check its header icons are now clearly visible.

Still open: deciding what to do about "even the navs be centered" (see PROJECT_STATUS.md for how
that's now understood - it's really about every page using the same header, not new centering);
Parish/Province descriptions and admin-editable banners/logos; the Countries-above-Provinces
restructuring for Lesotho; and the side-panel/chat/docs navigation idea, which you asked for a
written plan on before any code - that's coming separately.


## 2026-12-23 - Delete chat fixed (it was the same bug as the permission error), plus devtools and icon fixes

Bad news first: "Delete chat" was silently broken, and that's exactly what caused the
permission-denied error you saw opening a chat. Both are now fixed with one change.

What was actually wrong: Chat's "Delete chat" button has been there and working in the shared chat
package the whole time - it tries to mark the chat as cleared on your side. But the security rules
actually deployed for this app were never updated to allow that specific action, so Firestore
refused it every time, with exactly the error you saw. Fixed by updating the deployed rules (and
adding the matching search index, so a deleted chat actually disappears from your list instead of
quietly staying there).

Also fixed:
- The dev-tool buttons (bug/page-management/developer icons, bottom right) now have a small arrow to
  collapse them out of the way - handy on Chat's screen, where they were sitting right on top of the
  send button on a phone. Tap the small faded circle to bring them back. Note: this resets to
  showing them again each time you restart the app - it doesn't remember you hid them.
- The icons on Chat's own header (help, helpdesk, legal, reports, settings) were practically
  invisible - dark icons on the dark header bar, no colour ever set for them. Now white, matching
  everything else. This was a bug in the one shared page-header widget every page uses, so it's
  fixed everywhere a page adds its own header icons, not just Chat.

Please test: open a chat, use the "..." menu, choose "Delete chat" - it should actually disappear
from your chat list now (it comes back if the other person writes again, by design - nothing is
truly erased, same as other apps' "delete for me"). On your phone, try collapsing the dev-tool
buttons with the small arrow before using Chat, and check its header icons are now clearly visible.

Still open: deciding what to do about "even the navs be centered" (see PROJECT_STATUS.md for how
that's now understood - it's really about every page using the same header, not new centering);
Parish/Province descriptions and admin-editable banners/logos; the Countries-above-Provinces
restructuring for Lesotho; and the side-panel/chat/docs navigation idea, which you asked for a
written plan on before any code - that's coming separately.

## 2026-12-23 - Text size setting, and a "full screen" button on Hymns, Readings and PDFs

Two of the small side-panel-plan items are in: a text size setting in Settings, and a
full-screen button on a few screens.

Settings now has an Accessibility section with four text sizes (Small, Default, Large, Extra
Large) - picking one changes the whole app's text size immediately, and it's remembered as your
default next time you sign in anywhere.

Hymns, Readings, and the PDF viewer (hymn sheet music) now have a full-screen button in their
header (the new square icon next to the others). On Hymns and Readings it un-caps the page so it
fills the whole width instead of staying centered on a wide screen/browser window; on the PDF
viewer it hides the header bar entirely for more reading space - tap the small faded circle in the
top corner to bring the header back. None of these remember your choice - every screen always
starts normal when you open it, same as you asked.

Please test: Settings -> Accessibility -> try each text size and check it actually changes text
everywhere, not just on that screen. Then open Hymns/Readings on a wide browser window and try the
full-screen button; open a hymn's PDF and try its full-screen button too.

Still open: same remaining items as before (Parish/Province descriptions and banners, the
Countries-above-Provinces restructuring for Lesotho) - plus the bigger pieces of the side-panel
idea (the help/drill-down rail and the chat-shortcut rail), and an actual "app colour" setting,
which turned out to need a bigger change first (see PROJECT_STATUS.md).

## Country level on Browse (2026-12-23)
- Browse now shows a Country picker first, but only once there are 2 or more countries. Right now there's only South Africa, so nothing looks different yet — it goes straight to the provinces, same as before.
- To test: as Super Admin, add a second country (e.g. Lesotho) under Directory -> Countries. Then open Browse again and check a country list shows up, and that picking one still lets you drill into dioceses and parishes like before.
- IMPORTANT before adding a second country: go to Super Admin -> Directory -> Provinces and set the "Country" field on each of the 9 existing provinces to South Africa. If a province is left with no country set once a second country exists, it will disappear from BOTH countries' lists until you go back and set it.

## Wider content + nav bar aligned with page (2026-12-23)
- Page content now uses up to 1200px wide instead of 960px - less blank space on a wide screen/browser window.
- The bottom Map/Browse/Readings/Hymns nav bar now lines up with the page content between the two side rails, instead of running full width underneath them.
- The help/chat side rails were already opening by default - nothing to fix there, just confirming.
- To test: open on a wide browser window, check the blank gutters are smaller and the nav bar now sits directly under the page content, not stretching under the rails too.

## Browse header fixed, more space used (2026-12-23)
- Browse's header ("South Africa"/country name) now puts the title next to the icons, same as Readings/Hymns/Map - no longer sitting in its own row below them.
- The province/country list on Browse now uses the full width between the rails - no more narrow gutter down each side.
- The empty message in the Help and Chat rails is now centered in the space instead of stuck at the top.
- Still not fully solved: the Help/Chat rails still have more blank space than content - a real fix means putting more useful content in them (an actual chat list, more drill-down menu detail), which is bigger follow-up work, not done in this round.
- To test: open Browse on a wide browser window and check the title sits next to the icons, and the province list fills the space. Check Map/Readings/Hymns still look the same as before (no change intended there).

## Real chat list + real jump-to-section help (2026-12-23)
- The Chat rail now shows your actual conversations, not just a button - tap one to open it, or tap the pencil icon to start a new message.
- On Readings, the Help rail's "First Reading"/"Responsorial Psalm"/"Second Reading"/"Gospel" links now actually scroll you to that part of the page, instead of just sitting there as a list.
- Hymns' help rail is unchanged for now - "browse by season" needs a real season field on each hymn first (see PROJECT_STATUS.md for why), which isn't built yet.
- To test: open the Chat rail and check your conversations show up; on Readings, tap each Help rail item and check it jumps to the right spot on the page, on a day that has all 4 sections and one that doesn't (e.g. a weekday with no Second Reading).

---

## eFundaHR: people who are paid (2026-12-26)

- ✅ Who may connect and send, one record for each person, a role that ended (`functions/hr.test.js`), the words and the question (`test/services/hr_service_test.dart`)
- 🟡 On dev: Roles, **Who pays?**, paste a key of `efundahr-dev` for the app CatholicSA. You see the name of the business.
- 🟡 Give somebody a role, choose **Yes, paid**. The person is a draft in eFundaHR, and sees a card on Account.
- 🟡 Take the role away: a message here, and a red line on the record in eFundaHR.
- ⚠️ The live site cannot connect before `efundahr-prod` exists.
