# HADAL online battle build order

Accepted 24 December 2026. This file sets the order of the open tasks in [the plan](ONLINE_BATTLE_PLAN.md). It holds no progress marks. Status lives only in the plan's checkboxes, evidence only in [the work log](ONLINE_BATTLE_LOG.md). Run `python tools/battle_status.py` to see the current task and the progress of each stage.

## How to work through it

- Take the first task that is neither verified nor blocked. Finish it before starting the next one.
- A task is finished when its acceptance check in the plan passes with evidence in the log.
- When a task needs something we do not have, such as a second phone, finish everything else in it, mark it blocked and name what is missing. Return to it as soon as that arrives.
- Changes to the live database, the race host or a store release need the developer's approval first.
- Follow the ground rule in [AGENTS.md](../AGENTS.md).
- Change this order only with a reason written in the log.

## Stage A · Results that count

Ranks, leaderboards, missions and rewards all read saved results, so these come first.

1. P02.5 Database tables for races, seats and rewards
2. P03.5 The race host saves each result and reward once
3. P03.4 Start, finish, ties, leaving and restarts on the real service
4. P02.4 Safe saves across phones and public pilot cards
5. P02.3 Account recovery, logout and deletion
6. P06.4 Real rewards on the results screen

## Stage B · A race that is fair and steady

Ranked play is only fair once every phone sees the same race and recovers from a bad connection.

7. P03.3 Everyone sees the same race
8. P01.6 Same guardian for everyone after packet loss
9. P05.3 Reconnect after losing the internet
10. P05.1 Remaining lag, including the Wi-Fi freezes
11. P11.1 Measure speed, heat, battery and memory
12. P11.2 Adjust graphics to suit the phone
13. P05.4 Anti-cheat

## Stage C · Race screen and modes

14. P06.1 Position, progress, ping and laps
15. P06.2 Attack effects and missile warnings
16. P06.3 Results, spectating and podium
17. P04.5 Fair ships in Ranked
18. P04.3 Quick, Ranked and practice buttons
19. P04.4 Private rooms, invites and rematches
20. P01.5 Water effects and close-escape bonus

## Stage D · Real phones

Needs at least one more phone. Move it earlier when one is available.

21. P04.6 Two real phones, then three to six

## Stage E · Ranks and profiles

Skill matching follows the rating because it needs one.

22. P07.1 Skill rating
23. P04.2 Match by region, connection and skill
24. P07.2 Ranks from Reef to Ocean Sovereign
25. P07.4 Pilot profile and stats
26. P07.3 Leaderboards
27. P07.5 Compare profiles and top-100 rewards

## Stage F · Friends

Mute, report and block come before anything that lets strangers contact each other more.

28. P08.1 Search, requests and invites
29. P08.3 Quick messages, mute, report and block
30. P08.2 Rivals, rematches and ghosts
31. P08.5 Every offer gets an answer

## Stage G · Ready for the public

32. P10.1 Consent, age and store rules
33. P13.1 Admin dashboard
34. P13.2 Costs, income and alerts
35. P13.3 Bans, appeals and event tools
36. P11.3 Long sessions, crashes and outages
37. P13.4 Closed test, small beta, staged release

## Stage H · Growing the game

Reward checks on the server come before any ad that pays a reward.

38. P09.1 Daily and weekly missions
39. P09.2 Daily gifts and achievements
40. P10.4 Server checks each ad reward
41. P10.2 Optional ads for extra rewards
42. P09.3 Ship skins and effects
43. P10.3 Ship and skin trials
44. P10.5 Limited full-screen ads between races
45. P10.6 Shop, ad removal and season pass
46. P12.1 Seasons and tournaments
47. P12.2 Team and elimination modes
48. P12.3 Time Attack and Guardian Hunt
49. P08.4 Crews
