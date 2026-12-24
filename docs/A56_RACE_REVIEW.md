# A56 online race review · 19 December 2026

Two players joined the online preview. Only the A56 was instrumented. The second result screen showed P2 at 44.757 s and YOU at 46.181 s. The other phone's timings and screen, network round trips and arrival order were not measured. No fatal exception, unhandled exception or ANR was found in the sampled app logs.

## 1. Frame rate deteriorated over consecutive races

The Flutter timing logger emits a sample after roughly 240 frames. At 60 FPS each stage has about 16.7 ms to finish.

| A56 sample | FPS | UI p95 | Raster p95 |
|---|---:|---:|---:|
| Lobby | 60.1 | 2.2 ms | 4.7 ms |
| First recorded lap, early | 53.1 | 10.1 ms | 23.1 ms |
| First lap, later | 43.8 | 13.2 ms | 26.4 ms |
| Second lap, early | 40.7 | 10.2 ms | 30.3 ms |
| Second lap, later | 14.8 | 15.7 ms | 96.7 ms |

The raster stage is the strongest lead. Its slow frames took almost six 60 Hz frame budgets. The recorder can add load, but a pre-capture sample also reached 16.9 FPS with 86.1 ms raster p95. Android reported thermal status 3 throughout the samples. That is a status code, not a temperature or proof of a particular cause. Compare the same replay cold and after three runs with recording disabled. Measure frame timings during actual play only, excluding still results screens.

The current adaptation in descent_game.dart waits for a high proportion of frames over 23 ms. It can miss sustained 18–22 ms frames. Profile the ocean, transparent effects, nearby power-ups and ships separately. Reduce distant detail and translucent overlap first. Preserve obstacle outlines, opponent visibility and simulation timing.

## 2. Low FPS also slows control updates

BattleSession.advance sends new samples only when the game updates, targeting 30 Hz. At 14.8 FPS a frame takes about 68 ms on average. The player then waits for confirmed steps, sent every three 60 Hz server ticks. That can make steering feel late. The host neutralizes stale input after 250 ms. There is no evidence that threshold was crossed. Measure touch-to-send, acknowledgement time and correction distance. Schedule input independently of drawing, preserve one-shot presses and predict local motion with server reconciliation. Test the same movements at 15, 30 and 60 FPS.

## 3. Competitive readability

At the cargo lift the floating control and combat feedback share the right side. At Fossil Jaws the bright impact, HOOKED text, rival and gate overlap. Move secondary status feedback outside the steering area, limit impact opacity and keep a visible marker above the opponent. In the second queue both pilots were visible around 5 seconds on the lobby timer, then waited about another 20 seconds. Show the remaining wait and offer a mutual rematch.

## Local evidence

Recordings are in the ignored build/race-review directory. They are separate clips with gaps between them. The video timestamps below measure encoded frames, which may differ from displayed frames.

| Clip | Interval | Encoded FPS | Gaps over 100 ms | Longest gap |
|---|---|---:|---:|---:|
| play0.mp4 | 23–59 s | 49.8 | 0 | 70 ms |
| play1.mp4 | 34–45 s | 34.1 | 0 | 67 ms |
| play1.mp4 | 46–59 s | 15.2 | 18 | 132 ms |
| play2.mp4 | 1–12 s | 10.6 | 30 | 150 ms |

Use fps.txt for app timings. Repeated rows in stats.txt represent polls of the same sample. The phone clock ran about 94 seconds ahead of the computer. TCP connection counts include tunnel connections and do not identify player count.
