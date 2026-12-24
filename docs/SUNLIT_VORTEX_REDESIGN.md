# HADAL | Sunlit Vortex Shelf
## Single-ocean production brief · 16 December 2026

**Status — planning only. Begin implementation on the owner's signal.** Keep OceanId.sunlitShelf, its unlocks, rewards, race types and story identity. Preserve the seven other courses and the owner's working edits. Keep the existing gameplay stack for the first prototype. No account, service, engine migration or general performance project is assumed.

## Direction for the implementer

Build a place where a pilot can read the water before reading the HUD. Start just below a moving silver surface. A sand channel sweeps between two enormous limestone shoulders. One shaft of sunlight reaches through a breach, strikes the sand and lights the underside of a broken arch. The player can bank alongside two rivals, see blue water through the far opening and choose a line without aiming for a tiny ring. In the shadow, the craft loses its sharp top highlight while a pale reflection from the sand remains under its wings. A turn leaves a curved, thinning disturbance behind it. Beyond the arch, a ruined tidal observatory gives the place a history. Its scattered instruments point toward the current that swallowed it.

Use this shot as the first playable test. Judge it at full race speed from the normal phone camera, then from both walls, near the floor and looking back. Make the entire lap meet that standard. A beautiful opening frame alone fails.

## Why this ocean

I compared the active course lists in lib/features/descent/sim/ocean_course.dart with the generated cross sections in course_data.g.dart and the existing build/ocean_worlds captures. The renders sample the first structure, not a complete race. Values below are the smallest sampled laneR minus laneL across each course's active pieces. They are lane bounds in game units. Interior solids can reduce usable space. These measurements do not establish collision-free flight.

| Ocean | Active pieces | Minimum width | Decision for this brief |
|---|---:|---:|---|
| Sunlit Vortex Shelf | 4 | 120 | Default course. Best range of daylight, shadow, masonry, open water and currents. The first arch exposes the most important problem early. |
| Volcanic Helix | 4 | 240 | Strong spiral motion. Hot emissive surfaces would make it harder to judge daylight and material color. |
| Spire Colonnade | 4 | 168 | Strong depth cues and slalom. Shares gorge_road with Frost, complicating isolation. |
| Cryogenic Frost-Shelf | 4 | 168 | Strong translucency study. Shares the gorge and needs a more specialized ice treatment. |
| Leviathan Graveyard | 2 | 132 | Memorable silhouettes. Repeating ribs pose a camera and clearance challenge. |
| Midnight Void | 2 | 72 | Dark navigation study with very little scope for the requested sunlight. |
| Toxic Tanglewood | 2 | 624 | Generous outer bounds. Branches inside them still need checking. Dense foliage would make route clarity harder to assess. |
| Magma-Rift Core | 1 | 192 | Focused heat and rock study with limited variety over a lap. |

### Where Sunlit breaks down

| Piece | Length | Entry width | Median width | Minimum width and first local distance | Rows under 300 | Minimum vertical range* |
|---|---:|---:|---:|---|---:|---:|
| canyon_road | 4,780 | 432 | 372 | 120 at 2,200 | 43/240 | 122 |
| ruins_avenue | 3,660 | 720 | 720 | 180 at 2,160 | 16/184 | 294 |
| caldera | 9,260 | 768 | 768 | 360 at 2,360 | 0/464 | 182 |
| charybdis | 3,400 | 588 | 576 | 264 at 3,380 | 3/171 | 294 |

*Sample every 20 units. Vertical range uses min(ceiling, 340) − 10 − max(floor, 12) before hull probes. Minima need not coincide. At canyon 2,200 the bounds are −60 to +60, floor 12, ceiling 144. With the current 15-unit side radius that leaves only 90 units of center travel before wing and rock checks. At ruins 2,160 both bounds lie left of center, from −252 to −72. Widening around the wrong center would leave a sudden sideways diversion. Charybdis needs attention at the exit. The caldera needs a headroom and sightline pass even at its generous median width.

The existing road test permits widths just over 110, headroom over the line just over 40 and fewer than two average contacts per piece. It can pass a frustrating lap. The game already has airframe probes, voxel contacts and pilot assist. Check their agreement with the visible, banked model, especially between ticks and across piece seams. Do not attribute every visual overlap to physics.

