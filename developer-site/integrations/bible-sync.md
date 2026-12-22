# Bible & readings sync

Cloud Functions involved: `syncFullBible`, `searchBibleVerses`, `getBibleSyncSources`, `syncDailyReadingsCitations`, `syncUsccbCitations`, `syncFeastCalendar`.

## The standing rule

**Douay-Rheims only.** Never pursue the Ignatius Bible (RSV, 2nd Catholic Edition) or the NRSV as a sync source for this app. This is a deliberate, standing constraint on which translations are acceptable - not a gap to "improve" later.

## Known limitation: USCCB

Syncing citations from USCCB has previously hit a `403` block from their side. This is a known, already-investigated finding, not something to keep re-attempting without first checking whether that block is still in place.

## Readings

`syncDailyReadingsCitations` keeps the daily Mass readings' citations current; the actual Scripture text served to the app comes from the Douay-Rheims source synced via `syncFullBible`/`searchBibleVerses`, never from USCCB, RSV, or NRSV.
