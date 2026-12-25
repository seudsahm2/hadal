# The big redesign

Started 26 December 2026. Ships, power-ups, oceans and every screen get a new design, one piece at a time. A piece is finished when the developer has seen its pictures and said yes.

## Rules

- Each ship must be clearly better than the ship before it. Ship 1 is the ship of the logo, exactly. Ships 2 to 8 are new designs.
- A new look never changes the race. If a size or shape would change one, the phones and the race host have to be updated together, so it is discussed first.
- Menus never scroll. No gold circles, rings or halos around pickups.
- The app shows no design that was replaced.
- Speed and heat are checked on a real phone.

## Order

| Piece | State |
|---|---|
| Ship 1, Reef Striker | Built 26 December, waiting for the developer's yes |
| All menu screens | In work, see [UI_DESIGN.md](UI_DESIGN.md) |
| Ships 2 to 8 | After the yes to ship 1, one by one |
| Power-ups | Later |
| Oceans | Later |

The online battle plan is paused at P08.5 and continues when the developer says so.

## Ship 1

The hull, its paint, its light and its reflections are measured from `branding/hadal-master.png`. How it is built and drawn: [ASSET_PIPELINE.md, chapter 10](ASSET_PIPELINE.md).

| Check | Result |
|---|---|
| Same view as the logo | Nose, glass, dome, tower, turbines and wings lie on the logo's own outlines |
| Drawing order against a true depth buffer, 48 views | At most 139 of 416,000 pixels differ, half of the views under 31 |
| Time to draw, on the PC | Race size 0.8 ms (old hull 2.8 ms), far size 0.4 ms (old hull 1.4 ms) |
| Race rules | Unchanged: same collision size, same speeds, `raceRules` still 4 |
| Speed and heat on a phone | Not measured yet |

The wash of the engines now leaves from each ship's own exhausts. It used to come from one point behind the middle of the hull, which showed as a white spot on the new tail.
