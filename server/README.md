# Local race authority

## Private internet preview

For current tests install `build/HADAL-Online-Main.apk` (original package `com.sudotechlabs.hadal`). Open HADAL → Multiplayer. See [the room guide](../docs/MATCHMAKING.md). Run the main entry point with HADAL_SHELF_PREVIEW unset and both dart_defines.json and build/internet.json passed as separate --dart-define-from-file arguments. Sign updates with the matching original application certificate. The old separate Shelf builds below are for regression tests only.

Use the verified ARM64 build `build/HADAL-Online.apk` only on the two trusted test phones. Keep this PC online. If the host and tunnel are stopped, restart both with `./tools/start_shelf_internet.ps1` from the project root. Ctrl+C ends that session. This relies on the local ngrok account, ignored build/internet.json and the private host key in %LOCALAPPDATA%/HadalPreview. Keep that key on this computer. The preview invitation is embedded in the APK and is unsuitable for public distribution. The separate test service listens on loopback 18789. Never forward the USB host on 8787.

On each phone use **Multiplayer → Find Race**. Keep the game open. Each phone needs internet and a distinct guest. A two-pilot race starts after the oldest wait reaches 25 seconds and both phones load. See the departure rules below for live and mixed-version rooms. Start Race remains offline.

## USB development host

This is a development host for [phases 02–04](../docs/ONLINE_BATTLE_PLAN.md). The command-line server checks Supabase sessions and runs the Shelf simulation on loopback. It does not save race results. Keep it off the public internet.

## Reproduce

From the project root with the Flutter project dependencies resolved, run

```powershell
python tools/battle_status.py
flutter test --no-pub test/battle_room_test.dart test/sunlit_shelf_test.dart
dart --packages=.dart_tool/package_config.json tools/battle_smoke.dart
dart --packages=.dart_tool/package_config.json tools/guest_battle_smoke.dart
dart --packages=.dart_tool/package_config.json tools/shelf_client_smoke.dart
```

The first smoke test opens two through six local WebSocket connections, advances a manual clock and compares first and last frames and control acknowledgements. The second checks admission with simulated identities. The third exercises the same session and simulation code as the Shelf UI at two and six seats, including a delayed load, movement combinations, ordered events, finishing times and a separate disconnect case. All use ephemeral ports and work offline.

Only for an intentional live Auth check, appending `--live-guests` to the second command creates two new anonymous users in the configured Supabase project. It signs out their sessions at the end. The Auth records remain until a separate cleanup. It creates no game profiles, rankings or saved matches. Use the offline version for routine regressions.

For a manual session using the real clock and the project URL and publishable key from the ignored `dart_defines.json`, run

```powershell
dart --packages=.dart_tool/package_config.json server/local_battle.dart
```

## Play two or more Android previews over USB

The preview is a private test. Use trusted hardware only. The host checks each guest session with Supabase. Phones need internet for sign-in and a live USB connection to the same development PC for racing. The PC and app must use the same game code. Keep the host on loopback. There is no remote internet endpoint.

1. Build the preview from the project root and install it on each ARM64 phone. Confirm USB debugging on the phones. The preview has its own package, separate from the main app.

```powershell
$env:HADAL_SHELF_PREVIEW='1'
flutter build apk --profile --no-pub --target-platform android-arm64 --dart-define-from-file=dart_defines.json -t lib/shelf_preview.dart
adb devices
adb -s PHONE1 install -r build/app/outputs/flutter-apk/app-profile.apk
adb -s PHONE2 install -r build/app/outputs/flutter-apk/app-profile.apk
./tools/start_shelf_host.ps1 -Devices PHONE1,PHONE2
```

2. Replace PHONE1 and PHONE2 with device serials from `adb devices`. Keep the host running. Each device should have a distinct pilot. Open **HADAL Shelf → Multiplayer → Find race**. The first pilot waits as long as necessary. A second pilot starts the match when the oldest wait reaches 25 seconds. Rooms start earlier for four or more. There are no automatic bot entries.
3. All pilots use the ROV-7 with Nami and one lap. Offline ship and lap selections remain independent. The shared countdown waits for every device to finish loading. Updated rooms allow individual departures after the first confirmed packet. Use **Race again** to join a new queue. No progression, ad or rating writes occur on this path.
4. Stop the host with Ctrl+C after the test. Re-run the script if USB disconnects. Keep **Start race** for offline practice.

For an explicitly scripted integration check only, an operator can run `dart --packages=.dart_tool/package_config.json tools/shelf_test_peer.dart --usb-test` while exactly one consenting tester waits in an isolated room. This uses one new anonymous Auth record and signs out after the race. It never runs as a matchmaking fallback.

