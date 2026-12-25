# HADAL online battle plan and live tracker

Approved scope · 18 December 2026 · First arena **Sunlit Vortex Shelf** · Existing eight ships at 1.6× · One guardian species

## Resume here

**21 December checkpoint** — Use the original HADAL application for new installs. Quick Race stays offline. See [matchmaking](MATCHMAKING.md) and the [adaptive performance plan](ADAPTIVE_PERFORMANCE_PLAN.md). A05 installation verified on build 3. Check [versioning](VERSIONING.md) before distributing updates. Build 3 verified on A56 including Android audio output and offline pause. Next exercise private sharing, rejoining and brief backgrounding on two phones.

Read this section and the latest entry in [the work log](ONLINE_BATTLE_LOG.md) before resuming. Take tasks in [the build order](ONLINE_BATTLE_ORDER.md). Run `python tools/battle_status.py` at the repository root for the current counts, open dependencies and next check. Use the task IDs in code review, tests and work-log entries. Update the affected row and append evidence after each meaningful change. Capture the next action before pausing. The checkboxes are the source of truth. Counts describe tasks, not elapsed work or a release percentage.

- [ ] Planned
- [~] In progress or awaiting verification
- [!] Blocked by a named dependency in the log
- [x] Acceptance check passed with evidence in the log

**First playable milestone** — Two authenticated people can find each other even when nobody else is online. They see the same starting signal, pickups, swimming dragon, attacks and verified result. Extend the same room to three, four, five and six. An in-process simulation, a local network test and a live internet match are separate milestones.

**Scope boundary** — Keep offline play intact. Defer additional oceans, submarine remodels and new guardian art until the multiplayer foundation works. Keep casual play separate from ranked rewards. A player can always finish, requeue and earn the normal payout without seeing a rewarded ad.

## Architecture and release sequence

- The Flutter client sends controls, predicts the local hull, interpolates rivals, then reconciles to snapshots. Position, boosts, inventory, timers, creature hits, finish order, ratings and currency are decided on the server.
- Reuse the existing fixed-step Dart RaceSim on an independent, long-lived race service. Start at 60 simulation steps and 15–20 snapshots per second. Tune from measurements. Keep high-frequency physics out of database writes. Use match ID, build, rules revision, tick and input sequence to make replay and debugging possible.
- Supabase handles identity, persistent records, lobby presence and low-rate events. Use a trusted matchmaking transaction, short-lived seat reservations and a single result settlement per match. Protect all player data by ownership or membership. Keep administrative credentials off phones.
- First prove phases 01–05 in isolation. Gate public play on 06, core 07–08, reliable reconnect, device and abuse checks in 11, and essential 13 operations. Release 09–10 behind flags after fair rewards work. Open the optional 12 events gradually as population permits. Never split a small queue into every proposed mode at launch.
- Treat times, payout values, network thresholds, rank cutoffs and ad frequency as initial tuning proposals. Record changes against the same test scenarios. No estimated delivery date or service budget has been assumed.

## 01 · Swimming predator

- [x] P01.1 Replace the bank-mounted head with an inbound swimming animal. Check front, bank, passing flank and retreat captures from the race camera. Keep the escape route visible.
- [x] P01.2 Draw a seeded approach station, swim line, depth and timing for each lap. One shared animal per encounter. Test left, center, right, a complete miss and simultaneous victims. Keep clear of mandatory gates and the fork.
- [x] P01.3 Give every pilot the same warning rule, a direction to escape, a growl and a snap. Test a swept bite against moving boats even at boost. Apply hull loss, knockback and slowdown once per encounter. Never single out the local player, leader or a payer.
- [x] P01.4 Verify rolling, depth changes, shields, stealth, weapon hits and team-wide stun. Preserve three weak-point hits, four seconds of safe passage and 50 Lumens. Test a real Trident volley and prevent duplicate payouts.
- [x] P01.5 Add disturbed water, scattered fish, suspended debris and den reveals in suitable darkness, ruins or caves. Make close-escape bonuses measurable and server-verified. Profile on a phone in a six-ship pack. Built and tested on the PC on 25 December: cave dens, fish, silt, bubbles and debris, 25 Lumens for a pilot who flies clear, counted by the host. Live with version 36. Three attacks on a pack of six ran at 60 pictures a second on a warm A56 at detail level 3.
- [x] P01.6 One predator class carries the guardian and the behaviour every later predator shares, proven with a second test predator. A phone that gets its packets late, in bursts or after lost connections sees the same guardian, bites, dodges and stuns as the host at every step.

