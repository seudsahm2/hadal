import 'package:hadal/features/descent/sim/pilot_spec.dart';

/// Season 1 — "The Lantern" (HADAL v2 §1). Pure data.
class StoryPanel {
  const StoryPanel(this.speaker, this.text, {this.pilot});
  final String speaker;
  final String text;
  final PilotId? pilot;
}

class StoryChapter {
  const StoryChapter({
    required this.number,
    required this.title,
    required this.unlockRank,
    required this.panels,
    required this.hook,
  });
  final int number;
  final String title;
  final int unlockRank;
  final List<StoryPanel> panels;
  final String hook;
}

class SignalFragment {
  const SignalFragment(this.stamp, this.source, this.text);
  final String stamp;
  final String source;
  final String text;
}

class PilotBio {
  const PilotBio({
    required this.age,
    required this.tagline,
    required this.why,
    required this.quote,
  });
  final String age;
  final String tagline;
  final String why;
  final String quote;
}

abstract final class DescentStory {
  static const String premise =
      '2091. Forty thousand people lived on Meridian, a floating city anchored '
      'over the Mariana Trench. At 03:17 on the 9th of March, Meridian was not '
      'sunk. It was pulled down — whole — in eleven seconds. The anchor cables '
      'had been cut from below.\n\nForty days later, every radio in the rescue '
      'flotilla began to play the voices of Meridian.\n\nAt the bottom of the '
      'trench burns a light the size of a cathedral. The first pod to touch it '
      'gets something back.';

  static const Map<PilotId, PilotBio> bios = {
    PilotId.nami: PilotBio(
      age: '19',
      tagline: 'The youngest licensed pilot in the Wake.',
      why: 'Her brother Joren gave her his seat on the last ferry out.',
      quote: '"He said he\'d get the morning boat. I\'m going to go get him."',
    ),
    PilotId.ozias: PilotBio(
      age: '54',
      tagline: 'Former Tidewarden cable chief. A wall of a man.',
      why:
          'His daughter Ida was on Meridian. He was on duty the night it fell.',
      quote: '"I saw the cables. I was told what I saw. I\'m done being told."',
    ),
    PilotId.varga: PilotBio(
      age: '41',
      tagline: 'The acoustician who first decoded the Signal.',
      why: 'Not for a Return. For an answer.',
      quote:
          '"It isn\'t broadcasting. It\'s listening. And lately it asks me questions."',
    ),
    PilotId.wick: PilotBio(
      age: '??',
      tagline: 'No record. No face. Talks like it\'s still March.',
      why: 'Nobody knows. Wick won\'t say.',
      quote: '"Y\'all still drinking at the Harbor? Tell Marta I owe her."',
    ),
  };

  static const List<StoryChapter> chapters = [
    StoryChapter(
      number: 1,
      title: 'THE SHIFT',
      unlockRank: 0,
      panels: [
        StoryPanel(
          'THE WAKE · 03:16',
          'Every night at 03:17 the trench walls grind into a new shape. The divers call it the Shift. Tonight, Nami Kade dives licensed for the first time.',
        ),
        StoryPanel(
          'COMMODORE SOLL',
          '"Four pods. One Lantern. First touch takes the Return. Everyone else comes home with nothing — if they come home."',
        ),
        StoryPanel(
          'NAMI KADE',
          '"Kestrel, ready. Joren — if you can hear the Signal down there... I\'m coming."',
          pilot: PilotId.nami,
        ),
        StoryPanel(
          'TELEMETRY',
          'Halfway down, an Echo pod pulls alongside Kestrel. Its hull carries Meridian ferry markings. Its callsign reads: JOREN.',
        ),
      ],
      hook: 'Who is flying the pod with her brother\'s name?',
    ),
    StoryChapter(
      number: 2,
      title: 'WHAT COMES BACK',
      unlockRank: 150,
      panels: [
        StoryPanel(
          'OZIAS BRANDT',
          '"I touched it. I touched the Lantern."',
          pilot: PilotId.ozias,
        ),
        StoryPanel(
          'THE SURFACE',
          'A shape breaks the water beside Bastion. A girl, nine years old, breathing, warm, asking why her father is crying. Ida Brandt has come back.',
        ),
        StoryPanel(
          'DR. VARGA',
          '"She\'s healthy. Perfect, even. But listen to her at night, Ozias."',
          pilot: PilotId.varga,
        ),
        StoryPanel(
          'IDA BRANDT',
          '(humming — eleven seconds of a melody nobody ever taught her)',
        ),
      ],
      hook: 'Varga knows that melody. It\'s the carrier wave of the Signal.',
    ),
    StoryChapter(
      number: 3,
      title: 'ECHOES DON\'T KNOW',
      unlockRank: 400,
      panels: [
        StoryPanel(
          'DR. VARGA',
          '"Echoes were supposed to be recordings. Perfect copies of real dives."',
          pilot: PilotId.varga,
        ),
        StoryPanel(
          'ECHO TELEMETRY',
          'Echo of pilot Hale, deceased Day 98, took the left channel today. Hale always took the right.',
        ),
        StoryPanel(
          'DR. VARGA',
          '"They\'re making choices. New choices. The trench isn\'t remembering us."',
        ),
        StoryPanel('DR. VARGA', '"It\'s practising being us."'),
      ],
      hook: 'And every race you run is another lesson.',
    ),
    StoryChapter(
      number: 4,
      title: 'THE TITHE',
      unlockRank: 750,
      panels: [
        StoryPanel(
          'WICK',
          '"Hey. Kestrel. You\'re Joren\'s little sister, yeah? He talks about you."',
          pilot: PilotId.wick,
        ),
        StoryPanel('NAMI KADE', '"Joren\'s been gone two hundred days."'),
        StoryPanel(
          'WICK',
          '"Two hundred? Nah. It was Tuesday. ...Why is everyone looking at me like that?"',
        ),
        StoryPanel(
          'TIDEWARDEN LEDGER',
          'Tithe received: 1 Return (male, 30s). Paid: 214 race-hours of pilot telemetry.',
        ),
      ],
      hook: 'Soll isn\'t protecting the races. She\'s selling them.',
    ),
    StoryChapter(
      number: 5,
      title: 'LURE',
      unlockRank: 1200,
      panels: [
        StoryPanel(
          'NAMI KADE',
          'She touches the Lantern — and for one second she can see through it.',
        ),
        StoryPanel(
          'BELOW THE LIGHT',
          'Meridian. Intact. Every window lit. Forty thousand people standing in the streets, looking up. Joren waves.',
        ),
        StoryPanel(
          'DR. VARGA',
          '"Nami — anglerfish. The light is a lure. It isn\'t keeping them. It\'s learning how to be them."',
        ),
        StoryPanel('DR. VARGA', '"And when it\'s finished learning..."'),
      ],
      hook: '...it\'s coming up.  — SEASON 2: THE RISING',
    ),
  ];

