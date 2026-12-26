# Browse (Province → Diocese → Parish → Church)

Version **0.0.0.1**

The Browse tab is the app's drill-down directory: Country → Province → Diocese/Archdiocese → Parish → Church. This page documents, level by level, what can be edited, through which screen, and exactly which role is required - sourced from `firestore.rules` (the real, server-enforced authority), not just the client-side UI gates, which exist to spare someone a round-trip to a server error but are not themselves the security boundary.

## The role model

There's no dedicated admin role for Country, Province, or Diocese. Only **Super Admin** and **Developer** manage those three levels - the same place they're created, Super Admin's own "Directory" section. Parish and Church are different: a **Parish Admin** is a real per-parish role, stored as a document at `parishes/{parishId}/admins/{uid}`, and that person can edit their own parish and every church under it without being a Super Admin.

Roles, from broadest to narrowest:

- **Developer** - everything Super Admin can do, plus granting or revoking Super Admin (and Developer) status itself. A Super Admin can't do this to themselves or to anyone else - only a Developer can.
- **Super Admin** - can manage every Province, Diocese, Parish, and Church in the app, as if they were that parish's own admin everywhere at once. `getAdminProfile()` reflects this by handing back a synthetic `{'role': 'priest', ...}` profile for a Super Admin even where no real `admins/{uid}` doc exists for that specific parish, so priest-only sections (finances, verification) show correctly for them too.
- **Parish Admin (priest)** - full admin of their own parish and its churches, including finances/bank details and church verification.
- **Parish Admin (deacon / secretary)** - edits parish and church content (name, address, Mass times, photos, notices, etc.) but cannot touch finances/bank details or mark a church Verified. "Deacon" and "Secretary" are the same access tier under the hood (`firestore.rules` only ever special-cases the string `'priest'`) - the second label exists purely so a parish's own team can tell their people apart in the Current Admins list.
- **Visitor / any signed-in user** - read-only everywhere in Browse, plus a couple of narrow write actions anyone can do (see "What a visitor can do" below).

Two more roles exist but sit outside the Province→Church hierarchy entirely - **Designer** (sees draft/unpublished content for visual work) and **Auditor** (same, read-only) - granted the same way as Super Admin/Developer, from the same search-by-email screen. They don't affect who can edit anything here.

Every grant or revoke of a platform role (Super Admin, Developer, Designer, Auditor) is written to the Audit Log - see `AuditLogService` and Super Admin Panel's own "Audit Log" section.

## Province

- **Fields**: `name`, `photoUrl` + `photoOverlayOpacity`, `countryId`, `bounds` (a lat/lng box used only to *suggest* which province a new church's GPS point likely falls in - "a suggestion, not an authority," per `province_lookup_service.dart`'s own doc comment).
- **Create / rename / delete / hide from public Browse**: Super Admin Panel → "Provinces" section. This is the only place a province can be deleted or hidden.
- **Edit name + photo**: also reachable one click from the province's own page, via its "Edit this province" button - same `isSuperAdminOrDeveloper()` gate, just a shorter path if you're already looking at it.
- **Manage shared content** (Prayers/Notices/Devotions entered once, shown on every church under the whole province): same button, same gate.
- **`bounds` has no edit form anywhere in the app.** Changing it means editing the Firestore document directly. Worth knowing before assuming a form exists for it.
- **Who**: Super Admin or Developer, full stop. There's no delegated province-level role (a `DioceseLeadership`-style "delegated diocese admin, if that role is added later" comment exists for Diocese - nothing equivalent is even sketched out for Province).

## Diocese / Archdiocese