## 02 · Identity, save data and Supabase

- [x] P02.1 Inventory the mobile entry points, existing credentials by presence only, schema, auth, old duel and matchmaking logic. Identify what can be reused.
- [x] P02.2 Verify deployed migration history, guest login, provider settings, storage and functions. Record only redacted results.
- [~] P02.3 Google sign-in, sign out, switching and deletion tested on 24 December with a simulated Google account. The delete function is live and checked with a temporary guest. The developer linked a real Google account on the A56 with version 24 on 24 December. Sign out and back in on a phone still to be tried. Google is in testing mode until a home page and privacy policy exist. Use automatic guest identity and a pilot name. Build 4 reserves unique names for verified guest IDs. Keep Google and Apple optional for later recovery. Support linking, recovery, logout, account deletion and privacy controls. Check reinstall and identity conflicts on two devices.
- [~] P02.4 Local rules, sync and screens done on 24 December, tested with simulated phones. Applied to the live database and checked there with one temporary guest account. The A56 save reached the live database with version 24. Restore on a real phone pending with P02.3. Model public pilot cards separately from private saves, entitlements and balances. Version ship IDs and inventory, merge offline progress once, resolve cross-device conflicts, and test restore.
- [x] P02.5 Races, seats, inputs and reward ledger tested in a local PostgreSQL 17 and applied to the live project on 24 December. Rooms stay in host memory. Rating tables move to P07.1 with the rating rules. Add forward migrations and rollback notes for rooms, seats, completed races, reward ledger and ratings. Test row permissions with outsider, participant, owner and service identities. Client attempts to write rank, inventory or outcomes must fail.
- [x] P02.6 Verify authenticated sessions and short-lived, single-use seat tickets. Enforce build compatibility, expiry, replay protection and one active seat per account. Test sign-in failure and offline practice.

## 03 · Race authority

- [x] P03.1 Run the actual race simulation headlessly for 2–6 human inputs and 1–3 laps. Use equal start distance, avoid solo-player catch-up rules and keep the race alive after the first finisher. Compare repeated seeds and placements.
- [x] P03.2 Define the input contract, bounds, tick order, stale and duplicate handling, tap delivery and neutral controls on loss. Reject client results, speed overrides and impossible inputs. Exercise invalid and out-of-order messages.
- [x] P03.3 Phones and host compute a race to the last digit, with their own sine, cosine and arctangent and a rules number in the protocol. Verified live: 989 of 989 frames between the PC and the cloud host, and no difference in any A56 race. The confirmed controls are the versioned event stream, so no snapshots of every hull and projectile are needed. Every phone reports to the host whether its race agreed.
- [x] P03.4 Host rooms with a monotonic clock, loading barrier, timeout, synchronized start, race deadline, exact interpolated finish times, ties, withdrawals, spectating and clean shutdown. Six simultaneous crossings, exact ties and close finishes verified in memory. Planned shutdown and abrupt recovery expiry verified in memory. The time limit keeps finished pilots, tested locally. A planned restart of the live host during an A56 race cancelled it without penalty and the next race worked.
- [x] P03.5 The host saves each result, inputs and Lumens through record_race with retries. Verified locally and with a scripted race on the live host. Rating changes follow in P07.1. Persist signed-off results, replay inputs, rules version and seed through one trusted path. Duplicate delivery and retries must produce one reward and rating change. Void a broken race without rank loss.

## 04 · Matchmaking and initial modes

