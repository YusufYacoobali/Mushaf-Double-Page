/// The reference covers the complete passage. An excerpt is one continuous
/// span inside it. Word positions are one-based and ignore standalone signs.
/// The accompanying unvocalised word guards against cutting in the wrong place.
class QuranDua {
  const QuranDua(
    this.title,
    this.surah,
    this.first, {
    int? last,
    int? fromAyah,
    int? throughAyah,
    this.start,
    this.stop,
  }) : last = last ?? first,
       excerptFirst = fromAyah ?? first,
       excerptLast = throughAyah ?? last ?? first,
       assert(first <= (fromAyah ?? first)),
       assert((fromAyah ?? first) <= (throughAyah ?? last ?? first)),
       assert((throughAyah ?? last ?? first) <= (last ?? first));

  final String title;
  final int surah, first, last;
  final int excerptFirst, excerptLast;
  final (int, String)? start, stop;

  bool get isExcerpt =>
      start != null ||
      stop != null ||
      excerptFirst != first ||
      excerptLast != last;

  // Keep the original favourite keys even when a prayer gains surrounding
  // ayahs. Longer readings sharing an opening have independent favourites.
  String get id => switch ((surah, first, last)) {
    (1, 1, 7) => '1:5',
    (26, 78, 85) => '26:83',
    (2, 127, 129) ||
    (2, 285, 286) ||
    (21, 83, 84) ||
    (21, 85, 86) => '$surah:$first-$last',
    _ => '$surah:$first',
  };

  String get reference => _range(first, last);
  String get excerptReference => _range(excerptFirst, excerptLast);
  String _range(int a, int b) => a == b ? '$surah:$a' : '$surah:$a–$b';

  static final _word = RegExp(r'\S*[\u0621-\u063a\u0641-\u064a\u0671]\S*');

  /// Only normalise for the boundary check. Copy the displayed text, marks
  /// and spacing directly from the chosen Arabic database.
  String excerptAyah(int ayah, String full) {
    final left = ayah == excerptFirst ? start : null;
    final right = ayah == excerptLast ? stop : null;
    if (left == null && right == null) return full;
    final words = _word.allMatches(full).toList();
    RegExpMatch checked((int, String) boundary) {
      final (position, expected) = boundary;
      if (position > 0 && position <= words.length) {
        final word = words[position - 1];
        final letters = word[0]!
            .replaceAll(RegExp(r'[^ء-غف-يٱ]'), '')
            .replaceAll(RegExp('[ٱإأ]'), 'ا')
            .replaceAll('ى', 'ي');
        if (letters == expected) return word;
      }
      throw FormatException('Unrecognised excerpt boundary at $surah:$ayah');
    }

    return full.substring(
      left == null ? 0 : checked(left).start,
      right == null ? full.length : checked(right).end,
    );
  }
}

