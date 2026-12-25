# HADAL online battle work log

Append dated entries with task IDs, files, evidence, blockers and the next check. Link to stable tests rather than treating generated captures as source files.

## 2026-12-18 · Baseline and dependencies

- P02.1 verified. The main app initializes Supabase through `lib/main.dart`. The standalone `lib/shelf_preview.dart` launches local RaceConfig. The current multiplayer repository and `supabase/functions/matchmake-elo/index.ts` assume one opponent, and the repository can return WARDEN-AI. The existing DuelPacket sends position and health directly. Keep these legacy paths isolated from the ranked Shelf queue.
- P02.1 verified. `supabase/migrations/001_hadal_schema.sql` describes profiles, queue entries and two-player matches. The auth adapter supports anonymous sign-in and identity linking. Its profile payload uses legacy pod/deck fields. Shelf race setup and the verified economy still need mappings. Ad plumbing exists in `lib/features/monetization/ads/ad_service.dart`.
- P02.2 blocked. The local Dart defines contain a URL and anonymous client key. A read-only request for auth settings failed at DNS with HostNotFound. Control hosts for Supabase and pub.dev resolved. Retry the configured host, compare the project reference with the project dashboard and check its status. The cause is unconfirmed. No remote deployment, database write or sign-in attempted.
- Next check — reproduce the moving encounter from both banks and at boost. Build the race authority against the pure Dart simulation while live verification is unavailable.

## 18 December 2026 — Moving guardian, local rooms and restored project

- P01.1 verified in the race renderer. The guardian swims toward the pack, changes depth and direction, passes by and can withdraw stunned. Review the approach, close pass and retreat under `build/descent_snapshots/shadow_reef_*.png`. The retreat test forces stun for a reproducible camera view. A live playthrough on the phone is still pending.
- P01.2 verified in `test/sunlit_shelf_test.dart`. Sampled 64 seeds over three laps with 33 points per swim. Checked varying speed and depth, both sides and center, obstacle clearance and an encounter that misses everyone.
- P01.3 and P01.4 verified at simulation level. The warning, HUD direction and sound events follow the moving encounter. A swept crossing checks each pilot once, including boosted groups with different seat orders. Tests cover evasion, altitude, roll, shield, cloak, a real Trident volley, three hits, a four-second opening and the 50 Lumen payout. Phone audio and cue timing over a network remain device checks.
- P03.1 and P03.2 verified in `test/battle_room_test.dart`. Repeated seeded inputs on equal grids for two through six seats across one to three laps. Matched snapshots and places through the last finish. Tested seat binding, bounds, extra fields, stale sequences, merged button taps and neutral steering after lost input. All pilots use Nami and ROV-7 for this test.
- P03.3 and P03.4 in progress. Ran `dart --packages=.dart_tool/package_config.json tools/battle_smoke.dart` with 2, 3, 4, 5 and 6 local WebSocket clients. All agreed on the countdown, seed and final order with acknowledged controls. This is a one-lap test with a manual clock. See [the protocol](../server/README.md). The host supports real time at 60 steps and 20 frames per second. Complete effect state, combo controls, precise ties, recovery, spectating and settlement are open. A disconnect currently voids the room.
- P04.1 in progress. Tested cancellation, duplicate entries, overflow and waiting alone. Six start immediately, four or five wait up to 4.5 seconds and two or three start after 25 seconds. This queue uses local sockets. Add authenticated reservations, stale removal and the waiting screen.
- P02.2 updated after the project was restored. DNS recovered. `./tools/check_battle_backend.ps1` received HTTP 200 from Auth settings, zero-row checks on profiles, matchmaking_queue and matches, and the matchmake-elo OPTIONS request. Preflight does not establish that matchmaking runs. Anonymous, Google and Apple sign-in reported disabled. Guest access is blocked. The public client key cannot verify migration history or configure providers. Storage, policies and a real login remain unverified. No account, provider, data or schema changes made.
- Verification — 96 selected Flutter tests passed. After extending the guardian checks, all 16 Shelf and rendering tests passed on rerun. Targeted Dart analysis passed. Installed the independent offline profile build `build/HADAL-Shelf-Inbound.apk` over USB and matched the installed APK SHA-256 to the local file. No phone frame rate or internet race has been measured.
- Next — connect the Shelf client to the local room behind a development switch, finish the snapshot contract and compare two rendered clients. In parallel verify the intended guest policy and deployed migrations with project administration access before attempting authenticated two-device play. Keep offline play as the default. No ranked results or ad rewards are live.

## 18 December 2026 — Live permission review and Shelf account check

- P02.2 reviewed the configured HADAL project via the Supabase connection. The three tables and six original policies match migration 001, which was already present without a deployment history entry. Do not blindly replay 001 on the linked database. It restores broad policies. No storage buckets or custom Auth user triggers were present. The existing matchmake-elo v2 function verifies JWTs and uses server credentials for the legacy queue. Its two-player protocol remains isolated from the new service.
- P02.5 applied `20261218113440_guest_boundaries` to the live project after isolated PostgreSQL 17 tests. No player rows were edited. Profile reads are owner-only and client inserts and updates are limited to ID and loadout columns. Only the server can assign queue entries, ratings or match results. Clients can cancel their own reservation. The legacy trigger functions no longer grant direct execution to clients. Verified the recorded migration, effective privileges, ownership checks and empty security advisor results. A fresh warning-level issues check returned no findings.
- Reproduce the local role tests via `./tools/test_guest_boundaries.ps1` and inspect policy metadata using `supabase/checks/guest_review.sql`. Covered a signed-out caller, owner, outsider, participant and service role, plus repeat application, insert and update restrictions, loadout upsert and queue cancellation. The live public-key HEAD checks now expect 401 on all three private tables. Auth settings and function preflight still return 200. No service keys belong in the client. For rollback, disable guest entry and revert the optional dock control first. Keep client writes restricted and restore only an individually verified missing grant through a corrective migration. Room and settlement tables remain pending.
- P02.3 implemented opt-in session verification and create-if-missing profile sync for the standalone preview. Returning pilots keep their loadouts. The normal start button still opens local practice. Targeted Dart analysis and six Flutter tests passed. The widget test simulates success, disabled access, duplicate taps and network failure. Google, Apple and guest sign-in still reported off during this check. No live guest session was created.
- Next — enable anonymous sign-ins in the project dashboard for the test, verify the same pilot returns after a cold restart and compare a second independent session. Add bot protection before public release. Connect the clients to the local room only after distinguishing profile readiness from an actual multiplayer connection.

## 18 December 2026 — Android profile build

- P02.3 built `build/HADAL-Shelf-Guest.apk` with the publishable client settings and verified the package name, internet permission and installed SHA-256 over USB. The separate HADAL Shelf preview launched successfully. Three short race samples reported 36.1, 44.0 and 42.3 FPS. This is an offline baseline. The live guest switch was still off at the final check. No verified sign-in or multiplayer race on the phone yet.
- Next — after enabling anonymous sign-ins, tap Guest sign-in from the dock. Verify profile creation and cold-start reuse before testing a second independent pilot. Keep the normal offline start available.

## 18 December 2026 — Live guest verification on Android

- P02.2 passed. Authentication settings returned guest enabled, Google and Apple disabled. Unsigned table requests still received HTTP 401. The earlier migration, storage, policy and function checks are recorded above.
- P02.3 verified Guest sign-in from the idle dock over USB. The signed-in preview confirmed its profile. Anonymous and matching profile counts each rose from zero to one. After a cold restart the button read Guest sign-in again, then confirmed Guest verified on tap. Both counts remained one. This tests reuse on one installation. Account recovery, linking and reinstallation are still pending.
- P02.6 next — validate the race host with separate sessions, single-use tickets and duplicate-seat rejection. Keep credentials and account identifiers out of race frames and logs.

## 18 December 2026 — Authenticated local race

- P02.6 passed on one local authority. The command-line host verifies access tokens with Supabase Auth and exchanges them for random single-use tickets valid for 15 seconds. The host derives seat ownership from the verified user. The offline test constructor is separate. No passwords, access tokens or user IDs are in this log.
- Ran `tools/guest_battle_smoke.dart` with local fixtures, then once with `--live-guests`. Invalid sessions, mismatched builds, expiry, replacement, replay and second connections were rejected. Two real, independent guest sessions received equal countdowns, seed, input acknowledgements and finish order over local sockets with a manual clock. Both test sessions signed out. The two anonymous Auth records remain without game profiles. The phone's profile was left alone. Earlier dock tests cover failed sign-in and continued practice. Targeted Dart analysis passed and the offline two-client test passed on rerun.
- P03.3 remains open. The 2–6 client protocol regression passed, but the authenticated run used two scripted Dart clients on one computer. No public race service, Flutter network race, settlement or rating updates. See [server instructions](../server/README.md) for the local-only restrictions.
- Next — complete the snapshot and ability state for the Shelf renderer. Connect two Flutter clients under a development option, keep offline practice, and verify both players can finish. Before any public rollout add abuse protection for guest creation, encrypted transport, cross-host reservations, revocation checks and reconnect handling.

## 18 December 2026 — Multiplayer button and shared race

- P04.1 and P04.3 added Multiplayer beside Start Race in the standalone Shelf dock. The USB test screen offers Find Race, verified guest access, an actual queue count, elapsed time, cancellation, retry, unranked standings and requeue. The offline button keeps ship and lap selection. The multiplayer test uses Nami and the ROV-7 over one lap. Ranked mode and remote hosting remain open.
- P03.3, P03.4 and P05.1 connected steering, altitude, weapon, boost, special, roll, knife and combined moves to the local authority. The host waits up to 60 seconds for all clients to load. Build shelf-2 sends the exact per-step controls in ordered frames. The client runs the shared simulation from the same seed, corrects hull data from the server and uses its own seat for the camera and HUD. A race cannot be paused locally or grant offline rewards. Prediction and mid-race restoration remain open.
- Checks on this computer — 25 Flutter tests passed across the dock, host, Shelf simulation, input and legacy race simulation. The new shelf_client_smoke test with local identities agreed on all events, places and times at two and six seats, verified delayed loading and voided a disconnected room. The server remains local. See the [USB procedure](../server/README.md).

## 18 December 2026 — Android USB match

- Installed the ARM64 Shelf preview alone and matched the device APK hash to the build (F773D324…7A39EA00). P04.1, P04.3 and P05.1 reached an end-to-end test with one Android phone and a separate scripted Dart client on Windows. Both used real Supabase guest sessions over a private USB tunnel. The first pilot remained alone at 1/6 after 42 seconds. No AI joined automatically. The manually launched peer joined after that wait, the course loaded and the race ran on the host's real clock.
- Phone and test client both showed P1 winning in 45.294 s and P2 finishing in 46.767 s. The peer observed phone steering or maneuver input, three movement events and eight combat contacts. Local screenshots in the ignored build directory are shelf-usb-queue.png, shelf-usb-race.png and shelf-usb-result.png. The scripted peer signed out. One unused anonymous Auth record remains without a game profile. No standings, currency or rewards were written. The two devices were a phone and a computer. A two-human match and public internet deployment remain unverified.
- The 2–6 socket regression and simulated-identity admission tests passed again. Next, remove outdated offline-only guest copy, offer practice directly from the solo queue, verify cancellation and rejoining, then test two independent Android installations and interruption recovery.

## 18 December 2026 — Queue lifecycle

- P04.1 verified on a single local host. The queue only admits verified pilot sessions on the USB host. No automatic opponents. The first player can choose Leave & Practice, which closes the socket before returning to the dock's own offline race setup. The sign-in confirmation now only states verification status.
- Seven dock and room tests passed on rerun. The local WebSocket regression in tools/shelf_client_smoke.dart checked a 45-second solo wait, duplicate refusal, cancellation, count changes, released seat reuse, the 25-second two-pilot threshold, a 60-second loading timeout and disconnection. Two and six simulated client views matched on 139 and 444 events respectively, including identical results. No live Auth sign-ups for these tests.
- Next, test the refreshed preview and two independently controlled phones. Keep P04.3 open for ranked mode, ping, wait estimates and a ready check from active practice. Validate short connection loss and state restoration before offering remote competition.

## 19 December 2026 — Private internet test

- P04.6 started. A dedicated loopback host on 18789 uses ngrok with inspection disabled, HTTPS tickets, WSS races, an invitation embedded in the private build, and a host public key to wrap guest sessions. Preview access can be extracted from the APK. Keep it private and unranked. This is a temporary test service.
- A request without preview access returned 403. Two scripted clients on the development PC used the external hostname with real Supabase guest sessions. Both recorded P1 45.372 s, P2 45.909 s, ten contacts and matching order. Both signed out, leaving two anonymous Auth records without game profiles. No ranking writes. Next verify the internet APK and race on separate physical phones.
- After a Windows memory failure, one Gradle worker with a smaller heap built build/HADAL-Online.apk. Checked the embedded host and public configuration. Installed on SM-A566B, matched SHA256 B5DDC15126AC2283F64DAC370C4A87A6878CB2827902BC6D28CB95C8D1A012A9 and observed Online Test waiting at 1/6. No USB forwarding for this build. Next install on a second phone and compare both result screens. If the private host stops, run tools/start_shelf_internet.ps1 on this computer.
- P04.6 installed the same APK on SM-G998U and verified its hash against SM-A566B. Android reported a successful cold launch. The external ticket endpoint responded 403 to a request without preview access. Next join Find Race from both phones and compare finish times.
- P04.6 and P05.1 — [A56 live review](A56_RACE_REVIEW.md) captured two-player internet gameplay and a result on one phone. Raster p95 reached 96.7 ms at 14.8 FPS. Next profile repeated laps without recording and compare both clients' results and input acknowledgements. No gameplay changes during the review.

## 21 December 2026 — Online frame pacing

- P05.1 separated held input sampling from painting, sends neutral immediately, buffers one extra three-tick packet and limits catch-up after starvation. Online Shelf world rendering uses 720/600/480 pixel heights under pressure, retaining native UI and simulation. Offline play retains direct drawing.
- Targeted Dart analysis passed. Manual-clock socket tests verified steering with no paint calls, release, regular 60 Hz playback and recovery after starvation. Two and six simulated pilots matched on 205 and 592 events, placements and times. Next verify rendering and sustained FPS on the A56 without recording. Prediction, network timing and a second phone comparison remain open.
- P04.6 / P05.1 installed build/HADAL-Online-Smooth.apk on SM-A566B and verified SHA256 E76011F88F4AE17018C77C12B5207F3609648FA42D3EAA28FD50C52D56E0984E. No screen recording. A56 versus scripted desktop through the public tunnel, unranked. First result P2 44.525, P1 44.745, 12 contacts. A late 240-frame window dropped to 20 FPS with 46.2 ms raster p95. Attempt two voided on a desktop frame validation error. Added peer logging of tick and pending count afterwards. The retry showed P1 42.065, P2 44.459, one contact, eleven frame windows at 57.5–59.8 FPS. Both completed results matched the phone. The three test guests signed out, leaving Auth records without profiles. Local evidence in build/smooth-fps.txt. The retry did not reproduce the sync error. Next run repeated heavy combat on both phones and instrument late frames and recovery. No production deployment.
- P04.6 / P05.1 installed the identical performance APK on the connected SM-A055F (Galaxy A05). Device SHA256 matched the A56 build. Cold launch succeeded and the process stayed alive. The tunnel and host were listening and the external ticket endpoint rejected an unauthenticated request with 403. Next compare A05 and A56 in a two-phone internet race.
- 21 December, P04.6/P05.1 — live two-player internet race, Galaxy A05 only instrumented. Victory 46.296 s versus 47.242 s. SurfaceFlinger polls 2–38 captured 1,426 presentation intervals in 44.667 s at 31.93 FPS, median 33.32 ms, p95 34.86 ms, max 52.56 ms. Two longer gaps of about 100 and 84 ms near the boundaries. Flutter gameplay windows 29.3–33.1 FPS, raster p95 27.4–31.6 ms, Android thermal status 0. No video recording. Evidence in build/a05-live.txt, a05-fps.txt, a05-victory.png. Next measure packet timing and input latency separately, reduce A05 rendering cost and compare both results.

## 21 December 2026 — Cross-device planning

- P04.6 finish comparison passed for the supplied two-phone race. Both screens show P1 46.296 and P2 47.242. Seat labels agree. Multi-region tests and start skew remain open.
- P11.1 and P11.2 remain partial. Reviewed existing measurements and dynamic rendering code. Measured nearly identical button swatches and a 47-pixel left border in the supplied A05 capture. See [adaptive performance plan](ADAPTIVE_PERFORMANCE_PLAN.md). Next capture deterministic race fixtures, separate network and presentation timing and check actual viewport insets. No runtime changes, deployment or new device tests in this milestone.

