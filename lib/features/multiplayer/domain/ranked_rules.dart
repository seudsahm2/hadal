/// Quick Battles a pilot finishes before Ranked opens. Makes throwaway accounts
/// expensive and lets new pilots learn the race first. The host decides.
const rankedAfter = 3;

/// Ranked races until a rating means something. After this many a pilot also
/// counts fully as an opponent, see rate_race in the database.
const placementRaces = 5;

/// What a pilot reads who still needs [left] Quick Battles.
String rankedLater(int left) =>
    'Finish $left more Quick ${left == 1 ? 'Battle' : 'Battles'} to open Ranked';
