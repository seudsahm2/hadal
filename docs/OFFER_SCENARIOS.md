# Offers between pilots

Work list for P08.5. Written on 26 December 2026 and not started. "Now" is read from the code, not tried on phones. "Should" is a proposal for the developer.

## What was reported

- A declines B's offer, and B is never told.
- A and B make each other an offer at the same time.
- They made each other offers, and one of them declines.

## What the code explains so far

- **Declining is silent.** `dismiss_invite` only marks the invite as put away. Nothing carries that back to the pilot who asked, who goes on waiting in the room.
- **Joining looks the same as declining.** Both call `dismiss_invite`, so the database cannot tell them apart. Joining shows only because the pilot appears in the room.
- **Crossed offers know nothing of each other.** Each invite has its own room, so both pilots wait in their own room with an invite to the other one.
- **Rematch is another mechanism.** It is a vote on the race host. Whether a "no" or leaving is shown clearly must be checked there too.

## What makes up a case

| | Values |
| --- | --- |
| Offer | Race invite, one-against-one challenge, rematch |
| Direction | Only A to B, both at once, both one after the other, A to several pilots, several pilots to B |
| Answer | Accept, decline, no answer until it ends, A takes it back, too late |
| Where B is | Home screen, lobby, own room, searching, in a race, at the results, app in the background, app closed |
| What goes wrong | Lost connection of A or B, answer sent twice, two taps, app restarted, room full or gone, old app version, blocked or removed as a friend meanwhile |

Every combination that can happen gets a line with what it does, what it should do, and a test.

## Main cases

| # | Case | Now | Should |
| --- | --- | --- | --- |
| 1 | A asks, B accepts | B joins A's room | Same |
| 2 | A asks, B declines | A hears nothing | A is told at once and can ask somebody else |
| 3 | A asks, B does not answer | Nothing tells A when the invite ends | A sees that it ran out |
| 4 | A asks, then leaves the room | To be checked | The invite disappears for B |
| 5 | A and B ask each other at once | Two rooms, each waits | Two offers are a yes: both meet in one room |
| 6 | Both asked, A declines B's offer | B hears nothing, A's own offer stays | To be decided: one "no" ends both offers, and both are told |
| 7 | Both asked, both decline | Nobody hears anything | Both offers end, both are told |
| 8 | Both asked, both accept at once | To be checked, they may swap rooms | One room, chosen by one fixed rule |
| 9 | A asks B while B is in a race | The invite waits, A is not told why | A sees that B is racing |
| 10 | A asks B and C, B declines | A hears nothing | A is told about B, C's invite stays |
| 11 | A asks again right after a "no" | To be checked | A short pause, so nobody is pestered |
| 12 | B accepts, but the room is full or gone | To be checked | B is told, and A too if A still waits |
| 13 | B declines without internet | To be checked | The "no" arrives later or counts as run out |
| 14 | Rematch: one wants it, the other leaves or says no | To be checked | The one who waits is told at once |

Blocking stays silent. A blocked pilot must not learn of it through any of these messages.