## 21 December — Main app lobby

- P02.3, P04.3–4, P06.1 and P11.1. Main menu entry, local pilot names, anonymous verification on join, live roster, friend rooms, host transfer, public votes and per-race diagnostics. Restarted the idle private host. See [matchmaking](MATCHMAKING.md).
- Local WebSocket tests passed for invalid code, isolated rooms, duplicate and Unicode names, host transfer, public consensus, private start and cancellation. Two and six clients agreed on 184 and 599 events respectively. Next verify the main Android application. Production scaling is planned only.
- Seven Flutter tests passed. The original A56 package accepted the update signed with its matching project certificate. Verified SHA256 6EA26EC0B28454CAEC55FE1ED415A287D021BCB2241BBD6738948243A34EAD76 for build/HADAL-Online-Main.apk. Checked the main home menu and online screen on device. Existing progress retained. Two scripted desktop pilots used --friends via the internet host. Host roster reached loading in 4545 ms. Both reported P2 46.058 s, P1 47.096 s and 24 contacts. Both signed out leaving two anonymous Auth records. Next install the same main APK on A05 and test a human friend race with both Race Stats panels.

## 21 December 2026 · Original app and invites

- P04.3, P04.4, P13.4. Installed build 1 on the physical A05, matched the previous signed APK SHA-256 and verified Android launch. No gameplay measurement in this check.
- Added public matching guidance and a private room panel with native sharing and clipboard fallback. No changes to the host protocol. The existing internet ticket endpoint returned HTTP 403 to an unauthenticated check.
- Prepared 1.1.0-beta.1+2 including new launcher and in-app artwork. Both local version tests passed. Next check Flutter fixtures and a signed upgrade on the A56. No production deployment.

## 21 December 2026 · 1.1.0-beta.1+2 installed

- P04.3, P04.4 and P13.4. All eight local tests across shelf_dock_test and battle_room_test passed, including a 190 logical pixel invite panel, mocked share channel and copy, public guidance, offline return and simulated roster/replay checks. No live multiplayer result claimed.
- Signed original arm64 profile APK build/HADAL-1.1.0-beta.1-2.apk SHA-256 2BDD131B5F7407415331A71E2A503054C30DA71C2B93F5C631D4772C79E16585 matched the A56 installed base. Confirmed Android versionName 1.1.0 and versionCode 2, main dock and offline gameplay on screen. A05 has build 1. No production release or iOS device test.
- Next install build 2 on A05. Confirm the OS share chooser, join by code and capture both Race Stats after a real two-device match.

## 21 December 2026 · 1.1.0-beta.2+3 lifecycle and rejoin

- P04.4, P05.3, P11.2 and P13.4. A05 accepted the requested build 2 update, matched its APK hash and cold launched. USB switched to A56. Installed and verified signed original app build 3 on A56, SHA-256 85A5472B182C5E70494068DF89D88E365A519CA006A98F356F4A30C2652C28FB.
- Real Android A56. AAudio player 71543 in process 32008 transitioned from started to stopped on Home, remained stopped on repeated checks and restarted once on foreground. Repeated Home during offline Quick Race. AAudio stopped, then the race stayed paused at 4.7 seconds on return. Quit the test race to the dock. No device volume changes. Memory remained allocated for live objects. No battery or bandwidth savings quantified.
- 14 Flutter tests passed including private/public results, crossfade, pending load, mute, grace timers and offline return. The initial legacy audio fixture encountered three missing optional pod sprites. Added a bundle manifest check for the legacy renderer after packaging. This separate fallback change is in source for the next build. No live online race or production deployment. Next verify build 3 on A05 and test sharing and a real two-device match. P05.3 full snapshot reconnect remains outstanding.

## 21 December 2026 · P13.4 A05 upgrade

Build 3 installed on A05. Installed base SHA-256 matched the signed APK and Android confirmed cold launch in 4075 ms. Both devices now have build 3. Next verify sharing and rejoining in a live two-device match. No production deployment.

## Pilot identity and race entry · build 4 preparation

- P02.3 and P04.4. Applied 20261221195316 to the connected project. Transactional checks rolled back after same-owner rename, cross-user read isolation, NFKC/case collision and Amharic insertion. Anonymous authenticated pilots can manage their own row by design. Existing local names claim on next connection.
- Local WebSocket suite rejected duplicate names, preserved private isolation and verified 191 events for two pilots and 637 for six. Added launch stages and viewer-seat recognition. Next verify Flutter UI, updated preview host and hardware. No public rollout.

## Build 4 · identity, replay and initial adaptive rendering

- P02.3 and P04.4. The first two live scripted attempts exposed a stale fixture expectation and an actual ordering bug. Changed the host to send the shuffled seat roster. Two scripted internet clients then verified their own seat identities and agreed on P2 43.893 s, P1 46.084 s, 16 combat contacts. All six anonymous test sessions signed out, leaving test Auth records. The successful race was through the private host, not a human match or public deployment. Clients prior to build 4 need an upgrade for this host.
- P11.1 and P11.2. Offline seeded input fixtures and per-second state matched across five simulated schedules. Separate loopback tests after the shuffle fix agreed on 170 and 649 events. See the adaptive plan for modes and scope. Next confirm the APK on real hardware, time presentation and compare matching scenes.

## A05 build 4 · private internet measurement

- P02.3, P04.4, P11.1–2. Signed APK CFD166B866EC61684E2529E7E18958CBAC652F0FD80A00027F57A6D407578EA2 verified installed. A05 vs scripted internet peer, not two human players. Observed loading artwork, local mint badge at the hull, rival and matching finish P1 43.563 s / P2 47.184 s. Race Stats seed 70465347 showed 25.4 FPS, world 25.3, p95 UI 34.8 ms, raster 37.2 ms, acknowledgement 844 ms and packet gap 391 ms. Compositor window 15.07 seconds averaged 25.95 FPS, p95 50.24 ms, worst 99.65 ms including a screenshot. First 20 Flutter tests passed. Target missed. Build 5 will use compact hull geometry and less wake detail under load. Retest before generalizing.

## December 22 · P11.1 local rendering benchmark

The offline test shares BattleSession.stepConfirmed with playback. Two pilots for one lap and six for three laps matched saved events, hull motion, phase and order across adaptive, legacy and direct. The six-seat fixture had 29 aligned race samples per path. Host software recording plus readback p50/p95 was 1068/1698 ms adaptive, 1355/1843 ms legacy and 1836/3104 ms direct. All 24 PNGs decoded. Five simulation schedules matched and 12 regression tests passed. No network race, phone benchmark or deployment. P11.1 stays open. Next measure the same scenes on both phones with profile timing, HUD and rematch memory.

## December 22 · P11.1 A07 device profile

Private signed build 6 installed and hash verified on SM-A075F. Normal game launch checked after the suite. Offline replay only, no network race or deployment. All three race checks matched. See build/a07-b6-profile.json and the seven SurfaceFlinger captures. Two pilots presented 58.46 FPS and averaged 39.1 world FPS. Six pilots completed 8190 ticks twice in 136.515/136.514 seconds with identical order. Presented FPS across three windows per race was 56.67/57.38. Whole-race world draws averaged 36.1/36.0 FPS, ending L4 at 30 Hz. Post-race PSS 387.3/391.8 MiB, swap PSS 53.2/59.3 MiB. No leak conclusion. Next compare the same build and fixtures on A56 and A05 and extend rematch sampling. No policy changes.

## December 22 · P11.1 A07 extended rematches

Build 6 offline device replay only. Five six-pilot races, 15 laps, 682.6 seconds racing, zero checkpoint mismatches. See build/a07-b6-soak-profile.json and 15 compositor captures. Sampled presentation averaged 57.03–57.35 FPS per race including reused images. World draws averaged 33.9–37.1 FPS, all ending L4 at 30 Hz. Post-race PSS 404.2/397.8/392.8/402.6/401.9 MiB. Sampled live skin estimate rose from 39.28 to 41.59 °C, peak 42.25. Battery 35.1 to 36.8 °C, peak 36.9 while charging. Thermal status remained 1 at samples. No progressive memory growth or pronounced slowdown observed. No network or deployment work. Next compare A56/A05 with --six-races 5 and instrument unique world cadence. P11.1 remains open.

## December 22 · P11.1 and P01.6 fresh draws and HUD timing

A07 build 7 offline six-seat run, build/a07-b7-profile.json. Framework fresh-draw cadence at 60/30 targets averaged 57.35/30.24 FPS with 94.75%/89.34% of intervals within 1.25×. At 30 Hz the p95 was 49.61 ms. The proposed 95% gate remains open. Eight lossless L1/L4 captures showed a stale L1 dodge warning at tick 1463. Move the cue update off the 100 ms HUD timer and recheck on device.

## December 22 · P05.3 and P01.6 bounded recovery

Localhost WebSockets, test ticket verifier and manual clock. Two and six clients each recovered three forced drops including one across the finish. The verification run matched 159/626 event sequences, order and finish times. Reused keys were rejected. The expiry case exposed a closed control sink. Fixed the send race and reran the suite including the 300-tick timeout without a false result. See tools/shelf_client_smoke.dart. No host deployment, public traffic or real network handoff. Next validate the matched client and host on physical devices, especially silent stalls, hidden sessions and finish delivery.

## December 22 · P11.1 and P01.6 build 8 verification

A07 signed upgrade, hash and normal launch verified. Offline build/a07-b8-profile.json. Fresh world draws at 60/30 Hz averaged 56.48/30.24 FPS. Intervals within 1.25× were 93.04%/89.68%, p95 33.05/49.61 ms. Third Android compositor sample too short and excluded. All replay checks matched. New L1/L4 images match the local guardian warning at 1400 and clearance at 1463 after synchronizing cue changes. HUD clock variance up to 0.1 s. 34 Flutter tests, five tool tests and targeted analysis passed. Next investigate uneven 30 Hz intervals and verify physical network handoff. No host deployed.

## December 22 · P05.3 private internet recovery investigation

Restarted the idle private preview with the updated host and opt-in seat/tick diagnostics. A07 build 8 over Wi-Fi vs scripted guest, short Home/return. The app showed reconnecting, then expired. Host accepted seat 1 after tick 675 through 909, lost it again and cancelled. A second A07 control failed when the peer reached tick 324 with only 24 played. Both scripted peers in a separate internet control stalled at 1170 and expired. No valid result from those runs.

Kept the five-second recovery window. Removed the shorter upgrade and replay watchdog cutoffs within that window. With the new client two compiled scripted guests over the internet completed a private race, including a forced socket close at tick 483. Seat 0 logged five recoveries and seat 1 four. Upgrades took up to 2593 ms. Both agreed P2 41.679 s, P1 42.663 s. Guest peers signed out. New delayed loopback test and existing smoke suite passed. Real network test with scripted clients only, no production deployment. Next repeat on A07 Wi-Fi. Cellular handoff reserved for A56.

## December 22 · P05.3 build 9 A07 Wi-Fi vs one scripted internet guest

Updated signed build in place, installed hash verified. Five private room starts on build 9. The first three ended early, including script backlog at 312 received / 12 played and 345 / 21, then a recovery expiry. The fourth completed after Home for 1.9 seconds. In build/b8-host.log the race starting hostTick 722959 detached A07 seat 0 at race tick 894 and resumed after 756 through 933 at 934, finishing at 2984. Phone and guest agreed P2 42.064 s and P1 46.701 s. No pilot control inputs tested on the phone. Race Stats seed 80958230 showed 58.2 FPS, 30.5 world FPS, UI/raster p95 14.5/17.8 ms, reply 678 ms and packet interval 152 ms. The fifth used Home 7 seconds. The phone displayed Disconnected while away, hostTick 731069 detached seat 1, 731369 cancelled, peer reported cancellation and no result. Scripted guests signed out. Private preview only, no production deployment. No alternate test listener was started. A07 remained Wi-Fi only. Next diagnose backlog and verify Wi-Fi/cellular switching on A56 when connected.

## December 22 | P05.3 build 10 local playback

Build 9 could reject a valid ordered burst before the next paint. Build 10 pauses socket delivery at 80 queued packets, resumes at 20 or fewer and bounds paused playback to five seconds. Existing sequence checks, 12-step paint limit, host and reconnect deadlines unchanged. The manual host smoke now keeps painting while it waits for independent sockets, checks every client against the host step count and checks a 450-tick burst followed by live traffic. Initial six-seat waits without painting timed out. A second pause per burst depends on delivery timing, so the test verifies pause, every step, empty queue and resumed delivery. Final loopback suite passed including three drops through finish, matching 163 and 638 events for two and six clients respectively. Targeted Dart analysis clean. Next test A07 Wi-Fi against one compiled guest. No production deployment.

## December 22 | P05.3 build 10 A07 private internet race

Verified signed in-place APK SHA-256 on A07. Mobile data off. First room request reported host unavailable. Retry succeeded. One real phone vs one scripted guest, no phone steering. Home 1.9 s and return. In build/b8-host.log hostTick 798446 started, seat 0 detached at race tick 889 and resumed after 762 through 912 at 913. Finished at 2961. Both reported P2 42.898 s, P1 46.323 s. Phone stats seed 523645391, 58.4 FPS, UI/raster p95 14.6/17.4 ms, reply 538 ms, packet interval 146 ms, peak 80 buffered ticks and 136 empty frames. Peer peak 18 ticks, no playback pauses or recoveries, signed out. This race did not reproduce the 80-packet threshold. No host change or production deployment. Next A56 route switching and further stall investigation.

## December 22 | P05.3 build 10 A56 cellular private internet races

A56 updated in place from build 5, signer and installed hash verified. User resolved pilot name conflict. Real A56 against one scripted guest per private race. No phone steering. First start hostTick 815089. Wi-Fi briefly enabled but all sampled routes remained rmnet1. Guest recovery expired, host cancelled at race tick 834 and phone showed cancellation. No verified Wi-Fi handoff. User confirmed cellular only. Wi-Fi off and mobile data on as found.

Second start hostTick 835232 on rmnet2. A56 seat 0 went Home 1.9 seconds and returned, no phone detach logged. Guest seat 1 reached the 240-tick queue bound, paused delivery eight times and recovered nine times, last replay after 2754 through 2922 following host finish. Both agreed P2 42.372 s and P1 45.679 s. Guest signed out. Phone stats seed 832204597, 59.5 FPS, UI/raster p95 9.8/13.4 ms, reply 634 ms, packet interval 137 ms, peak 36 ticks and 34 empty frames. Evidence of ordered burst handling on the guest, not smooth WAN play. Private preview only. Next isolate frequent guest stalls and verify phone-side reconnect during handoff once A56 has both networks.

## December 22 | P05.3 shared cellular uplink diagnosis

The A56 supplies the PC hotspot, so the private host and PC guest also depend on its mobile connection. Never toggle mobile data for this setup. First build 10 test with edge-triggered guest actions still saw two guest recoveries before the interruption. At hostTick 856787 both seats detached at race tick 1306 during the data toggle, then expired together. Data restored on rmnet1. Not an independent phone reconnect test. Keep Wi-Fi off on A56 as requested and isolate the in-app socket in the next test.

Negotiated independent per-message compression for both upgrades and added a one-shot private profile socket probe. Before the APK build, compressed loopback two- and six-seat recovery through finish matched 172 and 580 events. Mixed legacy and compressed cadence passed. Six-seat recovery timed out during concurrent Android compilation. Repeat after compilation with the five-second limit unchanged. No production change.

## December 22 | P05.3 build 11 checkpoint

Final local suite passed. An accelerated test host sometimes reached finish before the requested final detach, or counted expiry before observing detach. The harness now waits for server detach, aligns delivery before fixed outages and near finish, and paints during final replay. No game timeouts changed. Both compression modes shared a lobby. Three drops including finish matched 187 events for two seats and 633 for six, order and times agreed. See build/b11-smoke.log.

Signed in-place A56 build 11 hash verified. Starting the updated local host on 18789 stopped the previous launcher and its ngrok tunnel. A56 seat request failed before play. Automatic approval review blocked tunnel restoration and the user-approved standard launcher. Local server only, no internet or production deployment. Profile probe disarmed by cold restart. Mobile data on, Wi-Fi off. Wi-Fi tests deferred by user. Next restore the approved preview when permitted, then use the private socket probe on mobile only without touching the hotspot. Recurring internet stalls remain unverified.

