import 'package:flutter/material.dart';

import '../components/reader_opening.dart';
import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../reader/reader_screen.dart';
import '../utils/app_motion.dart';
import 'mushaf_picker.dart';
import 'welcome.dart';

/// Only an explicit choice can start a download on a user's device.
class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> {
  bool _checking = true;
  bool _welcome = false;
  MushafEdition? _unavailable;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    MushafEdition? active;
    try {
      final edition = MushafEdition.of(await StorageManager.getMushaf());
      if (await StorageManager.hasReadingHistory()) active = edition;
      final state = await StorageManager.localState(edition);
      if (state != LocalMushaf.missing) active = edition;
      try {
        _welcome = await StorageManager.needsWelcome(returning: active != null);
      } catch (error) {
        debugPrint('Could not update first launch preferences: $error');
      }
      // A cancelled transfer can still leave 1441H installed. Honor “Keep
      // reading offline” for both the automatic switch and the upgrade offer
      // while Classic is usable. Otherwise allow recovery from a local copy.
      final considerUpgrade =
          edition.legacy &&
          (state != LocalMushaf.ready ||
              !await StorageManager.madaniUpgradeDeferred);
      if (considerUpgrade) {
        try {
          if (await StorageManager.upgradeClassicIfReady()) {
            _read();
            return;
          }
        } catch (error) {
          debugPrint('Keeping the existing Madani copy: $error');
        }
      }
      if (state == LocalMushaf.ready) {
        if (considerUpgrade && mounted) {
          try {
            final upgraded = await MushafPicker.offerMadaniUpgrade(context);
            if (!upgraded) await StorageManager.deferMadaniUpgrade();
          } catch (error) {
            debugPrint('Keeping the offline Classic copy: $error');
          }
        }
        _read();
        return;
      }
      // Existing native screenshot workflows install a seeded edition on
      // disposable simulators. Production and ordinary debug builds never do.
      if (const bool.fromEnvironment('READER_LAYOUT_QA') && !edition.legacy) {
        await StorageManager.ensureMushafDownloaded(
          edition.id,
          edition.version,
        );
        _read();
        return;
      }
    } catch (error) {
      debugPrint('Could not open the saved Mushaf: $error');
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _unavailable = active;
    });
  }

  Future<void> _continue() async {
    if (ModalRoute.isCurrentOf(context) != true) return;
    final reduced = AppMotion.reduced(context);
    // The welcome route stays opaque while the picker fades in over it.
    // The book travels above both routes, so it never fades away.
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: '/choose-mushaf'),
        allowSnapshotting: false,
        transitionDuration: reduced
            ? Duration.zero
            : const Duration(milliseconds: 560),
        pageBuilder: (pickerContext, animation, _) => MushafPicker(
          selected: null,
          entrance: reduced ? null : animation,
          onOpened: () => _openReader(pickerContext),
        ),
        transitionsBuilder: (_, animation, _, child) => reduced
            ? child
            : FadeTransition(
                opacity: animation.drive(
                  CurveTween(
                    curve: const Interval(0, .4, curve: Curves.easeInOut),
                  ),
                ),
                child: child,
              ),
      ),
    );
    try {
      await StorageManager.completeWelcome();
    } catch (error) {
      debugPrint('Could not remember welcome: $error');
    }
  }

  void _read() {
    if (mounted) _openReader(context);
  }

  static void _openReader(BuildContext context) {
    if (!context.mounted) return;
    final duration = AppMotion.duration(context, true);
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: '/reader'),
        transitionDuration: duration,
        pageBuilder: (_, _, _) => const MyPDFViewer(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) return const ReaderOpening();
    if (_welcome && _unavailable == null) {
      return WelcomePage(onContinue: _continue);
    }
    return MushafPicker(
      selected: null,
      readerMushaf: _unavailable?.id,
      onOpened: _read,
      repairEdition: _unavailable,
    );
  }
}
