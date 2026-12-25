import 'dart:math' as math;

/// Quick Battles a pilot finishes before Ranked opens. Makes throwaway accounts
/// expensive and lets new pilots learn the race first. The host decides.
const rankedAfter = 3;

/// Ranked races until a rating means something. After this many a pilot also
/// counts fully as an opponent, see rate_race in the database.
const placementRaces = 5;

/// What a pilot reads who still needs [left] Quick Battles.
String rankedLater(int left) =>
    'Finish $left more Quick ${left == 1 ? 'Battle' : 'Battles'} to open Ranked';

/// The rating every pilot starts with, as in the database.
const startRating = 1000.0;

/// How long a ranked search holds out, in ms, before it accepts a rival this
/// many points apart. 100 points at once, 5 more with every second, everybody
/// after a minute. tools/match_sim.dart compares it with other rules.
int rankedPatience(double gap) =>
    gap <= 100 ? 0 : math.min(60000, ((gap - 100) * 200).round());