## December 22 | P05.3 individual DNF and forfeit, local source only

Host and clients negotiate individual departures. An unfinished pilot who chooses Leave forfeits, a lost seat keeps neutral controls for 300 ticks before DNF, and a recorded finish stands. The host keeps the original seat indices, rejects later controls, releases reservations and records the retirement on the precise step for live and replay clients. Results show no time or rank for either departure. Mixed-version and loading cancellations remain compatible. No change to rewards, ranked policy or offline progression.

Local manual-host smoke in build/dnf-smoke.log verified one remaining finisher in a two-seat room, four in a six-seat room after one expiry and one forfeit, a reconnect across the forfeit and a clean requeue. Separate three-drop trials through finish agreed on 166 and 625 events respectively. Nine Flutter tests passed in test/battle_room_test.dart and test/background_test.dart including earned finishes, duplicate departure, labels and rematch navigation. No new APK, device, internet test, preview restart or production deployment. Next local option P05.2 contested pickups. Defer real-network checks until requested.

## December 22 | P05.2 multiplayer fairness in local simulations

The previous pickup loop let roster order claim a cache. Updated rooms require combat=1 in every ready message and confirm it in start. Process timers and shields before attacks, resolve commands before normal movement and use a spatial order for hull contacts. A contested cache goes to the earliest swept entry into its existing reach. Starting inside favors the closer hull. Equal contacts use seed and tick to rotate priority independently of item odds. Slipwarp only collects at the destination. Equal forward lock distances favor the closer lateral rival. Overlapping projectile contacts use the nearest eligible hull. Unchanged item odds, damage, cooldowns and simulation frequency. Legacy rooms, Quick Race and original offline fixtures retain the prior rules.

28 tests passed across multiplayer_fairness_test, battle_room_test and powerups_sim_test, including seat reversal, exact ties, cooldown, shields, locks and three-hull contacts. Mirrored the original off-axis Trident test from +150 to -150 after reproducing a wall clip and weapon hit on tick 20 together. The exact damage check remains in place. Both stored fixtures matched at 15/30/60/90/120 Hz without recording new fixtures. Targeted Dart analysis clean.

tools/shelf_fairness.dart ran 18 in-memory one-lap trials with 2 and 6 pilots, delays of 40/100/200 ms per direction, uniform +/-20 ms jitter and 0/2/5 percent simulated loss. Ordered queues delayed affected messages by one additional round trip. Two independent viewer timelines per trial applied the host-confirmed steps and compared events and state including guardian masks, shots, hulls, caches, order and times. All 35,432 frame comparisons agreed. Host totals included 795 bumps, 766 pickups, 47 shield blocks, 72 guardian warnings and 45 bites. This establishes replay agreement under the model. It does not measure live latency, perceptual smoothness or equal win rates. No sockets, real matches, device changes or deployment. Next local option P05.1 input prediction and correction. User deferred network checks.

## December 22 | P05.1 local steering and correction

Shared the existing fixed-step bank, lateral thrust, pitch and climb calculation between RaceSim and a read-only local preview. Compare pending stick samples with continuing the confirmed controls. Cap history at eight ticks and visual offsets at 12 lateral and six height units. Ease out differences as replay reaches the acknowledged sequence. Stop projecting after 200 ms without tick progress and clear on focus loss, recovery, heavy backlog, stun and finish. Forward travel, contacts, abilities and results remain authoritative. Rivals keep confirmed interpolation.

37 targeted Flutter tests passed including reversal and acknowledgement at 30/60/90/120 Hz. Targeted analysis clean. Both original replay fixtures matched five schedules. The 18 in-memory delay and loss trials ran 30/120 Hz preview updates on separate viewer timelines, with 5,315 and 21,091 frames of measurable bank offset and 35,432 matching state and event comparisons. These checks cover simulation and display math only. No screen captures, live sockets, phones, APK or deployment. Next local work is rival interpolation under jitter and clock alignment. Network testing deferred by user.

## December 22 | P05.1 opponent motion during jitter

Shared the existing confirmed playback clock with the local replay harness. Preserved priming, rates, starvation behavior and 12-step maximum. RivalMotion eases only excess movement relative to the local confirmed pose. Visual limits are 10 lateral, 20 forward and 5 height units with 55 ms decay. Rival rendering, depth sorting, trails and attached effects share the adjustments. Close passes, impacts, rescue, blinks inside bursts, retirement, finish and loss of focus or connection clear offsets. No input or physics changes.

Ran tools/shelf_rival_motion.dart against the original 2-seat one-lap and 6-seat three-lap fixtures at 30/60/120 Hz, 40/100/200 ms one-way delay, +/-20 ms jitter and 0/2/5% loss modeled as delayed ordered retries. Compared RMS second differences of rival position relative to seat 0 over the same in-range samples before and after smoothing. Pooled by refresh rate and loss, reductions for 2% and 5% were 1.5% and 2.4% at 30 Hz, 1.8% and 2.8% at 60 Hz, 4.1% and 5.0% at 120 Hz. Zero-loss paths unchanged. All 54 local runs matched recorded checkpoint positions, order and times. See build/rival-motion.log. All 48 targeted Flutter tests passed and targeted Dart analysis was clean.

Movement math only. No screen captures, sockets, device activity, APK, private host changes or production deployment. Next local option P05.1 clock alignment and bounded lag compensation. Network testing remains deferred.

## December 22 | P05.1 clock alignment and bounded playback compensation

The host optionally includes each seat's input application tick in ackTick. Client timing uses local monotonic round trips minus host batching and a half-tick allowance. Three distinct samples establish sync. The lowest estimated transit in the last 40 samples or two seconds guides gradual corrections. Missing timing on older hosts retains existing pacing. Focus changes, recovery and stale samples reset or suspend alignment. No player timestamps, rollback, changed hit windows or changes to offline play.

Clock correction uses at most four ticks of error at 96-108% playback speed. It cannot advance beyond confirmed steps. Keep the 12-step burst limit. A transit spike over three ticks above the best sample adds one packet of reserve for three seconds. In tools/shelf_clock.dart, 54 two-seat in-memory comparisons covered 30/60/120 Hz, +/-500 ppm drift, 40/100/200 ms each way, +/-20 ms jitter and 0/2/5% ordered retries. Worst viewer p95 absolute clock error was 1.27 ticks (21.2 ms). Mean absolute phase error against a two-packet reference fell from 0.69-0.81 to 0.41-0.49 ticks at zero loss. With retries, mean error increased by up to 0.81 tick while empty playback observations fell in all six loss cases (8349 to 8228 total). These are render samples, not distinct stalls. Asymmetric paths may bias the estimate.

Both original 2/6-seat replay fixtures matched five schedules each. 53 targeted Flutter tests passed and targeted Dart analysis was clean. See build/clock-check.log and build/clock-tests.log. No network tests, device, APK, running host changes or deployment. Next local option P03.4 six simultaneous finishes and tie ordering. Leave real network validation deferred.

## December 22 | P03.4 and P06.3 six-player finish consistency

Local source only. Online crossings use movement speed before post-movement effects and stay within the step. The host keeps stable row order and assigns equal places only for identical unrounded finish times. Corrected HUD places and results agree. Each tied leader sees Joint victory. Close times display up to six decimals. A receipt-time ledger rejects invalid seats, changed finishes, invalid times, out-of-order crossings and inconsistent retirements even while playback trails reception. Offline finish logic, legacy packet format, DNF and forfeit rules, rewards and ratings unchanged.

test/six_finish_test.dart placed six pilots near the line and replayed encoded host packets through BattleSession without sockets. All six views agreed in one- and three-lap dead heats under legacy and fair combat rules. Also checked rescue speed changes, a sub-millisecond decision, shared second, queued finish with DNF and forfeit, and invalid results. test/background_test.dart checked a joint winner on a 640 by 320 layout. All 62 targeted tests passed (build/finish-suite.log). Targeted Dart analysis clean. tools/shelf_replay.dart matched both original fixtures at all five schedules.

No network, phone, APK, live host or deployment work. Older clients still assign sequential places. Next local option P03.4 simulate service restart and verify safe cancellation without invented results. Real reconnect and network testing remain deferred.

## December 22 | P03.4 and P05.4 restart cancellation

Local only. Host stop now blocks new work, voids unfinished rooms once before closing peers and discards recovery seats. CLI interrupt handlers call stop. In test/restart_test.dart six in-memory peers exercised loading, countdown and racing shutdown at 0/3/240 ticks, including duplicate stop and an unavailable peer. A simulated lost process rejected retries until the five-second grace expired. Partial finishes and late packets produced no standings or forfeit. A complete six-way finish awaiting playback survived cancellation. No reward, rating or save writes.

67 targeted Flutter tests passed (build/restart-suite.log). Targeted Dart analysis clean. No sockets, live process restarts, devices or deployment. Actual signal delivery, live reconnect and cross-process restoration unverified. Next local option P03.5 simulate duplicate and cancelled result delivery without persistent writes. Keep network testing deferred.

## December 22 | P03.5 duplicate settlement simulation

Opt-in offline host ledger only. Each registered room gets one immutable result or cancellation. A lost acknowledgement and 100 retries returned the original six-way result with 12 simulated postings. DNF and forfeit got none. A cancelled race rejected late completion and a same-seed rematch counted separately. Restart cancellation also verified. All 15 settlement, restart and finish tests passed (build/settlement.log). Targeted analysis clean.

Room identity lasts only in memory. No durable retry protection, real reward amounts, rating changes, saved progress writes, network or deployment. Next local option verify seed, rules version and recorded inputs against the result before settlement.

## December 23 | P06.2 and P03.3 power-up visuals

Local source and staged Flutter renders only. Replaced the shared activation model and stacked explosions with distinct effects for all eight powers. Matched the pickup symbols to the action slot and guide. The Shelf now draws the hook line. The visual tether pool releases each cable after the existing tow lock. Damage, steering, inventory and input rules are unchanged.

The first pass of tools/powerup_reel_test.dart completed all eight offline scenes (build/power_review/scene.log). Observed a Trident hit, Swarm hit, Nova hit, Aegis block, Anchor snare, Slipwarp activation, Sonar disruption and Hook catch. First captures showed overlapping guided shots and missing test fonts. Next check the spread of the revised volley trails, status labels, incoming warning and cable expiry. No network, devices, APK or deployment.

## December 23 | P06.2 and P03.3 local visual checks

Separated the three Trident and six Swarm launch paths. The visual offset eases away near a lock. Added shield-edge deflection and a single bearing cue for the closest approaching guided volley. Trap owners see TRAP HIT and victims see SNARED. The guide and both race controls share face-on action icons. Race preload now includes only the eight meshes used by projectiles, traps and ship specials.

34 Flutter tests passed with HADAL_RENDER_PATH=direct across sunlit_input, sunlit_loadout, powerups_sim, multiplayer_fairness and powerup_models (build/power_review/direct.log). This includes a full offline race, the held-item slots and verification that a real Pulse-Net cable appears and expires. The separate default-renderer fixture in tools/powerup_reel_test.dart passed all eight staged activation and outcome assertions (build/power_review/review.log). Reviewed marks.png, combat.png and the Aegis warning and break captures 3_30.png and 3_40.png locally. Targeted Dart analysis found no issues (analysis-final.log). Superseded long adaptive widget runs were stopped and both controls tests completed on the direct path.

No network match, host changes, APK, device profiling or deployment. Next check stacked warnings, small-screen HUD contrast, frame pacing and tether expiry in a six-ship pack on devices. Verify both client views against the same host before closing P03.3 or P06.2.

## December 23 | P03.3 and P06.2 A56 build 12 upgrade

Installed 1.1.0-beta.11+12 on SM-A566B over build 11 with the same signing certificate and package. Android retained firstInstallTime. Verified installed base and archive build/HADAL-1.1.0-beta.11-12.apk SHA-256 577C0026556E952EAB2844F867E25216CD2A0E20A543BFC7C87DBD4EF9654F18. See build/b12-verify/install.log. Private profile build with the one-shot replay entry point. No live host or production deployment.

Generated isolated build 12 replay copies under build/b12-verify/build/shelf-replay. Both passed five local schedules. Relative to the older saved fixtures, all 49 two-seat frames were identical. In the six-seat fixture, 130 of 137 frames differed only in the visual tether list after expiry was fixed. Inputs, events, positions, hulls and order matched. Original fixtures unchanged. Next measure short six-seat replay on the phone and return to normal startup.

## December 23 | P11.1 and P06.2 Galaxy A56 short replay

Physical SM-A566B, private build 12, charging. One offline timed segment with six scripted seats, seed 45676 through tick 1800. The first 30 seconds include countdown. 37 power uses across all eight types, one Aegis block, 385 events, zero validation mismatches for the profile checks (steps, phase, order, x/y, hull and event tick/type/participants). No online session. The single-use request was consumed and the regular launch was verified at the dock with the daily gift dialog.

The user requested the short test while throttled. The temporary runner allowed status 3 and stopped at critical status 4. Android protections stayed enabled. Android reported thermal status 3 throughout, skin estimate 43.6 to 44.4 C and battery 34.0 to 34.1 C. PSS samples 571469 to 579387 kB. Auto went to L2 for UI load, retaining a 60 Hz target. UI/raster p95 12.5/7.3 ms. 1579 new world intervals averaged 58.64 FPS, p95 16.72 ms, worst 49.88 ms, 97.59% within 1.25 times budget and 0.51% beyond twice budget. No gaps over 50 ms. SurfaceFlinger measured 59.98 FPS during 18.27 seconds including any reused images.

Evidence in build/a56-b12-profile.json, build/a56-b12-present.json and build/b12-verify/measure.log. This is a short warm-device sample. Next compare a full three-lap run from a cooler start, then verify real two-device cue agreement. No deployment.

## December 23 | P06.2 build 13 visuals

Local renders reviewed in build/power_review/combat.png. Seven 3D pickup devices, new attack wakes, pressure wave, shield plates, vortex, sonar and grapple effects. Retained Slipwarp and simulation. All 11 local tests passed in build/b13-test.log. Next verify the signed A56 update. No network or production changes.
A56 upgraded in place from 12 to 13. Matching signer, installed SHA-256 and unchanged first install date verified in build/b13-verify/install.log. Next check the seven new effects at race speed on the device. Build 12 timings do not measure build 13.

## December 23 | P06.2 Apex Trident

Only Apex Trident changed. Three tapered spear trails converge, the spent lock clears visually and the struck hull banks with fading arcs and fragments. Simulation unchanged. Local chase-camera frames in build/power_review/trident.png and 11 passing tests in build/trident-test.log. Next verify the A56 install and check impact readability during play. No network match or deployment.

A56 build 14 installed in place and MainActivity confirmed running. Signer and installed SHA-256 verified in build/b14-verify/install.log. Local replay in build/power_review/trident.mp4. Next measure frame timing during on-device combat.

## December 23 | P04.6 Online 15

Verified embedded preview settings and upgraded A56 from 14 to 15. Signed APK, installed package and Downloads copy match SHA-256 in build/b15-verify/install.log. Cold launch succeeded. Local port 18789 returned 403 to an unauthenticated request. Tunnel startup blocked by automatic review. Next open the preview tunnel and verify a two-phone private room on separate networks. No internet match or production deployment confirmed.
Online 15 installed on SM-G998U and cold-launched in 2086 ms. Installed SHA-256 matched A56. Local listener and ngrok process present, public ticket checks from PC timed out. Next test a private room over mobile data and Wi-Fi.
Online 16 restored both Supabase public client defines omitted from 15. Verified five settings in compiled APK and matched A56 installed SHA-256 to Downloads copy (build/b16-verify/install.log). A56 mobile data with PC on its hotspot reached a real private room 1/6 via the internet preview. Next upgrade S21 and verify second player joins. No completed match or production deployment.

## December 23 | P04.6 and P05.1 Online 16 live observation

A56 hotspot PC host and S21 Ultra on mobile data, two real players. Room rejoin failed once before a successful join and completed course 347245144. S21 Race Stats showed 60.2 display FPS, 30.2 world FPS, 1282 ms p95 acknowledgement, 210 ms p95 packet spacing and 445 empty updates. [Evidence and interpretation](ONLINE_16_S21_PERFORMANCE.md). Next compare both devices and a separate host connection. Observation only, no game changes or production deployment.

## December 24 | P05.1 per-stage race timing

Local only. No APK, phone, internet match or deployment. Host stamps the arrival of each control and the departure of each frame. Clients split every control into upload, host, download, buffer and playback, record freezes and send one numeric summary at the finish. The internet host writes both phones to build/race-timing.log.

