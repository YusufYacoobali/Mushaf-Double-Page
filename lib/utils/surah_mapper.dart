import '../models/mushaf_edition.dart';
import 'page_ayah_index.dart';

final _mappedRanges = <String, List<SurahRange>>{};

List<SurahRange> getSurahRanges(String mushaf) {
  final edition = MushafEdition.find(mushaf);
  final names = edition?.isMadani == true
      ? madaniSurahRanges
      : indopakSurahRanges;
  if (edition == null ||
      edition.includeCovers ||
      !PageAyahIndex.supportsMushaf(mushaf)) {
    return names;
  }
  return _mappedRanges.putIfAbsent(
    mushaf,
    () => [
      for (final range in names.skip(1))
        SurahRange(
          range.surah,
          PageAyahIndex.pageForSurah(range.surah, mushaf: mushaf)!,
          PageAyahIndex.lastPageForSurah(range.surah, mushaf: mushaf)!,
          range.name,
          range.english,
        ),
    ],
  );
}

String surahNameFromPage(int pageNumber, String mushaf) {
  final ranges = getSurahRanges(mushaf);

  for (final entry in ranges) {
    if (pageNumber >= entry.start && pageNumber <= entry.end) {
      return entry.name;
    }
  }
  return "Surah";
}

String surahNameFromNumber(int surah, String mushaf) {
  final ranges = getSurahRanges(mushaf);
  return ranges
      .firstWhere((r) => r.surah == surah, orElse: () => ranges.first)
      .name;
}

List<SurahRange> surahsFromLogicalPage(int logicalPage, String mushaf) {
  final ranges = getSurahRanges(mushaf);

  return ranges.where((range) {
    return logicalPage >= range.start && logicalPage <= range.end;
  }).toList();
}

int pageFromSurah(int surah, String mushaf) {
  final ranges = getSurahRanges(mushaf);
  final entry = ranges.firstWhere(
    (e) => e.surah == surah,
    orElse: () => ranges[0],
  );
  return entry.start;
}

class SurahRange {
  final int surah;
  final int start;
  final int end;
  final String name;
  final String english;

  const SurahRange(this.surah, this.start, this.end, this.name, this.english);
}

