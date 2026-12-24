# HADAL working rules

## Ground rule, never broken

Never patch a problem just to make the symptom go away. Handle every fix the way a professional team would.

1. Reproduce or measure the problem, then find its cause before changing code. If the cause is unknown, say so and keep it open.
2. Fix the cause where it belongs. No special cases scattered through the code, copied logic, magic delays or tuned numbers without a measured reason.
3. Think through the edge cases first: retries, duplicates, lost connections, restarts, old app versions, two to six players, slow phones and offline play.
4. Add a test that fails without the fix, then run the related checks.
5. Remove the code the fix replaces. Leave nothing half done or unexplained.
6. If only a temporary fix is possible, ask the developer first and record it as open work.

## Online battle work

For changes to multiplayer or the Sunlit Shelf guardian, resume from [the approved plan](docs/ONLINE_BATTLE_PLAN.md) and [the latest work log](docs/ONLINE_BATTLE_LOG.md). Work through the tasks in [the build order](docs/ONLINE_BATTLE_ORDER.md). Check progress and the current task with `python tools/battle_status.py`. Update affected tasks and append evidence and the next action after each milestone. Distinguish local simulations, real network matches, and production deployments. Keep offline play available.