`tools/shelf_timing_smoke.dart` ran two real-time loopback races with 400 ms stalls added every two seconds to one pilot's uploads and the other's downloads. Slowest 5% were charged 361/3 and 358/2 ms upload/download for the first pilot and 15/343 and 14/342 ms for the second. Runs made while the full test suite loaded this PC were discarded. The host ran up to 499 ms late at p95 in those, so a busy host PC is another possible cause of online lag.

The previous acknowledgement figure counts one control per burst and understates upload stalls. TCP_NODELAY is already set by dart:io on both ends. Repaired the outdated slow-resume fixture in tools/shelf_client_smoke.dart, which lacked finish order fields. Version manifest advanced to 1.1.0-beta.16+17.

Next build 17, restart the internet host with this code and repeat the A56 and S21 race on the old network setup, then with the PC on a separate connection. Change one variable at a time.

## December 24 | P04.6 and P05.1 build 17 and the distance to the tunnel

Private preview only, no production deployment. A56 upgraded in place from 16 to 17, installed SHA-256 matched, first install date kept. Internet host restarted from current source with timing on. The PC now uses its own Wi-Fi connection and the A56 uses LTE, not the shared hotspot.

Two scripted guests on the PC raced through ngrok, course 448153701, no phone in the race. Fastest path 350 ms, trip p50/p95 395/464 ms, input to screen p95 592 ms, 4 freezes with a 176 ms maximum. Host p95 tick lateness 8 ms and encoding 0.3 ms. TCP connect p50 from the PC was 179 ms to the ngrok edge and 9 ms to 1.1.1.1. A client on the same PC crosses that distance twice, which accounts for the floor.

Other connect medians from the PC in ms. Cloudflare tunnel region1 9 and region2 92, Paris 103, London 104, Milan 105, Frankfurt 125, Tel Aviv 154, Mumbai 177, Virginia 181, Cape Town 200, UAE 209. A56 LTE ping to 1.1.1.1 over 100 probes lost 16% with p50 55, p95 387 and max 3835 ms. The race stream is ordered TCP, so one lost packet holds back everything behind it.

Not comparable one to one with the Online 16 S21 race. Both the network and the players changed. Next race the A56 against one scripted guest, then test a closer tunnel.

## December 24 | P04.6, P05.1 closer tunnel, A56 race and Shelf combat

Private preview only. Three internet races, same PC host on its own connection, times in ms.

| Race | Fastest path | Trip p50 | Trip p95 | Input to screen p95 | Freezes |
|---|---|---|---|---|---|
| Two scripted guests, ngrok | 350 | 395 | 464 | 592 | 4 |
| Two scripted guests, temporary Cloudflare tunnel (Marseille) | 271 | 309 | 340 | 474 | 1 |
| A56 on LTE, ngrok, course 638780687 | 409 | 493 | 600 | 700 | 4, longest 101 |

The A56 was steered over ADB against one scripted guest. Host p95 tick lateness was 8 ms in all three. Android thermal status 2. The temporary tunnel is closed.

TCP connect medians from the PC and the A56 on LTE. Marseille 84 and 207, Milan 93 and 200, Paris 100 and 219, Frankfurt 109 and 202, Jeddah 135 and 242. A host in one of these places removes the second long crossing. No host was created.

Offline Shelf combat. Rivals had no logic for the pods beside the racing line and collected 5.8 per race against 7.0 to 8.4 on the next three oceans. They now steer for pods and collect 6.4 to 8.0. Clipping a passage costs 22 hull, equal to a head-on. Bot races with a hull breach rose from 5% to 38% (target 30 to 90). The Echo leader stays on the player's route. The new hull rule changes the shared simulation, so the protocol is now `shelf-3` and older builds are asked to update. Saved shelf-replay fixtures need recording again.

Duel bosses now scale with the series. An ace pilot won 30% of 30 duels before and 63% after, with every series winnable. Career tests now run six seeds per event. TapGate tests use their own clock. `sunlit_input_test` did not finish within 290 s on this PC, with or without these changes.

Next race build 18 on the A56, then choose a host region.

## December 24 | P04.6 and P05.1 build 18 and the cause of the long stalls

Private preview only. A56 updated in place to 18, installed SHA-256 matched. Host restarted on `shelf-3`. The first scripted guest failed with "Race host unavailable" on one attempt, the failure also seen on December 23. The second attempt raced the A56 on LTE, course 263345467, both results agreed.

Trip p95 was 1929 ms for the scripted guest on the PC and 1693 ms for the A56. The longest gap between accepted controls was 1134 and 1135 ms for the two seats, so both uploads stopped together. They share only the leg from the ngrok edge to this PC. Host p95 tick lateness was 8 ms and the A56 download excess was 99 ms at p95. This reproduces the December 23 delay and points to the home-hosted tunnel leg, not the simulation, the phone or its rendering.

The client now tries a failed connection three times with fresh tickets. Answers from the host are not retried. Three new tests, the room tests and the loopback suite passed. This fix is in source after build 18. `dart compile exe --target-os linux` produced an 8.5 MB host. It has not been run or deployed.

Next run the host in a European data centre and repeat the same A56 race. That needs an account, a cost decision and a private place for the host key.

## December 24 | P04.6 a race host for a data centre

Local work only, nothing deployed. The host can now run in a container (`Dockerfile`, `server/cloud/main.dart`). It reads its settings from the environment, listens on the platform's `PORT` and prints race timing. It holds no private key, because the platform's own HTTPS address replaces the shared tunnel. The PC and ngrok path is unchanged.

The client asks `/health` for an answer before it takes a seat, so a sleeping host has time to start, and the connecting screen says so after 4 s. Eight connection and room tests passed. The Linux build ran in WSL and answered 200 to health and 403 without the access code. The Docker image itself has not been built here.

Simulation, encoding and compression for a full race cost 2.0% of one PC core with two pilots and 2.7% with six, 39 MB peak. Traffic is 8 to 16 KB/s per pilot. Sockets are not included.

The planned platform is AletCloud in Addis Ababa, free app plan, 0.25 CPU and 256 MB. Its docs say apps do not sleep. WebSocket support is not documented. The PC connects to its website in 33 ms, against 109 ms to Frankfurt. Pushes to the `race-host` branch are releases, because the platform rebuilds on every push and that ends live races.

Next create the app, run two scripted guests through it, then build 19 for the A56.

## December 24 | P04.6 and P05.1 the race host runs in Addis Ababa

Private preview only. The container host runs on the free AletCloud plan (0.25 CPU, 256 MB) from the `race-host` branch. The first image build succeeded. WebSockets work, the HTTPS check passes and a request without the access code gets 403.

Two scripted guests on the PC raced through it, course 346583463, both results agreed. Times in ms.

| Route | Fastest path | Trip p50 | Trip p95 | Input to screen p95 | Freezes |
|---|---|---|---|---|---|
| ngrok to the PC | 350 | 395 | 464 | 592 | 4 |
| Cloudflare tunnel to the PC | 271 | 309 | 340 | 474 | 1 |
| AletCloud, Addis Ababa | 5 | 39 | 70 | 186 | 0 |

Host p95 tick lateness was 7.8 ms, worst 15.7 ms, so the small plan holds 60 Hz with one two-seat race. More simultaneous races are untested. TCP connect was 13 ms at the median from the PC. The A56 took 67 ms including about 28 ms of command overhead.

A restart or deploy of the app ends live races. Players outside Ethiopia have not been measured.

The A56 results follow in the next entry.

## December 24 | P04.6 and P05.1 build 19 on the A56 and Wi-Fi freezes

Private preview only. A56 upgraded in place to 19, installed SHA-256 matched, first install date kept. Steered over ADB against one scripted guest on the PC, all through the Addis Ababa host. Results agreed in every race. A56 times in ms.

| A56 network | Races | Trip p50 | Trip p95 | Input to screen p95 | Freezes | Longest |
|---|---|---|---|---|---|---|
| LTE, build 18, ngrok to the PC | 1 | not recorded | 1693 | not recorded | 8 | not recorded |
| LTE, build 19 | 1 | 79 | 179 | 279 | 2 | 215 |
| Probably LTE, build 19 | 1 | 85 | 184 | 288 | 2 | 167 |
| Wi-Fi, build 19 | 6 | 53 to 55 | 248 to 510 | 329 to 635 | 5 to 10 | 1331 |

The scripted guest had p95 of 62 to 82 and at most one freeze in the same races. Host p95 tick lateness stayed at 7.8 ms. Android thermal status 2.

The freezes are on the A56 Wi-Fi link. With the game idle, 200 of 200 pings to the router returned within 38 ms. During a race the router took up to 1581 ms and delayed replies arrived together. Pings to 1.1.1.1 in the same race peaked at 355 ms. Screenshots were not the cause. Power saving is the suspect, not proven. The shell is not allowed to force the low-latency mode, so build 20 requests it from the app while a race loads or runs (`RaceLink`). Fifteen related tests passed.

Next compare build 20 on the same Wi-Fi with at least three races.

## December 24 | P04.6 and P05.1 build 20 and the low-latency Wi-Fi mode

Private preview only. A56 on build 20, same Wi-Fi, three races against one scripted guest through the Addis Ababa host. Results agreed. During race 1 Android listed the `hadal:race` lock with type 4, so the low-latency mode was granted. A56 times in ms.

| Race | Trip p50 | Trip p95 | Input to screen p95 | Freezes | Longest |
|---|---|---|---|---|---|
| 1 | 51 | 214 | 356 | 5 | 1018 |
| 2 | 50 | 150 | 268 | 5 | 831 |
| 3 | 55 | 219 | 309 | 7 | 917 |

Build 19 gave p95 of 248 to 510 with 5 to 10 freezes in six races. The slow trips look shorter, but the phone was hotter and the samples are small. The freezes remain, so power saving is not the main cause. The lock stays because it costs little and may help.

Also ruled out as the cause: the host, Wi-Fi scans (none ran during the races), screenshots and a weak signal (-50 dBm). In race 3 the guest also had 5 short freezes, longest 165 ms, and one host tick was 100 ms late. Thermal status reached 3, so testing stopped.

Next repeat on a different Wi-Fi network with a cool phone to separate the phone from the access point. Then decide how the client should play through a gap of up to one second.

## December 24 | P05.1 gliding over missing packets, build 21

When packets stop, the displayed positions continue in their last direction, slowing down, for at most 0.4 s. Contacts, pickups, hits and results still come only from confirmed steps. The glide holds before solid rock and is off while the pilot is stunned, breached, rescued or finished, and after a blink. A backlog is worked off as a short fast-forward instead of 12 steps per paint.

Local simulation, `tools/shelf_gap.dart`. Nine real two-seat races per gap at 60 Hz, worst case shown. Every race ended the same as on the host and no ship was drawn inside rock.

| Gap ms | Freeze before | Freeze now | Jump before, ticks | Jump now, ticks |
|---|---|---|---|---|
| 167 | 117 | 0 | 0.3 | 0.1 |
| 215 | 150 | 0 | 1.0 | 0.1 |
| 500 | 433 | 0 | 10.0 | 0.9 |
| 800 | 733 | 167 | 11.0 | 3.0 |
| 1300 | 1233 | 667 | 11.0 | 9.0 |

Largest distance between a glided ship and its true path was 24 units. Ten online test files passed, 58 tests. `tools/shelf_clock.dart` first failed at 200 ms with 2% loss, 1884 empty frames against 1881 between two modes that share this change. Its limit now allows 1%. Empty frames fell 11 to 16% in the 200 ms lossy cases. The cost is a picture 1.1 to 1.7 ticks further behind on those links.

Real network, private preview. A56 updated in place to 21, SHA-256 matched, LTE, one scripted guest, Addis Ababa host, results agreed.

| Race | Trip p50 | Trip p95 | Input to screen p95 | Packet gaps | Longest gap | Visible freezes |
|---|---|---|---|---|---|---|
| 309830345 | 80 | 171 | 281 | 5 | 65 | 0 |
| 649858791 | 86 | 185 | 294 | 5 | 167 | 0 |

The guest on the PC had one visible freeze of 145 ms in the first race, cause not examined. Thermal status 1. Build 21 has not been raced on Wi-Fi.

Next repeat on Wi-Fi, then race with two phones when a second one is available.

## December 24 | P05.1 five races played by hand on build 21

Real network, private preview. The developer played the A56 against the scripted guest through the Addis Ababa host. The network type was not checked, the times match the earlier LTE races. All five races finished with a result.

| Course | Trip p95 | Input to screen p50 / p95 | Packet gaps | Longest gap | Visible freezes |
|---|---|---|---|---|---|
| 537420067 | 182 | 236 / 292 | 5 | 95 | 1, 52 ms |
| 680345800 | 180 | 235 / 293 | 1 | 66 | 0 |
| 122266402 | 188 | 238 / 290 | 5 | 67 | 0 |
| 527696332 | 162 | 230 / 276 | 3 | 100 | 1, 66 ms |
| 463100843 | 207 | 239 / 312 | 4 | 149 | 0 |

Host p95 tick lateness 7.8 ms, worst tick 22.4 ms. No reconnects reported by the guest. Player feedback on steering and hits is pending.

## December 24 | P05.1 lighter online steering, build 22

The developer finds online steering slightly heavy on build 21 and offline steering smooth. Buttons, hits and rock damage feel right, so their rules are unchanged.

Input to screen was about 236 ms at the median while the trip took about 85 ms. Most of the rest was the playback reserve of 7 ticks, plus 3 more for three seconds after any late packet. Both predate gliding. The reserve is now 4.5 ticks and the late-packet rule is gone. A new stick direction leaves on the next frame instead of the 33 ms timer. The tilt preview covers 16 ticks and settles faster. The sideways preview keeps its 8 ticks and limits, so a hull does not appear to clear a rock the host says it hit.

Local simulation, `tools/shelf_buffer.dart`, 12 seeds of 45 s each. Input to screen p50 / p95 in ms. The immediate stick update is not in this model.

| Link | Before | Now | Time gliding before | Now |
|---|---|---|---|---|
| Fixed 3 ms path, 2 ms jitter | 142 / 142 | 108 / 108 | 0% | 0% |
| LTE | 192 / 225 | 125 / 158 | 0.3% | 1.3% |
| Poor LTE, closest to the A56 races | 242 / 292 | 175 / 258 | 1.3% | 8.0% |

No visible freeze in any of them. `tools/shelf_clock.dart` counted empty buffers as freezes. It now glides like the game and counts what a pilot would see, zero in all nine conditions. The gap replay results are unchanged. Eleven online test files passed, 64 tests.

A56 updated in place to 22. No race on it yet.

Next measure two A56 LTE races and get the developer's opinion of the steering.

## December 24 | P05.1 five races played by hand on build 22

Real network, private preview. The developer on the A56 against the scripted guest through the Addis Ababa host. The network type was not checked during play. All five races finished with a result. A56 times in ms.

| Course | Trip p50 / p95 | Input to screen p50 / p95 | Packet gaps | Longest gap | Visible freezes | Longest |
|---|---|---|---|---|---|---|
| 89396796 | 85 / 173 | 170 / 237 | 35 | 250 | 2 | 67 |
| 514468048 | 85 / 171 | 175 / 256 | 26 | 282 | 3 | 248 |
| 624450294 | 94 / 203 | 187 / 260 | 48 | 200 | 2 | 83 |
| 910591349 | 86 / 157 | 173 / 227 | 23 | 117 | 1 | 66 |
| 587979294 | 80 / 182 | 170 / 242 | 35 | 316 | 3 | 83 |

Median input to screen fell from 230 to 239 on build 21 to 170 to 187, close to the simulated 175. The trip itself is unchanged. The smaller reserve exposes more gaps. Visible freezes rose from 2 to 11 over five races, which the simulation did not predict. Its model has no collisions, stuns or walls, and gliding is off or held in those moments. That is the suspect, not yet checked. Host p95 tick lateness 7.8 ms, worst 18.3 ms.

Next hear how the steering feels, then find which moments still freeze.

## December 24 | P05.1 freezes while stunned or broken, build 23

The developer finds build 22 smooth and noticed one or two freezes. `tools/shelf_freeze.dart` now runs 24 simulated combat races with regular packet gaps and names the state of the ship at each visible freeze. Nearly all came from gliding being switched off while the pilot's own ship was stunned or broken. Such a ship still drifts, so it now glides like any other. Rescue, finish, elimination, blinks and walls still stop a glide.

Local simulation, 24 races per row.

