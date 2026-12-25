# HADAL · Players in other countries

Research of December 25, 2026. A proposal, nothing here is built yet. It is the first half of P04.2.

## Today

- One race host in Addis Ababa, at most 12 connected pilots. It runs the whole race and every phone follows it.
- The app knows exactly one host address, fixed when the app is built.
- Accounts, names, saved races and Lumens are already in one central database. The host sends it a race only after the finish, with retries that cannot save twice.
- Tickets, search queue, room codes and the key for coming back live in the memory of the host.

So the races and the central data are already separate parts. What is missing is a second race host and a way for the app to choose.

## Measured distance

Time for a signal to go and return in ms, TCP to port 443, middle of two test computers per country, measured once. Rough values. Mobile internet adds to them. A star marks lost packets.

| From | Addis Ababa | Frankfurt | Virginia | Singapore |
|---|---:|---:|---:|---:|
| Kenya | 228 | 147 | 219 | 231 |
| Nigeria | 184* | 111 | 196 | 308 |
| South Africa | 251 | 173 | 244 | 329 |
| Egypt | 130 | 56 | 127 | 190 |
| Saudi Arabia | 310 | 94 | 146 | 115 |
| UAE | 298 | 70 | 253 | 85 |
| Germany | 271 | 6 | 102 | 209 |
| United Kingdom | 275 | 16 | 87 | 208 |
| USA | 199* | 120 | 44 | 204 |
| Brazil | 304 | 206 | 122 | 343 |
| India | 384 | 132 | 224 | 53 |
| Indonesia | 292* | 183 | 290 | 21 |
| Japan | 310 | 251 | 169 | 70 |
| Australia | 309* | 255 | 202 | 93 |

From Ethiopia itself, measured on December 24: Frankfurt 109 ms from the PC and 202 ms from the A56 on LTE.

Addis Ababa is the best place for Ethiopia only. Even Kenya reaches Frankfurt faster. Frankfurt stays under 150 ms for Europe, the Middle East, India, the USA and most of the African countries measured.

What distance does to HADAL, from our own races on December 24: through a distant tunnel with 395 ms from control to host and back, the picture followed a control after up to 592 ms. With 493 ms it took 700 ms with visible freezes. The Addis Ababa host gives an Ethiopian phone about 190 ms. A study of a racing game found nothing lost up to 50 ms, and a later paper advises to stay under 100.

## What other games do

- Hill Climb Racing 2 avoids the problem. Its opponents are recordings, not live pilots.
- Rocket League has regions with a recommended one and a manual choice.
- Photon, a common multiplayer service, keeps regions completely apart and says fewer regions mean more players in each. It warns that two friends can land in different regions when the app only picks the fastest.
- Amazon's matchmaking example starts with at most 50 ms, allows 100 after 10 seconds and 150 after 20.

## The advice that was given, checked against HADAL

| Advice | Verdict |
|---|---|
| Separate central data from race servers | Right, and already so |
| Race servers in several regions, phone measures and chooses | Right, needed before players abroad |
| Region inside the room code | Right, small change |
| One database, country code for local standings | Right, belongs to P07.3 |
| Four regions from the start | Too early. Few pilots spread over four queues meet nobody |
| CDN for pictures and sound | Not needed. They are inside the app and the store delivers them |
| DNS that picks the nearest server | Not needed. The app measures itself, which is more exact |
| Photon or Nakama | Not needed. It would mean rewriting a working race system |
| 15 to 20 position updates a second with smoothing | We send 20 a second and replay the exact race, so hits agree on every phone |
| Offline coins with a hash against cheating | A hash on the phone stops nobody. Only races run by a host may count for ranks |

## Proposal

1. **Prepare for regions, without new cost.** A server list in the central database with address, region, protocol and open or closed. The app reads it, measures each host and shows the chosen region with its ms. A manual choice stays possible. The room code names its region. The phone remembers which host holds its race. A pilot may hold only one seat over all hosts. The list also lets an old and a new host run side by side during an update, so a new version no longer locks out everyone at once.
2. **Second host in Frankfurt**, before testers or players abroad. Addis Ababa stays the home of Ethiopian races.
3. **Search.** First the best region. If nobody comes, both hosts send waiting pilots to one agreed meeting place, Frankfurt, and only if it is close enough for each of them. Without one agreed place two waiting pilots could swap servers and miss each other. The limits come from test races, not from a guess.
4. **USA and Singapore later**, each when the saved races show enough pilots there. Then it is one more line in the server list.

## Still open

- Prices, seen on other websites in December 2026 and to be checked before buying: about 2.5 dollars a month for a very small machine at Fly.io in Frankfurt, about 6 euros at Hetzner in Germany. Fly.io closes Johannesburg in 2027.
- How many races one small machine holds with real connections. The race itself needed 2.7 percent of one PC core with six pilots, connections not counted. Traffic is 8 to 16 KB a second per pilot.
- Every host needs a key that can save races. Each should get its own, so one can be cancelled alone.
- The weak-connection freeze of P05.1 is a separate problem. A closer server does not repair a bad mobile connection.
- Where the central database stands and how long menus take from far away.

## Sources

Measurements with globalping.io against the public website of the hosting company, which has the same address as the race host, and Amazon's regional addresses.
[HCR2 help](https://fingersoft.helpshift.com/hc/en/3-hcr2/faq/86-am-i-playing-against-other-players-in-real-time/),
[Rocket League help](https://www.epicgames.com/help/c-202300000001622/c-Trending_0/how-do-i-change-my-region-in-rocket-league-a202300000012391),
[Photon regions](https://doc.photonengine.com/quantum/current/reference/regions),
[Amazon matchmaking example](https://docs.aws.amazon.com/gameliftservers/latest/flexmatchguide/match-examples-3.html),
[Pantel and Wolf, delay in a racing game](https://www.cs.ubc.ca/~krasic/cpsc538a/papers/p23-pantel.pdf),
[later summary with the 100 ms advice](https://www.researchgate.net/publication/220851172_The_Effects_of_Network_Loads_and_Latency_in_Multiplayer_Online_Games),
[Fly.io regions](https://docs.fly.io/reference/regions),
[Fly.io prices in Europe](https://hostim.dev/blog/fly-io-pricing-2026/),
[Hetzner prices](https://cloudtally.eu/hetzner-cloud-prices).
