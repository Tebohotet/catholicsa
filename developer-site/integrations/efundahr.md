# eFundaHR (people who are paid)

When a Super Admin gives somebody a role and says that the person is paid, the server sends the name, email address and role to eFundaHR. The person adds the rest there.

| File | What |
|---|---|
| `functions/hr.js` | All of it on the server. `functions/index.js` only exports the functions |
| `functions/hr.test.js` | Tests without an emulator: `cd functions && node --test hr.test.js` |
| `lib/services/hr_service.dart` | The calls, and the words for the person and the administrator |
| `lib/widgets/hr_widgets.dart` | "Is this person paid?", the connections, and the card on Account |

## Functions

| Function | Who | What |
|---|---|---|
| `hrStatus` | Super Admin | Connected employers, and who of a parish was sent |
| `hrConnect`, `hrDisconnect` | Super Admin | The key of an employer. It is tried first |
| `hrSend` | Super Admin | Sends a person with a role and a proven email address |
| `hrRoleEnded` | Super Admin | After a role was taken away. Tells the employer when no paid role is left |
| `hrMine` | The person | How far they are. Asks eFundaHR at most once an hour |

## Why the keys are in Firestore

A key belongs to one business, and every parish can be a business. A Firebase secret is one value for all, and declaring one that does not exist yet stops the whole deploy (it happened with `GITHUB_TOKEN`).

So a key is in `hrConnections`, which has **no rule in `firestore.rules`**. No rule means closed for every app user, Super Admins included. `hrPeople` is closed in the same way. Never add a rule for them. Whoever has the Firebase console can read a key, so keep that list of people short. A key can add people and ask how far they are. It cannot read pay, papers or bank details.

## Test and live

`catholicsa-dev` talks to `efundahr-dev`, and `catholicsa-61b87` to `efundahr-prod`. The live one cannot connect before `efundahr-prod` exists. Until something is connected, nobody is asked anything and the screens look as before.
