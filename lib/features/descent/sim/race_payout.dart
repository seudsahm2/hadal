/// Lumens for finishing a race, before pickups and bounties. Shared by
/// offline races on the phone and online races on the host.
int racePayout(int place) => const [60, 40, 25, 15][(place - 1).clamp(0, 3)];
