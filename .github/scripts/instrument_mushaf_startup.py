"""Add playback diagnostics only to the temporary simulator build."""
from pathlib import Path

def inject(file, before, after):
    p = Path(file)
    s = p.read_text()
    assert s.count(before) == 1, before
    p.write_text(s.replace(before, after))

inject("lib/main.dart", "import 'dart:async';", """import 'dart:async';
import 'logic/quran_audio_controller.dart';
import 'models/quran_audio.dart';""")
inject("lib/main.dart", "  runApp(const MyApp());", """  runApp(const MyApp());
  Timer(const Duration(seconds: 1), () async {
    final c = QuranAudioController.instance;
    final r = quranReciters.firstWhere((r) => r.id=='yasser_dussary');
    print('MUSHAF_BOOT start At-Tariq');
    Timer.periodic(const Duration(seconds: 2), (_) {
      print('MUSHAF_BOOT phase=${c.phase.name} path=${c.activeBackend} ayah=${c.currentAyah} ms=${c.playbackPosition.inMilliseconds} reloads=${c.queueReloadCount} fallback=${c.continuousFallbackReason} error=${c.error}');
    });
    try {
      await c.playPlan(AudioPlaybackPlan(reciter:r,surah:86,fromAyah:1,toAyah:17,repeatCount:1,repeatMode:AudioRepeatMode.range,sourceMode:AudioSourceMode.surah));
    } catch(e,st) {
      print('MUSHAF_BOOT play failed $e $st');
    }
  });""")
output="packages/quran_pcm_audio/ios/Classes/PcmOutput.swift"
inject(output, "let overlap = Int64(mushaf_mp3_overlap(stream))",
    r'''let overlap = Int64(mushaf_mp3_overlap(stream))
                    NSLog("MUSHAF_BOOT continuous verse=%d overlap=%lld",verse,overlap)''')
inject(output, "try PcmDecoder.decode(path: path,",
    '''NSLog("MUSHAF_BOOT platform decoder verse=%d",verse)
                    try PcmDecoder.decode(path: path,''')
inject(output, "private func fail(_ error: String) {",
    '''private func fail(_ error: String) {
        NSLog("MUSHAF_BOOT error %@", error)''')
inject(output, "if let log = log { NSLog(\"%@\", log) }",
    '''if let log = log { NSLog("MUSHAF_BOOT %@", log) }''')
inject("packages/quran_pcm_audio/ios/Classes/QuranPcmAudioPlugin.swift", 'let method = call.method',
    'let method = call.method\n        NSLog("MUSHAF_BOOT command %@ %lld",method,generation)')

inject(output, 'if count == 0 { throw PcmError.emptyRecording }',
    '''if count == 0 { throw PcmError.emptyRecording }
                NSLog("MUSHAF_BOOT decoded verse=%d frames=%lld",verse,count)''')
inject(output, "decodedAll = true",
    '''decodedAll = true
                    NSLog("MUSHAF_BOOT decoded all frames=%lld underruns=%d",decoded,underruns)''')
inject(output, 'let terminal = cancelled || failure != nil || state == "completed"',
    '''let terminal = cancelled || failure != nil || state == "completed"
        if state == "completed" { NSLog("MUSHAF_BOOT complete frames=%lld underruns=%d",clock.played,underruns) }''')