- [x] P04.1 Build a human-only queue with one entry per pilot, cancellation, stale removal, no duplicate assignment and a visible waiting count. Prefer 4–6, allow 2–3 around 25 seconds, never start alone. Offer practice or continued waiting if alone. Verified on the private single host. Cross-host reservations are part of P04.2.
- [~] P04.2 Ranked matches by rating since 25 December. The longest waiting pilot gets the closest rivals, 100 points at once, 5 more each second, everybody after a minute. Quick Battle takes anybody. On the live host since 25 December. Open: region and ping, which need a second race host in another country and the developer's word on its price. Match by region, measured ping and skill, widening skill tolerance with wait. Test unfair connections, concurrent reservations and disconnects during ready-up. Keep Duel at two, allow Quick and Ranked seats 2–6.
- [~] P04.3 New lobby with Quick Battle and Practice done on 25 December and checked live on the A56. Practice runs while the search goes on and gives way to the race. Ranked has its own search and button since 25 December, live on the host, and opens after three Quick Battles. Open: Ranked on a phone. Add Quick Battle and Ranked Battle to the dock, plus separate AI practice. Public queue guidance added. Show selected ocean, class, laps, ping and estimated wait. Let a practice session yield to a ready check.
- [~] P04.4 Rooms with 1–3 laps, 1v1, ready pilots, a place held for five minutes and host transfer done on 25 December and checked live on an A07 with a scripted friend. Then a room between the A56 and the A07, entered with the code. The SHARE button still to be tried between two phones. Original wording: Add 1v1 challenges and private rooms with invite codes, room sharing, host transfer, 1–3 laps, ready indicators and rematches. Exclude private farming from public ranks. Large code, copy and native invite implemented. Direct Join Room tested on private and public results in Flutter. Device sharing check pending.
- [x] P04.5 Every online race is fair: a pilot chooses an owned ship, its strengths and special count, upgrades and perks do not. Measured and tested locally, then checked live on the A56 on 25 December. No Open Class with upgrades, because a save is only the phone's claim. Original wording: Open Class uses owned equipment. Ranked normalizes performance budgets and upgrade levels while preserving handling differences and ship specials. Test all eight builds for competitive balance. Keep rewarded trials casual.
- [~] P04.6 Online 16 A56 and S21 Ultra completed a private race. S21 results recorded. Since build 19 the host runs in Addis Ababa and the A56 has raced a scripted guest through it on LTE and Wi-Fi, trip p95 171 to 185 ms on LTE with build 21. On 25 December the A56 and an A07 finished six races on this host, the last two with a slow download on both. The A07 was on the hotspot of the A56, so two phones on separate networks are still to be tested. Demonstrate a real internet match with two devices and no other users, then test three through six clients across regions. Record queue time, start skew, disconnects and identical results.

## 05 · Synchronization and fair play

- [~] P05.1 Local steering and climb preview with acknowledgement-based correction verified in memory at 30/60/90/120 Hz. Rival catch-up smoothing checked across 54 in-memory jitter replays at 30/60/120 Hz. Host clock alignment and bounded playback compensation passed 54 local drift/jitter comparisons. Online 16 S21 real race showed 1282 ms p95 acknowledgement and 445 empty updates. Per-stage timing for upload, host, download, buffer and freezes added after build 16 and checked on loopback with injected delays. See [measurements](ONLINE_16_S21_PERFORMANCE.md). Build 21 glides up to 0.4 s over missing packets, no visible freeze in two A56 LTE races with gaps up to 167 ms. A56 Wi-Fi gaps up to 1.3 s remain, cause unknown. On 25 December two phones on one weak mobile connection got the race up to 3 s late and froze for almost 9 s, unplayable. Postponed by the developer, see the log.
- [x] P05.2 Local simulations verified contested pickups, missile locks, collisions, shield timing, synchronized guardian encounters and finish order. Two and six seats at 40/100/200 ms one-way delay, jitter and 0/2/5% simulated loss with ordered retransmission. Real network validation remains separate.
- [x] P05.3 Done on 25 December. A pilot has 15 seconds to return after losing the connection, pressing Home or closing the app, and the race is caught up exactly. Proven live on the A56 for Home and for a closed app. Changing from Wi-Fi to mobile data during a race was not tried on a phone. Earlier work: neutral controls, bounded background grace and five-second in-process replay recovery verified on loopback and with scripted internet clients. A07 Wi-Fi short return and timeout observed against one scripted guest. Ordered 150-packet loopback burst and build 10 A07 Wi-Fi 150-tick recovery verified. A56 cellular Home return verified with scripted guest recovering through finish. Build 11 mixed compression and replay passed locally. Isolate phone socket on shared A56 hotspot, then verify network handoff and full snapshot recovery. Local individual departure checks passed for 300 neutral ticks, immediate voluntary forfeit, DNF without placement, replay, continued racing and requeue. Validate on devices later. Avoid invincibility or duplicated controls. No hidden ranked AI.
- [~] P05.4 Limits against misuse, leaving before the start, repeated grid breaking and a win-trading report done on 25 December. Who handles reports and appeals is the developer's decision and belongs to P10. Host restart cancellation verified locally without individual penalties. Audit impossible speed, health, boost, cooldowns, malformed packets, forged results, collusion and repeated win trading. Keep evidence and appeals. Test disconnect abuse and match cancellation.

