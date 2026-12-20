import 'quran_duas.dart';

extension DuaTranslation on QuranDua {
  /// Match an exact, unique opening in this source. Arabic word offsets do
  /// not transfer across languages. Leave Full ayah available on a mismatch.
  Map<int, String>? translatedExcerpt(
    String source,
    Map<int, String> surahText,
  ) {
    final opening = _openings[source]?[id];
    final verse = surahText[first];
    if (!isExcerpt || opening == null || verse == null) return null;
    final offset = verse.indexOf(opening);

    if (offset <= 0 ||
        offset != verse.lastIndexOf(opening) ||
        (verse[offset - 1] != ' ' && verse[offset - 1] != '"')) {
      return null;
    }

    final result = <int, String>{};
    for (int n = first; n <= last; n++) {
      // Only remove outer speech delimiters, including the trailing
      // dialogue dash at 23:98 in Farooq Khan. Keep translator notes.
      final text = n == first
          ? verse.substring(offset)
          : surahText[n]?.replaceFirst(RegExp(r'^"'), '');
      if (text == null) return null;
      final excerpt = text.replaceFirst(RegExp(r'"(?: -)?$'), '');
      if (excerpt.trim().isEmpty) return null;
      result[n] = excerpt;
    }
    return result;
  }
}

// Boundary markers only. All displayed wording comes from the named asset
// loaded by TranslationManager, including the remaining ayahs of 20:25–28
// and 23:97–98. Longer markers distinguish repeated invocations (e.g. 2:286).
const _openings = {
  'Saheeh International': {
    '2:127': 'Our Lord, accept',
    '2:201': 'Our Lord, give',
    '2:286': 'Our Lord, do not impose',
    '3:38': 'My Lord, grant',
    '7:23': 'Our Lord, we have',
    '7:126': 'Our Lord, pour',
    '17:24': 'My Lord, have mercy',
    '18:10': 'Our Lord, grant',
    '20:25': 'My Lord, expand',
    '20:114': 'My Lord, increase',
    '21:87': 'There is no deity',
    '23:97': 'My Lord, I seek',
    '23:118': 'My Lord, forgive',
    '25:74': 'Our Lord, grant',
    '27:19': 'My Lord, enable',
    '28:21': 'My Lord, save',
    '28:24': 'My Lord, indeed',
    '59:10': 'Our Lord, forgive',
  },
  'Muhammad M. Pickthall': {
    '2:127': 'Our Lord! Accept',
    '2:201': 'Our Lord! Give',
    '2:286': 'Our Lord! Condemn',
    '3:38': 'My Lord! Bestow',
    '7:23': 'Our Lord! We have',
    '7:126': 'Our Lord! Vouchsafe',
    '17:24': 'My Lord! Have mercy',
    '18:10': 'Our Lord! Give',
    '20:25': 'My Lord! relieve',
    '20:114': 'My Lord! Increase',
    '21:87': 'There is no Allah',
    '23:97': 'My Lord! I seek',
    '23:118': 'My Lord! Forgive',
    '25:74': 'Our Lord! Vouchsafe',
    '27:19': 'My Lord, arouse',
    '28:21': 'My Lord! Deliver',
    '28:24': 'My Lord! I am',
    '59:10': 'Our Lord! Forgive',
  },
  'Hilali & Muhsin Khan': {
    '2:127': 'Our Lord! Accept',
    '2:201': 'Our Lord! Give',
    '2:286': 'Our Lord! Punish',
    '3:38': 'O my Lord! Grant',
    '7:23': 'Our Lord! We have',
    '7:126': 'Our Lord! pour',
    '17:24': 'My Lord! Bestow',
    '18:10': 'Our Lord! Bestow',
    '20:25': 'O my Lord! Open',
    '20:114': 'My Lord! Increase',
    '21:87': 'La ilaha illa Anta',
    '23:97': 'My Lord! I seek',
    '23:118': 'My Lord! Forgive',
    // The quote closes before a parenthetical note in this edition.
    '25:74': '"Our Lord! Bestow',
    '27:19': 'My Lord! Inspire',
    '28:21': 'My Lord! Save',
    '28:24': 'My Lord! Truly',
    '59:10': 'Our Lord! Forgive',
  },
  'English Transliteration': {
    '2:127': 'rabbana taqabbal',
    '2:201': 'rabbana atina',
    '2:286': 'rabbana la tuakhithna',
    '3:38': 'rabbi hab',
    '7:23': 'rabbana thalamna',
    '7:126': 'rabbana afrigh',
    '17:24': 'rabbi irhamhuma',
    '18:10': 'rabbana atina',
    '20:25': 'rabbi ishrah',
    '20:114': 'rabbi zidnee',
    '21:87': 'la ilaha illa',
    '23:97': 'rabbi aAAoothu',
    '23:118': 'rabbi ighfir',
    '25:74': 'rabbana hab',
    '27:19': 'rabbi awziAAnee',
    '28:21': 'rabbi najjinee',
    '28:24': 'rabbi innee',
    '59:10': 'rabbana ighfir',
  },
  'Farooq Khan (Hindi)': {
    '2:127': 'ऐ हमारे रब! हमारी',
    '2:201': 'हमारे रब! हमें',
    '2:286': 'हमारे रब! यदि',
    '3:38': 'मेरे रब! मुझे',
    '7:23': 'हमारे रब! हमने',
    '7:126': 'हमारे रब! हमपर',
    '17:24': 'मेरे रब! जिस',
    '18:10': 'हमारे रब! हमें',
    '20:25': 'मेरे रब! मेरा',
    '20:114': 'मेरे रब, मुझे',
    '21:87': 'तेरे सिवा कोई',
    '23:97': 'ऐ मेरे रब! मैं',
    '23:118': 'मेरे रब! मुझे',
    '25:74': 'ऐ हमारे रब! हमें',
    '27:19': 'मेरे रब! मुझे',
    '28:21': 'ऐ मेरे रब! मुझे',
    '28:24': 'ऐ मेरे रब, जो',
    '59:10': 'ऐ हमारे रब! हमें',
  },
  'Fateh Jalandhry (Urdu)': {
    '2:127': 'اے پروردگار، ہم',
    '2:201': 'پروردگار ہم کو',
    '2:286': 'اے پروردگار اگر',
    '3:38': 'پروردگار مجھے',
    '7:23': 'پروردگار ہم نے',
    '7:126': 'اے پروردگار ہم پر',
    '17:24': 'اے پروردگار جیسا',
    '18:10': 'اے ہمارے پروردگار',
    '20:25': 'میرے پروردگار (اس',
    '20:114': 'میرے پروردگار مجھے',
    '21:87': 'تیرے سوا کوئی',
    '23:97': 'اے پروردگار! میں',
    '23:118': 'میرے پروردگار مجھے',
    '25:74': 'اے پروردگار ہم کو',
    '27:19': 'اے پروردگار! مجھے',
    '28:21': 'اے پروردگار مجھے',
    '28:24': 'پروردگار میں',
    '59:10': 'اے پروردگار ہمارے',
  },
};
