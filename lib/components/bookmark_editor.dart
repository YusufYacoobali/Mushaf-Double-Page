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
    this.moving = false,
    this.usedNames = const {},
    this.onSave,
  });

  final String? name;
  final PositionColour? colour;
  final Bookmark location;
  final Bookmark? current;
  final bool creating;
  final bool moving;
  final Set<String> usedNames;
  final Future<bool> Function(BookmarkEdit edit)? onSave;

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
  late bool _move = widget.moving;
  bool _deleting = false;
  bool _saving = false;
  bool _failed = false;
  bool get _position => _colour != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _finish({bool delete = false}) async {
    if (_saving || (!delete && _position && _name.text.trim().isEmpty)) return;
    final edit = (
      name: _name.text.trim(),
      colour: _colour,
      move: _move,
      delete: delete,
    );
    final save = widget.onSave;
    if (save != null) {
      setState(() {
        _saving = true;
        _failed = false;
      });
      final saved = await save(edit);
      if (!mounted) return;
      if (!saved) {
        setState(() {
          _saving = false;
          _failed = true;
        });
        return;
      }
    }
    Navigator.pop(context, edit);
  }

  void _delete() {
    FocusScope.of(context).unfocus();
    setState(() {
      _failed = false;
      _deleting = true;
    });
  }

  void _cancelDelete() {
    setState(() {
      _failed = false;
      _deleting = false;
    });
  }

  String _location(Bookmark mark) =>
      '${mark.location}${mark.isAyah ? " · p. ${mark.printedPage}" : ""}';

  // Confirm in the same panel. Cancelling retains any name or colour draft.
  Widget _confirmation(AppPalette p) {
    final error = Theme.of(context).colorScheme.error;
    final title = _deleting
        ? (_position ? 'Delete position?' : 'Delete bookmark?')
        : 'Move position?';
    final destination = widget.current;
    void cancel() {
      if (_deleting) {
        _cancelDelete();
      } else {
        Navigator.pop(context);
      }
    }

    Widget location(Bookmark mark, String title, IconData icon) => Row(
      children: [
        Icon(icon, size: 22, color: p.accent),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: p.accent,
                ),
              ),
              Text(
                _location(mark),
                style: TextStyle(
                  color: p.surfaceText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return PopScope(
      canPop: !_deleting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _deleting && !_saving) cancel();
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 410),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: GlassPanel(
          floating: true,
          radius: 28,
          child: ColoredBox(
            color: p.surface.withValues(alpha: .82),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: TextStyle(
                        color: p.text,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (widget.name != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        widget.name!,
                        style: TextStyle(
                          color: p.text,
                          fontSize: 16,
                          fontFamilyFallback: const ['NotoNaskh'],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surfaceRaised,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      children: [
                        location(
                          widget.location,
                          _deleting ? 'Saved at' : 'From',
                          Icons.bookmark_outline_rounded,
                        ),
                        if (!_deleting && destination != null) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Divider(),
                          ),
                          location(
                            destination,
                            'To this place',
                            Icons.near_me_outlined,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_failed) _failure(),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: p.surfaceText,
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: cancel,
                          child: const Text('Cancel'),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _deleting
                                ? error
                                : const Color(0xff17483e),
                            foregroundColor: _deleting
                                ? Theme.of(context).colorScheme.onError
                                : Colors.white,
                          ),
                          onPressed: () => _finish(delete: _deleting),
                          child: Text(
                            _deleting ? 'Delete' : 'Move and save',
                            textAlign: TextAlign.center,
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
      ),
    );
  }

  Widget _details(AppPalette p) {
    final mark = widget.location;
    final presets = [
      'Daily reading',
      'Hifdh',
      'Revision',
    ].where((name) => !widget.usedNames.contains(name.toLowerCase()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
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
                _move ? 'From · ${_location(mark)}' : _location(mark),
                style: TextStyle(
                  fontSize: 13,
                  color: Color.lerp(p.muted, p.text, .3),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _name,
          style: const TextStyle(fontFamilyFallback: ['NotoNaskh']),
          maxLength: 48,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            suffixIcon: _name.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear name',
                    onPressed: () => setState(_name.clear),
                    icon: const Icon(Icons.clear_rounded),
                  ),
            labelText: _position ? 'Name' : 'Name (optional)',
            hintText: _position ? 'Name your position' : 'Add a name',
            counterText: '',
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _finish(),
        ),
        if (widget.creating &&
            _name.text.trim().isEmpty &&
            presets.isNotEmpty) ...[
          const SizedBox(height: 9),
          Wrap(
            spacing: 6,
            children: [
              for (final preset in presets)
                ActionChip(
                  label: Text(
                    preset,
                    style: TextStyle(fontSize: 12, color: p.accent),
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
      ],
    );
  }

  Widget _positionOptions(AppPalette p, {required bool stack}) {
    final target = widget.current;
    final mark = widget.location;
    final movable =
        _position &&
        !widget.creating &&
        target != null &&
        (!mark.sameAs(target) || target.pageNumber != mark.pageNumber);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (stack) const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          children: [
            Text(
              'Colour',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: p.surfaceText,
              ),
            ),
            ExcludeSemantics(
              child: Text(
                '${_colour!.name[0].toUpperCase()}${_colour!.name.substring(1)}',
                style: TextStyle(color: p.surfaceMuted),
              ),
            ),
          ],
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
                              color: p.isDark ? Colors.black : Colors.white,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (movable)
          SwitchListTile.adaptive(
            contentPadding: const EdgeInsets.only(left: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            tileColor: _move ? p.accentSoft : Colors.transparent,
            title: Text(
              _move ? 'Move to' : 'Move to current place',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              _location(target),
              style: TextStyle(
                fontSize: 12,
                color: p.surfaceText,
                fontWeight: _move ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            value: _move,
            onChanged: (value) => setState(() => _move = value),
          ),
      ],
    );
  }

  Widget _failure() => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        'Could not save. Please try again.',
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving && !_deleting,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _deleting && !_saving) _cancelDelete();
    },
    child: AbsorbPointer(absorbing: _saving, child: _dialog(context)),
  );

  Widget _dialog(BuildContext context) {
    final p = AppPalette.of(context);
    if (_deleting || widget.moving) return _confirmation(p);
    final title = widget.creating
        ? 'New position'
        : _position
        ? 'Edit position'
        : 'Edit bookmark';
    final size = MediaQuery.sizeOf(context);
    final wide = _position && size.width > size.height && size.width >= 570;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      constraints: BoxConstraints(maxWidth: wide ? 640 : 410),
      child: GlassPanel(
        floating: true,
        radius: 28,
        child: ColoredBox(
          color: p.scaffold.withValues(alpha: .77),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, wide ? 7 : 15, 20, wide ? 12 : 20),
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
                LayoutBuilder(
                  builder: (context, box) {
                    final stack = !wide || box.maxWidth < 470;
                    final details = _details(p);
                    if (!_position) return details;
                    final colour = _positionOptions(p, stack: stack);
                    if (stack) return Column(children: [details, colour]);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: details),
                        const SizedBox(width: 24),
                        Expanded(child: colour),
                      ],
                    );
                  },
                ),
                if (_failed) _failure(),
                SizedBox(height: wide ? 10 : 17),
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
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xff17483e),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        onPressed: _position && _name.text.trim().isEmpty
                            ? null
                            : () => _finish(),
                        child: Text(
                          widget.creating
                              ? 'Save position'
                              : _move
                              ? 'Move and save'
                              : 'Save changes',
                          textAlign: TextAlign.center,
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