## 06 · HUD, spectators and results

- [x] P06.1 Done with version 31 and checked live on the A56, except flags, which stay optional because they need a country from the pilot. Show live position and a legible six-ship progress rail, player colors, callsigns, optional flags, nearby warnings, gaps ahead/behind, ping, lap splits, records and final lap. Check small screens and safe areas.
- [x] P06.2 Message priority, overtakes, rival hull and guardian order done with version 32 and raced live with three pilots on 25 December. Apex Trident launch and hull response checked locally, build 14 installed on A56. Build 13 revised seven devices and effects. Slipwarp retained. All eight local chase-camera outcomes and action slots checked. A56 build 12 replay matched 37 activations across all eight items. Nearest guided volley gets a directional warning. Verify incoming volley warnings and cue priority on phones. Show targeting, rival health, incoming missile direction, creature cues and overtakes. Prioritize urgent cues during multiple attacks. Keep controls and the next opening clear.
- [x] P06.3 Watching rivals, podium, exact gaps and photo finish done with version 32 and checked live on the A56 with three pilots on 25 December. A real photo finish has not happened yet, only in tests. Six local clients agree on timed results and shared places. Joint victory UI tested locally. Verify spectating and reconnect results. Add exact gaps, photo finishes, underwater podium and winner showcase.
- [x] P06.4 Results show counts, titles, saved Lumens, personal records, a rematch vote, a new search and a victory card to share. Verified live with scripted pilots and on the A56. Hits are counted instead of accuracy. The rank change follows in P07.1 and P07.2, XP and unlocks in P07.4.

## 07 · Rating, leaderboards and profiles

- [~] P07.1 Rating rules tested locally and live in the database since 25 December. The first five ranked races count as placement. A ranked race of two scripted guests on the live host gave 1027 and 973 points. Open: ranked races of real pilots. Use placement matches and opponent-strength-adjusted ratings normalized by field size. Test favorites, upsets, ties, forfeits, two-player rematch farming and six-player finishes.
- [~] P07.2 Eight ranks with emblems, a promotion animation, the highest rank and wins in a row built on 25 December, live in the database, not seen on a phone yet. Open: champion badges and season history, which need the seasons of P12.1. Implement Reef → Current → Trench → Abyss → Kraken → Leviathan → Hadal Elite → Ocean Sovereign. Add promotion animations, emblems, highest rank, win streaks, champion badges and season history.
- [ ] P07.3 Build paginated global, country and friends standings by week, month, season and all time. Include personal neighbors, wins, streaks, championships, combat, predator hunting, submarine records, fastest laps and full runs per ocean. Separate rules revisions.
- [~] P07.4 A pilot sees their own profile since 25 December: rank, highest points, wins in a row, races, wins, rate, best time, combat numbers, the ship flown most and the last five races. Open: everything others may see (visibility controls first), pilot IDs, avatar, country, frame, level, trophy shelf, achievements, favorite power. Add pilot IDs, moderated names, avatar, optional country, animated frame, level, favorite sub, rank, trophy shelf, achievements, recent matches, wins, rates, overtakes, damage, dodge and predator stats, favorite power and records. Respect visibility controls.
- [ ] P07.5 Support profile comparison and eligible challenges. Test board ties, hidden profiles, pagination and season resets. Award top-100 frames and world champion recognition from verified standings.

## 08 · Friends and rivals

- [ ] P08.1 Search by pilot ID or name, requests, presence, invitations and recent racers. Rate-limit requests, respect blocks and test offline recipients.
- [ ] P08.2 Mark favorite rivals, display head-to-head records, offer rematches, opt-in friend record alerts and challenge recorded ghosts.
- [ ] P08.3 Add quick communications, underwater emotes, mute, report and blocking. Build moderation review before enabling public communication.
- [ ] P08.4 Introduce optional crews, roles and team boards once group queues can sustain them.

## 09 · Progress and customization

- [ ] P09.1 Daily and weekly missions with transparent reset times. Trial Lumen awards for three finishes (150), victory (200), five missile dodges (100), predator escape (150), three maneuvers (120), clean finish (300), higher-rank upset (250) and perfect lap (200). Simulate earnings before enabling them.
- [ ] P09.2 Track daily gifts, weekly collections, achievements, welcome-back rewards, submarine mastery and community goals. Verify one claim per eligible account and period. No penalty for taking breaks.
- [ ] P09.3 Create cosmetic inventory and previews for metallic, carbon, camouflage, bioluminescent and guardian skins, engine colors, wakes, torpedoes, shields, lighting, hull numbers, flags, decals, crew insignia, avatar frames and victory animations. Test visibility and identical hitboxes.