const List<SurahRange> indopakSurahRanges = [
  SurahRange(0, 0, 3, "Start", "Start"),
  SurahRange(1, 4, 4, "Al-Fatiha", "The Opening"),
  SurahRange(2, 5, 69, "Al-Baqarah", "The Cow"),
  SurahRange(3, 70, 107, "Aal-E-Imran", "Family of Imran"),
  SurahRange(4, 108, 148, "An-Nisa", "The Women"),
  SurahRange(5, 149, 178, "Al-Maidah", "The Table Spread"),
  SurahRange(6, 179, 210, "Al-Anam", "The Cattle"),
  SurahRange(7, 211, 247, "Al-Araf", "The Heights"),
  SurahRange(8, 248, 261, "Al-Anfal", "The Spoils of War"),
  SurahRange(9, 262, 289, "At-Tawbah", "The Repentance"),
  SurahRange(10, 290, 309, "Yunus", "Jonah"),
  SurahRange(11, 310, 329, "Hud", "Hud"),
  SurahRange(12, 330, 347, "Yusuf", "Joseph"),
  SurahRange(13, 348, 356, "Ar-Rad", "The Thunder"),
  SurahRange(14, 357, 365, "Ibrahim", "Abraham"),
  SurahRange(15, 366, 373, "Al-Hijr", "The Rocky Tract"),
  SurahRange(16, 374, 394, "An-Nahl", "The Bee"),
  SurahRange(17, 395, 409, "Al-Isra", "The Night Journey"),
  SurahRange(18, 410, 426, "Al-Kahf", "The Cave"),
  SurahRange(19, 427, 436, "Maryam", "Mary"),
  SurahRange(20, 437, 450, "Taha", "Ta-Ha"),
  SurahRange(21, 451, 463, "Al-Anbiya", "The Prophets"),
  SurahRange(22, 464, 478, "Al-Hajj", "The Pilgrimage"),
  SurahRange(23, 479, 488, "Al-Muminun", "The Believers"),
  SurahRange(24, 489, 502, "An-Nur", "The Light"),
  SurahRange(25, 503, 512, "Al-Furqan", "The Criterion"),
  SurahRange(26, 513, 526, "Ash-Shuara", "The Poets"),
  SurahRange(27, 527, 538, "An-Naml", "The Ant"),
  SurahRange(28, 539, 553, "Al-Qasas", "The Stories"),
  SurahRange(29, 554, 563, "Al-Ankabut", "The Spider"),
  SurahRange(30, 564, 572, "Ar-Rum", "The Romans"),
  SurahRange(31, 573, 578, "Luqman", "Luqman"),
  SurahRange(32, 579, 582, "As-Sajda", "The Prostration"),
  SurahRange(33, 583, 596, "Al-Ahzab", "The Confederates"),
  SurahRange(34, 597, 604, "Saba", "Sheba"),
  SurahRange(35, 605, 612, "Fatir", "Originator"),
  SurahRange(36, 613, 619, "Ya-Sin", "Ya-Sin"),
  SurahRange(37, 620, 629, "As-Saffat", "Those Who Set the Ranks"),
  SurahRange(38, 630, 636, "Sad", "Sad"),
  SurahRange(39, 637, 648, "Az-Zumar", "The Groups"),
  SurahRange(40, 649, 660, "Ghafir", "The Forgiver"),
  SurahRange(41, 661, 669, "Fussilat", "Explained in Detail"),
  SurahRange(42, 670, 678, "Ash-Shura", "Consultation"),
  SurahRange(43, 679, 687, "Az-Zukhruf", "Gold Ornaments"),
  SurahRange(44, 688, 692, "Ad-Dukhan", "The Smoke"),
  SurahRange(45, 693, 698, "Al-Jathiya", "The Kneeling"),
  SurahRange(46, 699, 705, "Al-Ahqaf", "The Wind-Curved Sandhills"),
  SurahRange(47, 706, 711, "Muhammad", "Muhammad"),
  SurahRange(48, 712, 717, "Al-Fath", "The Victory"),
  SurahRange(49, 718, 722, "Al-Hujurat", "The Rooms"),
  SurahRange(50, 723, 726, "Qaf", "Qaf"),
  SurahRange(51, 727, 730, "Adh-Dhariyat", "The Scatterers"),
  SurahRange(52, 731, 733, "At-Tur", "The Mount"),
  SurahRange(53, 734, 737, "An-Najm", "The Star"),
  SurahRange(54, 738, 741, "Al-Qamar", "The Moon"),
  SurahRange(55, 742, 746, "Ar-Rahman", "The Most Merciful"),
  SurahRange(56, 747, 751, "Al-Waqia", "The Inevitable"),
  SurahRange(57, 752, 758, "Al-Hadid", "The Iron"),
  SurahRange(58, 759, 762, "Al-Mujadila", "The Pleading Woman"),
  SurahRange(59, 763, 767, "Al-Hashr", "The Exile"),
  SurahRange(60, 768, 771, "Al-Mumtahina", "She That Is to Be Examined"),
  SurahRange(61, 772, 774, "As-Saff", "The Ranks"),
  SurahRange(62, 775, 776, "Al-Jumuah", "The Congregation"),
  SurahRange(63, 777, 778, "Al-Munafiqun", "The Hypocrites"),
  SurahRange(64, 779, 781, "At-Taghabun", "Mutual Loss and Gain"),
  SurahRange(65, 782, 784, "At-Talaq", "Divorce"),
  SurahRange(66, 785, 788, "At-Tahrim", "The Prohibition"),
  SurahRange(67, 789, 791, "Al-Mulk", "The Sovereignty"),
  SurahRange(68, 792, 795, "Al-Qalam", "The Pen"),
  SurahRange(69, 796, 798, "Al-Haaqqa", "The Reality"),
  SurahRange(70, 799, 801, "Al-Maarij", "The Ascending Stairways"),
  SurahRange(71, 802, 804, "Nuh", "Noah"),
  SurahRange(72, 805, 807, "Al-Jinn", "The Jinn"),
  SurahRange(73, 808, 809, "Al-Muzzammil", "The Enshrouded One"),
  SurahRange(74, 810, 812, "Al-Muddathir", "The Cloaked One"),
  SurahRange(75, 813, 814, "Al-Qiyama", "The Resurrection"),
  SurahRange(76, 815, 817, "Al-Insan", "Man"),
  SurahRange(77, 818, 820, "Al-Mursalat", "The Emissaries"),
  SurahRange(78, 821, 821, "An-Naba", "The Tidings"),
  SurahRange(79, 822, 823, "An-Naziat", "Those Who Drag Forth"),
  SurahRange(80, 824, 825, "Abasa", "He Frowned"),
  SurahRange(81, 826, 826, "At-Takwir", "The Overthrowing"),
  SurahRange(82, 827, 827, "Al-Infitar", "The Cleaving"),
  SurahRange(83, 828, 829, "Al-Mutaffifin", "Defrauding"),
  SurahRange(84, 830, 830, "Al-Inshiqaq", "The Splitting Open"),
  SurahRange(85, 831, 831, "Al-Buruj", "The Constellations"),
  SurahRange(86, 832, 832, "At-Tariq", "The Morning Star"),
  SurahRange(87, 833, 833, "Al-Ala", "The Most High"),
  SurahRange(88, 834, 834, "Al-Ghashiya", "The Overwhelming"),
  SurahRange(89, 835, 836, "Al-Fajr", "The Dawn"),
  SurahRange(90, 837, 837, "Al-Balad", "The City"),
  SurahRange(91, 838, 838, "Ash-Shams", "The Sun"),
  SurahRange(92, 839, 839, "Al-Layl", "The Night"),
  SurahRange(93, 840, 840, "Ad-Duha", "The Morning Brightness"),
  SurahRange(94, 840, 840, "Ash-Sharh", "The Relief"),
  SurahRange(95, 841, 841, "At-Tin", "The Fig"),
  SurahRange(96, 841, 841, "Al-Alaq", "The Clot"),
  SurahRange(97, 842, 842, "Al-Qadr", "The Power"),
  SurahRange(98, 842, 843, "Al-Bayyina", "The Clear Proof"),
  SurahRange(99, 843, 843, "Az-Zalzalah", "The Earthquake"),
  SurahRange(100, 844, 844, "Al-Adiyat", "The Chargers"),
  SurahRange(101, 845, 845, "Al-Qaria", "The Calamity"),
  SurahRange(102, 845, 845, "At-Takathur", "Rivalry in Worldly Increase"),
  SurahRange(103, 846, 846, "Al-Asr", "The Time"),
  SurahRange(104, 846, 846, "Al-Humazah", "The Slanderer"),
  SurahRange(105, 846, 847, "Al-Fil", "The Elephant"),
  SurahRange(106, 847, 847, "Quraish", "Quraysh"),
  SurahRange(107, 847, 847, "Al-Maun", "Small Kindnesses"),
  SurahRange(108, 848, 848, "Al-Kawthar", "Abundance"),
  SurahRange(109, 848, 848, "Al-Kafirun", "The Disbelievers"),
  SurahRange(110, 848, 849, "An-Nasr", "Divine Support"),
  SurahRange(111, 849, 849, "Al-Masad", "The Palm Fiber"),
  SurahRange(112, 849, 849, "Al-Ikhlas", "Sincerity"),
  SurahRange(113, 849, 850, "Al-Falaq", "The Daybreak"),
  SurahRange(114, 850, 850, "An-Nas", "Mankind"),
];

