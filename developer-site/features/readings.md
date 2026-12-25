# Readings

Version **0.0.0.1**

The Readings tab shows that day's Mass readings (First Reading, Responsorial Psalm, Second Reading where there is one, Gospel Acclamation, Gospel), plus a reflection, antiphons, and prayers of the faithful - with previous/next-day arrows and a "Jump to a date" calendar picker. One document per date, shared by the whole country - the lectionary doesn't vary by parish, so this is never duplicated per-church.

## Where the data comes from

`liturgicalReadings/{date}` in Firestore (`YYYY-MM-DD` doc IDs), modeled by `LiturgicalDay`/`ReadingSet` in `lib/models/liturgical_day.dart`. Kept current by `syncDailyReadingsCitations`/`syncUsccbCitations` (citations only) - see [Bible & readings sync](/integrations/bible-sync) for the Cloud Functions side and the standing Douay-Rheims-only rule, which this page doesn't repeat.

Each `ReadingSet` carries a `source` field (`'USCCB API'` or `'manual'`), and a `hiddenFields` list - individual fields (e.g. `entranceAntiphon`) can be switched off for regular readers without deleting the underlying text, so un-hiding later needs no re-entry.

Two structures exist for the days that don't fit the ordinary one-Mass shape:

- **`vigilReadings`** - several Old Testament readings *within one liturgy* (the Easter Vigil's up to 7, each with its own order/reading/psalm), for a liturgy that genuinely has more readings than the ordinary slots cover.
- **`alternateMasses`** - several *separate* Masses on the same day, each with a complete reading set of its own (Christmas: Vigil / Night / Dawn / Day). `firstReading`/`gospel`/etc. at the top level still carry one of these four, picked as a sensible default, so every screen that only knows the ordinary shape keeps working; `alternateMasses` is purely what lets a picker offer the other three as well.

## The Psalm-numbering bridge, and the one that doesn't exist yet

Lectionary psalm citations use modern Hebrew/NABRE numbering; the synced Douay-Rheims text uses the older Vulgate numbering, and the two traditions split or merge differently at several psalms (9/10, 114/115, 116, 147). `PsalmNumbering` maps each cited verse individually so the inline Douay-Rheims preview lines up with the citation printed above it - this was verified against real missal citations, not assumed.

Seven more books have the same kind of mismatch with no bridge built yet: Tobit, Judith, 1-2 Maccabees, Wisdom, Sirach, and Baruch. Confirmed as a real, live mismatch on 2026-12-12 (Feast of Our Lady of Guadalupe) - the citation "Judith 13:18bcde, 19" is correct for that day, but Douay-Rheims chapter 13 has 31 verses against the NABRE's 20, so the inline preview was showing an unrelated verse. Rather than guess an offset the way `PsalmNumbering` was properly verified, the screen skips the inline preview entirely for these seven (`_unreliableVerseNumbering` in `readings_screen.dart`) - the citation text and the tap-through to the full Bible screen both still work correctly either way; only the convenience snippet is held back until each book gets the same kind of verified mapping Psalms already has.

## Editing

An **"Edit this page"** icon appears in the header, gated to `isRealSuperAdminProvider` - Super Admin or Developer only, the same two roles that manage Province/Diocese (see [Browse](/features/browse)). There's no parish-admin angle here at all: a parish's own priest or secretary can't touch a reading, since the lectionary is national, not parish-specific. In edit mode, the vigil readings list opens as a single table-style editor - fill in as many rows as needed, one save rewrites the whole array at once (Firestore has no way to touch a single array element directly), with a real success/failure confirmation rather than silent save.

## What doesn't show up here yet: the Feast Calendar

`feastCalendar/{date}` is a separate collection, populated by its own `syncFeastCalendar` Cloud Function (real feast name, rank, and liturgical details) - genuinely separate from the readings citations above, per `content_courses_service.dart`'s own doc comment: "a date can have one without the other." `getFeastForDate()` exists and works, but today it's wired only into the app's internal diagnostics test-case registry (`page_registry.dart`) - nothing on the actual Readings screen (or anywhere else a normal user sees) displays the feast name, rank, or Saint of the Day yet.

## Known limitations (v0.0.0.1)

- No Saint of the Day / feast name shown anywhere in the UI, even though the data is synced and fetchable - see above.
- No liturgical color or rank displayed - `LiturgicalDay.liturgicalTitle` is free text (e.g. "17th Sunday in Ordinary Time"); there's no separate color/season/rank field feeding any visual treatment.
- Seven deuterocanonical books (Tobit, Judith, 1-2 Maccabees, Wisdom, Sirach, Baruch) have no inline Douay-Rheims preview, for the verse-numbering reason above.
- USCCB citation sync has previously hit a `403` from their side - a known, already-investigated finding (see [Bible & readings sync](/integrations/bible-sync)), not something to keep re-attempting blind.
- `alternateMasses` (Christmas Vigil/Night/Dawn/Day) exists in the data model and is synced, but this page hasn't verified whether the picker UI for switching between them is fully wired up end to end - worth a dedicated look before relying on it for a specific feast day.

## See also

- [Bible & readings sync](/integrations/bible-sync) - the Cloud Functions, the Douay-Rheims-only rule, and the USCCB `403` note.
- [Browse](/features/browse) - the same Super Admin/Developer role gate used here.
