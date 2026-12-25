# HADAL release workflow

The original Android and iOS app reads numeric version and build from pubspec.yaml. The Multiplayer menu shows the full release label. The source is version.json. Commit that file, pubspec.yaml and lib/core/app_version.dart together.

| Intent | Run from the repository root |
| --- | --- |
| Verify the tree before building | `python tools/version.py check` |
| Another test build of this milestone | `python tools/version.py next` |
| Bug fix | `python tools/version.py patch` |
| Compatible features | `python tools/version.py minor` |
| Breaking change or new generation | `python tools/version.py major` |
| Begin a new beta after stable | `python tools/version.py minor --stage beta` |
| Move to release candidate | `python tools/version.py promote --stage rc` |
| Ship the current version | `python tools/version.py promote --stage stable` |

Each release advances the integer build across all stages, including promotions. A new version keeps its stage unless specified. Stages progress through alpha, beta, rc and stable. Use next for iterations before launch. Example progression from 1.1.0-beta.1+2 through 1.1.0-beta.2+3, 1.1.0-rc.1+4, 1.1.0+5 and 1.1.1+6. Build numbers must exceed every previously distributed build. Coordinate allocations on the release branch. Use sync only to regenerate derived files from a reviewed manifest. Never downgrade a distributed number.

Before distribution, record changes and compatibility, run tests and check, build without overriding Flutter version flags, verify the package name, signature and version, then test an upgrade with existing progress. Archive the artifact and SHA-256 under its full version. Use a fresh build number even when reverting a released change. Keep server protocol compatibility separate from marketing versions.

## 1.1.0-beta.44+45

Private Android profile. No ad is asked for before Google's consent tool allows it. A page about privacy, ads and online rules in the account panel, and five short rules to accept once before the first online action. Leaving the results never waits for an ad. Protocol `shelf-8.4`, unchanged, so versions 36 to 44 can still race online, and the race host stays as it is.

## 1.1.0-beta.43+44

Private Android profile. Up to 20 favourite rivals, marked in the menu of a pilot. The friends page shows the score against each, and the home screen says "Record beaten" when one of them beats the best time. Protocol `shelf-8.4`, unchanged, so versions 36 to 43 can still race online, and the race host stays as it is.

## 1.1.0-beta.42+43

Private Android profile. Eight quick messages while pilots wait together and after their race, with mute, block and report in the menu of a pilot. Friend requests answer at once on a weak connection. A race that starts closes any page or question that is still open above the lobby. Messages need the host of the same commit. Protocol `shelf-8.4`, unchanged, so versions 36 to 42 can still race online, but neither see nor send messages.

## 1.1.0-beta.41+42

Private Android profile. Friends: add by pilot name, see who is here, invite into a private room, challenge to one against one, block. The home screen tells of requests and invites. Protocol `shelf-8.4`, unchanged, so versions 36 to 41 can still race online, but only this one shows invites.

## 1.1.0-beta.40+41

Private Android profile. A tap on a pilot in the leaderboards shows both side by side, with the races flown together. Profiles show the place in the world by ranked points. Protocol `shelf-8.4`, unchanged, so versions 36 to 40 can still race online.

## 1.1.0-beta.39+40

Private Android profile. Leaderboards for ranked points, wins, best time and hits landed, with pages, periods and a switch to hide from them. A search for rivals goes on after a lost connection, which needs the host of the same commit. Protocol `shelf-8.4`, unchanged, so versions 36 to 39 can still race online.

## 1.1.0-beta.38+39

Private Android profile. The pilot name in Multiplayer opens a profile with rank, numbers, the ship flown most and the last five races. The name is changed there. Protocol `shelf-8.4`, unchanged, so versions 36 to 38 can still race online.

## 1.1.0-beta.37+38

Private Android profile. Eight ranks with emblems, promotion and wins in a row. The countdown in the lobby comes from the host. A host that is just restarting is asked again instead of showing "Seat unavailable". Protocol `shelf-8.4`, unchanged, so versions 36 and 37 can still race online.

## 1.1.0-beta.36+37

Private Android profile. Ranked has its own button and search. It opens after three finished Quick Battles, and the results show the new points. Protocol `shelf-8.4`, unchanged, so version 36 can still race online, but not in Ranked.

## 1.1.0-beta.35+36

Private Android profile. The guardian breaks out of a cave, fish and silt react to it, and a pilot who flies clear of its bite earns 25 Lumens. Best pace times start new. Protocol `shelf-8.4`, so the host must be deployed with it and older versions cannot race online.

## 1.1.0-beta.34+35

Private Android profile. Private rooms with one to three laps, 1v1, ready pilots and places that are held for five minutes. Protocol `shelf-8.3`, so the host must be deployed with it and older versions cannot race online.

## 1.1.0-beta.33+34

Private Android profile. The special button of an online race names the special of the own ship. Protocol `shelf-7.3`, unchanged.

## 1.1.0-beta.32+33

Private Android profile. Pilots choose their ship for online races, all equally strong. New Multiplayer page with Quick Battle and Practice, which runs while the search goes on. Protocol `shelf-7.3`, so the host must be deployed with it and older versions cannot race online.

