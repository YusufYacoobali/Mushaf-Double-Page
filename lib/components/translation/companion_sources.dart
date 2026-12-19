import 'package:flutter/material.dart';

import '../../utils/app_motion.dart';
import '../../utils/app_palette.dart';
import '../../utils/translation_manager.dart';
import '../glass.dart';

/// Compare two renderings without changing the sources saved in Study.
Future<List<String>?> chooseCompanionSources(
  BuildContext context,
  List<String> selected,
) {
  final draft = [...selected];
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    sheetAnimationStyle: AppMotion.style(context),
    builder: (sheet) => StatefulBuilder(
      builder: (context, update) {
        final p = AppPalette.of(context);
        final small = MediaQuery.textScalerOf(context).scale(16) > 21;
        Widget option(String name) {
          final index = draft.indexOf(name);
          final isSelected = index >= 0;
          return Semantics(
            selected: isSelected,
            hint: isSelected
                ? 'Remove source'
                : draft.length == 2
                ? 'Replace second source'
                : 'Add source',
            child: Material(
              color: isSelected ? p.accentSoft : p.surfaceRaised,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => update(() {
                  if (isSelected) {
                    draft.remove(name);
                  } else if (draft.length == 2) {
                    draft[1] = name;
                  } else {
                    draft.add(name);
                  }
                }),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        if (isSelected)
                          CircleAvatar(
                            backgroundColor: p.accent,
                            radius: 12,
                            child: Text(
                              '${index + 1}',
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                color: p.onAccent,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          )
                        else
                          Icon(
                            Icons.circle_outlined,
                            size: 24,
                            color: p.surfaceMuted,
                          ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            name,
                            style: TextStyle(
                              fontSize: 14,
                              color: p.surfaceText,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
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

        final header = Row(
          children: [
            Expanded(
              child: Text(
                'Translations',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.text,
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                ),
              ),
            ),
            if (draft.length == 2)
              IconButton(
                tooltip: 'Swap translation order',
                icon: const Icon(Icons.swap_vert_rounded),
                onPressed: () => update(() => draft.add(draft.removeAt(0))),
              ),
            FilledButton(
              onPressed: draft.isEmpty
                  ? null
                  : () => Navigator.pop(sheet, draft),
              child: const Text('Done'),
            ),
          ],
        );
        final choices = TranslationManager.sources.keys.toList();
        return GlassSheet(
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .92,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide = box.maxWidth >= 552 && !small;
                    final fixed = box.maxHeight >= 238 && !small;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (fixed) header,
                        Flexible(
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (!fixed) header,
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    draft.length == 2
                                        ? 'Choose another to replace 2, or tap a number to remove it.'
                                        : 'Choose one or two sources for this session.',
                                    style: TextStyle(color: p.surfaceText),
                                  ),
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final source in choices)
                                      SizedBox(
                                        width: wide
                                            ? (box.maxWidth - 8) / 2
                                            : box.maxWidth,
                                        child: option(source),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
