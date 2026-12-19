import 'package:flutter/material.dart';

/// Keep the prompt distinct from the revealed text on paper.
class RecallCover extends StatelessWidget {
  const RecallCover({super.key, required this.child, this.onTap});

  static const gold = Color(0xffefd398);
  static const ivory = Color(0xfffffbf2);
  static const ink = Color(0xff211e1b);
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    clipBehavior: Clip.antiAlias,
    color: ink,
    borderRadius: BorderRadius.circular(24),
    child: Ink(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff493f32), ink, Color(0xff151414)],
        ),
        border: Border.all(color: gold.withValues(alpha: .45)),
        borderRadius: BorderRadius.circular(24),
      ),
      child: InkWell(
        onTap: onTap,
        child: DefaultTextStyle(
          style: const TextStyle(
            color: ivory,
            fontFamily: 'Inter',
            height: 1.4,
            fontSize: 15,
          ),
          child: child,
        ),
      ),
    ),
  );
}