## 1.1.0-beta.31+32

Private Android profile. Urgent warnings come first, finished pilots watch the others, and a podium opens the results. Protocol `shelf-6.2`, unchanged.

## 1.1.0-beta.30+31

Private Android profile. The race display shows seconds to the pilots ahead and behind, the connection, the comparison with the own best run and the final lap. Menus and Battery Saver races draw half as many pictures. Protocol `shelf-6.2`, unchanged.

## 1.1.0-beta.29+30

Private Android profile. Leaving before the start no longer cancels the race for the others, and a pilot left alone searches on by itself. A warm phone gets less detail before Android has to slow it down. Protocol `shelf-6.2`. Requires the matching race host, and that host refuses version 29 and older.

## 1.1.0-beta.28+29

Private Android profile. After Android closes the app during an online race, the next start goes straight back to it. Protocol `shelf-5.2`, unchanged. Needs the host released with it.

## 1.1.0-beta.27+28

Private Android profile. A lost connection or a closed app can return to its race. Protocol `shelf-5.2`. Requires the matching race host, and that host refuses version 26 and older.

## 1.1.0-beta.25+26

Private Android profile. The phone computes a race exactly as the host does. Protocol `shelf-4.2`. Requires the matching race host, and that host refuses version 25 and older. The last part of the protocol is the rules number in `lib/features/descent/sim/race_rules.dart`.

## 1.1.0-beta.24+25

Private Android profile. Results show counts, titles, saved rewards and records. Race Again keeps the same pilots together, and a victory card can be shared. Protocol `shelf-3`. Installed on the A56 only and replaced by 26 before use.

## 1.1.0-beta.23+24

Private Android profile. Saves follow the account, and Google can be linked. Protocol `shelf-3`, unchanged.

## 1.1.0-beta.22+23

Private Android profile. A stunned or broken ship keeps drifting on screen while packets are missing, instead of freezing. Protocol `shelf-3`, unchanged.

## 1.1.0-beta.21+22

Private Android profile. Lighter online steering through a shorter playback reserve, immediate stick updates and a longer tilt preview. Protocol `shelf-3`, unchanged.

## 1.1.0-beta.20+21

Private Android profile. Ships glide for up to 0.4 s when race packets stop. Race Stats separates packet gaps from visible freezes. Protocol `shelf-3`, unchanged.

## 1.1.0-beta.19+20

Private Android profile. Holds low-latency Wi-Fi during online races. Protocol `shelf-3`, unchanged.

## 1.1.0-beta.18+19

Private Android profile. Uses the race host in Addis Ababa instead of the tunnel to the development PC. Retries a dropped connection and waits for a sleeping host. Protocol `shelf-3`, unchanged.

## 1.1.0-beta.17+18

Private Android profile. Shelf rivals collect pods, passage hits cost hull. Protocol `shelf-3`. Requires the matching host and rejects builds up to 17.

## 1.1.0-beta.16+17

Private Android profile on the A56. Builds 14 to 16 were installed on phones without advancing the manifest, so 17 is the next unused number. Adds per-stage race timing in Race Stats. The host stamps are optional and older builds ignore them.

## 1.1.0-beta.12+13

Private arm64 profile update. Seven rotating pickup devices and combat effects revised. Retains Slipwarp, build 12 race rules and the private replay target.

## 1.1.0-beta.11+12

Private Android arm64 profile update for the original package. All eight pickup icons, activation cues and impacts revised. Expired visual tethers now leave the snapshot. Message format and race inputs retained. Existing offline play and normal launch remain available. The optional local profile target consumes a single use replay request.

## 1.1.0-beta.8+9

Private Android profile. A single five-second recovery deadline covers the socket upgrade and confirmed-frame replay. Existing host protocol, signing identity and offline modes retained.

## 1.1.0-beta.7+8

Private profile build. Guardian HUD warning updates with simulation changes. Short race recovery requires a matching host and live client state. Original package, signing identity and offline modes retained.

## 1.1.0-beta.6+7

Private Android profile replay adds fresh world timing and isolated visual capture passes. Original package and signing identity. This APK predates the multiplayer recovery work.

## 1.1.0-beta.5+6

Private Android profile replay with the original package and signing identity. Normal launches enter the game. See [profile replay instructions](ADAPTIVE_PERFORMANCE_PLAN.md#android-profile-replay). No server protocol or graphics threshold changes.

## 1.1.0-beta.4+5

Compact rendering under pressure, corrected name separator, tracking on reused frames and a six-race local history.

## 1.1.0-beta.3+4

Unique online names, shuffled roster identity fix, staged launch and first adaptive Shelf renderer. The private host requires the name-aware ticket request introduced in this build.

## 1.1.0-beta.2+3 · 21 December 2026

Direct Join Room from race results, stopped native output in the background, paused offline races, idle course cache release and bounded multiplayer inactivity. Same server protocol.

## 1.1.0-beta.1+2 · 21 December 2026

Private Android test. Adds a large friend code, native sharing, public matching guidance and submarine branding. Retains the previous battle protocol and offline Quick Race. Launcher sources live under branding. Run `dart run flutter_launcher_icons` to regenerate Android and iOS icons.
