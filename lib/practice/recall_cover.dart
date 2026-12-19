import 'package:flutter/material.dart';

import '../plan/khatm_cover.dart';

/// The book-cover treatment is reserved for prompts. Quran text stays on paper.
class RecallCover extends StatelessWidget {
  const RecallCover({super.key, required this.child, this.onTap});

  static const gold = Color(0xffefd398);
  static const ivory = Color(0xfffffbf2);

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    clipBehavior: Clip.antiAlias,
    borderRadius: BorderRadius.circular(24),
    child: KhatmCover(
      compact: true,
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
