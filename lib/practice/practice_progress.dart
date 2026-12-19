import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/quran_audio.dart';
import '../utils/preference_write.dart';

typedef PracticePassage = ({int surah, int first, int last, int current});

/// Use the selected length even after resuming partway through a round.
/// A shorter final passage is preferable to crossing a surah boundary.
PracticePassage? followingPassage(PracticePassage passage) {
  final end = quranAyahCounts[passage.surah - 1];
  if (passage.last >= end) return null;
  final from = passage.last + 1;
  return (
    surah: passage.surah,
    first: from,
    current: from,
    last: (from + passage.last - passage.first).clamp(from, end),
  );
}

/// Keep one place in a passage, independent of the Mushaf's reading position.
/// Reviewing individual ayahs never moves that place.
class PracticeProgress {
  const PracticeProgress({this.passage, this.review = const {}});

  static const storageKey = 'memorisation.v1';
  final PracticePassage? passage;
  final Map<int, Set<int>> review;

  static bool _valid(int surah, int ayah) =>
      surah >= 1 &&
      surah <= quranAyahCounts.length &&
      ayah >= 1 &&
      ayah <= quranAyahCounts[surah - 1];

  static Future<PracticeProgress> load() async {
    final data = (await SharedPreferences.getInstance()).get(storageKey);
    if (data is! String) return const PracticeProgress();
    final Object? decoded;
    try {
      decoded = jsonDecode(data);
    } on FormatException {
      return const PracticeProgress();
    }
    if (decoded is! Map) return const PracticeProgress();
    PracticePassage? passage;
    if (decoded['passage'] case [int s, int first, int last, int current]
        when _valid(s, first) &&
            _valid(s, last) &&
            first <= current &&
            current <= last) {
      passage = (surah: s, first: first, last: last, current: current);
    }
    final review = <int, Set<int>>{};
    if (decoded['review'] case List entries) {
      for (final entry in entries) {
        if (entry case [int s, int a] when _valid(s, a)) {
          (review[s] ??= {}).add(a);
        }
      }
    }
    return PracticeProgress(passage: passage, review: review);
  }

  Future<bool> save() async {
    final p = passage;
    final prefs = await SharedPreferences.getInstance();
    final data = jsonEncode({
      if (p != null) 'passage': [p.surah, p.first, p.last, p.current],
      'review': [
        for (final entry in review.entries)
          for (final ayah in entry.value) [entry.key, ayah],
      ],
    });
    return writePreference(prefs, () => prefs.setString(storageKey, data));
  }

  PracticeProgress assess({
    required int surah,
    required int ayah,
    required bool again,
    required bool reviewing,
  }) {
    final nextReview = {...review};
    final selected = {...?review[surah]};
    if (again) {
      selected.add(ayah);
    } else {
      selected.remove(ayah);
    }
    if (selected.isEmpty) {
      nextReview.remove(surah);
    } else {
      nextReview[surah] = selected;
    }

    var next = passage;
    if (!reviewing && next != null) {
      assert(next.surah == surah && next.current == ayah);
      next = ayah == next.last
          ? null
          : (
              surah: surah,
              first: next.first,
              last: next.last,
              current: ayah + 1,
            );
    }
    return PracticeProgress(passage: next, review: nextReview);
  }
}

/// Original string offsets preserve the exact diacritics and spacing. A pause
/// sign, rub el hizb or ayah marker alone is never offered as a word hint.
List<int> wordEnds(String text) {
  final letter = RegExp(r'\p{Lo}', unicode: true);
  final ends = <int>[];
  for (final token in RegExp(r'\S+').allMatches(text)) {
    if (letter.hasMatch(token[0]!)) {
      ends.add(token.end);
    } else if (ends.isNotEmpty) {
      ends.last = token.end;
    }
  }
  return ends;
}