- **Fields**: `name`, `photoUrl` + `photoOverlayOpacity`, `dioceseType` (`diocese` or `archdiocese`), plus a separate `leadership` sub-document: `bishopTitle`, `bishopName`, `cathedralName`, `phone` - and, per the `DioceseLeadership` model, several more fields (`auxiliaryBishop`, `vicarGeneral`, `chancellor`, `address`, `email`, `website`, `deaneries`, `religiousCommunities`) that **have no edit form in the app at all** - the Super Admin Panel's "Leadership" form only covers the four fields listed above. Anything beyond that is a direct Firestore edit.
- **Create**: Super Admin Panel → "Dioceses / Archdiocese" section (name + type + parent province).
- **Rename + photo**: the diocese's own "Edit this diocese" button.
- **Leadership info** (the four editable fields): same Super Admin Panel section, a dropdown-pick-a-diocese form.
- **Manage shared content**: same pattern as Province.
- **No delete and no hide-from-Browse exists for a Diocese** - unlike Province, which has both. If one is ever created by mistake, today that's a Firestore-console fix, not an in-app one.
- **Who**: Super Admin or Developer only, same as Province. The `DioceseLeadership` model's own doc comment floats a possible future "delegated diocese admin" role - not implemented; today it's edited "same as any other document," i.e. by Super Admin.

## Parish

- **Fields**: `name`, `contactPhone`, `contactEmail`, `description`, `socialLinks` (website/Facebook/WhatsApp), `photoUrl` + `photoOverlayOpacity`, plus a few fields with no form at all yet: `slug`, `iconUrl`, `featureFlags` (finances/shop/comments/associations toggles), `hideChristmasSection`.
- **Create**: Super Admin Panel → "Create Parish" only. A parish cannot create itself, and no parish admin - priest included - can create a sibling parish. `firestore.rules`: `allow create: if isSuperAdmin();`.
- **Delete**: Super Admin only, deliberately - Firestore doesn't cascade-delete, so removing a parish orphans every church, course, product, and comment nested under it.
- **Edit most fields** (name, phone, email, description, socials, photo): any of that parish's own registered admins (priest, deacon, or secretary) - via the parish's own "Edit this parish" button - or Super Admin/Developer.
- **`featureFlags` and bank details specifically require the `priest` role** (or Super Admin) - a secretary/deacon can fix a typo in the parish name but can't flip the finance toggle or touch payment settings. `firestore.rules`' own comment: "bank details are financial, same sensitivity tier as the finances toggle."
- **Payment gateway credentials** live in a separate `private` subcollection under the parish specifically so they're never exposed on the parish's own publicly-readable document. Read/write: Super Admin or that parish's own priest - not a secretary/deacon, even though a secretary can see and edit everything else about the parish.
- **Visible / hidden toggle** (`isActive`, hides an unfinished parish from public Browse): any registered parish admin or Super Admin, from `ParishVisibilitySection` right on the parish's own page.
- **Adding/removing a parish's own admins** (who's a priest, deacon, or secretary for this parish): **Super Admin only**, even for the parish's own priest. A priest cannot add their own secretary - they have to ask a Super Admin to do it, by searching the person's email on the "Current Admins" screen (the person must already have signed in with Google at least once). This is a real, deliberate gate (`admins/{uid}` write rule is `isSuperAdmin()` alone), not an oversight.
- **Priests roster** (`parishes/{id}/priests/{priestId}` - name/role/phone/photo/notes, separate from the `admins/{uid}` auth-role doc, since one priest commonly serves several church buildings): any registered parish admin, not priest-gated.
- **Parish-wide policies** (e.g. safeguarding documents), **default associations/societies**, and **shared Prayers/Notices/Devotions** (shown on every church under the parish): any registered parish admin, not priest-gated.
- **Manage this parish** button → opens the full Admin Panel (see "Admin Panel sections" below) with this parish pre-selected.
- **Who**: any of the parish's own `admins/{uid}` (priest/deacon/secretary, except the finance/bank-detail carve-out above), or Super Admin/Developer for any parish.

## Church

