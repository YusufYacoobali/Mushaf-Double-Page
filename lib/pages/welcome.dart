import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../components/glass.dart';
import '../components/translation_modal.dart';
import '../components/welcome_mushaf.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import 'mushaf_picker.dart';

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key, required this.onContinue});
  final VoidCallback onContinue;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage>
    with SingleTickerProviderStateMixin {
  late final _arrival = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1650),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) MushafPicker.preloadFirstRows(context);
    if (AppMotion.reduced(context)) {
      _arrival.value = 1;
    } else if (!_started) {
      // Decode the reverse side before the cover reaches its halfway point.
      precacheImage(
        const AssetImage('assets/mushaf/welcome_fatihah.png'),
        context,
      );
      _arrival.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _arrival.dispose();
    super.dispose();
  }

  void _continue() {
    if (!_arrival.isCompleted) {
      _arrival.animateTo(1, duration: const Duration(milliseconds: 300));
    }
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final count = MushafEdition.all.where((e) => !e.legacy).length;
    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final wide =
                  bounds.maxWidth >= 540 && bounds.maxWidth > bounds.maxHeight;
              final short = bounds.maxHeight < 610;
              final art = ExcludeSemantics(
                child: Center(
                  child: SizedBox.square(
                    dimension: math.min(
                      wide ? bounds.maxWidth * .43 : bounds.maxWidth * .94,
                      math.min(
                        480,
                        bounds.maxHeight *
                            (wide
                                ? .92
                                : short
                                ? .34
                                : .4),
                      ),
                    ),
                    child: WelcomeMushaf(animation: _arrival),
                  ),
                ),
              );
              final copy = ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _arrive(
                      .10,
                      .49,
                      Text(
                        'السلام عليكم',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontFamily: 'NotoNaskh',
                          fontSize: short ? 24 : 30,
                          height: 1.4,
                          color: palette.accent,
                        ),
                      ),
                    ),
                    _arrive(
                      .16,
                      .56,
                      Text(
                        'Welcome',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.text,
                          fontSize: short ? 32 : 39,
                          height: 1.15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -1.5,
                        ),
                      ),
                    ),
                    SizedBox(height: short ? 10 : 17),
                    _arrive(
                      .22,
                      .63,
                      Text(
                        wide
                            ? 'Choose from $count editions for two-page reading, or open the Quran text right away.'
                            : 'Choose from $count editions and turn sideways for two pages, or open the Quran text right away.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.text.withValues(alpha: .84),
                          height: 1.52,
                          fontSize: short ? 15 : 16.5,
                        ),
                      ),
                    ),
                    SizedBox(height: short ? 12 : 30),
                    _arrive(
                      .27,
                      .72,
                      Text(
                        'No ads. No paywalls. Ever.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.text,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    SizedBox(height: short ? 8 : 19),
                    FilledButton(
                      key: const ValueKey('welcome-continue'),
                      onPressed: _continue,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.isDark
                            ? palette.accent
                            : const Color(0xFF155748),
                        foregroundColor: palette.isDark
                            ? palette.onAccent
                            : Colors.white,
                        minimumSize: Size(double.infinity, short ? 50 : 56),
                        padding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: short ? 10 : 15,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Flexible(
                            child: Text(
                              'Choose my Mushaf',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _arrive(
                            .35,
                            .78,
                            const Icon(Icons.arrow_forward_rounded, size: 20),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextButton.icon(
                      key: const ValueKey('read-without-download'),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.isDark
                            ? palette.accent
                            : const Color(0xFF155748),
                      ),
                      onPressed: () =>
                          TranslationModal.readWithoutDownload(context),
                      icon: const Icon(Icons.auto_stories_outlined, size: 20),
                      label: const Text(
                        'Read without downloading',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              );
              final inset = wide
                  ? 16.0
                  : bounds.maxWidth < 370
                  ? 20.0
                  : 30.0;
              final content = Padding(
                padding: EdgeInsets.fromLTRB(
                  inset,
                  0,
                  inset,
                  wide
                      ? 0
                      : short
                      ? 12
                      : 26,
                ),
                child: copy,
              );
              if (wide) {
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: Row(
                      children: [
                        Expanded(child: art),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Center(child: content),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: bounds.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [art, content],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _arrive(double begin, double end, Widget child) {
    final progress = _arrival.drive(
      CurveTween(curve: Interval(begin, end, curve: Curves.easeOutCubic)),
    );
    return FadeTransition(
      opacity: progress.drive(Tween(begin: .86, end: 1.0)),
      alwaysIncludeSemantics: true,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .15),
          end: Offset.zero,
        ).animate(progress),
        child: child,
      ),
    );
  }
}
