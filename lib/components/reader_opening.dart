import 'package:flutter/material.dart';

import '../utils/app_palette.dart';
import 'glass.dart';
import 'welcome_mushaf.dart';

class ReaderOpening extends StatelessWidget {
  const ReaderOpening({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: Semantics(
              label: 'Opening Quran',
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Flexible(
                    child: SizedBox.square(
                      dimension: 168,
                      child: MushafEmblem(),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: 104,
                    child: LinearProgressIndicator(
                      color: palette.accent,
                      backgroundColor: palette.accent.withValues(alpha: .18),
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