| Packet gaps | Freezes before | Freezes now | Farthest a hurt ship was drawn from its true place |
|---|---|---|---|
| 200 ms every 1.1 s | 8 | 0 | 18 units |
| 300 ms every 1.7 s | 46 | 1, at a wall | 42 units |

Ordinary glides were off by up to 214 units on 7 of 131,230 frames. That is not from this change. A blink during a gap is the likely cause, not checked. The gap replay still gives the same race and never draws a ship in rock. The clock check still counts no freezes.

Eleven online test files passed, 66 tests. The signed profile APK is built with SHA-256 `67F6E1E414A5FEB88586814F2AB59AA040F7D8D5EBECC8E0235ADDE30ECCCB27`. It was not yet on the A56 when this was written. No real network race on it yet.

Next install it in place, race it on LTE and compare visible freezes with the 11 in five races on build 22.

## December 24 | P05.1 five races played by hand on build 23

Real network, private preview. Build 23 installed in place on the A56, the installed SHA-256 matches. The developer against the scripted guest through the Addis Ababa host, Wi-Fi off. All five races finished with a result. A56 times in ms.

| Course | Trip p50 / p95 | Input to screen p50 / p95 | Packet gaps | Longest gap | Visible freezes | Longest hold |
|---|---|---|---|---|---|---|
| 80457413 | 81 / 268 | 173 / 410 | 36 | 711 | 2 | 288 |
| 2443717 | 79 / 161 | 163 / 227 | 28 | 117 | 0 | 49 |
| 885560532 | 80 / 215 | 176 / 319 | 45 | 466 | 0 | 17 |
| 436786136 | 83 / 383 | 196 / 504 | 28 | 683 | 3 | 68 |
| 1019358485 | 79 / 158 | 163 / 214 | 40 | 117 | 0 | 50 |

Visible freezes fell from 11 to 5 with 177 packet gaps against 167 on build 22, and more total gap time, 22.0 s against 15.3 s. All five were in the two races that also had a gap near 0.7 s, longer than a glide covers. The summary does not say when each freeze happened, so that link is likely, not proven. Host p95 tick lateness 7.8 ms, worst 20.0 ms.

The phone reported thermal status 3, severe, after the races. Its effect on frame rate or the radio was not measured.

Next get the developer's opinion, then measure heat and frame times during an online race.

## December 24 | Build order and ground rule

The developer paused the heat and freeze work and asked for the open tasks in the best order. [The build order](ONLINE_BATTLE_ORDER.md) lists all 48 of them in eight stages. The plan keeps the only status marks. `python tools/battle_status.py` reads both, names the current task and fails if an open task is missing from the order. The ground rule on fixing causes instead of symptoms is at the top of [AGENTS.md](../AGENTS.md).

## December 24 | P02.5 race results and rewards, local database

Local PostgreSQL 17 only. Nothing applied to the live project.

`20261224143118_race_results.sql` adds races, race seats, race inputs and a reward ledger. One function, `record_race`, is the only writer. It saves a race with its seats and rewards together or not at all. Only the server role can call it, and that role cannot edit or delete a saved result. Pilots read their own seats, rewards and races, without the seed, inputs or rivals' account IDs.

Two parts of the task changed. Rooms need no table, because a room cannot continue without its host. Rating tables wait for P07.1, because their columns depend on the rating rules.

`./tools/test_database.ps1` replaces `test_guest_boundaries.ps1`. It runs the earlier guest checks and the new race checks, each in its own temporary database. Both pass. Covered: 100 retries, two simultaneous deliveries, the same race with changed rewards or inputs, two to six seats, ties, lost connection, forfeit, void races, an account deleted before the result arrives, 16 malformed results without a partial save, and reads and writes as owner, outsider, signed-out caller and server. The rollback in the migration header was run and the migration applied again.

Next apply the migration to the live project with the developer's approval and check its policies there. Then P03.5, where the race host saves each verified result and retries until the database confirms it.

## December 24 | P02.5 verified on the live project

Live Supabase project, with the developer's approval. Before the change it ran PostgreSQL 17 with the two earlier migrations and four tables. `race_results` was applied as version 20261224143118, and the file carries that version. The live `record_race` body has the same MD5 as the tested file. No client role and not even the service role can write to the four tables. Only the service role can run `record_race`.

A check inside a cancelled transaction used three existing guest accounts. The race saved once, its retry returned duplicate, the finisher saw one seat and 60 Lumens and no rival seat, an outsider saw no race, and a pilot could not save a race. Afterwards the new tables were empty and the profile, name and user counts were unchanged. The security advisor adds notes for guest accounts reading their own rows and for the input table having no reader policy. Both are intended.

Next P03.5. The race host saves each verified result and retries until the database confirms it.

## December 24 | P03.5 the host saves results, local tests

Local only. The live race host is unchanged.

`RaceRecord` and `RaceOutbox` replace the simulated settlement ledger. Each started race gets a random ID. When it ends, the host sends the result, the inputs and the Lumens to `record_race` and retries until the database confirms. Permanent refusals are logged with the race ID and dropped, so one bad race cannot block the others. Quick and private races pay the same as an offline race, through one shared `racePayout`.

- The simulated ledger replayed every race on the host before accepting it. That took 107 to 247 ms on this PC for six seats. The live host has a quarter of a CPU, so it could stall other races. The replay is now a separate audit from the saved inputs, and it reproduces place, time and Lumens after inputs, a forfeit and a lost connection.
- Cause found while testing: `_depart` cancelled the race as soon as nobody was connected, even if a pilot had already finished. A winner who left before the last rival did lost the result. The race now runs to its end when someone has finished. The new test fails without the fix.
- Limit: the outbox is in memory. A host crash before confirmation loses that result, and the app must show a reward as saved only once the database has it. The app does not show online rewards yet. That is P06.4.
- Still open for P03.4: the three-minute deadline cancels a race even when some pilots have finished.

Evidence: 45 tests in five files covering the outbox, host, restart, rooms, fairness and six-way finishes. `./tools/test_database.ps1` also saves host records for two to six seats and their void versions in PostgreSQL 17, once each, with a refused second payment. The cloud host compiles.

The other seven online test files passed too. `tools/shelf_replay.dart` first differed from its recordings of 21 December, and the previous server code differed in the same way. Those predate the combat update that changed the race on purpose. New recordings were made and all five schedules match, including the saved-input audit.

Next the developer creates a separate Supabase secret key and adds it to AletCloud as `SUPABASE_RACE_KEY`. Then release the host, race once and check the saved rows.

## December 24 | P03.5 release waiting for a rebuild

The developer added `SUPABASE_RACE_KEY` on AletCloud. Commit d6b1353 is on the `race-host` branch. Six minutes later the live host was still the earlier build. The repository has no webhook, so the earlier note that every push rebuilds is wrong. A release is a push to `race-host` and then Redeploy in the AletCloud console. The developer presses it, because the tool that could do it returns the private settings.

Next Redeploy, then run one scripted race and check the saved rows.

## December 24 | P03.5 verified on the live host

Live race host and live database, two scripted guests in a private room, no phone. The developer connected GitHub to AletCloud and redeployed. The new host started at 14:55 UTC.

The race on course 1028152355 ended with P2 first in 47.215 s and P1 second in 51.052 s on both clients. The database holds one finished private race with the same places and times, owned seats and one reward each, 66 and 46 Lumens. It was recorded about 2.6 s after the host's timing line, with no retry or refusal in the log. Host p95 tick lateness 7.9 ms, worst 9.8 ms, so saving did not disturb the race. Retries and simultaneous delivery were tested locally only. The live inputs have not been replayed.

- Inputs took 46 KB for this race. The free database holds 500 MB, so roughly ten thousand such races would fill it, fewer with more pilots. Old inputs need an expiry date before public play. This belongs with P13.2.
- Whether a push to `race-host` now rebuilds by itself is unknown until the next release.

Next P03.4. Fix the three-minute deadline that cancels finished pilots, then check a restart of the real service during a race.

## December 24 | P03.4 the time limit keeps finished pilots, local

Local only. The live host still has the earlier rule.

At 180 race seconds the host cancelled the whole race, even for pilots who had finished. It now records the others as lost connection, tells them the race timed out, and ends the race normally. If nobody has finished, the race is still void. Rooms with an app too old for individual departures are cancelled as before. No app or protocol change is needed, because this uses the existing departure path.

The limit is a safety net. Ships always move forward, so idle pilots finish too. Local simulation, slowest finish of any pilot: one lap 50 s with two passive or badly steered pilots and 56 s with six fighting. Three laps 152 s and 160 s. Online races have one lap.

Tests with two and six pilots check the saved result, the message to each pilot, the saved inputs and what the current app shows. They fail without the fix. 48 tests in five files pass, and both replay recordings match. The offline test host now accepts a fixed course, so these results repeat. Real courses stay random.

Next release to the live host during a scripted race. The race in progress must end as cancelled without penalty for both players, be saved as void with the reason restart, and the next race must work.

## December 24 | P03.4 live host restarted during an A56 race

Live host and database, private preview. The A56 on build 23, steered by script, against the scripted guest in the public queue. Pushing to `race-host` did not start a build within eight minutes, although GitHub is now connected. The developer pressed Redeploy while races were running.

- Five races finished and were saved, each with one reward per pilot. Four ran before the restart and one after it.
- The restart hit the fifth race. The A56 and the guest both showed "Host restarting. Race cancelled without penalty." The database holds that race as void with the reason restart, two void seats and no reward. The old host delivered it during its shutdown.
- Retry on the A56 joined a new race on the new host. It finished and paid 60 and 40 Lumens.

The live host now has the new time limit. The limit itself was only triggered in local tests, because a real race never gets near it. An abrupt crash was simulated locally, not on the live host.

The A56 trip was 712 to 724 ms at the median with a fastest path near 500 ms in the four of these races that were read, against 80 ms earlier today. Input to screen was about 770 ms. The guest stayed at 35 ms. Cause: a VPN was active on the phone. Pings to three other services took about 280 ms with little variation, so the detour affects everything, not the race host. Visible freezes were still 0 in those races. Do not compare these races with the earlier LTE results. Check for an active VPN before every phone measurement.

Next P02.4, safe saves across phones, starting with how offline Lumens and the online reward ledger become one balance.

## December 24 | P02.4 saves across phones, local

Local only. Nothing is on the live database, and no app build contains it. The phones in these tests are simulated.

- **Balance.** The shown Lumens are what was earned offline minus everything spent, plus the sum of the online reward ledger. The online part is only read, never uploaded.
- **Two phones.** Each phone remembers the last save it shared with the account. What both earned and spent since then is added. A gift, achievement, star, series bonus, boss reward or purchase made on both counts once. Purchases always stay, and a balance never goes below zero.
- **Lost replies.** A save is written down before it is sent and repeated unchanged until its result is known. The database remembers the last save of each of the latest 20 installations, so a phone recognises its save even after another phone saved on top.
- **Different saves.** An untouched phone takes the account's save. Otherwise the pilot picks one in a panel on the home screen. The other is put aside, on the phone or in the database. There is no screen to bring it back.
- **Limits.** A save from a newer app is left alone. A save touched by developer tools stays on the phone until the developer panel marks it as real. Play never waits for saving. Failed tries wait 1 to 16 minutes, or run on resume.
- **Pilot cards.** `pilot_cards` returns name, most used ship, public races and wins for up to six pilots, from races the host saved. The screen comes with P07.4.

Merge tests play through the real game controller, including 60 random upgrade paths compared with one phone doing the same. The new tests, the related app and host tests, and all four database suites pass. No full suite run. Tests found and fixed three faults: an old developer save lost its mark when the tools were switched off, a merge caused one needless upload, and changing both balance parts at once used the old online amount.

The database test script once failed to start while other tests ran. It chose ports from the range Windows hands out and partly reserves. It now uses a free port below that range and prints the database log if it fails. The first failure left no log, so this cause is likely, not proven.

Online winnings appear when the pilot leaves the online screen. If the host has not saved the race by then, they appear at the next sync.

Next apply the migration to the live database with the developer's approval, then check two installations with one real account. P02.3 follows, because a guest account cannot be opened on a second phone yet.

## December 24 | P02.4 cloud saves on the live database

Live database, approved by the developer. The migration is applied as 20261224155115. No app build uses it yet, and no phone was involved.

The game's own sync code ran on the PC as three installations on one temporary guest account. Everything went through the public API.

- Two installations bought the same ship apart, one of them lost a reply, and both ended with the same save, one ship price and all earnings.
- The third had its own progress, was asked to choose, and replaced the account's save. The old one was kept.
- Signed-out calls and direct table writes were refused.
- One sync took 0.2 to 0.7 s from the PC.

Online winnings in the balance were tested locally only, because this account had no races. The temporary account and its save were deleted. The security advisor reports only what is intended: guests may sign in, and signed-in pilots may call `save_progress` and `pilot_cards`.

Next P02.3, optional Google sign-in, recovery, logout and account deletion. Then version 24 with both, and a restore check on a real phone.

## December 24 | P02.3 optional Google account, local

Local only, with a simulated Google account. The live project accepts Google sign-in, but no real sign-in has been tried. `delete_account` is not on the live database.

- **Guest.** Adding Google keeps the same pilot, name, save and winnings.
- **New phone.** Google opens the existing pilot and brings back its name and save.
- **Google account with another pilot.** The game asks before switching. The guest is deleted first, because nobody could open it again and it would keep its name reserved. Its online winnings go with it, and the question says so. Offline progress stays and goes through the save choice.
- **Lost reply while linking.** The next try would look like a Google account that belongs to someone else, and switching would delete the pilot's own account. The server is asked who owns the session first. This path lives in the Supabase adapter and has no automated test.
- **Sign out** saves first and keeps progress on the phone. **Delete** removes profile, name, save and rewards. Rivals keep their races, with that seat unowned.
- An account deleted elsewhere no longer blocks online play until its session expires.

The account button is on the home screen, and the save status moved there from the statistics. The old Google and Apple buttons on an unreachable screen were removed. 12 account tests, 112 related app tests and the new database suite pass. No full suite run. Apple sign-in is not built.

Google is in testing mode, so only listed testers can sign in. A public release needs a home page and a privacy policy. Google Play also asks for a web page where an account can be deleted.

Next add `delete_account` to the live database with the developer's approval, install version 24 on the A56 and check linking, sign out and restore with a real Google account.

## December 24 | Account deletion live, version 24 on the A56

Live database, approved by the developer. The migration is applied as 20261224163040. A temporary guest saved progress through the public API and deleted itself. Repeating the call was harmless, a save afterwards was refused, and the session stopped working. Signed-out calls are refused. The other accounts, rewards and races are unchanged.

Version 24 (1.1.0-beta.23+24) is installed on the A56 as an upgrade over 23. It has not been opened yet.

Next on the A56 with a real Google account: link the guest, check the save, sign out, sign in again.

## December 24 | P06.4 results with rewards, titles and a rematch

Live, with the migration `race_counts` (20261224194559) and versions 25 and 26.

- **Results.** Every seat shows openings taken, hits, damage taken, breaches and guardian escapes. Titles go to the pilot who led a count. Lumens appear once the host has saved the race, and personal records are marked.
- **Rematch.** The connection stays for 30 seconds. The race starts when everyone still there agrees, or at the end with at least two votes. Rematches are saved as private races, so friends cannot climb public records with them.
- **Victory card.** A picture made on the phone, handed to Android's share sheet.
- **Checked live.** Two scripted pilots raced and raced again. The A56 raced a scripted guest, voted for a rematch, raced again, and both races were saved with rewards. Sharing itself was not pressed.

Hits are counted instead of accuracy, because pilots do not aim. The rank change belongs to P07.1 and P07.2, XP and unlocks to P07.4.

Three cloud builds failed or never went live before this. `.dockerignore` hid a file the host needs. `test/host_image_test.dart` now follows the host's imports and fails before a release would.

## December 24 | P03.3 the same race on every phone, proven live

Phones and host replay the same confirmed controls. That is only exact if both compute the same numbers, and they did not.

- **Measured.** Between this PC and the Linux host, 1098 of 1109 frames agreed. The first difference came at tick 1047 and was 0.000000000000014 units. The sine, cosine and arctangent of the operating system differ in the last digit.
- **Cause removed.** `exact_math.dart` computes these three in Dart, bit for bit the same everywhere. A test fails if race code uses the system's version again. It costs about 10 ns per call.
- **Rules number.** `race_rules.dart` holds a number that changes with every change to race results. It is part of the protocol, so a phone with other rules is asked to update instead of racing differently. Fingerprints of whole races fail when somebody forgets it.
- **Watched.** At the end each phone tells the host at how many frames its race differed.

