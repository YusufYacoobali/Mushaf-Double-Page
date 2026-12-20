/// A file page is the number in the WebP filename and in the bundled ayah
/// map. Some scans include front matter and appendices outside the reader.
class MushafEdition {
  const MushafEdition({
    required this.id,
    required this.name,
    required this.lines,
    required this.bytes,
    required this.fileCount,
    required this.firstAyahPage,
    required this.lastAyahPage,
    required this.aspectRatio,
    required this.firstPrintedNumber,
    this.version = 1,
    required this.sha256,
    this.includeCovers = false,
  });

  final String id, name;
  final int lines, bytes, fileCount, firstAyahPage, lastAyahPage;
  final int firstPrintedNumber, version;
  final double aspectRatio;
  final String sha256;
  final bool includeCovers;

  String get title => '$name ($lines lines)';
  String get downloadSize => '${(bytes / 1000000).ceil()} MB';
  // The ZIP and extracted pages coexist until the atomic swap completes.
  // The two older archives compress their pages slightly more than the others.
  int get installationMB => ((2 * bytes + 8000000) / 1000000).ceil();
  String get storagePath => 'Quran-images/quran_$id.zip';
  String get preview => 'assets/mushaf/${id}_preview.webp';
  String get mapKey => id == 'indopak_tajweed' ? 'indopak' : id;
  String get pageMap => 'assets/arabic-text/${mapKey}_page_map.json';
  String get ayahRegions => 'assets/arabic-text/${mapKey}_ayah_rects.json';
  bool get isMadani => id.startsWith('madani');
  static const classicId = 'madani';
  static const replacementId = 'madani_1441h_15';

  bool get legacy => id == classicId;
  bool get recommended => id == 'indopak_tajweed' || id == 'madani_1441h_15';
  int get firstPage => includeCovers ? 1 : firstAyahPage;
  int get lastPage => includeCovers ? fileCount : lastAyahPage;

  /// Convert a stored file number only for display. Front matter and
  /// appendices have no numbered ayah page, so keep their file labels.
  int printedNumber(int page) => page < firstAyahPage || page > lastAyahPage
      ? page
      : page - firstAyahPage + firstPrintedNumber;

  // The two 15-line maps have identical verse segments on files 4–607.
  // The Classic cover and appendix pages have no 1441H reader equivalents.
  static bool sameMadaniPage(String from, String to, int page) =>
      ((from == classicId && to == replacementId) ||
          (from == replacementId && to == classicId)) &&
      page >= of(replacementId).firstAyahPage &&
      page <= of(replacementId).lastAyahPage;

  static final _byId = {for (final edition in all) edition.id: edition};

  static MushafEdition? find(String id) =>
      _byId[id == 'indopak' ? 'indopak_tajweed' : id];

  static MushafEdition of(String id) =>
      find(id) ?? (throw ArgumentError.value(id, 'mushaf'));

