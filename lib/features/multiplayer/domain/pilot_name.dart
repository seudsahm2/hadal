/// Where this phone keeps the online pilot name.
const onlinePilotKey = 'online_pilot';

final _pilotPattern = RegExp(
  r'^[\p{L}\p{N}][\p{L}\p{M}\p{N}_-]*$',
  unicode: true,
);
bool validPilotName(String name) =>
    name.runes.length >= 3 &&
    name.runes.length <= 12 &&
    name.toUpperCase() != 'YOU' &&
    _pilotPattern.hasMatch(name);
