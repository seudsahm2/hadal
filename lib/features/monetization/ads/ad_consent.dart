import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// A privacy question that is loaded and waits for a good moment.
abstract class ConsentQuestion {
  /// Ends when the player answered or closed it.
  Future<void> show();
}

/// What the game asks Google's consent tool.
abstract class ConsentGateway {
  /// False when it could not ask. The last known answer then still counts.
  Future<bool> update();
  Future<bool> questionNeeded();
  Future<ConsentQuestion?> loadQuestion();
  Future<bool> canRequestAds();

  /// True where the player must be able to change the answer later.
  Future<bool> choicesNeeded();
  Future<void> showChoices();
  Future<void> startAds();
}

/// Decides whether the game may ask for advertisements at all. Until Google
/// says yes, no ad system starts and the game plays on without one.
class AdConsent extends ChangeNotifier {
  AdConsent({ConsentGateway? gateway})
    : _gateway = gateway ?? GoogleConsentGateway();

  static final AdConsent instance = AdConsent();

  final ConsentGateway _gateway;
  ConsentQuestion? _question;
  Future<void>? _asking;
  bool _updated = false, _started = false;

  bool get adsAllowed => _allowed;
  bool _allowed = false;

  /// Whether the player has an answer to change.
  bool get hasChoices => _choices;
  bool _choices = false;

  /// Asks Google, and the player where a question is needed. Called whenever
  /// the home screen comes to the front, so a start without internet is made
  /// up for later. [calm] is false while something else is in front, and then
  /// the question waits for the next time.
  Future<void> ask({required bool Function() calm}) =>
      _asking ??= _ask(calm).whenComplete(() => _asking = null);

  Future<void> _ask(bool Function() calm) async {
    var asked = false;
    try {
      if (!_updated) _updated = await _gateway.update();
      if (await _gateway.questionNeeded() && calm()) {
        final question = _question ??= await _gateway.loadQuestion();
        if (question != null && calm()) {
          _question = null;
          asked = true;
          await question.show();
        }
      }
    } catch (error) {
      debugPrint('Ad consent: $error');
    }
    await _settle(answered: asked);
  }

  /// Opens the player's earlier answer again.
  Future<void> change() async {
    try {
      await _gateway.showChoices();
    } catch (error) {
      debugPrint('Ad choices: $error');
    }
    await _settle(answered: true);
  }

  /// Tells the others about every answer, even when ads stay allowed: ads that
  /// were asked for under the old one must go.
  Future<void> _settle({required bool answered}) async {
    var allowed = false, choices = false;
    try {
      choices = await _gateway.choicesNeeded();
      allowed = await _gateway.canRequestAds();
      if (allowed && !_started) {
        await _gateway.startAds();
        _started = true;
      }
    } catch (error) {
      debugPrint('Ads stay off: $error');
      allowed = false;
    }
    final same = allowed == _allowed && choices == _choices;
    _allowed = allowed;
    _choices = choices;
    if (answered || !same) notifyListeners();
  }
}

class GoogleConsentGateway implements ConsentGateway {
  ConsentInformation get _info => ConsentInformation.instance;

  @override
  Future<bool> update() {
    final done = Completer<bool>();
    _info.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => done.complete(true),
      (error) {
        debugPrint('Ad consent not updated: ${error.message}');
        done.complete(false);
      },
    );
    return done.future;
  }

  @override
  Future<bool> questionNeeded() async =>
      await _info.getConsentStatus() == ConsentStatus.required &&
      await _info.isConsentFormAvailable();

  @override
  Future<ConsentQuestion?> loadQuestion() {
    final done = Completer<ConsentQuestion?>();
    ConsentForm.loadConsentForm(
      (form) => done.complete(_GoogleQuestion(form)),
      (error) {
        debugPrint('Ad question not loaded: ${error.message}');
        done.complete(null);
      },
    );
    return done.future;
  }

  @override
  Future<bool> canRequestAds() => _info.canRequestAds();

  @override
  Future<bool> choicesNeeded() async =>
      await _info.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> showChoices() => ConsentForm.showPrivacyOptionsForm((error) {
    if (error != null) debugPrint('Ad choices: ${error.message}');
  });

  /// The game does not know how old a player is, so everybody gets the ads of
  /// a teenager: not personal, and nothing above a PG rating.
  @override
  Future<void> startAds() async {
    await MobileAds.instance.updateRequestConfiguration(
      RequestConfiguration(
        ageRestrictedTreatment: AgeRestrictedTreatment.teen,
        maxAdContentRating: MaxAdContentRating.pg,
      ),
    );
    await MobileAds.instance.initialize();
  }
}

class _GoogleQuestion implements ConsentQuestion {
  _GoogleQuestion(this._form);
  final ConsentForm _form;

  @override
  Future<void> show() async {
    final done = Completer<void>();
    _form.show((error) {
      if (error != null) debugPrint('Ad question: ${error.message}');
      done.complete();
    });
    await done.future;
    await _form.dispose();
  }
}
