# HADAL · Online play

## Current private test

Use Multiplayer inside the original HADAL app. Choose an editable public pilot name once on this device. The host verifies a Supabase session and permits one seat per identity. Build 4 reserves a name against the verified pilot at ticket request time. Case and Unicode compatibility variants share one unique key. The first successful reservation wins. If a name is taken, Rename & Retry keeps the current queue or invite choice. A successful rename releases the old spelling. The roster is sent in assigned seat order. Only the verified account can reuse its reservation. Losing an anonymous session can strand a name until recovery is implemented. Reinstalling or switching app packages can create a new anonymous identity. Account recovery is future work.

- **Find Race** joins in arrival order. Six start immediately, four or five after 4.5 seconds, two or three after 25 seconds from the oldest seat. Start Now shortens the wait if all current players vote. Everyone still loads before the countdown.
- **Create Room** generates a six-character code. Show the ROOM CODE panel to nearby pilots, copy the code or tap Share and choose a destination in the system share sheet. Anyone with the code can join while the room is open. Public Find Race requires no invitation. **Join Room** enters only that group. The host chooses one to three laps, and a group of up to six or a 1v1 for two. Every other pilot presses READY, and a change by the host takes that back, because they agreed to another race. The host starts once everyone is ready. The next pilot becomes host if the host leaves the room or loses the connection. Started rooms close. A new private race requires a new code, a rematch keeps the laps.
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

Home stops native audio output. Offline races pause for manual resume. In multiplayer, losing focus clears held controls and stops sending periodic inputs. The host clock continues. While hidden the client stops refreshing the lobby UI. A private room stays connected for up to 90 seconds away to send the code, and then keeps the place like after a lost connection. A pilot behind another app is not ready, and is again on return if the race is still the same. A public queue ends after five seconds. In a race the phone stops the stream after three seconds, the ship drifts on, and the race is caught up on return. Individual departures require all pilots advertising dnf=1. Before the first confirmed packet a departure leaves the others racing. A phone that has not loaded after 60 seconds loses only its own seat. In a public race a pilot left alone goes back to the queue with the time already waited. A friends' race with one pilot left is cancelled.

In an upgraded race the host keeps a detached seat for 15 seconds while the world advances and the ship drifts without controls. Reconnecting in time preserves the seat. Expiry marks an unfinished pilot DNF. Choosing Leave forfeits an unfinished place immediately on delivery. An existing finish stands. Departed seats cannot send more inputs or receive old race updates after requeue. Results put timed finishers first and show DNF or FORFEIT without a rank or time. The final remaining pilot must cross the line. An empty room closes. No replacement bot, ranked settlement or reward write. Planned host shutdown sends void/restart to unfinished rooms before closing peers. After a sudden loss of the host process the seat no longer exists and the phone says so. An unconfirmed result stays empty and a complete finish already received stands. Neither path creates a local penalty.

In the local source, the unrounded host finish time decides placement. Exact ties share competition places (1, 1, 3). The host keeps the previous row order within a tie. All tied leaders see Joint victory. Updated clients display up to six decimals for close times and reject any change to a confirmed finisher's time or row. Older clients can still show sequential places until upgraded.

A lost connection:

1. The host sends each pilot a random seat key with the race assignment. It stays the same for the whole race, is kept in memory only and never logged.
2. When the socket closes, or nothing arrives for 1.5 seconds, the phone starts an attempt every second without giving up the earlier ones. The key travels as bearer authorization to `/resume`.
3. The first connection that opens sends `{"type":"back","after":tick}`. Only then does it take the seat, and any older connection is closed.
4. The host answers with one `resumed` message. It holds the confirmed controls since that tick, with equal steps counted instead of repeated, and who left meanwhile. The newest frame follows. The phone replays this in a moment, without sounds for anything older than a second.
5. After a finish every seat stays for the same 15 seconds, because the host cannot know whether the result arrived.

A place in a private room is held for five minutes in the same way, with a key of its own and the same `/resume`. The code keeps working meanwhile, also when nobody is connected. The others see the pilot as away. For the first 15 seconds nobody can start, because a short outage must not cost a friend the race. After that the race starts without the pilot, who is told so. If the host did not notice the loss and the race has begun, the same key opens the seat in it: the phone sends `back` with `lobby: 1` and gets the assignment once more. Entering the code again after the app was closed gives back the same place.

A phone remembers that a race runs. If Android closes the app, the next start goes straight back and asks only for that race (`back: 1` on ready). The host answers `over` if there is nothing to go back to. Find Race works the same way, but looks for a new race then. The host knows the pilot, sends the assignment with `back: 1`, and the whole race follows once the course is loaded. A pilot who chose Leave without a connection sends the old key as `left` with the next search, so the choice stands. A second connection of the same pilot replaces the first, which gets `replaced`. There is no pause, substitute bot, invulnerability or extra reward.

Run `dart --packages=.dart_tool/package_config.json tools/shelf_client_smoke.dart` for manual-clock loopback tests with test identities. These do not validate an internet host, production identity service or physical network change.

### Recovery checks for private testing

For an authorized preview test, set HADAL_RECOVERY_TRACE=1 before starting the host to log seat numbers and ticks without names or keys. With the existing private internet defines, tools/shelf_test_peer.dart --private-phone takes a fresh invitation on stdin. Start the room on the phone once both are present. The --friends-recovery test uses two scripted guests and interrupts one socket. These modes create real guest records. Keep preview configuration private. Check the phone results against the guest output and the host trace. A resume handshake alone does not prove recovery.

## Local combat rules

Updated pilots advertise `combat: 1` on ready. Use the new rules only when the host confirms that flag on start for the entire roster. A mixed room stays on legacy rules. Every pilot gets the same 60 Hz steps. The host resolves same-tick shields before attacks and awards a cache once at earliest contact. Ties use initial distance and then rotating priority from the race seed and tick. Run `dart --packages=.dart_tool/package_config.json tools/shelf_fairness.dart` for the in-memory delay and retry scenarios. Existing performance replays use legacy rules.