Local evidence, if still in build/
- ocean_worlds/sunlitShelf_a.png shows a hard seam, a square overhead frame and an intensely lit flat strip of seabed.
- ocean_worlds/sunlitShelf_b.png shows the rock throat, noisy repeated surface detail and a bright trail covering the center.
- descent_snapshots/ui_06_race.png shows a foreground rock obscuring the craft, overlapping feedback and square icon glyphs. Recheck current device fonts and draw order before diagnosing the cause.
- The snapshots are dated Dec 13. Capture a fresh baseline with the current working tree before editing. Existing test names and older shot labels may refer to an earlier course.

## How to use the references

Read the [full Afterlight article](https://developers.openai.com/blog/building-afterlight-with-astra) alongside the [interactive demo](https://afterlight-piscine-des-ormes.openai.chatgpt.site/). The pasted excerpt ends mid-discussion. The transferable workflow is to compare a target composition to playable geometry, separate static light from changing reflections, hold exposure constant for comparisons, and revisit the same defect from multiple viewpoints. Its pool, browser stack and reported timings are specific to that example. The linked WebP comparisons were available as captions in this review. The five supplied screenshots were visible directly.

| Supplied frame | Take into HADAL |
|---|---|
| Night chase | One landmark visible beyond the immediate action. Keep a clean contour around the craft against a quieter patch of water. |
| Aerial rider | Layer near, middle and distant forms. Let the craft occupy a modest part of the view so the player can anticipate a bend. |
| Pool hall | Use this as the main lighting reference. Repeated structural bays establish scale. Openings explain where light comes from. Preserve detail in shade. |
| Moving boat | Leave a history of steering in the water. Translate surface foam into submerged turbulence, fine bubbles and displaced sediment. |
| City junction | Give each material and object a purpose. Cluster small details near joints and edges. Keep the route easy to read through the clutter. |

Treat the narration as context. No dependency on the advertised tools or claims. Gather real reference photos of submarine limestone arches, submerged masonry, sand ripples, backlit suspended particles and underwater thrusters before asset work. Record provenance and usage rights for any incorporated material. Keep concept art separate from gameplay evidence.

## Lap design

Keep the current 41,200-unit lap as the initial timing constraint, including 3,300 units before the first piece and four 4,200-unit connecting stretches. Verify the finish trigger independently. Rebuild the connectors too. No blank straight between landmarks.

| Lap distance | Experience and construction |
|---|---|
| 0–3,300 | Launch over pale sand. Sparse seagrass leans down-current. A pair of weathered survey pylons brackets the start outside the racing space. Show the split crown of the first arch from the grid. Keep the launch pack clear. |
| 3,300–8,080 | **Canyon**. Replace the narrow tube with a tall asymmetric arch and a second broken shoulder. Undercut the base, build a real soffit and rear face, and bury the feet in talus. Open a skylight off the line. The exit is visible before the jet enters shade. |
| 8,080–12,280 | Fade from rough rubble to sand fans, then introduce fragments of cut stone. Reveal the observatory across a bay. Let players regroup and pass. |
| 12,280–15,940 | **Ruins Avenue**. Two offset terraces flank a broad flooded avenue. Give columns bases, broken capitals, believable support and erosion at joints. Move the fallen lintel out of the central line. Use the negative space of a missing wall to frame the next turn. |
| 15,940–20,140 | Stonework gives way to fractured ledges. Schools of small fish turn away from the approaching pack. Silt curls toward the basin. Show the far rim before the descent. |
| 20,140–29,400 | **Caldera**. Carve a long banked shelf into a basin. Separate near ledges, middle terraces and a distant opposite wall. Show the inner drop through drifting particles. A broad turn, a sun break and a recovery stretch divide the longest section. No solid-looking surface across the route. |
| 29,400–33,600 | Reduce sunlight under an overhang. Debris and trailing plants signal accelerating flow. Give the player time to line up for the last arc. |
| 33,600–37,000 | **Charybdis**. Keep the vortex to one side of a wide crescent. Use concentric shearing currents, suspended grit and a dark core below. Frame the bright exit with high rock shoulders. Remove the final pinch. Preserve existing gameplay forces unless separately tested. |
| 37,000–41,200 | Return to open water. Bring the split crown back from another angle. Frame the Lantern against uncluttered blue, clear the finish approach, and validate the wrap through the start gate. |

## Flight, collision and framing

Treat the figures below as initial design targets. Recalculate after measuring every rendered hull and its swept volume during banks and rolls. Never shrink the craft or its collision body to manufacture clearance.

1. Establish one local coordinate frame for the road, mesh, solid volumes, pickups, AI line and camera. Measure maximum lateral and vertical spans W and H over all hull poses. Inspect cross sections every 20 units and more densely at transitions. Require a connected free passage through each section, including between samples.
2. Start with a clear main opening at least max(480, 6W) wide and max(260, 4H) high. Aim for 600–800 width on passing stretches. Add space for camera travel above and behind the racing line. Enlarge the actual mesh and its surrounding terrain. Derive bounds from the rebuilt space. Keep any collision padding explicit and apply it once.
3. Provide at least 1.25 seconds of readable route before forced changes at measured boosted speed. At nominal 950 × 1.55 this is about 1,841 units. The existing 700-unit entry blend alone lasts about 0.48 seconds at that speed. Preview corners earlier, soften abrupt line offsets and blend floor, pitch and bank across seams. Test faster loadouts separately.
4. Make a deliberate choice for every opening. A tunnel gets a continuous solid roof and tall side masses extending beyond legal ascent. A broken arch can be crossed above only if that route is intentionally built, clear and rejoinable. For this first pass keep one broad route. Avoid a visibly open gap blocked by an invisible ceiling. Mark open-water boundaries with terrain, current and gentle steering cues.
5. Check the swept nose, tips, belly and tail against geometry through each 60 Hz step, including rolls, boosts and piece entry/exit. Resolve contact along the surface, retain tangential motion and prevent repeated punishment for one scrape. Validate after resolution. Keep assists predictable and allow players to choose their own overtaking line.
6. Sweep a small camera volume from the follow target to the desired eye and test near-plane corners. Shorten or raise the rig before obstruction, then restore distance smoothly. Limit roll, anticipate bends and keep the full player hull in view. Test a starting framing of 18–24% screen width and a center around 68% screen height. Adjust against real phone captures.
7. Classify overlaps in diagnostic views. A hull inside solid geometry is a physics failure. A clear hull hidden by rock is a camera or visibility failure. A marker drawn over the jet is a compositing failure. Fix each at its source.

## Rendering and material instructions

**Prove visibility first.** Inspect render/structure_mesh.dart, trench_3d.dart, course_mesh.dart and descent_game.dart. The current Canvas path groups geometry by material and road slice. Build a test with a craft crossing behind one column and in front of another, an arch overhead and a transparent wake. Inspect opaque depth, near-plane clipping, two-sided surfaces, seams and transparency order. Compare projected silhouettes with the collision overlay. If sorting fails, subdivide and clip the affected batches. If this cannot solve intersecting geometry, prototype a depth-buffered scene pass behind a Sunlit-only switch before investing in final assets. Document device support and integration costs before any wider renderer change.

**Build finished forms.** Start from large silhouettes, add stratified fractures, then small erosion, shell colonies and sediment at plausible scales. Use a consistent physical texture scale. Vary rock strata across formations, break repetition with local masks, and give exposed edges thickness. Inspect undersides and reverse views. Seal unintended holes and intersections. Avoid flat ribbons, paper-thin walls, isolated props floating above the floor, repeated cones and unrelated neon trim.

**Light the place.** Establish a shallow shelf with one fixed sun direction. Treat race progress and optical depth separately. Check the HUD's distance/depth wording against the fiction before displaying a physical depth. Deeper parts get softer blue fill and weaker surface patterns. Use bright sand as a secondary source under the arch. Bake direct visibility, indirect color and contact shading separately into geometry or lightmaps. Sample a small grid of ambient light along the course for moving hulls. Test a bright sand patch and a dark rock patch at the same distance. They should illuminate the underside differently.

**Make materials react.** Use neutral base color without painted highlights. Give limestone a broad chalky response, sand a fine diffuse grain, cut masonry chipped edges and seams, metal fittings localized corrosion, and the ship clean changing highlights with subtle wear. Use roughness and surface normals where the selected rendering path supports them. Otherwise prove baked shading plus view-dependent hull highlights in the prototype. Hold highlights below clipping, especially on white ships. Do not promise real-time global illumination or HDR display output.

**Render the water volume.** Start with a clear foreground. Attenuate scene color by camera-to-surface distance per channel and blend toward a local scattering color as distance increases. Keep nearby warm details. Let far silhouettes lose contrast gradually. Use a moving surface seen from below only where there is an unobstructed view upward. Confine shafts to openings, soften their boundaries and stop them at solid surfaces. Apply shifting caustics in world space to illuminated receivers with depth, angle and shadow masks. Keep the cave dark except for bounced light and direct openings. Disable the repeating lens wash for this ocean during comparison. Do not stack it over the replacement. Separate background, world effects, optics and HUD.

**Make the jet displace water.** Emit from actual thruster sockets and wing tips. Store a short world-space history, advect old samples with local flow, broaden and dissipate the trail over time. At cruise use faint distortion and sparse particles. Under acceleration introduce a short denser core, then thinning eddies. During hard turns let outside and inside trails differ. On throttle release detach the old wake. Near sand raise a localized delayed plume that settles. Keep stone clean. Never let trails shine through rock, cover the vehicle or become a solid glowing ribbon. Tie sound and subtle vibration to acceleration, confinement and proximity. Avoid continuous camera shake.

**Redesign this race HUD.** Use compact aligned numerals and a clear progress indicator along the top with pause at the edge. Group controls in lower thumb zones, respect safe areas and retain touch area even when icons shrink. Use tested bundled glyphs or drawn icons. Keep the central 50% of width between 20% and 80% of height free of persistent labels. Move transient boost feedback beside its control. Place world guidance on the two outer shoulders. A gate's open middle must be visibly empty. Solid supports collide, luminous passage cues fade as crossed, hidden markers respect occlusion, collected pickups disappear at contact. Review with the HUD on and off, including small screens and multiple simultaneous events.

## Implementation sequence after the signal

1. **Baseline.** Record git status and preserve existing edits. Capture seed 11 at fixed camera poses, exposure, resolution and time. Use test/ocean_worlds_render_test.dart and test/descent_ui_snapshot_test.dart as starting points. Add deterministic checkpoints at every entry, narrowest point, exit and join. Record both gameplay and debug views. Save comparisons outside disposable build output for review.
2. **Playable canyon first.** Use tools/build_road_piece.py and tools/build_ocean_course.py to trace source models through mesh, path and collision generation. Work on isolated Sunlit inputs. Do not hand-edit course_data.g.dart. Build the arch and adjacent open water in plain materials, then prove three-abreast flight, a boosted pass, a roll and camera clearance. Inspect sim/ocean_course.dart, trench_track.dart, race_sim.dart and bot_pilot.dart together. Log all unexpected corrections with local coordinates.
3. **Finish one sequence.** Take the approach, shaded arch and daylight exit to final visual quality. Compare fixed-exposure versions with bounce, haze, caustics and wake individually disabled. Review normal speed and slow motion. Fix defects and repeat from the same poses. Reject any solution that only works from the center.
4. **Extend through the lap.** Rebuild the remaining three pieces and all connections in order. Reuse material rules while keeping each silhouette distinctive. Check generated diffs for shared assets. Keep Sunlit-specific water and effects in render/ocean_water.dart, water_fx.dart and descent_game.dart scoped by ocean. Trace actual shader usage before editing shaders/hadal_underwater_optics.frag. Isolate the race overlay in ui/descent_race_screen.dart and its active HUD widgets.
5. **Verify and deliver.** Extend road_structures_test.dart, ocean_worlds_test.dart, camera_smoothness_test.dart, descent_sim_test.dart and ui_fit_test.dart. Run relevant tests and analysis. Confirm other oceans retain their geometry, presets, timing and HUD. Report device, mode, resolution and frame times as context only. Defer general optimization. No device claims from stills.

## Definition of done

- [ ] A continuous measured free corridor meets the agreed hull-relative targets. Three craft can overtake through the canyon. No required precision threading or unmarked overflight.
- [ ] Run every hull with three fixed seeds and scripted center, left, right, high, low, boost and roll cases. Add deliberate wall contacts and full-pack runs. Clean center runs have zero unintended structure contacts. No penetration persists after resolution, no trapped racers, no missed finish.
- [ ] The player and next safe route stay readable at launch, in turns, under roofs, at the vortex and on exit. No foreground wall hides the player. No visible gaps, missing backs, depth inversions or floating scenery. Review a whole lap in motion.
- [ ] Fixed-exposure comparisons show real differences in shade, caustics stop under cover, the moving hull picks up local light and the wake follows the previous turn. No screen-locked water texture or washed-out white craft.
- [ ] Test landscape 16:9, 19.5:9 and 4:3 with safe areas, HUD on/off, small glyphs, boost, pickups and crowded starts. No missing icons, overlapping messages or feedback blocking the route.
- [ ] Deliver matched before/after gameplay frames, a continuous lap recording if capture is available, clearance and contact results, test outcomes, remaining limitations and a list of changed files. Mark unverified checks explicitly. Concept images never count as a playable result.