enum DuaTopic {
  guidance('Guidance', [
    QuranDua('The straight path', 1, 1, last: 7, fromAyah: 5),
    QuranDua('Steadfast hearts', 3, 8, last: 9, throughAyah: 8),
    QuranDua('Mercy and right guidance', 18, 10, start: (7, 'ربنا')),
    QuranDua('Growth in knowledge', 20, 114, start: (15, 'رب')),
    QuranDua('The knowledge Allah teaches us', 2, 32, start: (2, 'سبحنك')),
    QuranDua('Musa looks for the right way', 28, 22, start: (6, 'عسي')),
    QuranDua('Guidance when we forget', 18, 24, start: (10, 'عسي')),
    QuranDua('Truth in entering and leaving', 17, 80, start: (2, 'رب')),
    QuranDua(
      'Count us among the witnesses',
      5,
      83,
      last: 84,
      start: (17, 'ربنا'),
      throughAyah: 83,
    ),
    QuranDua('The prayer of the disciples', 3, 52, last: 53, fromAyah: 53),
    QuranDua('A just decision', 7, 89, start: (34, 'ربنا')),
    QuranDua(
      'Judgement in truth',
      21,
      112,
      start: (2, 'رب'),
      stop: (4, 'بالحق'),
    ),
    QuranDua('Ibrahim turns to his Creator', 6, 79),
    QuranDua('Guidance and healing for the heart', 10, 57),
  ]),
  ease('Ease', [
    QuranDua('Ease and clarity of speech', 20, 25, last: 28, start: (2, 'رب')),
    QuranDua('Relief from burdens', 2, 286, start: (13, 'ربنا')),
    QuranDua('In a time of need', 28, 24, start: (8, 'رب')),
    QuranDua('Patience under pressure', 7, 126, start: (11, 'ربنا')),
    QuranDua('Patience and firm steps', 2, 250, start: (6, 'ربنا')),
    QuranDua('Ayyub calls out in distress', 21, 83),
    QuranDua('Healing in illness', 26, 80),
    QuranDua('Nuh asks for help', 54, 10),
    QuranDua('When calamity strikes', 2, 156, start: (6, 'انا')),
    QuranDua('Trials and patience', 2, 155, last: 156),
    QuranDua('Patience in the face of loss', 12, 18),
    QuranDua('Hope of reunion', 12, 83, start: (9, 'عسي')),
    QuranDua('Taking grief to Allah', 12, 86, start: (2, 'انما')),
    QuranDua('Trusting Allah for success', 11, 88, start: (28, 'وما')),
    QuranDua('Hud puts his trust in Allah', 11, 56),
    QuranDua('Hearts at rest', 13, 28),
    QuranDua('Unexpected provision', 65, 3),
  ]),
  family('Family', [
    QuranDua('Mercy for parents', 17, 24, start: (8, 'رب')),
    QuranDua('Comfort in family life', 25, 74, start: (3, 'ربنا')),
    QuranDua('Good offspring', 3, 38, start: (6, 'رب')),
    QuranDua('Prayer across generations', 14, 40, last: 41),
    QuranDua('A righteous child', 37, 100),
    QuranDua('Zakariyya asks for an heir', 21, 89, start: (5, 'رب')),
    QuranDua('Zakariyya in old age', 19, 4, last: 5, start: (2, 'رب')),
    QuranDua('Gratitude for parents and children', 46, 15, start: (22, 'رب')),
    QuranDua('Musa asks for his brother’s support', 20, 29, last: 32),
    QuranDua('Forgiveness for two brothers', 7, 151, start: (2, 'رب')),
    QuranDua('Lut seeks safety for his family', 26, 169),
    QuranDua('Yaqub advises his sons', 12, 67),
    QuranDua('Provision for a family in the valley', 14, 37, last: 38),
    QuranDua(
      'Ibrahim prays for Makkah and his sons',
      14,
      35,
      last: 38,
      start: (4, 'رب'),
    ),
    QuranDua('Nuh prays for his parents and believers', 71, 28),
  ]),
  forgiveness('Forgiveness', [
    QuranDua('Turning back after a mistake', 7, 23, start: (2, 'ربنا')),
    QuranDua('The prayer of Yunus', 21, 87, start: (15, 'لا')),
    QuranDua('Forgiveness and mercy', 23, 118, start: (2, 'رب')),
    QuranDua('A heart free of resentment', 59, 10, start: (6, 'ربنا')),
    QuranDua('Hearing and obeying', 2, 285, start: (22, 'سمعنا')),
    QuranDua('Forgive us and protect us', 3, 16, start: (3, 'ربنا')),
    QuranDua(
      'Musa seeks forgiveness',
      28,
      16,
      start: (2, 'رب'),
      stop: (7, 'لي'),
    ),
    QuranDua('Nuh asks for mercy', 11, 47, start: (2, 'رب')),
    QuranDua(
      'Musa asks for mercy for his people',
      7,
      155,
      last: 156,
      start: (11, 'رب'),
      stop: (11, 'اليك'),
    ),
    QuranDua(
      'The angels pray for believers',
      40,
      7,
      last: 9,
      start: (14, 'ربنا'),
    ),
    QuranDua('Trust and repentance', 60, 4, last: 5, start: (46, 'ربنا')),
    QuranDua('Light and forgiveness', 66, 8, start: (35, 'ربنا')),
    QuranDua('Isa entrusts judgement to Allah', 5, 118),
    QuranDua('Hud calls his people to repent', 11, 52),
    QuranDua('Nuh teaches the rewards of forgiveness', 71, 10, last: 12),
  ]),
  protection('Protection', [
    QuranDua('Refuge from harm', 113, 1, last: 5),
    QuranDua('Refuge from whispers', 114, 1, last: 6),
    QuranDua('Refuge from devils', 23, 97, last: 98, start: (2, 'رب')),
    QuranDua('Safety from wrongdoing people', 28, 21, start: (6, 'رب')),
    QuranDua('Ayat al-Kursi', 2, 255),
    QuranDua('The closing ayahs of Al-Baqarah', 2, 285, last: 286),
    QuranDua(
      'Deliverance from oppression',
      10,
      85,
      last: 86,
      start: (5, 'ربنا'),
    ),
    QuranDua(
      'Refuge from the fate of wrongdoers',
      23,
      93,
      last: 94,
      start: (2, 'رب'),
    ),
    QuranDua('Protection from Hell', 25, 65, last: 66, start: (3, 'ربنا')),
    QuranDua('Help against corruption', 29, 30, start: (2, 'رب')),
    QuranDua('Musa and the disobedient people', 5, 25, start: (2, 'رب')),
    QuranDua('The prayer of Pharaoh’s wife', 66, 11, start: (10, 'رب')),
    QuranDua('Healing and mercy in the Quran', 17, 82),
    QuranDua('A warning about magic', 2, 102),
    QuranDua('The magicians believe', 7, 117, last: 122),
    QuranDua('Allah upholds the truth', 10, 81, last: 82),
    QuranDua('Musa faces the magicians', 20, 69),
    QuranDua('Hostility towards the reminder', 68, 51, last: 52),
  ]),
  goodness('Goodness', [
    QuranDua('Good in this life and the next', 2, 201, start: (4, 'ربنا')),
    QuranDua('Gratitude and good deeds', 27, 19, start: (6, 'رب')),
    QuranDua(
      'Acceptance of our efforts',
      2,
      127,
      last: 128,
      start: (8, 'ربنا'),
      throughAyah: 127,
    ),
    QuranDua(
      'Wisdom and righteous company',
      26,
      78,
      last: 85,
      fromAyah: 83,
      throughAyah: 83,
    ),
    QuranDua(
      'Ibrahim and Ismail pray for their descendants',
      2,
      127,
      last: 129,
      start: (8, 'ربنا'),
    ),
    QuranDua(
      'Safety and provision for a city',
      2,
      126,
      start: (4, 'رب'),
      stop: (18, 'الاخر'),
    ),
    QuranDua('Isa asks for a table from heaven', 5, 114, start: (5, 'اللهم')),
    QuranDua('Dawud and Sulayman give thanks', 27, 15, start: (7, 'الحمد')),
    QuranDua('A test of gratitude', 27, 40, start: (20, 'هذا')),
    QuranDua(
      'A promise to turn away from wrongdoing',
      28,
      17,
      start: (2, 'رب'),
    ),
    QuranDua(
      'Gratitude when travelling',
      43,
      13,
      last: 14,
      start: (12, 'سبحن'),
    ),
    QuranDua('Setting out in Allah’s name', 11, 41),
    QuranDua(
      'A blessed landing',
      23,
      28,
      last: 29,
      fromAyah: 29,
      start: (2, 'رب'),
    ),
    QuranDua(
      'The prayer of those who reflect',
      3,
      191,
      last: 194,
      start: (13, 'ربنا'),
    ),
    QuranDua('A sound heart on the Last Day', 26, 87, last: 89),
    QuranDua('Yusuf asks to join the righteous', 12, 101),
    QuranDua(
      'Praise on entering Paradise',
      7,
      43,
      start: (12, 'الحمد'),
      stop: (28, 'بالحق'),
    ),
  ]),
  prophets('Prophets', [
    QuranDua('Allah answers Ayyub', 21, 83, last: 84),
    QuranDua('Ayyub calls upon his Lord', 38, 41, last: 44, throughAyah: 41),
    QuranDua('Examples of patience', 21, 85),
    QuranDua('Patience rewarded with mercy', 21, 85, last: 86),
    QuranDua('The truthfulness of Idris', 19, 56, last: 57),
    QuranDua('Ismail, Al-Yasa, Yunus and Lut', 6, 86),
    QuranDua('Remembering the chosen servants', 38, 48),
    QuranDua('Ilyas calls his people to worship Allah', 37, 123, last: 132),
    QuranDua('Glad tidings of Ishaq and Yaqub', 11, 71, last: 73),
    QuranDua('Blessings upon Ibrahim and Ishaq', 37, 112, last: 113),
    QuranDua('Salih calls Thamud to worship Allah', 11, 61),
    QuranDua('Salih and the she-camel', 26, 142, last: 159),
    QuranDua('The birth and character of Yahya', 19, 7, last: 15),
  ]),
  worship('Worship', [
    QuranDua('Allah answers those who call', 2, 186),
    QuranDua(
      'Sovereignty belongs to Allah',
      3,
      26,
      last: 27,
      start: (2, 'اللهم'),
    ),
    QuranDua('Dedicating life and prayer to Allah', 6, 162, start: (2, 'ان')),
    QuranDua('The oneness of Allah', 112, 1, last: 4),
    QuranDua('Remembrance and gratitude', 2, 152),
    QuranDua('Remembering Allah in humility', 7, 205),
    QuranDua('Praise morning and evening', 33, 41, last: 42),
    QuranDua('Recitation and prayer', 29, 45),
    QuranDua('Turning away from remembrance', 20, 124),
    QuranDua('The purpose of fasting', 2, 183, last: 184),
    QuranDua('Ramadan and the Quran', 2, 185),
    QuranDua('Nights and days of fasting', 2, 187),
    QuranDua('Revelation on a blessed night', 44, 3, last: 6),
    QuranDua('The Night of Decree', 97, 1, last: 5),
  ]),
  reflection('Reflection', [
    QuranDua('Reflecting on the Quran', 4, 82),
    QuranDua('Considering the message', 23, 68),
    QuranDua('Opening the heart to reflection', 47, 24),
    QuranDua('Signs in the earth', 13, 3),
    QuranDua('Creation and command', 7, 54),
    QuranDua('The orbits of the sun and moon', 21, 33),
    QuranDua('The phases of the moon', 36, 37, last: 40),
    QuranDua('Counting the years', 17, 12),
    QuranDua('A night for rest', 10, 67),
    QuranDua('Night as a covering', 25, 47),
    QuranDua('Signs in night and day', 27, 86),
    QuranDua('Gratitude for night and day', 40, 61),
    QuranDua('Sleep and livelihood', 78, 9, last: 11),
    QuranDua('Reassurance and rain at Badr', 8, 11),
    QuranDua('Sleep and seeking Allah’s bounty', 30, 23),
    QuranDua('Souls during sleep', 39, 42),
  ]);

  const DuaTopic(this.label, this.duas);

  final String label;
  final List<QuranDua> duas;
}