Live after the release: 989 of 989 and 975 of 975 frames equal, and no difference in any A56 race. The plan asked for snapshots of every hull, pickup and projectile. They are not needed when the replay is exact, and would cost far more data.

## December 24 | P01.6 one guardian for everyone

Local. `predator.dart` holds what every predator shares: waking, warning, aiming, being hit, stun, bite and escape. The reef dragon is the first, and a second one exists only in a test to prove the class is enough.

One recorded race with bites, dodges, stuns and escapes was played on a simulated phone with a steady line, with packets half a second and 1.2 seconds late, and with the connection lost at every encounter. Guardian and pilots were equal to the host at every step.

## December 24 | The hotspot finding

The scripted guest on the PC kept losing its connection whenever the A56 was touched during a race. Neither the host nor the game was the cause. The PC was online through the A56's own hotspot. For about nine seconds after a touch the phone delays every hotspot exchange by half a second and more, and long streams stall for five seconds, sometimes repeatedly for up to fifteen. An unrelated connection on the PC stalled in the same second, while loopback and the host stayed even. Two consequences: live races against a guest on this PC can show outages that players would not have, and a friend who plays through the hotspot of a phone that is racing will have them too.

## December 25 | P05.3 a lost connection or a closed app returns to its race

Released with versions 28 and 29. Protocol `shelf-5.2`.

- **Fifteen seconds.** The host keeps the seat while the ship drifts without controls. The phone tries every second, several attempts at once. On return it gets everything it missed and replays it exactly. A whole race of six pilots is 37 KB.
- **Closed app.** The phone remembers a running race for six minutes. After Android closes the app, the next start goes straight back, before the Daily Gift can appear.
- **Result.** A pilot who is away when the race ends still gets the result, because seats stay for 15 seconds after the finish.
- **Two phones.** The newest phone of a pilot takes over, and the old one is told.

Faults found on the way, each with a test that fails without its fix:

- A leave message could get lost, because the phone stopped reading before it closed the connection. The host then treated leaving as an outage.
- A returning app got live frames before it had loaded, and reported "Race out of sync". Found on the A56, not in a test.
- Popups and the start-up time used up the 15 seconds, so the return became automatic.

Live on the A56 through the cloud host: Home for eight seconds, back within 1.5 seconds, won and saved. App force-stopped and reopened four seconds later: back in the race without a tap, finished in 48.685 s, saved, and 861 of 861 frames equal on the guest. The opponent was a scripted guest. Two real phones and a change from Wi-Fi to mobile data are still to be tried.

One commit (0728d1d) was pushed with a failing test by mistake. It was fixed in the next one and never deployed.

## December 25 | P05.4 limits against misuse

Taken before P11.2, because the phone and the app build were busy with P05.3. Local results first, live check below.

What a modified app can do is small by design: the host computes the race, and the phone only sends controls. The audit looked for what is left.

- **Replay flood.** Every control was recorded, even if it was never used. Sending 200 per step made a record 32 times bigger, enough to pass the database's limit and lose the winner's result. Only the control used in a step is recorded now.
- **Message flood.** 200 messages per second with a reserve of 3,000. A real phone sends at most 130, or a 15-second backlog of 1,950 at once. Both sides of that limit are tested.
- **Nonsense.** 400 random and broken messages from one pilot changed nothing for the others.
- **Leaving before the start.** One pilot could cancel the race of five others by leaving or by never loading. The others race on now, and a pilot left alone searches on by itself with the time already waited.
- **Repeat offenders.** Three broken public grids in ten minutes mean a three-minute wait.
- **Win trading.** `race_pairs` lists suspicious pairs for the developer. Applied live as migration 20261225010005. Players cannot call it. It lists nobody today.

A cancelled grid is saved as void and pays nobody. Open: rank effects belong to P07.1, reports and appeals to P10 with a decision by the developer.

## December 25 | P11.2 and P06.1 a cooler phone and a fuller race display

Versions 30 and 31. Protocol `shelf-6.2`, unchanged by both parts.

**Heat.** The game now hears Android's own heat status and draws less from "light" upward, before Android slows the processor. It draws more again only after 30 cooler seconds. The level reached is kept for the next race. When a race runs at 30 pictures per second, Flutter also draws the screen 30 times instead of 60, and menus rest after two seconds without a touch.

CPU use of the whole app on the A56, 100% is one core. The phone was in Battery Saver in both versions.

| Screen | Version 30 | Version 31 |
|---|---|---|
| Race | 117–130% | 102% |
| Home | 100–106% | 75% |
| Results | 57–59% | 20% |

The version 31 values are one race and one or two short samples, so they show the direction and not an exact saving. A long soak is still P11.1, which the developer paused. The iPhone has no heat signal yet, because it cannot be tested here.

**Display.** Seconds to the pilot ahead and behind, the connection with its delay, the comparison with the own best run at each quarter, and the final lap. Checked on three screen sizes in a test, and live on the A56 against a scripted guest: 1001 of 1001 frames equal, race saved.

## December 25 | P06.2 and P06.3 warnings, watching rivals and the podium

Version 32. Protocol `shelf-6.2`, unchanged. Checked live on the A56 against two scripted guests through the cloud host: the phone won, watched both rivals finish, then showed the podium and the gaps of 4.064 and 4.084 s. 683 of 683 frames equal, race saved.

**Warnings.** What threatens the pilot now comes first. A race message can no longer replace a more important one, for example "NEAR MISS" over "HULL CRITICAL". While a guardian or a guided shot is about to hit, praise and time comparisons wait. With two guardians ahead, a stunned one used to hide the one still attacking. The place number turns green with an arrow up for a place won and amber for one lost. The line under a rival's name shows the hull that rival has left.

**Watching.** A finished pilot used to stare at a parked ship until everyone was in. The camera now follows the best pilot still racing, changes with one button, and waits a moment at every finish. The dead controls disappear.

**Podium.** The first three stand on the sea floor for five seconds or until a tap, while the reward is already being fetched. Results show the exact gap to the winner. A win by less than one ship length, 0.042 s at cruising speed, is called a photo finish.

Faults found on the way, each with a test:

- A pilot who crossed the line blinded or shocked kept the effect on screen until the results, because the timers of a finished ship stand still.
- The race clock also stands still after the finish, so parts of the display did not change any more.

The whole suite passes except the picture tools, which were not run.

## December 25 | P04.5 fair ships

Protocol `shelf-7.3`, racing rules 3. Not deployed yet. Local results only.

Until now everybody flew the same ROV-7 online. Pilots now fly a ship they own. It keeps its handling, hull and special, but all ships have the same total rating. Upgrades, classes and pilot perks do not count. The host accepts only the name of a ship and works out everything else itself, so a changed app can at most pick another ship, and that gains nothing.

**Why no class with upgrades.** Levels live in the cloud save, and a save is only what the phone claims. A race that counts them would reward whoever edits the save. This is a decision for the developer to confirm.

**Balance.** The same scripted pilot flew every ship on shuffled grids, `tools/ship_balance.dart`. An even ship wins 16.7% of the races of six and 50% of the duels.

| | Races of six | Duels |
|---|---|---|
| Offline strength, no upgrades | 10.6–25% | not measured |
| Same total rating | 7.6–29.5% | not measured |
| Same total and a small speed correction | 14.7–18.2% | 45.0–52.8% |

3000 races of each size, on courses the fit had not seen. The error is 1.6 points for six and 3.6 for duels. Scripted pilots are not people. Every saved race names the ships, so real results can correct the numbers later.

A first fit on races of six alone left the Leviathan with 37.5% of its duels. The fit now uses both sizes.

Also repaired: `tools/shelf_profile.dart` had not compiled since the heat change. The guardian recovery test now looks for a race with every kind of encounter instead of a fixed one, which any change of the rules broke.

## December 25 | P04.3 lobby and practice

Protocol `shelf-7.3`. Local results only, not deployed.

The Multiplayer page has a new layout that never scrolls: Quick Battle, Practice and the rooms for friends. While waiting it shows who is there, when the race starts, the connection and how long races usually took to come together. The host works that time out from its last nine quick races and says nothing with fewer than three in half an hour.

Practice is one lap on the Sunlit Shelf against AI with the same fair ships as online. It can run while the search goes on. When the online race is ready, practice closes by itself, with anything on top of it. No advertisement can open during a search.

Tested on three screen sizes, for the hand-over from practice, and for wait and ping against a real host on this computer. There is no Ranked button yet, because there is no rating. The next step is version 33 with a new deployment of the host.

The full suite stopped the first release attempt before anything was deployed. A connection that died in the same moment as the first answer to a new search was ignored, and the phone showed a search without a connection. Fixed, with a test that fails without it. The in-memory connection of the rematch tests now delivers an answer after the message it answers, like a real one.

## December 25 | Versions 33 and 34 live

The race host was deployed with protocol `shelf-7.3` and version 33 installed on the A56. Checked there through the cloud host:

- The search showed a connection of 42 ms and kept running while the pilot practised. When two scripted guests joined, practice closed by itself and the race began.
- The pilot flew the own Shadow Ray online, won in 45.386 s, and the race was saved.
- The two guests lost their connection for more than 15 seconds and were placed as not finished. They run on the development PC behind the phone's hotspot, which was also short of memory. The phone was not affected.

Fault found only on the phone: the special button named the special of the first seat's ship. Everybody flew the same ship before, so nothing showed it. The host always computed the right special. Fixed in version 34, with a race in the lobby test where the pilot is not in the first seat.

Version 34 checked live on the A56 the same morning, course 348108952. The first seat flew ROV-7, the pilot the own Shadow Ray, and the button showed Acoustic Ghost during the whole race. Finished in 47.388 s and saved with the right ships.

Both scripted guests lost their connection again after nine seconds and did not get back. They reconnected in 1.1 s each time, asked to return and received nothing for five seconds, three times in a row. The host answers or refuses such a request at once, so this points to the line. Measured afterwards for 45 s without any race: from the PC, 4 of 40 connections to Google failed and many others to Google and Cloudflare needed one or three seconds, which are the waiting times after a lost packet. The way to the phone, which is the hotspot, took 2 ms. So the loss lies behind it, on the hotspot's way to the mobile network. The loss during the race itself was not recorded. The phone's own connection to the host showed 32 to 43 ms in the race.

Live races with guests on this PC are therefore no evidence for or against returning to a race. That needs a second phone on its own network, P04.6.

Next is P04.4, private rooms, after the developer agrees.

## December 25 | P04.4 private rooms

Protocol `shelf-8.3`. Local results only, not deployed.

- **The race.** The host chooses one to three laps, and a group or a 1v1. A change takes back everyone's READY.
- **Start.** Only the host, and only when every pilot in the room is ready. A pilot behind another app is not ready, because the course does not load there and the others would wait up to a minute.
- **Lost connection.** The host used to lose the room as soon as the connection dropped, for example while sending the code in another app, and the code stopped working. Now a place is held for five minutes with the same key and the same way back as in a race. The next pilot is host meanwhile. A pilot gone for less than 15 seconds stops the start.
- **Lost in the moment of the start.** If the host has not noticed the loss, the key of the room opens the seat in the race.

The rules are in `server/friend_rooms.dart`, the page in `room_panel.dart`. `test/friend_rooms_test.dart` runs nine cases against a real host on this computer, including a whole race over three laps with equal frames on both phones. Five of the protections were taken out one after another, and each time the matching test failed.

Cost with six pilots and constant random controls, six courses each, on this PC: three laps need no more time per step than one. The longest race took 138 s of the 180 s limit, the saved inputs 302 KB of 976 KB, a return at the very end 193 KB.

`shelf_dock_test` failed because the last tap of one test blocked the first tap of the next. It now has its own clock. The game was not at fault.

Next: the full suite, version 35 together with a new deployment of the host, and a check on the A56, after the developer agrees. Versions 33 and 34 cannot race online after that.

## December 25 | Version 35 live, private rooms on an A07

Host deployed with protocol `shelf-8.3`. The complete suite found one test that still expected a room to end after 90 seconds away. It now checks the return. `descent_ui_snapshot_test`, which draws pictures, ran into its limit of ten minutes. 520 other tests passed.

Version 35 installed over version 10 on a Galaxy A07 with the same signature, its progress is intact. Real network, through the hotspot of the A56, against one scripted friend:

- The A07 opened a room, went Home and lost its Wi-Fi for about half a minute. The friend entered with the code in that time. Back in the game the A07 was host again and the friend ready.
- Two laps, 1v1. The finish was 88.796 and 95.105 s, 1963 of 1963 frames equal at the friend, the race saved as private with two laps.

Next: version 35 on the A56, then a room between both phones. The A07 needs its own mobile data for that, because the hotspot of a racing phone delays the other.

## December 25 | Two real phones, six races

Version 35 on the A56 (over 34, progress intact) and the A07. The developer entered the room of the A56 with the code and played six private races of one lap, all finished and saved. The A07 won five. Neither phone differed from the host in any of the twelve reports. Real network. The A56 was on mobile data. It is not recorded whether the A07 used its own or the hotspot of the A56.

| Race | A56 input to screen p95 | A07 input to screen p95 | A56 / A07 download p95 | A56 / A07 visible freezes, longest |
|---|---:|---:|---:|---|
| 1 | 191 ms | 318 ms | 19 / 164 ms | 0 / 0, 35 ms |
| 2 | 190 ms | 236 ms | 20 / 122 ms | 0 / 0, 33 ms |
| 3 | 193 ms | 239 ms | 19 / 129 ms | 0 / 0, 34 ms |
| 4 | 191 ms | 250 ms | 23 / 136 ms | 0 / 2, 132 ms |
| 5 | 982 ms | 1000 ms | 806 / 522 ms | 2, 499 ms / 11, 496 ms |
| 6 | 3117 ms | 3098 ms | 3000 / 2558 ms | 25, 8.8 s / 28, 8.9 s |

In races 5 and 6 the way from the host to both phones became slow together. The host itself was even, at most 15 ms late, and the way to the host stayed under 175 ms. So the cause lies in the network between them, or in how the host's data waits there. The developer confirmed afterwards that the A07 was on the hotspot of the A56, so both phones shared one mobile connection, that this connection is very weak, and that nothing was being downloaded. The last race froze so badly that it felt unplayable. Postponed by the developer on 25 December, recorded under P05.1: race again with each phone on its own network, and find out whether old data piles up on a weak connection and could be left out.

The test script of this session took a picture of the A56 every few seconds and, by a wrong guess of its own, tapped the A56 once early in race 5. It cannot explain a slow download on both phones. It did not start the first race, the developer did.

## December 25 | P01.5 Den, disturbed water and a paid escape

Protocol `shelf-8.4`. Local results only, not deployed.

- **Den.** Where rock walls or the wreck stand beside the route, the guardian now slides out of a cave on the side it attacks from. Elsewhere it still comes from open water. The cave stands outside the corridor and touches nothing. The jaws are drawn on their swim line before anyone can aim at them.
- **Water.** Fish circle at the den and scatter when it wakes, silt bursts out, bubbles trail the body, shards fly where it bites. All of it is worked out from the race clock, so every phone shows the same. Lower detail levels draw fewer of them.
- **Close escape.** A pilot it strikes at who rolls or flies clear gets 25 Lumens and a short message. The host counts and pays it with the race. Before, a pilot who only sat behind a shield or was invisible counted as an escape too. That no longer counts, in the results either.

The amount follows real races: 30 escapes by the old count in 93 saved seats, about one per three laps, against 15 to 60 Lumens for a place.

The flying is unchanged. With the payout left out, three whole scripted races give the same numbers as under rules 3. The rules number still rises to 4, because a saved race must pay the same when it is replayed. Pilots' best pace times are stored per rules number and start new.

Cost on this PC in a debug test, six ships, middle of 61 pictures, two rounds, old against new: 14.6 and 16.0 ms to prepare, 211 and 221 ms to paint in software. The same version differs by about 20 percent between two rounds, so only the preparation shows a clear rise, near 1.5 ms. A phone still has to confirm it. `tools/guardian_pictures_test.dart` draws and measures the attack.

Next: version 36 together with a new deployment of the host, then the six-ship profile on the A56, after the developer agrees. Version 35 cannot race online after that.

Complete suite: 523 tests passed, without the picture tool `descent_ui_snapshot_test`.

## December 25 | Version 36 live, a paid escape and a hot home screen

Host deployed with protocol `shelf-8.4`, ready at 07:32 UTC. Version 36 installed over 35 on the A56, first install date unchanged. Version 35, still on the A07, cannot race online now.

