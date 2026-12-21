import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' show StereoCorrection;
import 'package:mushaf_two_page/logic/recording_stereo_probe.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('quran/pcm');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test(
    'concurrent occurrences share analysis and a replaced file is measured again',
    () async {
      final dir = await Directory.systemTemp.createTemp('recording-polarity');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/a.mp3');
      await file.writeAsBytes([1]);
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'needsStereoCorrection');
        expect(call.arguments['path'], file.path);
        return ++calls == 1;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final probe = RecordingStereoProbe();
      expect(
        await Future.wait([probe.inspect(file.path), probe.inspect(file.path)]),
        [StereoCorrection.inverted, StereoCorrection.inverted],
      );
      expect(await probe.inspect(file.path), StereoCorrection.inverted);
      await file.writeAsBytes([2, 3]);
      expect(await probe.inspect(file.path), StereoCorrection.original);
      expect(calls, 2);
    },
  );

  test(
    'iOS retries transient probe failures without caching a failed read',
    () async {
      final dir = await Directory.systemTemp.createTemp('recording-retry');
      addTearDown(() => dir.delete(recursive: true));
      final file = await File('${dir.path}/a.mp3').writeAsBytes([1]);
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (++calls) {
          case 1:
            throw PlatformException(code: 'read');
          case 2:
          case 3:
            return null;
          default:
            return 'inverted';
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final probe = RecordingStereoProbe();
      expect(await probe.inspect(file.path), StereoCorrection.original);
      expect(calls, 2);
      expect(await probe.inspect(file.path), StereoCorrection.inverted);
      expect(await probe.inspect(file.path), StereoCorrection.inverted);
      expect(calls, 4);
    },
  );

  test(
    'iOS distinguishes original, inverted and mixed polarity per file',
    () async {
      final dir = await Directory.systemTemp.createTemp('recording-stereo');
      addTearDown(() => dir.delete(recursive: true));
      final file = await File('${dir.path}/a.mp3').writeAsBytes([1]);
      final probe = RecordingStereoProbe();
      var calls = 0;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      for (final mode in StereoCorrection.values) {
        probe.forget(file.path);
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls++;
          return mode.name;
        });
        expect(await probe.inspect(file.path), mode);
        expect(await probe.inspect(file.path), mode);
      }
      expect(calls, 3);
    },
  );
}