## Protocol v1

Use the native Dart `BattleTransport` on a trusted development machine. Both requests require `X-Hadal-Build` with the value of `raceBuild` in `lib/features/descent/sim/race_rules.dart`. The host accepts no query parameters or browser origins.

1. Send an empty POST to `http://127.0.0.1:8787/ticket` with a Supabase access token as the bearer credential. The host resolves the user through the configured project's HTTPS Auth endpoint.
2. Use the returned single-use ticket as the bearer credential for `ws://127.0.0.1:8787/battle` within 15 seconds. Issuing a replacement invalidates the earlier ticket. A new connection of the same pilot replaces the earlier one. Never pass credentials in URLs or log them.
3. Wait for `hello` and send the following text message within ten seconds. Each message is a UTF-8 JSON object.

```json
{"type":"ready","v":1}
```

The host sends `queued`. Six seats start immediately. Four or five may wait 4.5 seconds for a full grid. Two or three can start after the oldest active entry has waited 25 seconds. A single seat waits for a second person. Closing a queued socket cancels that entry. In a private room `queued` also carries the code, the laps, `duel`, who is host, ready and away, whether the race can start (`go`) and the key of the place. Pilots answer with `{"type":"room"}` and `ready`, the host also with `laps` (1 to 3) or `duel`. The host decides what is allowed and sends the state to everyone with its next step. The rules are in `friend_rooms.dart`. Race setup sends `start` with a seed, seat index, roster size, simulation frequency and version. Every pilot uses Nami and the ROV-7 for the prototype.

After assignment, prepare the scene and send `{"type":"loaded"}`. Every pilot has up to 60 seconds to load. A phone that needs longer loses its seat, and the others race on. The host waits for all remaining seats before advancing the countdown. In a public race a pilot left alone before the start gets `queued` again on the same connection, with the time already waited. Send controls after assignment. Sequence numbers increase within the assigned seat. Higher samples replace analog inputs while pending taps and the latest optional move are saved for the next tick. The optional integer `move` follows FlightMove order from 0 through 4.

```json
{"type":"input","seq":1,"steer":0.25,"climb":-0.1,"buttons":2}
```

Both axes must be finite within −1 to +1. Button bits 1, 2, 4 and 8 mean boost, roll, use and special. Bit 16 holds the knife-edge control. The room drops unknown fields, replayed samples and invalid ranges. It neutralizes held controls after 15 ticks without input. The server takes 60 fixed steps per second, broadcasting one identical frame every three ticks and a final frame when everyone finishes. See `BattleRoom.takeFrame` for the current compact list fields.

## Limits against misuse

- The host computes speed, health, boost, cooldowns, hits and results. A phone sends only controls, and at most one of them counts per step. Only that one is recorded for the replay.
- A connection may send 200 messages per second, with a reserve of 3,000 for the backlog after an outage. Beyond that it counts as leaving the race.
- A pilot who breaks three public grids within ten minutes gets `{"type":"wait","seconds":n}` and may search again three minutes after the last one. Friends' rooms are not affected. The count lives in memory and ends with the host.
- At most 32 sign-ins are checked at once. Others get 503 and try again.
- `select * from race_pairs()` with the service role lists pilots who meet often in public races while the same one wins. It is a hint to look at the saved races, not proof, and nothing is punished automatically.

## Saved results

The cloud host saves every race that started through `record_race` in Supabase. See [the migration](../supabase/migrations/20261224143118_race_results.sql). `RaceRecord` builds the result from the host's own simulation under a random race ID. `RaceOutbox` sends it until the database confirms, waiting 1 to 60 seconds between tries, and never blocks a race. The local and ngrok hosts have no outbox and save nothing.

With an outbox, `start` also carries the race ID as `race`. A pilot reads the saved race with `race_summary(race)`, which stays null until the database has it. The `finish` frame carries `stats`, one entry per seat with `passes`, `hits`, `taken`, `breaches` and `escapes`. `RaceTally` counts them from the simulation, so `RaceRecord.reproduces` checks them too.

A client that sends `rematch: 1` in `ready` gets `rematch: 1` in `start` and keeps its connection after the finish. The host then sends `{"type":"rematch","here":[seats],"votes":[seats],"left":ms}` on every change, and the client votes with `{"type":"rematch","want":true}`. The next `start` comes when everyone still here agrees, or after 30 seconds with at least two votes. Rematches are saved as `private`. Everyone else is disconnected after those 30 seconds. Sending `ready` again on the open connection looks for another race.

