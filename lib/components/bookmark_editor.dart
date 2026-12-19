import 'package:flutter/material.dart';

import '../models/bookmark.dart';
import '../models/reading_position.dart';
import '../pages/bookmark.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import 'glass.dart';

typedef BookmarkEdit = ({
  String name,
  PositionColour? colour,
  bool move,
  bool delete,
});

/// All changes are drafts until Save. Ordinary bookmarks keep their location.
class BookmarkEditor extends StatefulWidget {
  const BookmarkEditor({
    super.key,
    required this.location,
    this.name,
    this.colour,
    this.current,
    this.creating = false,
  });

  final String? name;
  final PositionColour? colour;
  final Bookmark location;
  final Bookmark? current;
  final bool creating;

  Future<BookmarkEdit?> open(BuildContext context) => showDialog<BookmarkEdit>(
    context: context,
    animationStyle: AppMotion.style(context),
    builder: (_) => this,
  );

  @override
  State<BookmarkEditor> createState() => _BookmarkEditorState();
}

class _BookmarkEditorState extends State<BookmarkEditor> {
  late final _name = TextEditingController(text: widget.name);
  late PositionColour? _colour = widget.colour;
  bool _move = false;
  bool get _position => _colour != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _finish({bool delete = false}) {
    if (!delete && _position && _name.text.trim().isEmpty) return;
    Navigator.pop(context, (
      name: _name.text.trim(),
      colour: _colour,
      move: _move,
      delete: delete,
    ));
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (context) => AlertDialog(
        title: Text(_position ? 'Delete position?' : 'Delete bookmark?'),
        content: Text(
          'Remove “${widget.name ?? widget.location.location}” from Saved?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) _finish(delete: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final target = widget.current;
    final mark = widget.location;
    final movable =
        _position &&
        !widget.creating &&
        target != null &&
        (!mark.sameAs(target) || target.pageNumber != mark.pageNumber);
    final title = widget.creating
        ? 'New position'
        : _position
        ? 'Edit position'
        : 'Edit bookmark';
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      constraints: const BoxConstraints(maxWidth: 410),
      child: GlassPanel(
        floating: true,
        radius: 28,
        child: ColoredBox(
          color: p.scaffold.withValues(alpha: .77),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 15, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: p.text,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      tooltip: 'Cancel',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Icon(
                      Icons.bookmark_rounded,
                      color: _colour?.tint(p.isDark) ?? p.accent,
                      size: 19,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${mark.location}${mark.isAyah ? '  ·  p. ${mark.printedPage}' : ''}',
                        style: TextStyle(fontSize: 13, color: p.surfaceMuted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _name,
                  maxLength: 48,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: _position ? 'Name' : 'Name (optional)',
                    hintText: _position ? 'Daily reading' : 'Add a name',
                    counterText: '',
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _finish(),
                ),
                if (widget.creating) ...[
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final preset in [
                        'Daily reading',
                        'Hifdh',
                        'Revision',
                      ])
                        ActionChip(
                          label: Text(
                            preset,
                            style: const TextStyle(fontSize: 12),
                          ),
                          backgroundColor: p.accentSoft,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          onPressed: () => setState(() => _name.text = preset),
                        ),
                    ],
                  ),
                ],
                if (_position) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Colour',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: p.text,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      for (final shade in PositionColour.values)
                        Expanded(
                          child: Semantics(
                            selected: _colour == shade,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              tooltip:
                                  '${shade.name[0].toUpperCase()}${shade.name.substring(1)}',
                              onPressed: () => setState(() => _colour = shade),
                              icon: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: shade.tint(p.isDark),
                                ),
                                child: _colour == shade
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 21,
                                        color: p.isDark
                                            ? Colors.black
                                            : Colors.white,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (movable)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Move to current place',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${target.location}  ·  p. ${target.printedPage}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: _move,
                    onChanged: (value) => setState(() => _move = value),
                  ),
                const SizedBox(height: 17),
                Row(
                  children: [
                    if (!widget.creating) ...[
                      IconButton(
                        tooltip: _position
                            ? 'Delete position'
                            : 'Delete bookmark',
                        color: Theme.of(context).colorScheme.error,
                        onPressed: _delete,
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: _position && _name.text.trim().isEmpty
                            ? null
                            : () => _finish(),
                        child: Text(
                          widget.creating
                              ? 'Save position'
                              : _move
                              ? 'Move and save'
                              : 'Save changes',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
