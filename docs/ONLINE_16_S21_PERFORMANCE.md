# HADAL Online 16 · Two-phone race performance

23 December 2026 · Sunlit Vortex Shelf · Private internet preview · Course 347245144

## Finding

The S21 Ultra kept displaying frames on schedule while the simulation repeatedly ran out of confirmed movement. The strongest measured problem is the delay and uneven arrival of server updates. A separate 30 FPS world setting makes motion less fluid even when the connection is healthy. Increasing display FPS alone would leave the delayed controls and pauses in place.

Both phones used mobile data. The Windows host used the A56 hotspot and a public ngrok tunnel. The S21 Ultra was observed over USB. These are real online observations from the S21, with no matching A56 timing trace. No game code, server settings or graphics preferences were changed.

## Completed race

The S21 showed two finish times of 44.677 and 46.434 seconds. Its in-game Race Stats and the Android compositor provide complementary measurements. The 95th percentile is the point at or below which about 95% of samples fall. It is neither the average nor the worst case.

| S21 measurement | Observed | What the player experiences |
|---|---:|---|
| Input sent to acknowledgement received, p95 | 1,282 ms | Slow acknowledgements leave a long gap between attempted control and confirmation. This includes server and client processing. It is not a pure ping or an exact button-to-screen time. |
| Interval between race updates, p95 | 210 ms | About 4.2 times the expected 50 ms packet spacing. Several updates can arrive close together after a gap. |
| Updates starting with zero confirmed ticks | 445 | The race can appear stuck while the app continues drawing. This counts update calls, not 445 distinct freezes. At 60 updates per second it represents about 7.4 seconds of update opportunities, not measured freeze duration. |
| Largest queue | 33 ticks | Up to 550 ms of confirmed simulation waiting to play. The same session saw an empty queue and a substantial backlog. |
| Flutter frames / world draws | 60.2 / 30.2 FPS | Auto L3 targeted 30 world draws per second. The display can show the same underwater image twice. |
| UI and raster times, median | 2.3 / 6.0 ms | Neither stage was persistently overloaded in this sample. |
| UI and raster times, p95 | 5.2 / 13.2 ms | Each was under the 16.7 ms display interval at p95. These stages overlap. |
| Flutter frame gaps over 50 / 100 ms | 0 / 0 | No long display stalls in the race report. This does not measure movement. |

## Why movement can pause at 60 FPS

1. The server sends a batch every three simulation steps at 60 ticks per second. The client normally starts with six ticks, about 100 ms, and its synchronized playback target includes seven ticks of headroom, sometimes ten. A 210 ms gap can exhaust that reserve.
2. The client advances only confirmed steps. At zero available ticks it cannot advance the authoritative ship or opponent. The renderer can keep presenting frames. When a backlog returns, the clock can speed playback up to 108% while it drains. This matches a pause followed by uneven movement. The summary counters do not timestamp individual pauses.
3. Steering and climbing have a limited visual preview of eight steps, about 133 ms. It cannot simulate forward race progress or confirm attacks. Long acknowledgements can outlast what this preview covers.
4. The renderer also reuses the prior world image between scheduled draws. That explains steady lower motion detail, but cannot account for the 1.282-second acknowledgement measurement.

Code references in the current checkout include [packet batching](../server/local_battle.dart#L579), [acknowledgement timing](../lib/features/multiplayer/data/race_metrics.dart#L33), [confirmed playback](../lib/features/multiplayer/data/battle_session.dart#L542), [clock limits](../lib/features/multiplayer/data/rival_motion.dart#L8), [preview](../lib/features/multiplayer/data/steering_preview.dart#L10) and [world reuse](../lib/features/descent/render/descent_game.dart#L1857).

## Independent checks

Android SurfaceFlinger presentation timestamps were deduplicated across overlapping samples. Windows below are approximate PC local time, aligned to the phone's monotonic presentation clock. Menus, keyboard and reconnection screens are excluded.

| In-race window | Intervals | FPS | p95 gap | Longest gap |
|---|---:|---:|---:|---:|
| 21:48:30–21:49:08 | 2,288 | 60.24 | 16.68 ms | 33.13 ms |
| 21:50:30–21:51:13 | 2,590 | 60.25 | 16.67 ms | 17.25 ms |

The S21 reported Android thermal status 0 at sampled points. The data provides little support for a sustained thermal or display stall during those windows. It does not rule out brief hardware or scheduling delays.

Between races the S21 showed “Race host unavailable” and later joined successfully. This is a separate connection-stage symptom. Eight paired PC checks returned the expected HTTP 403 for unauthenticated requests to the local and public ticket endpoints. Median total time was 1.8 ms locally and 1,151 ms publicly, with public requests ranging from 940 to 2,385 ms. These fresh requests include connection setup and TLS. They did not use the running race socket or perform a successful ticket exchange. They cannot establish the exact cause of the join error.

## What remains unknown

The data cannot apportion delay between the mobile carriers, hotspot sharing, tunnel routing, host scheduling and client processing. There is no direct packet-loss measurement. It would be premature to blame one provider or the S21 hardware. A useful next comparison is the same two phones and course with the host on an independent connection, retaining both phones' Race Stats and server send timestamps. Compare acknowledgement p95, interval p95, empty updates per second and fresh world FPS separately. No such comparison or fix was performed here.

## Local evidence

[Race Stats](../build/s21-215127.png) · [Results](../build/s21-215117.png) · [Join failure](../build/s21-214928.png) · [Presentation samples A](../build/s21-online16.jsonl) · [Samples B](../build/s21-online16b.jsonl) · [Connection checks](../build/online16-probes.txt)

To reproduce the window summaries from the project directory, run `python build/race16both.py 140 183`. The raw files are local build artifacts and can disappear after a clean.