- **Fields**: `name`, `address`, `contactPhone`, `contactEmail`, `socialLinks` (Facebook/WhatsApp), `seatingCapacity`, `history`, `buildingType` (Church/Cathedral/Basilica/Convent/Chapel), GPS point (with an "I'm here now" one-tap capture), `photoUrl` + `photoOverlayOpacity`, `verificationStatus`, `isActive`, `venueType` (`church` or the lighter-weight `venue` - a Mass venue like a school hall, created with just name/address/capacity/accessibility notes).
- **Create**: any registered parish admin (any role) or Super Admin, via the "Add a church or Mass venue" menu on the parish's own page.
- **Edit most fields**: same - any registered parish admin or Super Admin, via "Edit this church."
- **Delete**: any registered parish admin or Super Admin - unlike Parish, deleting a Church does **not** require the priest role specifically. The confirm dialog is explicit that services, notices, and associations under that church are left behind as orphaned data and this can't be undone.
- **`verificationStatus` / `verifiedAt` / `verifiedBy` specifically require the `priest` role** (or Super Admin) - a secretary can edit every other field on a church but can't be the one to certify it Verified. See the docs-site companion page for the real-world checklist a church needs to clear first.
- **Visible on the public map toggle** (`isActive`): any registered parish admin or Super Admin, via `ChurchVisibilitySection` right on the church's own page.
- **Mass/Communion times, recurring schedule templates, confession times, devotions, notices, events (+ RSVPs)**: any registered parish admin or Super Admin. None of these are priest-gated.
- **Manage this church** button → opens the Admin Panel pre-selected to this specific church.
- **Who**: any registered parish admin (priest/deacon/secretary), except verification which is priest-only, or Super Admin/Developer for any church.

## What a visitor can do, with no role at all

Anyone signed in (no parish-admin or Super Admin role needed) can: favourite a church, share/QR a church's link, look up the Song Book by number, and **flag a church's information as incorrect** (`reports` subcollection - `allow create: if true`). Only that parish's own admins or Super Admin can see or act on the resulting report list; this is also where "Reported Issues" in the Admin Panel comes from.

## Admin Panel sections (parish + church level, 19 total)

Reached via "Manage this parish" / "Manage this church," gated the same way as everything above (parish admin for that parish, or Super Admin/Developer for any parish): Mass Times, Finances *(priest-gated)*, Reply to Comments, Photos & Videos, Song Book, Prayers, Courses, Confession Bookings, Mass Intention Requests, Reported Issues, Devotions, Associations & Societies, Parochial Notices, Events, Marketplace Listings, Marketplace Orders, Donations, Catechist Applications, Shared Content (Parish-Wide).

## Super Admin Panel sections (platform + hierarchy level, 17 total)

Current Admins, Saints Database, Marketplace Fee, Dev Flags, Custom Pages, Design Tokens, App Branding, National Catechist Applications, Liturgical Readings, Create Parish, Dioceses / Archdioceses, Countries, Provinces, Feast Calendar Sync, Bible, Bible Cross-References, Audit Log.

## A quirk worth knowing: the demo parish

`parishId == 'demo-parish'` is a deliberate special case in `firestore.rules`: any signed-in user is automatically treated as a full admin (including priest-level access) of this one parish, with no `admins/{uid}` doc needed. It exists purely for training and QA, so a new trainee doesn't need a manual "add them as admin" step first. Every real parish still requires the normal registered-admin doc.

## Known limitations (v0.0.0.1)

- No Province- or Diocese-level admin role exists yet - every edit at those two levels funnels through Super Admin/Developer, even for a diocese with an active, engaged leadership team.
- Province `bounds` and most of a Diocese's `DioceseLeadership` fields (auxiliary bishop, vicar general, chancellor, address, email, website, deaneries, religious communities) have no in-app edit form at all - direct Firestore edits only.
- A Diocese can be created but not deleted or hidden from Browse through the app.
- A parish's own priest cannot add or remove their own fellow admins (deacon/secretary) - every admin grant or removal is a Super Admin action, even for a parish's own leadership.
- "Deacon" and "Secretary" are cosmetic labels over one identical permission tier; if the project ever wants deacons to have different access than secretaries, that needs a real code change, not just a new dropdown label.
- This page documents what the code and rules currently allow - it does not cover UI polish, i.e. whether a given screen makes an allowed action easy to find.

## See also

- [Your church on the Map tab](https://docs.catholicsa.co.za/admin/church-on-the-map) and [Verifying a church](https://docs.catholicsa.co.za/admin/verifying-a-church) (docs-site) - what admin-entered data controls once a church is live.
- [Becoming an admin](https://docs.catholicsa.co.za/admin/becoming-an-admin) (docs-site) - the plain-language version of the Parish Admin role described above.