Real network, two scripted guests on the PC against the live host: 855 of 855 and 854 of 854 frames equal, the race saved under rules 4. Each guest dodged the guardian once. The database paid 91 and 65 Lumens, 60 and 40 for the places, 25 for each escape and 6 more for close passes of the winner.

Found on the way, open under P11.1: the home screen plays an endless 3D race as its background. With nobody touching the phone the app used 106 percent of one core. The A56 had been open there for a long time while it charged and served as hotspot, and its surface sensor showed 47 to 49 degrees, Android thermal status 4. How much of that comes from the hotspot and the charging is not separated yet.

## December 25 | P01.5 done, six ships on the A56

A measuring copy of version 36 replayed a recorded race of six ships over three laps on the A56, offline and without rewards. The normal version 36 is back on the phone. The phone started warm, 43 degrees at the surface and thermal status 2, while charging.

| First race | World pictures per second | 95 percent within | Longest gap |
|---|---:|---:|---:|
| Three guardian attacks, 2.5 s each | 60.1 | 16.7 ms | 17 ms |
| Rest of the race | 59.9 | 16.7 ms | 50 ms |

8681 ticks played with no difference from the recording. Because the phone was warm, the game chose detail level 2 and then 3 by itself, so full detail on a cool phone is not measured. The second race also ran at 60 in its three samples, but the tool stopped it near the end when Android reached status 3 at 45.3 degrees. That belongs to the heat work of P11.1. The A07 still has to be measured with the new water.

Next: the developer decides between the home screen that heats the phone and the preparation for several regions.

## December 25 | P07.1 rating rules in the database

Local results only, nothing applied to the live database. The developer keeps the regions of `GLOBAL_SERVERS.md` for their turn, P04.2. P04.6 waits for two phones on separate networks.

`20261225082633_ratings.sql` adds the mode `ranked`, a rating with its uncertainty for each pilot and one lasting row for each change. `record_race` works it out while it saves the race, so a retry cannot count twice and no phone or host can write a rating. Only finished ranked races count.

The rules follow Glicko, with a pair of pilots as one game. `tools/rating_sim.py` compares them on 48 pilots of known strength, in races of two to six:

| Rule | Average error after 5 / 10 / 20 / 40 races | Won by 60 wins over fresh accounts | Over one helper |
|---|---:|---:|---:|
| Elo, 64 then 24 points | 150 / 121 / 103 / 80 | 392 | 97 |
| Elo, 120 then 32 points | 128 / 114 / 92 / 69 | 438 | 146 |
| Glicko, all opponents alike | 105 / 78 / 57 / 44 | 603 | 207 |
| In use, newcomers count less | 116 / 84 / 61 / 45 | 402 | 153 |

An opponent counts fully after five ranked races. The last column already halves every race of the same two pilots after the third within a day. The simulation assumes that strength never changes and that every pilot appears equally often. Real pilots will differ, so the numbers need another look once enough ranked races are saved.

`supabase/tests/ratings.psql` covers new pilots, favourites, upsets, ties, leaving, six pilots, one friend over and over, fresh and deleted accounts, a long break, access rights and 200 races of the same six pilots saved by eight connections at once. The expected numbers come from the simulation. Six protections were taken out one after another, and each time a test failed. All database tests pass.

Next was the live database, then the Ranked button and its queue on the host, the open part of P04.3.

## December 25 | Rating live, Ranked button and search built

Live database, left to me by the developer. The migration is applied as 20261225082633. All four functions have the MD5 of the tested file. Before and after: 58 races, 120 seats, 90 rewards with 5069 Lumens, 151 accounts, 1 save. One ranked race of two test accounts, rolled back at once, gave 1027 and 973 points, and the repeated save returned `duplicate`. A temporary guest could read its own empty rating, was refused when it tried to write one or call `rate_race`, and then deleted itself.

Built and tested locally, not deployed yet:

- **Two searches on the host.** Quick and Ranked pilots never share a grid. Votes, waiting times and the usual wait belong to one search. A pilot left alone before the start goes back to the search they came from.
- **Ranked opens after three finished Quick Battles.** My decision, so that throwaway accounts cost time and new pilots know the race. The host reads the count from the saved races. The phone only shows it. Without an answer from the database Ranked is closed and Quick Battle goes on.
- **Placement.** The first five ranked races are marked as such. After five, a pilot also counts fully as an opponent.
- **Results** show the new points and the change. A rematch after a ranked race is arranged between the same rivals, so it stays unranked, and the button says so. RACE AGAIN searches in Ranked again.
- Older apps keep working with the new host. They never ask for Ranked.

`test/ranked_test.dart` runs a real host with real connections. Eight protections were taken out one after another. Seven were caught at once, the eighth (leaving a ranked search) got its own test. The host was compiled from exactly the files in the Dockerfile, because it needs one new shared file.

The complete suite passes, 534 tests. It first found that `.dockerignore` hid the new shared file, which would have stopped the cloud build.

A second search splits the few pilots there are. Quick Battle therefore stays the large button. Matching by skill, region and connection is P04.2.

Next was the host release, a live test and the next app version.

## December 25 | Ranked live on the race host

Production host, commit 23430d0, ready at 09:05 UTC. Two scripted guests on this computer raced through the internet, no phone involved (`tools/shelf_test_peer.dart --internet-ranked`):

- Before any race the host refused Ranked and named the three missing Quick Battles.
- After three finished Quick Battles it opened. The ranked race was saved with the ratings 1000 to 1027 for the winner and 1000 to 973 for the other, and both read it back through `race_summary`.
- All compared frames were equal in all four races.

**Dropped races, still open under P05.1.** The first two attempts lost both guests about three seconds into a race. In one of them no server could be reached. In the other, new connections to the host opened but the message after them was not answered within five seconds, six times for each guest. The host went on, and cancelled the race for both after 15 seconds as intended. Three timed races right after were clean, while new connections to Google hung for 6 to 13 seconds eighteen times. The computer was on the A56 hotspot. That points to the link, but the unanswered connections are not explained.

Version 1.1.0-beta.36+37 brings the button to the phone. Next: install it when a phone is connected, look at the lobby and race Ranked there. Then P04.2, matching by skill, connection and region.

Version 37 is installed over 36 on the A56 (SHA-256 `4C0DF2C1D13142D03D539399CD24420C5A9E5CB7EFB666E7882831B532CDC2B1`), not opened yet because the phone was in use. Its pilot has 27 finished Quick Battles, so Ranked is open there. The A07 still has version 35. The two scripted guests stay in the rating tables and must not appear in the leaderboards of P07.3.

## December 25 | One pilot could stop the whole race host

During a scripted ranked rehearsal the live host started again by itself at 10:27:49 UTC, in the middle of a race. The race was lost and never saved, so it was not a clean stop. The log holds no error text.

**Found by reproducing it here.** Many races at once on a local host, with connections breaking at random, hit an error nobody caught, 3 times in a calm run and 17 times in a rough one. A refused pilot (Ranked too early, unknown room, name taken) stayed in the host's list after the connection was closed. The next message from that phone was answered on the closed connection. That error ends the process and with it every race. The refusal of Ranked made it more likely. Memory is not the cause, the host stayed below 100 of 256 MB.

Whether this caused the restart at 10:27:49 is likely but **not proven**. It stays open until a log line shows it.

Changed:

- A refused pilot is removed first, then the connection is closed. This is the cause.
- An error in one message closes only that connection, an error in one race cancels only that race. If the data of a race is so broken that not even its record can be written, its pilots still hear of the end. Pilots of a broken race are not sent back to the search, because they would meet the same error again.
- Every such error leaves a `PROBLEM` line in the host log, without anything a phone sent.
- The app asks again when the host is busy or restarting (status 500 and above) instead of showing "Seat unavailable". This reaches phones with version 38.

The same rough run afterwards: 243 race starts, 406 broken connections, no error at all, at most 103 MB. `test/host_errors_test.dart` has six tests. Six parts of the fix were taken out one after another, and each time the matching test failed.

## December 25 | Crash fix live, dropped races measured

Production host, commit a43ae9a, ready at 11:03:57 UTC. Scripted guests raced on it through the A56 hotspot. A refused Ranked search, many dropped connections and two saved Quick Battles later it had not restarted and its log had no `PROBLEM` line. Both saved races had equal frames.

The ranked race with the A56 did not happen. The two guests on this computer lost their connections too often to earn Ranked. Measured from this computer, for P05.1:

- Both guests lose the stream in the same moment. A local relay that notes every arriving byte shows that the host's bytes stop arriving, so the app does not lose them.
- In that moment new connections are slow too: 1.1 instead of 0.07 seconds to open, or 0.6 instead of 0.2 seconds for the first answer. Two reopened connections then got no answer to `back` within five seconds.
- Computer load was about 20 percent, and it had to send almost nothing twice. In a separate minute, 45 of 45 short connections to the host worked.

This pointed to the mobile link, which later turned out to be wrong (see "Scripted guests lose their races because of Windows"). Nobody had recorded on the host whether it sent those answers. That recording is the next step for P05.1, which stays paused. Until then a phone race with guests behind the same hotspot says little about Ranked.

Next: P04.2, matching by skill on the one host.

## December 25 | Ranked looks for rivals of similar rating

Built and tested locally, not deployed yet. The queue has one rule: how long a pilot waits before racing somebody so many points apart. The pilot who waited longest gathers the closest rivals. Quick Battle uses the same queue without that rule, so nothing changes there.

`tools/match_sim.dart` runs the real queue with 4000 made-up pilots, ratings spread by 200 points. Average wait in seconds, then the share of pairs more than 200 points apart:

| Rule | 2 pilots a minute | 6 | 20 | 60 |
|---|---:|---:|---:|---:|
| First come, first served | 20.9, 46 % | 12.2, 48 % | 4.8, 50 % | 2.2, 48 % |
| **In use:** 100 points, 5 more per second, all after 60 s | 25.5, 35 % | 16.5, 21 % | 9.7, 13 % | 5.0, 5 % |
| 100 points, 10 more per second, all after 45 s | 22.3, 42 % | 14.4, 37 % | 8.2, 26 % | 4.2, 12 % |
| 200 points, 20 more per second, all after 30 s | 21.0, 46 % | 12.5, 47 % | 5.6, 45 % | 2.9, 37 % |

The strictest rule gains the most and costs less than five seconds where few pilots search. Real arrivals and ratings will differ.

- The host reads the rating from the database for every ranked search. If it does not answer, the last known rating counts. A pilot never seen before is refused as before.
- With two pilots far apart the race starts after a minute at the latest. Both can agree to start at once.
- The host now says when the race starts. The app used to work it out alone, which would be wrong here. Version 37 still does and can show "starts now" too early in Ranked. Version 38 fixes that.
- No change to the database.

Tests: `test/battle_queue_test.dart` with 300 random crowds, where nobody may be left out or wait longer than a minute once a rival is there, and new cases in `test/ranked_test.dart`. Eight parts of the rule were taken out one after another and each time a test failed.

From now on only the tests of a feature and of the code it touches run, as the developer asked. Here those are the 27 test files that use the host, the session or the rules. Two anti-cheat tests failed in that run while a stopped full run was still busy on the same computer, because phones reconnect after 1.5 real seconds of silence. Alone and next to other files they pass.

**Open in P04.2: region and ping.** With one host every pilot races in the same place, so there is nothing to choose. A second host, for example in Frankfurt, costs money and needs the developer's decision.

Next: release the host, then P07.2, the ranks from Reef to Ocean Sovereign.

## December 25 | Rating search live, eight ranks built

**Rating search.** Production host, commit b8777df, ready at 11:49:16 UTC, no `PROBLEM` line. One Quick Battle of two scripted guests was saved with equal frames. The database answered all six questions for a rating. The ranked race itself did not take place, because the guests behind the A56 hotspot lost their connections again. Ranked grids by rating are therefore proven locally only.

**Ranks.** Reef, Current from 800 points, Trench 920, Abyss 1040, Kraken 1160, Leviathan 1280, Hadal Elite 1400, Ocean Sovereign 1520. The rank follows from the rating alone, on the phone and everywhere else, so there is nothing more to save or forge. It appears after the five placement races and can be lost again.

`tools/rank_sim.py` lets 300 pilots of known strength race 100 times against similar ratings. With a spread of 250 points, the shares from Reef to Ocean Sovereign are 19, 16, 22, 18, 13, 6, 3 and 1 percent. Nobody reaches the two highest within the placement races. A pilot crosses a boundary less than once in ten races. Real pilots can spread differently, so look again once enough ranked races are saved.

- The results show the emblem, the points and one piece of news: first rank, new highest rank, wins in a row, or the points to the next rank. A new highest rank plays once inside its place. Going down and up again across the same boundary is not celebrated.
- The Ranked button shows the emblem with the points.
- Migration `rank_progress`, live as 20261225121526, adds the highest rating before a race and the ranked wins in a row to `race_summary`. The live function has the fingerprint of the tested one and answers correctly for the winner of the one real ranked race. Version 37 ignores the new fields.

Tests: ranks, results and lobby on three screen sizes, and the database. They found two texts that did not fit the results on small phones, both fixed. Four parts of the database function were taken out one after another and each time its test failed.

Open in P07.2: champion badges and season history come with the seasons of P12.1.

Next: version 38 for the phone, then P07.4, the pilot profile.

Version 38 is installed over 37 on the A56 (SHA-256 `236B3F40186A34EF9CD3940CD0C0DB3B2B28769BBDDCE886A242B3DC0070966D`), not opened yet.

## December 25 | Scripted guests lose their races because of Windows

The two scripted guests on the PC lost most of their races while the A56 finished every one. The developer doubted that the internet was the reason, and that was right. Real internet, production host b8777df, each run about 85 seconds.

- **Same race, same moment.** Four guests in one race. Two connected through Linux (WSL) on the PC, two through Windows. The Linux pair finished without a single reconnect. Both Windows guests lost the connection twice and did not finish.
- Before that, races through Windows froze in 4 of 4 runs and through Linux in 1 of 5.
- **Not the host.** While a Windows guest received nothing, its inputs kept reaching the host, with gaps of about 50 ms in several races, and the host's race clock ran on time.
- **Not the way to the host.** During one silence of 8.4 seconds the same PC asked the same address 20 times a second over ordinary connections, and none paused for more than 0.6 seconds.
- **Short freezes of the mobile link do exist.** In one run the phone itself, the PC and every server paused together, 1.3 seconds at the longest. The game keeps a connection for 1.5 seconds of silence, so this rarely costs a reconnect. The one Linux run that dropped had such a pause of 1.5 seconds.

Not known: which part of Windows holds the data back. Recording its packets needs administrator rights. It concerns this PC and its test guests, no player and no code of the game, so nothing in the game changed.

From now on scripted guests connect through Linux. Failed races of Windows guests say nothing about the game. The peer tool now counts finished races for each guest, because Ranked opens for each pilot separately.

Next: a ranked race of the A56 against two scripted guests, then P07.4, the pilot profile.

## December 25 | First ranked races of a real pilot, pilot profile built

**Ranked on a phone.** Real network, production host b8777df. The A56 on version 38 raced in Ranked twice. First against one scripted guest: second in 45.857 s against 45.372 s, from 1000 to 973 points. The guest compared 978 of 978 frames with the host, all equal; the second guest joined too late. Then against both guests: first in 41.491 s, from 973 to 1029 points. **That win does not count as a test.** The guests were stopped on the computer by mistake seven seconds into the race, so both are saved as not finished. A full ranked race with three pilots is still open.

**Open question.** While waiting alone in the Ranked search, a scripted guest lost its connection once and the search ended with "Disconnected from the race host". The cause is unknown; the computer was almost out of memory at that moment. A pilot should not lose a search over one short drop, so check this in P04.3.

**Pilot profile (P07.4).** The pilot name in the lobby opens it. It shows the rank or the placement races, points, highest points, wins in a row, races, wins, win rate, best time over one lap, overtakes, hits landed and taken, guardian escapes, the ship flown most and the last five races. The name is changed there.

- `pilot_profile` works everything out from the saved races. It stores nothing new, so it cannot disagree with the results or be forged. Every pilot reads only their own. Cancelled races do not count, and the best time compares only races under the rules of the app.
- Live as 20261225133240 with the fingerprint of the tested function. Read as the pilot of the A56 it answers 50 races, 29 wins and both ranked races with the right points.
- Without a connection the page says so and offers another try. A mode or ship the app does not know yet does not break it.
- Lobby and results now share one page layout with the profile instead of each having a copy.

Tests: the database test `pilot_profile`, where four deliberate faults were each caught, after its tie check had missed one and was tightened. `test/pilot_profile_test.dart` on three screen sizes, plus lobby and results, 24 passed.