A host that knows quick messages says so with `say: 1` in `hello`, and a client that shows them sends `say: 1` in `ready`. While pilots wait together or stay after a race, the client sends `{"type":"say","m":"ahoy"}` with a name from `QuickMessage`. Everybody there, the sender too, gets `{"type":"said","by":"MARLIN","m":"ahoy"}`. Unknown messages are dropped. Each pilot has four at once and one more every two seconds. Nothing is passed on during a race.

- Finishers earn the same Lumens as in an offline race. Pilots who left or lost connection earn none. A cancelled race is saved as void with its reason.
- The outbox lives in memory. A host that crashes before the database confirms loses that result. A normal stop gets eight seconds to deliver.
- Each finished race keeps its inputs. `RaceRecord.reproduces` replays them and compares the result. Run it away from the host, because it takes longer than a live race can wait.
- `SUPABASE_RACE_KEY` is a Supabase secret key used only by the cloud host. Give the host its own key, so it can be revoked alone. It has full database access, so never put it in the app, the repository or a log.

Check both sides with `./tools/test_database.ps1`.

## Unexpected errors

One broken connection or race must not take the others down. An error while reading a message closes that connection. An error in a race cancels only that race, saved as void with the reason `error`. The host goes on and writes one `PROBLEM` line with the place, the error and the stack, then every 3600th time it comes back. Exceptions appear by type only, because they can quote what a phone sent. The cloud host still exits when it cannot start.

Look for `PROBLEM` in the log after every release. Each one is a bug to fix, not noise.

## Race timing

Every frame carries `srv: [sentUs, [arrivedUs per seat]]` on the host's monotonic clock. At the finish each client sends one `timing` message of whole numbers. The internet host appends both sides to `build/race-timing.log` (set `HADAL_RACE_TIMING=0` to disable). Lines hold the course, seat and numbers only. Clients and hosts without this support ignore it. Nothing here affects playback, hits or results.

- `slowUp`, `slowHold`, `slowDown` split the slowest 5% of controls into upload, server and download milliseconds. Upload and download are relative to the fastest exchange of that race. `floor` is that fastest path.
- `buffer95` is the wait before a received packet is played. `screen95` runs from sending a control to simulating it on the phone.
- `stalls`, `stallMax`, `stallSum` are pauses over 50 ms in race motion.
- Host `tickLate95` shows whether this PC kept up. Discard a race when it is far above 20 ms. `inputGap95` is the spacing of accepted controls per seat.

The older "Input to server reply" counts only the newest control in a burst and understates stalled uploads. `trip95` counts every control.

Check the attribution with `dart --packages=.dart_tool/package_config.json tools/shelf_timing_smoke.dart`. It runs one real-time loopback race with added delays. Run it without other heavy work.

## Remaining work

- Add TLS, shared seat reservations across hosts, session revocation checks, skill and latency matching and limits per address before a public release. Tickets and active seats are currently in memory on one host.
- The Shelf renderer now replays the confirmed control steps from the seed and reconciles hull state and order every frame. A pilot who was away gets the confirmed controls of the missed time, or of the whole race. See [the reconnect steps](../docs/MATCHMAKING.md).
- Individual departures require every ready message to advertise `dnf: 1` and the start message to confirm it. Older rooms and pre-play departures retain cancellation. In live rooms `forfeit` applies only to its sender. Close 4001 signals leave, 4002 an unrecoverable client failure. A lost connection keeps its seat for 15 seconds without controls. The host sends each retirement in the affected frame as `retired: [[stepOffset, seat, isForfeit]]` with zero-based offsets. Replay applies it before that step. Hull finish time stays null for unplaced seats. Earned times survive subsequent departures. A pilot who leaves a ranked race shares last place in the rating.
- `ranked: 1` in a ready message asks for the ranked search. The host answers `denied` with `rankedLater` and `left` while fewer than three Quick Battles are saved, or with `rankedClosed` when the database does not answer. `queued` and `start` carry `ranked: 1` for a ranked race. An older app never asks for it.
- The ranked search goes by rating. The pilot who waited longest gets the closest rivals, those within 100 points at once and 5 points more with every second. After a minute anybody will do. Pilots who all vote start at once, whatever their rating. `queued` shows each pilot the six closest, and `starts` says in how many milliseconds they race if nobody else comes. An app without `starts` counts from `wait` and can show zero too early in Ranked.
- Keep the deterministic tests and the two-device internet release check distinct. There is no rating in this host.