  static const List<SignalFragment> fragments = [
    SignalFragment(
      '[03:16:52]',
      'MERIDIAN · HARBOR BAR',
      '"Last call, folks. Sea\'s flat as glass tonight. Never seen it this flat."',
    ),
    SignalFragment(
      '[03:17:01]',
      'JOREN KADE → FERRY 7',
      '"Nami. You\'ve got my seat, don\'t argue. I\'ll get the morning boat. See you tomorrow."',
    ),
    SignalFragment(
      '[03:17:04]',
      'UNKNOWN CHILD',
      '"Mama, why is the water going down instead of up?"',
    ),
    SignalFragment(
      '[03:17:06]',
      'ANCHOR CONTROL',
      '"Tension on cables four through nine — that\'s not possible, the load\'s pulling downward—"',
    ),
    SignalFragment(
      '[03:17:09]',
      'T. BRANDT, CABLE CREW',
      '"Chief, they\'re being cut. Something is cutting them from underneath."',
    ),
    SignalFragment(
      '[DAY 41]',
      'SIGNAL · FIRST CONTACT',
      '(laughter) "—so I told him, keep the change. Anyway. Goodnight, everyone."',
    ),
    SignalFragment(
      '[DAY 63]',
      'TIDEWARDEN LOG',
      '"Divers report the trench geometry changed overnight. Third time this week. Same minute every time: 03:17."',
    ),
    SignalFragment(
      '[DAY 112]',
      'RETURN LOG · PILOT ESME ROW',
      '"He\'s breathing. He\'s warm. He asked me why I\'m crying. He says it\'s still the 9th."',
    ),
    SignalFragment(
      '[DAY 140]',
      'DR. VARGA, PRIVATE',
      '"The Signal has a carrier wave under the voices. 19 hertz. It isn\'t broadcasting. It\'s listening."',
    ),
    SignalFragment(
      '[DAY 151]',
      'ECHO TELEMETRY',
      '"Echo of pilot Hale, deceased Day 98, took the left channel today. Hale always took the right."',
    ),
    SignalFragment(
      '[DAY 166]',
      'JOREN KADE → ???',
      '"Nami, I saw your pod today. Kestrel\'s a good name. Don\'t come down here."',
    ),
    SignalFragment(
      '[DAY 166]',
      'NAMI KADE (UNSENT)',
      '"You can\'t have seen it. I named it yesterday."',
    ),
    SignalFragment(
      '[DAY 170]',
      'IDA BRANDT',
      '(eleven seconds of humming — Varga\'s note: identical to carrier wave)',
    ),
    SignalFragment(
      '[DAY 181]',
      'COMMODORE SOLL → COUNCIL',
      '"We will continue to call them recordings. Panic is a bigger killer than the trench."',
    ),
    SignalFragment(
      '[DAY 190]',
      'WICK',
      '"Y\'all still drinking at the Harbor? Tell Marta I owe her. ...Why\'s everyone looking at me like that?"',
    ),
    SignalFragment(
      '[DAY 203]',
      'TIDEWARDEN LEDGER',
      '"Tithe received: 1 Return (male, 30s). Paid: 214 race-hours of pilot telemetry."',
    ),
    SignalFragment(
      '[DAY 214]',
      'DR. VARGA',
      '"The Lantern isn\'t a light. It\'s the lure on the end of something very, very large."',
    ),
    SignalFragment(
      '[DAY 220]',
      'JOREN KADE',
      '"It\'s warm down here, Nami. Everyone\'s here. It\'s learning our names. It wants to learn yours."',
    ),
  ];

  /// Echo rival callsigns (real players' names replace these in v2.1).
  static const List<String> echoNames = [
    'E. ROW',
    'M. HALE',
    'K. OSEI',
    'R. VANCE',
    'L. MORAU',
    'S. ITO',
    'D. KAHALE',
    'T. BRANDT',
    'A. QUELL',
    'J. MARSH',
    'N. ADEYEMI',
    'V. SORA',
  ];

  static StoryChapter? chapterUnlockedAt(int rank) {
    StoryChapter? last;
    for (final c in chapters) {
      if (rank >= c.unlockRank) last = c;
    }
    return last;
  }
}
