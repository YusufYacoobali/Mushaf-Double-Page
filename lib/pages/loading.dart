import '../components/glass.dart';
import '../models/mushaf_edition.dart';
import 'package:flutter/material.dart';
import '../reader/reader_screen.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import '../logic/storage_manager.dart';

class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> {
  bool _downloadFailed = false;
  String _status = 'Preparing your Mushaf';
  double? _progress;

  @override
  void initState() {
    super.initState();
    Future.microtask(_prepareApp);
  }

  Future<void> _prepareApp() async {
    try {
      final mushaf = await StorageManager.getMushaf();

      await StorageManager.ensureMushafDownloaded(
        mushaf,
        MushafEdition.of(mushaf).version,
        onProgress: (progress) {
          if (!mounted) return;

          setState(() {
            _status = progress.message;
            _progress = progress.value;
          });
        },
      );

      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          settings: const RouteSettings(name: '/reader'),
          builder: (_) => const MyPDFViewer(),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _downloadFailed = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 370),
                child: GlassPanel(
                  radius: 32,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const GlassIcon(Icons.auto_stories_rounded, size: 68),
                        const SizedBox(height: 14),
                        Text(
                          'Quran',
                          style: TextStyle(
                            color: palette.text,
                            fontSize: 28,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _status,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: palette.muted, fontSize: 14),
                        ),
                        const SizedBox(height: 24),
                        if (_downloadFailed) ...[
                          Text(
                            'Download failed',
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: () {
                              setState(() {
                                _downloadFailed = false;
                                _status = 'Preparing your Mushaf';
                                _progress = null;
                              });
                              _prepareApp();
                            },
                            child: const Text('Retry'),
                          ),
                        ] else ...[
                          LinearProgressIndicator(
                            value: _progress,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(999),
                            backgroundColor: palette.accentSoft,
                            color: palette.accent,
                          ),
                          if (_progress != null) ...[
                            const SizedBox(height: 16),
                            Text(
                              'The first download can take a few minutes.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: palette.muted),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
