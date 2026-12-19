import 'package:flutter/material.dart';

import '../utils/app_palette.dart';
import 'glass.dart';

class ReaderOpening extends StatelessWidget {
  const ReaderOpening({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      body: GlassBackground(
        child: Center(
          child: Semantics(
            label: 'Opening Quran',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const GlassIcon(Icons.auto_stories_rounded, size: 72),
                const SizedBox(height: 20),
                SizedBox(
                  width: 84,
                  child: LinearProgressIndicator(
                    color: palette.accent,
                    backgroundColor: palette.accentSoft,
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
