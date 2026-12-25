/// The host and every phone run the same race from the same inputs. That only
/// works when both run the same simulation, so they must agree on this number.
///
/// Raise it with every change after which the same inputs could lead to
/// another race. `test/race_rules_test.dart` notices such changes.
/// 4: flying clear of a guardian's bite pays, waiting behind a shield does not.
/// 3: every pilot flies their own ship with fair equipment.
/// 2: angles come from exact_math.dart instead of the device's C library.
const raceRules = 4;

/// Sent with every connection. A host refuses any other build.
const raceBuild = 'shelf-8.$raceRules';