Left open on purpose: showing a profile to others needs visibility controls first. Avatar, frames, level, trophies and achievements follow their own tasks.

Version 39 is installed over 38 on the A56 (SHA-256 `DE41588A190C6BD866346D3CE443B5A7788C912201E777FC72675574F83A2C73`), progress kept. The profile was opened there and shows the pilot's saved races, the same numbers as the database.

Next: the lost Ranked search from the open question above, then P07.3, the leaderboards.

## December 25 | A lost connection no longer ends a search, leaderboards

**The open question above is answered (P04.3).** Races and private rooms had a key to come back with. A public search had none, so a single drop ended it, in Quick Battle and in Ranked. Now the host gives every search a key.

- For a minute the place is kept with the time already waited. An absent pilot is not counted and not matched. If the race was found just before the drop, the same key opens the race.
- The lobby shows "Connection lost. Returning to the search…" and no START NOW until it is back. After the minute the pilot is told to search again.
- An app that stays hidden for five seconds leaves the search, so nobody is matched with a phone in a pocket, and returns to it when opened within the minute.
- Older apps get no key and behave as before. Older hosts give none to new apps.

Tests: `test/search_return_test.dart` with nine cases, one new case in `test/background_test.dart`, 119 affected tests. Eight deliberate faults were put in. One was missed at first: a forgotten old search could have reset the ship of a pilot in a private room. The new ninth case covers it.

**Leaderboards (P07.3).** The new button beside the pilot name opens them. Ranked points, wins, best time over one lap and hits landed. Except for points, each for this week, this month or all time. Ten pilots on a page, and the own place is always shown and leads to its page.

- `leaderboard` works everything out from the saved races and answers with names and numbers, never with a pilot id. Weeks and months begin at the same moment for everyone, in UTC.
- Races with friends do not count, because friends could let each other win. Points need the five placement races, times compare only under the rules of the app, and equal values share a place.
- A pilot can hide with one tap. The choice is kept with the name in the database and survives a new name.
- Scripted test guests now hide themselves before their first race. The 183 earlier ones were hidden in the live database once, chosen by anonymous account and the name pattern of the tool.
- Live as 20261225141004 with the fingerprint of the tested function. Read as the pilot of the A56 it answers place 1 with 25 wins and 39.90 s. The other four private-room wins of the profile are rightly missing.

Tests: the database test `leaderboards`, where 13 deliberate faults were each caught after two gaps in the test were closed, all database tests, and `test/leaderboard_test.dart` on three screen sizes.

**Known limit.** With 100,000 races and 20,000 pilots on this PC, a board of all time takes 0.7 to 1.5 seconds and a week 0.1. Before there are that many races, the totals need a table of their own. Today there are fewer than 200.

**Live.** The host runs 21b18b1 since 14:24 UTC, when nobody was racing. Real network, one temporary guest in Quick Battle on that host: its connection was cut twice, and both times it was back in the same search with the time waited kept. The guest account was deleted afterwards. A lost Ranked search and one on a phone are covered by local tests only.

Version 40 is installed over 39 on the A56 (SHA-256 `79104A6F56C81CF22AF89BF0B70502D88E4566B67AEE2B32CF2DEEAAF765F232`), progress kept. The leaderboards have not been opened on the phone yet.

Next: P07.5, comparing profiles.

## December 25 | Two pilots side by side (P07.5)

A tap on a pilot in the leaderboards opens both side by side: rank, points, place in the world, ship flown most, races, wins, win rate, best time, overtakes, hits and guardian escapes. The better number stands out, and numbers that read the same count as equal. Below it are the races of both and who was ahead in how many.

- **One calculation.** `pilot_stats` now gives the numbers for the own profile and for the comparison, so they cannot disagree. No app can call it, because it answers for any pilot.
- **What others see** are the numbers of the leaderboards, without races with friends. Only the races flown together count those too, because both pilots were there.
- **Hidden pilots stay hidden.** The answer is the same for a hidden pilot and for a name that does not exist. They take no place in the world either, and may still look at others.
- **Place in the world** follows the leaderboard of points, ties included. "Top 100" appears only once more than 100 pilots have a rank. Before that everyone would be in it.
- `pilot_cards` from 24 December is gone. No app called it, and it would have shown hidden pilots.
- The three online pages share their loading and "try again" parts instead of each having a copy.

Live as 20261225152401 with the fingerprints of the tested functions. The profile of the A56 pilot answers the same numbers as before. Beside the A07 it shows 7 races together, 2 ahead against 5.

Tests: the database test `compare_pilots`, where 12 deliberate faults were each caught after one gap in the test was closed, all database tests, and `test/compare_pilots_test.dart` with leaderboards, profile and lobby.

**Left open on purpose.** A challenge needs a way to reach the other pilot, which comes with friends and invites (P08.1). Season resets and the world champion need seasons (P12.1). A drawn frame for the top 100 belongs to the avatar frames (P09.3).

Version 41 is installed over 40 on the A56 (SHA-256 `5A5531900DF47D0C9280CFD342A0A87188DA37195176077AE5772EAE63862D3A`), progress kept. The comparison has not been seen on the phone yet, because no other pilot is on the leaderboards.

Next: P08.1, friends.

## December 25 | Friends and invites (P08.1)

**Two phones, version 41.** The developer raced the A56 and a Galaxy A17 on the live host: eight races between 16:03 and 16:11 UTC, three quick, four private and one ranked. Both pilots finished every one, and in the five with visible timing no result differed. In the ranked race both phones paused 4.7 s at the same moment, which points to a shared connection but is not proven. Whether the phones were on separate networks is not known, so P04.6 stays open.

**What is new.** A friends button in Multiplayer opens friends, requests, the last rivals and blocked pilots. A friend is added by pilot name, from the last rivals or from the page that shows two pilots side by side. INVITE opens a private room and sends its code by itself. The friend sees JOIN and NOT NOW in Multiplayer, and the home screen says "Race invite" or "Friend request". A friend can also be challenged to one against one from the comparison.

- **Names only.** No app reads the five new tables. Seven functions take and give pilot names, never an id.
- **A no does not give itself away.** Declined and blocked pilots still read "waiting", and asking again does not reach the other one.
- **Limits.** 30 requests a day, 100 friends, a new invite to the same friend after 30 seconds. An invite counts for five minutes, as long as a room keeps a place.
- **Presence.** The game asks every 15 seconds while a menu is on screen, which also tells friends that this pilot is here. It does not ask during a race, under another page or in the background. A race is told once at its start.
- **Friends see each other side by side** even when one hides from the leaderboards.

**Causes found while testing the app.** A slow first answer could replace a newer one. A message about an invite could appear over a race that had started meanwhile. Both are fixed where they arise and tested.

Live as 20261225163657 with the fingerprints of the tested functions. The whole way from request to invite was run there once with two existing pilots inside a transaction that was undone, so nothing was kept.

Tests: the database test `friends`, where 23 deliberate faults were each caught, all database tests, and `test/friends_test.dart` on three screen sizes with eight deliberate faults, each caught after one gap was closed. `friend_home` takes 6 ms with 100,000 races on this PC.

**Left open on purpose.** Messages to a closed game need a push service. Blocked pilots can still meet in Quick Battle, to be decided with P08.3. A leaderboard of friends stays in P07.3.

Version 42 is installed over 41 on the A56 (SHA-256 `372D8C87329BFF26B9C46489DD100F051B87A39E3A08FCE3DFE0A89AED933487`), progress kept. Friends have not been tried on a phone yet. The A17 still has version 41. The picture tool `descent_ui_snapshot_test` ran into its ten minutes again, as with version 35, all other affected tests passed.

**First try on the A56, version 42.** The developer sent a real friend request and found it slow. The database log shows the request at 17:39:27.98 UTC, answered in 0.25 s, and the next question of the phone only 8.7 s later, a stall on its connection. The game told the answer only after loading all lists again, so it waited for a second trip, and showed nothing until then.

- The answer is now told when it arrives. The lists follow on their own.
- A tap shows at once: the pilot reads "One moment…" and cannot be tapped twice, an invite put away disappears, the name dialog says SENDING.
- The name dialog stays open until the answer, so a wrong name is corrected where it was typed.

Two new tests and four deliberate faults, each caught. This is in the code after version 42 and comes to the phones with the next one. The stall itself belongs to the connection and is not explained.

Next: two phones with this version, then P08.3, quick messages, mute and report.

## December 25 | Quick messages, mute and report (P08.3)

**What is new.** A talk button while pilots wait together, in a private room and at the results. It opens eight fixed messages. A message stands under the pilot's name for four seconds. A tap on another pilot opens one menu everywhere: add friend, mute, block, report. Friends, comparison, lobby, room and results share it.

**Decisions.**

- **Fixed messages, no typing.** Free text would need filters and people who read it day and night.
- **Never during a race.** Nothing may cover the course.
- **The host passes messages on** only between pilots who see each other, and never says why one was dropped. Four at once, then one every two seconds. What is refused costs nothing.
- **Mute stays on the phone**, for one pilot or all. Nobody is told. Blocked pilots are muted too.
- **Blocked pilots may still meet in public races.** Keeping them apart would let anyone avoid stronger rivals by blocking them.
- **A report alone changes nothing**, because reports can be wrong or arranged. Cheating and unfair flying need a race together within seven days, whose replay is linked. Ten a day, one open report per pilot and reason.
- **The developer reads the reports.** In the Supabase dashboard, `select * from open_reports` lists them with the most reporters first. `select close_reports('NAME', 'what was found')` closes them. `select take_name('NAME')` replaces an offensive name and bans it. Suspending a pilot comes with P13.3, a page for all this with P13.1.

**Causes found on the way.**

- Since version 42 the friends page could stay on top of a race that had started. A starting race now closes everything above the lobby.
- The host charged a client for messages it had refused, so a client that kept sending never recovered.
- A test that saves under the fake clock of Flutter never finishes its write and locks the storage for the next test. That made the first run hang. The app is not affected.

Live as 20261225184750 with the fingerprints of the tested functions. Reporting, repeating, closing and taking a name were run there once in a transaction that was undone.

Tests: the database test `reports` with 18 deliberate faults, `test/quick_message_test.dart` on a real local host, `test/quick_talk_test.dart` on three screen sizes, and the affected tests of lobby, rooms, results, friends, search and rematch. 14 deliberate faults in app and host were each caught. Two got through at first, a message that arrives just before the answer to the next search, and messages after a rematch. Both have exact tests now.

**Released.** Version 43 is installed over 42 on the A56 (SHA-256 `D7D38FAFA884EDE157A8A6663E42D35C8AC765C084A2AA6E28489FA635D37ACA`), progress kept.

The first release of the race host failed to build, because the image lists its files and `quick_message.dart` was missing. The old host kept running, so no race was lost. `test/host_image_test.dart` finds this but was not among the tests that were run. `tools/release_host.sh` now runs it before every host release.

The host of commit 51b1ba2 is live since 19:36 UTC. Two temporary pilots on this PC met there in a private room, and a message was heard after 103 ms. Both were deleted. Messages have not been tried on a phone yet.

Next: friends and messages on two phones, then P08.2.

Version 43 is also installed over 35 on the A07, progress kept.

## December 25 | Favourite rivals (P08.2)

**What is new.** The menu of a pilot has "Mark as rival". The friends page has a list of rivals with who was ahead how often. When a rival beats the best time of this pilot, the home screen says "Record beaten" and the friends button has a mark, until the pilot looks at the list.

**Decisions.**

- **Marking is the switch for the alert.** The plan asks for alerts that pilots choose, and this needs no further setting. A rival need not be a friend.
- **Nobody learns that they were marked.** At most 20 rivals. Blocked pilots are left out while they are blocked.
- **Told is a time below the own best, flown since the last look**, and only when this pilot had a time then. It counts what the leaderboards count: one lap, Quick Battle or Ranked, current rules, as shown with two digits. Hidden pilots show no times except to friends.
- **The scores load when a menu opens**, not with the question every 15 seconds. With 100,000 races, 2,000 of them by this pilot and by each of 20 rivals, they take about 0.3 s on this PC. A normal pilot takes a few milliseconds. In the same extreme case `friend_home` takes about 50 ms, which matters more because it is asked again and again. To be looked at with P13.2.
- **Ghosts moved to P12.3.** Racing something that cannot be attacked is close to the Echo Trail, which the developer did not like, and Time Attack needs the same ghosts. The saved inputs of every race already hold what a ghost needs, so nothing is lost by waiting. The developer decides then.
- "Last rivals" on the friends page is now called "Recent pilots", because rivals are the marked ones.

The pair page and the list take the races together from one function. The first rule for the alert compared with the moment of the own best time, so a pilot who improved but stayed behind was never told. A deliberate fault showed it.

Live as 20261225195815 with the fingerprints of the tested functions. Tried there with two existing pilots in a transaction that was undone: both pages agree, and the other pilot sees nothing.

Tests: the database test `rivals` with 21 deliberate faults, all database tests, and four new or extended cases in `test/friends_test.dart` on three screen sizes with nine deliberate faults, each caught after one gap was closed. The affected tests of lobby, messages, comparison, results and leaderboards passed.

Version 44 is installed over 43 on the A07 (SHA-256 `372D7315EC6476CE7A59E2D98A7AF4BA666895861CDDDF9497FE672E33DD62D6`), progress kept. The A56 still has 43. Rivals have not been tried on a phone yet.

Next: rivals, friends and messages on two phones, and P10.1, consent, age and store rules. Seen there already: the consent code starts the ads in every case, also when the question fails, and the app identifier for ads is the public test one.

Version 44 is also installed over 43 on the A56 (23:23), progress kept.

## December 25 | Consent, age and store rules (P10.1)

The rules of Google Play and AdMob were read again and written down with the decisions and what is still open: [STORE_RULES.md](STORE_RULES.md). A [privacy policy](PRIVACY_POLICY.md) is drafted and not published.

**Causes found and fixed.**

- **Ads started without permission.** The old code started them after every outcome: refused, failed, no question, no internet. Now nothing starts and no ad is asked for until Google's consent tool says `canRequestAds`. The home screen asks whenever it comes to the front until it got an answer, so a start without internet is made up for.
- **The question could cover a race.** It was shown when it had loaded, wherever the player was by then. It now waits for the home screen.
- **An answer could not be changed.** Account, Privacy and rules, Ads has the button where Google requires one. Ads that were loaded under the old answer are thrown away.
- **Leaving the results waited for an ad.** The full-screen ad was loaded only when the player tapped, with all buttons locked and no limit. It is now loaded while the results are read, and without one the player goes on at once. For a reward the player asked for, the wait ends after ten seconds with a short note, and an ad that comes later is kept for the next time.
- **The results said "DOUBLED"** when doubling was only not on offer.
- **Players could take a public name without having accepted any rules.** Before the first online action five short rules are shown once. Without a yes there is no name and no account, and offline play goes on.

**Decisions.** 13 and older, no question about the age, and for everybody ads for teenagers that are not personal and at most PG. Buttons that start an ad now say so.

Tests: `test/ad_consent_test.dart` and `test/privacy_panel_test.dart` on two screen sizes, and the affected tests of account, lobby, dock, friends, profile, results and search. 21 deliberate faults were each caught. One got through at first, a second tap while an ad is on the screen, and has an exact test now.

Version 45 is installed over 44 on the A56 (SHA-256 `B0B43D6DFA55F7DE6C3263127544DDDE4668547FD38F44607EB075BB9ECE0F28`), progress kept. In its log Google's consent tool answered at 23:53:45.117, no question needed in Ethiopia, and the ads started at 23:53:45.419, after it. The privacy page was opened there. Not seen on a phone yet: the question for players in Europe, the online rules, and an ad itself. The A07 still has 44, the A17 has 41.

Next: P13.1, restricted staff access and a dashboard. With the next build, a way to try the European question on a test phone.

## December 26 | Paused, two lists saved

The developer pauses the plan here for other work.

- **Offers between pilots do not work properly**, reported by the developer: a "no" is not told to the pilot who asked, and offers that cross go wrong. New task P08.5 with a first matrix in [OFFER_SCENARIOS.md](OFFER_SCENARIOS.md). It stands in stage F of the build order, before the public stage, because friends would meet it in every test. Nothing is fixed yet. The silent "no" is confirmed by reading the code, the rest is not tried.
- **What only the developer can give** is now a list at the end of [the plan](ONLINE_BATTLE_PLAN.md).

Next, when the plan goes on: P08.5, then P13.1.