  // Installation IDs, versions and cover pages for the two original
  // editions must stay compatible with existing downloads and bookmarks.
  static const all = [
    MushafEdition(
      id: 'indopak_tajweed',
      name: 'Indo-Pak Tajweed',
      lines: 13,
      bytes: 85161846,
      sha256:
          '2a6caf28086a36929a9fabe2142e2184e1b9a45b5a122389c5245b3d81b54ba2',
      fileCount: 851,
      firstAyahPage: 4,
      lastAyahPage: 850,
      // This print counts the front matter. Al-Baqarah starts on 5 and
      // the bundled preview (file 6) shows both ۶ and 6 in its header.
      firstPrintedNumber: 4,
      aspectRatio: 721 / 1058,
      includeCovers: true,
    ),
    MushafEdition(
      id: 'madani',
      name: 'Madani Classic',
      lines: 15,
      bytes: 242107658,
      sha256:
          'c09cbafec601146fed2b02b7a97e2db8b43c40408c8857826934acce9723d189',
      fileCount: 624,
      firstAyahPage: 4,
      lastAyahPage: 607,
      firstPrintedNumber: 1,
      aspectRatio: 2096 / 3008,
      version: 2,
      includeCovers: true,
    ),
    MushafEdition(
      id: 'indopak_classic_11',
      name: 'Indo-Pak Classic',
      lines: 11,
      bytes: 234722526,
      fileCount: 1215,
      firstAyahPage: 10,
      lastAyahPage: 1213,
      firstPrintedNumber: 2,
      aspectRatio: 0.67365,
      sha256:
          'ef092917faaf10d60fd1fe667a129e3c33791f9bc46dfd29da53724586dbdc85',
    ),
    MushafEdition(
      id: 'indopak_classic_13',
      name: 'Indo-Pak Classic',
      lines: 13,
      bytes: 196861942,
      fileCount: 847,
      firstAyahPage: 1,
      lastAyahPage: 847,
      firstPrintedNumber: 2,
      aspectRatio: 0.68085,
      sha256:
          '96ee8544c4603de8816a6b24a1c73b7d10b9504079d509400feaf64ecd21da6c',
    ),
    MushafEdition(
      id: 'indopak_classic_15',
      name: 'Indo-Pak Classic',
      lines: 15,
      bytes: 159299656,
      fileCount: 616,
      firstAyahPage: 2,
      lastAyahPage: 611,
      firstPrintedNumber: 2,
      aspectRatio: 0.61917,
      sha256:
          '6663cc1610518123de172fc43005dd010faefd02586a6ebdafd3cfb422b6ddb9',
    ),
    MushafEdition(
      id: 'indopak_classic_16',
      name: 'Indo-Pak Classic',
      lines: 16,
      bytes: 329488214,
      fileCount: 565,
      firstAyahPage: 3,
      lastAyahPage: 550,
      firstPrintedNumber: 2,
      aspectRatio: 0.66348,
      sha256:
          '923fd19925f1ffa3d305eab67d87d78fecaaa3a1f13c8004f966c0b453c9aa3d',
    ),
    MushafEdition(
      id: 'indopak_tajweed_15',
      name: 'Indo-Pak Colour Tajweed',
      lines: 15,
      bytes: 160171660,
      fileCount: 645,
      firstAyahPage: 2,
      lastAyahPage: 611,
      firstPrintedNumber: 2,
      aspectRatio: 0.6285,
      sha256:
          'cc2ae86b15a5188fbf4b6abdceeddeea2c521335bb4d923584aa6cc6afa971e7',
    ),
    MushafEdition(
      id: 'indopak_tajweed_16',
      name: 'Indo-Pak Colour Tajweed',
      lines: 16,
      bytes: 155254026,
      fileCount: 568,
      firstAyahPage: 6,
      lastAyahPage: 553,
      // The heading on the bundled preview (file 8) reads ۴.
      firstPrintedNumber: 2,
      aspectRatio: 0.62248,
      sha256:
          '71ad7c932308aa0c50adb253341baeb91ddbea4e2048e4f312a287d74270783b',
    ),
    MushafEdition(
      id: 'madani_1441h_15',
      name: 'Madani 1441H',
      lines: 15,
      bytes: 116970620,
      fileCount: 640,
      firstAyahPage: 4,
      lastAyahPage: 607,
      firstPrintedNumber: 1,
      aspectRatio: 0.60679,
      sha256:
          '63d31ba98b9a332926c186c259771ea8f8763037d78859bbd356dd13bb386a8f',
    ),
    MushafEdition(
      id: 'madani_tajweed_15',
      name: 'Madani Colour Tajweed',
      lines: 15,
      bytes: 188148218,
      fileCount: 685,
      firstAyahPage: 10,
      lastAyahPage: 613,
      firstPrintedNumber: 1,
      aspectRatio: 0.7253,
      sha256:
          '72984b08afe36dbcec0193cd5a9bcab0be69e087011b5f206418894801df7487',
    ),
    MushafEdition(
      id: 'madani_shamarly_15',
      name: 'Madani Shamarly',
      lines: 15,
      bytes: 106069278,
      fileCount: 560,
      firstAyahPage: 4,
      lastAyahPage: 524,
      firstPrintedNumber: 1,
      aspectRatio: 0.60509,
      sha256:
          '0e1d87a57e2e4f7b03bb4be7ee5e292403b25e69c0565581301e8473bc0004ca',
    ),
  ];
}