## 10 · Advertising and optional purchases

- [ ] P10.1 Review consent, age and regional requirements, app-store rules and current ad network policies before release. Start with test ads, consent handling and opt-out paths. Keep normal play and base rewards available when declined or unavailable.
- [ ] P10.2 Implement clearly labeled opt-in bonuses for completed races, daily claims, missions, weekly challenges, event cosmetics, welcome-back rewards and victory XP. Show the exact extra reward in advance. Grant only nontransferable in-game value.
- [ ] P10.3 Add casual submarine and skin trials, daily showcase tests, cosmetic materials, profile decorations and sponsor tasks. Never sell competitive advantage, ranked revives, ad clicks or guaranteed wins.
- [ ] P10.4 Verify eligible reward callbacks on the server, bind them to account and placement, deduplicate and reconcile late or offline grants. Test cancellation, duplicate callbacks, missing inventory, no fill and SDK failure.
- [ ] P10.5 Trial capped interstitials only at a natural break after 3–4 races. Protect beginners, suppress after rewarded views, and never interrupt play, result claims, matchmaking, readiness or rematches. Gate native lobby ads separately and keep them away from controls.
- [ ] P10.6 Add mediation, remote caps and kill switches, optional ad removal, premium cosmetic shop, seasonal cosmetic pass and purchase restoration. Track revenue per region, impressions, completion, fill, retention and complaints together.

## 11 · Performance and reliability

- [~] P11.1 A56 build 12 short six-seat replay measured 58.64 fresh FPS at Android thermal status 3. Full A56 three-lap soak pending. A07 five-race soak complete. Fresh world pacing missed the proposed 95% window in builds 7–8. Build 8 matched L1/L4 guardian cues at sampled ticks. Local fixture rendering and matched captures available via the [adaptive plan](ADAPTIVE_PERFORMANCE_PLAN.md). Benchmark six racers, stacked effects, guardian and three laps on low- and mid-range Android and iOS devices. Target 60 FPS on capable devices and stable 30 FPS on lower-end phones. Record frame percentiles, memory, battery, heat and bandwidth. Open since 25 December: the home screen plays a 3D race without end and used a whole core of the idle A56.
- [~] P11.2 First adaptive Shelf controller in build 4. Android heat signal and half as many pictures in menus and 30 FPS races since versions 30 and 31. iPhone heat signal and dynamic resolution in the other oceans open. Tune dynamic resolution, opponent detail, culling, texture lifetimes, packet size and snapshot frequency. Retain identical collision and timing rules at every quality level.
- [ ] P11.3 Exercise multi-hour sessions, network transitions, crashes, backend outages, clock drift, old clients and interrupted settlement. Verify alerting, recovery and safe rollback against a staging environment.

## 12 · Seasonal play and expansion

- [ ] P12.1 Pilot six-week seasons with rank rewards, exclusive skins, Hall of Fame and permanent champion records. Schedule weekend tournaments and weekly ocean championships.
- [ ] P12.2 Rotate 2v2 and 3v3 Team Warfare, Elimination, Survival Race and multi-race Championship. Publish scoring and tiebreaks. Monitor queue fragmentation.
- [ ] P12.3 Add Time Attack with verified ghosts and cooperative Guardian Hunt. Schedule special invasions, community bosses, country competitions, double-Lumen weekends, weather and lighting variants and future ocean launches.

## 13 · Operations and release

- [ ] P13.1 Set up restricted staff access, audit logs and a dashboard for online pilots, active rooms, registrations, daily/monthly users, retention, session length, countries, popular ships and oceans, ship win rates, latency and crashes.
- [ ] P13.2 Monitor ad revenue, impressions, completion, grants, server load and cost per race. Set alerts and test independent switches for matchmaking, settlement and ad placements.
- [ ] P13.3 Support investigation, bans and appeals, tournament scheduling, season rewards and remote events. Test permissions and record administrative changes.
- [ ] P13.4 Run a closed two-device test, then a six-device beta, then a staged rollout. Document host region, operating budget, support owner, backup restore and rollback. Preserve offline racing if the service stops.
