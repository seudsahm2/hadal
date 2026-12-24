# HADAL · Online play

## Current private test

Use Multiplayer inside the original HADAL app. Choose an editable public pilot name once on this device. The host verifies a Supabase session and permits one seat per identity. Build 4 reserves a name against the verified pilot at ticket request time. Case and Unicode compatibility variants share one unique key. The first successful reservation wins. If a name is taken, Rename & Retry keeps the current queue or invite choice. A successful rename releases the old spelling. The roster is sent in assigned seat order. Only the verified account can reuse its reservation. Losing an anonymous session can strand a name until recovery is implemented. Reinstalling or switching app packages can create a new anonymous identity. Account recovery is future work.

- **Find Race** joins in arrival order. Six start immediately, four or five after 4.5 seconds, two or three after 25 seconds from the oldest seat. Start Now shortens the wait if all current players vote. Everyone still loads before the countdown.
- **Create Room** generates a six-character code. Show the ROOM CODE panel to nearby pilots, copy the code or tap Share and choose a destination in the system share sheet. Anyone with the code can join while the room is open. Public Find Race requires no invitation. **Join Room** enters only that group. The host starts with two to six pilots. The next pilot becomes host if the host leaves the lobby. Empty and started rooms close. A new private race requires a new code.
- This temporary host has a 12-connection limit. Older Shelf clients can join the public queue with seat labels. Install the main app on both phones for friend rooms. All races here are unranked with equal equipment and no ad benefits. Race Stats measures local frames and input acknowledgements including server batching.

## Scaling to thousands of players · proposed P04.2

1. Verify identity once and enforce a shared seat reservation across hosts. Measure latency to several regions. Partition by compatible rules, build, class and reachable region. Never use spending, ads, names or phone model.
2. Anchor each group on the oldest eligible pilot. Retrieve a bounded candidate set near that pilot's rating from an indexed queue. Prefer low worst-player latency, similar skill and longer waits. Use trusted results and a provisional band for new players. Widen skill tolerance gradually while protecting latency limits. Allow fair two-player starts. Keep friend rooms separate.
3. Atomically reserve the roster with a short lease. Allocate an available regional simulation worker and issue server-specific tickets. Release failed reservations and restore queue priority. Use idempotent result settlement.
4. Load test thousands of synthetic arrivals and worker failures. Record p95 wait, worst ping, skill spread, duplicate reservations, simulation deadlines, memory and bandwidth. Size the fleet from observed capacity. Production scale is unverified.

## Future ships, effects and oceans

Keep ability IDs, server timing, collisions and danger cues independent of rendering. Test each new effect and course with deterministic inputs and race timing metrics. Recheck frame budgets whenever art changes.

## Leaving and returning

The results screen offers Join Room directly after a public or private race. Enter the new host code. The previous race code expires at start.

Home stops native audio output. Offline races pause for manual resume. In multiplayer, losing focus clears held controls and stops sending periodic inputs. The host clock continues. While hidden the client stops refreshing the lobby UI. Private lobbies allow up to 90 seconds away to send invitations. Other active sessions allow up to five seconds away, subject to connectivity and the live packet buffer. Build 8 or newer and a matching updated host can resume a short live race disconnect in the same app process. Individual departures require the updated host and all pilots advertising dnf=1. Before the first confirmed packet, or in mixed rooms with older clients, a departure can still cancel the race.

In an upgraded race the host neutralizes a detached seat for 300 ticks while the world advances. Reconnecting in time preserves the seat. Expiry marks an unfinished pilot DNF. Choosing Leave forfeits an unfinished place immediately on delivery. An existing finish stands. Departed seats cannot send more inputs or receive old race updates after requeue. Results put timed finishers first and show DNF or FORFEIT without a rank or time. The final remaining pilot must cross the line. An empty room closes. No replacement bot, ranked settlement or reward write. Planned host shutdown sends void/restart to unfinished rooms before closing peers. A sudden process loss can only expire recovery if the replacement has no history. An unconfirmed result stays empty and a complete finish already received stands. Neither path creates a local penalty. Cross-process restoration remains open under P05.3.

In the local source, the unrounded host finish time decides placement. Exact ties share competition places (1, 1, 3). The host keeps the previous row order within a tie. All tied leaders see Joint victory. Updated clients display up to six decimals for close times and reject any change to a confirmed finisher's time or row. Older clients can still show sequential places until upgraded.

The updated client opts in at ready. After ticket authentication the host sends a random race-specific seat key in the assignment. Keep it in memory only and out of logs. A socket loss or a 1.5 second stream stall triggers a bounded retry over the same transport. The client sends the key as bearer authorization and its last received complete tick in the resume handshake. The host rotates the key, supersedes the old socket and replays contiguous authoritative frames from a shared 100-packet history, including a finish during the grace period. Queued confirmed frames and partially played packets stay intact. The host clears pending inputs and retains sequence history. There is no pause, substitute bot, invulnerability or extra reward during recovery.

Run `dart --packages=.dart_tool/package_config.json tools/shelf_client_smoke.dart` for manual-clock loopback tests with test identities. These do not validate an internet host, production identity service or physical network change.

### Recovery checks for private testing

Build 9 retains the five-second recovery limit while waiting for the upgraded socket and replay. Build 8 could abandon an accepted upgrade at two seconds after the host rotated the key. The 1.5 second stall detector resumes after receipt of the missing frames. The independent hidden-session timeout still applies.

For an authorized preview test, set HADAL_RECOVERY_TRACE=1 before starting the host to log seat numbers and ticks without names or keys. With the existing private internet defines, tools/shelf_test_peer.dart --private-phone takes a fresh invitation on stdin. Start the room on the phone once both are present. The --friends-recovery test uses two scripted guests and interrupts one socket. These modes create real guest records. Keep preview configuration private. Check the phone results against the guest output and the host trace. A resume handshake alone does not prove recovery.

## Local combat rules

Updated pilots advertise `combat: 1` on ready. Use the new rules only when the host confirms that flag on start for the entire roster. A mixed room stays on legacy rules. Every pilot gets the same 60 Hz steps. The host resolves same-tick shields before attacks and awards a cache once at earliest contact. Ties use initial distance and then rotating priority from the race seed and tick. Run `dart --packages=.dart_tool/package_config.json tools/shelf_fairness.dart` for the in-memory delay and retry scenarios. Existing performance replays use legacy rules.
