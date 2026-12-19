import 'package:flutter/material.dart';

import '../components/navigation_list_view.dart';
import '../utils/app_palette.dart';

/// Compact, draggable ayah picker with a stable centred starting row.
class AyahGrid extends StatelessWidget {
  const AyahGrid({
    super.key,
    required this.first,
    required this.last,
    required this.selected,
    this.label = 'Ayah',
  });

  final int first, last, selected;
  final String label;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final palette = AppPalette.of(context);
      final size = MediaQuery.textScalerOf(context).scale(16);
      final width = bounds.maxWidth - NavigationListView.listPadding.horizontal;
      final columns = (width / (size * 3 + 12)).floor().clamp(1, 9);
      final height = (size * 1.65 + 16).clamp(56.0, double.infinity);
      final id = 'ayah-grid-$columns-${MediaQuery.orientationOf(context)}';
      final rows = (last - first + columns) ~/ columns;
      return SizedBox(
        height: height * rows + NavigationListView.listPadding.vertical,
        child: NavigationListView(
          key: ValueKey(id),
          storageKey: id,
          itemCount: rows,
          initialIndex: (selected - first) ~/ columns,
          itemExtentBuilder: (_, _, _) => height,
          itemBuilder: (context, row) => Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var col = 0; col < columns; col++)
                Expanded(
                  child: _cell(context, palette, first + row * columns + col),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _cell(BuildContext context, AppPalette p, int number) {
    if (number > last) return const SizedBox.shrink();
    final active = selected == number;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Semantics(
        selected: active,
        button: true,
        child: Material(
          color: active ? p.accent : p.surfaceRaised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: active ? p.accent : p.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.pop(context, number),
            child: Center(
              child: Text(
                '$number',
                semanticsLabel: '$label $number',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? p.onAccent : p.surfaceText,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