const List<SurahRange> madaniSurahRanges = [
  SurahRange(0, 0, 3, "Start", "Start"),
  SurahRange(1, 4, 4, "Al-Fatiha", "The Opening"),
  SurahRange(2, 5, 52, "Al-Baqarah", "The Cow"),
  SurahRange(3, 53, 79, "Aal-E-Imran", "Family of Imran"),
  SurahRange(4, 80, 108, "An-Nisa", "The Women"),
  SurahRange(5, 109, 130, "Al-Maidah", "The Table Spread"),
  SurahRange(6, 131, 153, "Al-Anam", "The Cattle"),
  SurahRange(7, 154, 179, "Al-Araf", "The Heights"),
  SurahRange(8, 180, 189, "Al-Anfal", "The Spoils of War"),
  SurahRange(9, 190, 210, "At-Tawbah", "The Repentance"),
  SurahRange(10, 211, 223, "Yunus", "Jonah"),
  SurahRange(11, 224, 237, "Hud", "Hud"),
  SurahRange(12, 238, 251, "Yusuf", "Joseph"),
  SurahRange(13, 252, 257, "Ar-Rad", "The Thunder"),
  SurahRange(14, 258, 264, "Ibrahim", "Abraham"),
  SurahRange(15, 265, 269, "Al-Hijr", "The Rocky Tract"),
  SurahRange(16, 270, 284, "An-Nahl", "The Bee"),
  SurahRange(17, 285, 295, "Al-Isra", "The Night Journey"),
  SurahRange(18, 296, 307, "Al-Kahf", "The Cave"),
  SurahRange(19, 308, 314, "Maryam", "Mary"),
  SurahRange(20, 315, 324, "Taha", "Ta-Ha"),
  SurahRange(21, 325, 334, "Al-Anbiya", "The Prophets"),
  SurahRange(22, 335, 344, "Al-Hajj", "The Pilgrimage"),
  SurahRange(23, 345, 352, "Al-Muminun", "The Believers"),
  SurahRange(24, 353, 361, "An-Nur", "The Light"),
  SurahRange(25, 362, 369, "Al-Furqan", "The Criterion"),
  SurahRange(26, 370, 379, "Ash-Shuara", "The Poets"),
  SurahRange(27, 380, 387, "An-Naml", "The Ant"),
  SurahRange(28, 388, 398, "Al-Qasas", "The Stories"),
  SurahRange(29, 399, 406, "Al-Ankabut", "The Spider"),
  SurahRange(30, 407, 413, "Ar-Rum", "The Romans"),
  SurahRange(31, 414, 417, "Luqman", "Luqman"),
  SurahRange(32, 418, 420, "As-Sajda", "The Prostration"),
  SurahRange(33, 421, 430, "Al-Ahzab", "The Confederates"),
  SurahRange(34, 431, 436, "Saba", "Sheba"),
  SurahRange(35, 437, 442, "Fatir", "Originator"),
  SurahRange(36, 443, 448, "Ya-Sin", "Ya-Sin"),
  SurahRange(37, 449, 455, "As-Saffat", "Those Who Set the Ranks"),
  SurahRange(38, 456, 460, "Sad", "Sad"),
  SurahRange(39, 461, 469, "Az-Zumar", "The Groups"),
  SurahRange(40, 470, 479, "Ghafir", "The Forgiver"),
  SurahRange(41, 480, 485, "Fussilat", "Explained in Detail"),
  SurahRange(42, 486, 491, "Ash-Shura", "Consultation"),
  SurahRange(43, 492, 498, "Az-Zukhruf", "Gold Ornaments"),
  SurahRange(44, 499, 501, "Ad-Dukhan", "The Smoke"),
  SurahRange(45, 502, 504, "Al-Jathiya", "The Kneeling"),
  SurahRange(46, 505, 509, "Al-Ahqaf", "The Wind-Curved Sandhills"),
  SurahRange(47, 510, 513, "Muhammad", "Muhammad"),
  SurahRange(48, 514, 517, "Al-Fath", "The Victory"),
  SurahRange(49, 518, 520, "Al-Hujurat", "The Rooms"),
  SurahRange(50, 521, 522, "Qaf", "Qaf"),
  SurahRange(51, 523, 525, "Adh-Dhariyat", "The Scatterers"),
  SurahRange(52, 526, 528, "At-Tur", "The Mount"),
  SurahRange(53, 529, 530, "An-Najm", "The Star"),
  SurahRange(54, 531, 533, "Al-Qamar", "The Moon"),
  SurahRange(55, 534, 536, "Ar-Rahman", "The Most Merciful"),
  SurahRange(56, 537, 539, "Al-Waqia", "The Inevitable"),
  SurahRange(57, 540, 544, "Al-Hadid", "The Iron"),
  SurahRange(58, 545, 547, "Al-Mujadila", "The Pleading Woman"),
  SurahRange(59, 548, 551, "Al-Hashr", "The Exile"),
  SurahRange(60, 552, 553, "Al-Mumtahina", "She That Is to Be Examined"),
  SurahRange(61, 554, 555, "As-Saff", "The Ranks"),
  SurahRange(62, 556, 556, "Al-Jumuah", "The Congregation"),
  SurahRange(63, 557, 558, "Al-Munafiqun", "The Hypocrites"),
  SurahRange(64, 559, 560, "At-Taghabun", "Mutual Loss and Gain"),
  SurahRange(65, 561, 562, "At-Talaq", "Divorce"),
  SurahRange(66, 563, 564, "At-Tahrim", "The Prohibition"),
  SurahRange(67, 565, 566, "Al-Mulk", "The Sovereignty"),
  SurahRange(68, 567, 568, "Al-Qalam", "The Pen"),
  SurahRange(69, 569, 570, "Al-Haaqqa", "The Reality"),
  SurahRange(70, 571, 572, "Al-Maarij", "The Ascending Stairways"),
  SurahRange(71, 573, 574, "Nuh", "Noah"),
  SurahRange(72, 575, 576, "Al-Jinn", "The Jinn"),
  SurahRange(73, 577, 577, "Al-Muzzammil", "The Enshrouded One"),
  SurahRange(74, 578, 579, "Al-Muddathir", "The Cloaked One"),
  SurahRange(75, 580, 580, "Al-Qiyama", "The Resurrection"),
  SurahRange(76, 581, 582, "Al-Insan", "Man"),
  SurahRange(77, 583, 584, "Al-Mursalat", "The Emissaries"),
  SurahRange(78, 585, 585, "An-Naba", "The Tidings"),
  SurahRange(79, 586, 587, "An-Naziat", "Those Who Drag Forth"),
  SurahRange(80, 588, 588, "Abasa", "He Frowned"),
  SurahRange(81, 589, 589, "At-Takwir", "The Overthrowing"),
  SurahRange(82, 590, 590, "Al-Infitar", "The Cleaving"),
  SurahRange(83, 590, 591, "Al-Mutaffifin", "Defrauding"),
  SurahRange(84, 592, 592, "Al-Inshiqaq", "The Splitting Open"),
  SurahRange(85, 593, 593, "Al-Buruj", "The Constellations"),
  SurahRange(86, 594, 594, "At-Tariq", "The Morning Star"),
  SurahRange(87, 594, 594, "Al-Ala", "The Most High"),
  SurahRange(88, 595, 595, "Al-Ghashiya", "The Overwhelming"),
  SurahRange(89, 596, 596, "Al-Fajr", "The Dawn"),
  SurahRange(90, 597, 597, "Al-Balad", "The City"),
  SurahRange(91, 598, 598, "Ash-Shams", "The Sun"),
  SurahRange(92, 598, 598, "Al-Layl", "The Night"),
  SurahRange(93, 599, 599, "Ad-Duha", "The Morning Brightness"),
  SurahRange(94, 599, 599, "Ash-Sharh", "The Relief"),
  SurahRange(95, 600, 600, "At-Tin", "The Fig"),
  SurahRange(96, 600, 600, "Al-Alaq", "The Clot"),
  SurahRange(97, 601, 601, "Al-Qadr", "The Power"),
  SurahRange(98, 601, 601, "Al-Bayyina", "The Clear Proof"),
  SurahRange(99, 602, 602, "Az-Zalzalah", "The Earthquake"),
  SurahRange(100, 602, 602, "Al-Adiyat", "The Chargers"),
  SurahRange(101, 603, 603, "Al-Qaria", "The Calamity"),
  SurahRange(102, 603, 603, "At-Takathur", "Rivalry in Worldly Increase"),
  SurahRange(103, 604, 604, "Al-Asr", "The Time"),
  SurahRange(104, 604, 604, "Al-Humazah", "The Slanderer"),
  SurahRange(105, 604, 604, "Al-Fil", "The Elephant"),
  SurahRange(106, 605, 605, "Quraish", "Quraysh"),
  SurahRange(107, 605, 605, "Al-Maun", "Small Kindnesses"),
  SurahRange(108, 605, 605, "Al-Kawthar", "Abundance"),
  SurahRange(109, 606, 606, "Al-Kafirun", "The Disbelievers"),
  SurahRange(110, 606, 606, "An-Nasr", "Divine Support"),
  SurahRange(111, 606, 606, "Al-Masad", "The Palm Fiber"),
  SurahRange(112, 607, 607, "Al-Ikhlas", "Sincerity"),
  SurahRange(113, 607, 607, "Al-Falaq", "The Daybreak"),
  SurahRange(114, 607, 607, "An-Nas", "Mankind"),
];
