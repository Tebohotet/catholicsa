# API integrations - overview

A quick map of every external service the app talks to, and why.

| Integration | What it's for | Where |
|---|---|---|
| [PayFast](/integrations/payfast) | Payments (donations, etc.) | `createPayfastPayment`, `payfastNotify` Cloud Functions |
| [Geoapify](/integrations/geoapify) | Real walking/cycling directions and time estimates | `GEOAPIFY_KEY` secret, used in routing |
| [Chat (efunda_chat)](/integrations/chat) | In-app chat, moderation, legal hold | `functions/` chat exports, see `CHAT.md` |
| [Bible & readings sync](/integrations/bible-sync) | Keeping Scripture text and daily-reading citations current | `syncFullBible`, `syncDailyReadingsCitations`, `syncUsccbCitations` |
| [eFundaHR](/integrations/efundahr) | People with a paid role go to the pay system | `functions/hr.js`, a key for each employer |

## One standing rule that applies across all Bible-related work

**Douay-Rheims only.** Never pursue the Ignatius Bible (RSV, 2nd Catholic Edition) or the NRSV as a sync source - this is a deliberate, standing constraint, not an oversight. See [Bible & readings sync](/integrations/bible-sync).
