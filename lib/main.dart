import 'dart:async';

import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'logic/quran_audio_handler.dart';
import 'utils/deferred_reminders.dart';
import 'utils/reminder_notifications.dart';
import 'utils/retired_audio_cache.dart';

export 'app.dart' show MyApp, MyAppState;
export 'reader/reader_screen.dart' show MyPDFViewer;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Lora',
    ], await rootBundle.loadString('assets/fonts/Lora-OFL.txt'));
  });
  unawaited(removeRetiredAudioCache());
  // Never await optional notification setup before Flutter's first frame.
  // On iOS 27 its plugin initialization can wait indefinitely for a scene or
  // permissions; previously this trapped the app on the launch storyboard.
  runApp(const MyApp());
  unawaited(_initBackgroundAudio());
  scheduleDeferredReminders(ReminderNotifications.initialize);
}

Future<void> _initBackgroundAudio() async {
  try {
    await QuranAudioHandler.initialize();
  } on MissingPluginException {
    // The reader can still be used without system playback controls.
  } catch (error) {
    debugPrint('Background audio unavailable: $error');
  }
}
