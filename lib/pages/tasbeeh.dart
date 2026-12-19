import 'dart:async';
import 'package:flutter/material.dart';
import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../components/tasbeeh_counter.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/tasbeeh_store.dart';

class TasbeehPage extends StatefulWidget {
  const TasbeehPage({super.key, this.store});
  final TasbeehStore? store;
  @override
  State<TasbeehPage> createState() => _TasbeehPageState();
}

class _TasbeehPageState extends State<TasbeehPage> with WidgetsBindingObserver {
  late final TasbeehStore _store = widget.store ?? TasbeehStore.instance;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_store.restore());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_store.flush());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_store.flush());
    super.dispose();
  }

  void _count() => _store.increment();

  Future<void> _confirm(Dhikr dhikr) async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Reset this count?'),
        content: _confirmation(dhikr, deleting: false),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted && _store.selected.id == dhikr.id) {
      _store.reset();
    }
  }

  Widget _confirmation(Dhikr dhikr, {required bool deleting}) {
    final p = AppPalette.of(context);
    final count = _store.countFor(dhikr.id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: p.surfaceRaised,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dhikr.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 17,
                    fontFamilyFallback: ['NotoNaskh'],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  deleting ? 'Saved count · $count' : 'Count · $count → 0',
                  style: TextStyle(
                    color: p.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          deleting
              ? 'This removes the phrase and its saved count.'
              : 'Your other counts will stay the same.',
          style: const TextStyle(height: 1.4),
        ),
      ],
    );
  }

  Future<void> _sheet({required bool manage}) {
    final p = AppPalette.of(context);
    final compact = MediaQuery.sizeOf(context).height < 500;
    Dhikr? selected;
    bool editing = false, deleting = false;
    return showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.style(context),
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: !compact,
      backgroundColor: p.surface,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            compact ? 12 : 0,
            16,
            MediaQuery.viewInsetsOf(ctx).bottom + 12,
          ),
          child: StatefulBuilder(
            builder: (ctx, update) {
              void clear() => update(() {
                editing = deleting = false;
                selected = null;
              });
              void edit([Dhikr? d]) => update(() {
                selected = d;
                editing = true;
              });
              if (editing) {
                return _DhikrEditor(
                  initial: selected,
                  existing: _store.dhikrs,
                  cancel: clear,
                  submit: (name) {
                    if (selected == null) {
                      _store.addCustom(name);
                      Navigator.pop(ctx);
                    } else {
                      _store.renameCustom(selected!.id, name);
                      clear();
                    }
                  },
                );
              }
              if (deleting) {
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Delete custom dhikr?',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _confirmation(selected!, deleting: true),
                      const SizedBox(height: 20),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          TextButton(
                            onPressed: clear,
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Theme.of(ctx).colorScheme.error,
                              foregroundColor: Theme.of(
                                ctx,
                              ).colorScheme.onError,
                            ),
                            onPressed: () {
                              _store.removeCustom(selected!.id);
                              clear();
                            },
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }
              final items = _store.dhikrs.where((d) => !manage || d.custom);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  manage ? 'Custom dhikr' : 'Choose your dhikr',
                                  style: TextStyle(
                                    color: p.surfaceText,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 21,
                                    letterSpacing: -.5,
                                  ),
                                ),
                              ),
                              if (!manage && items.any((d) => d.custom))
                                IconButton(
                                  tooltip: 'Edit saved phrases',
                                  onPressed: () => update(() => manage = true),
                                  icon: const Icon(Icons.edit_note_rounded),
                                ),
                              const CloseButton(),
                            ],
                          ),
                          if (manage)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 6, 8, 12),
                              child: Text(
                                items.isEmpty
                                    ? 'Add a phrase in any language. Each dhikr keeps its own count on this device.'
                                    : 'Tap a phrase to count. Renaming keeps its saved count.',
                                style: const TextStyle(height: 1.4),
                              ),
                            ),
                          const SizedBox(height: 6),
                          LayoutBuilder(
                            builder: (context, box) {
                              final two =
                                  box.maxWidth >= 550 &&
                                  MediaQuery.textScalerOf(context).scale(16) <
                                      21 &&
                                  items.length > 1;
                              final width = two
                                  ? (box.maxWidth - 10) / 2
                                  : box.maxWidth;
                              return Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  for (final d in items)
                                    SizedBox(
                                      width: width,
                                      child: manage
                                          ? _customRow(
                                              ctx,
                                              p,
                                              d,
                                              () => edit(d),
                                              () => update(() {
                                                selected = d;
                                                deleting = true;
                                              }),
                                            )
                                          : _choice(ctx, p, d),
                                    ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    tileColor: p.accentSoft,
                    leading: Icon(Icons.add_rounded, color: p.accent),
                    title: Text(
                      manage ? 'Add custom dhikr' : 'Custom dhikr',
                      style: TextStyle(
                        color: p.accent,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    onTap: edit,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _customRow(
    BuildContext ctx,
    AppPalette p,
    Dhikr d,
    VoidCallback rename,
    VoidCallback remove,
  ) {
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Rename ${d.label}',
          icon: const Icon(Icons.edit_outlined, size: 21),
          onPressed: rename,
        ),
        IconButton(
          tooltip: 'Delete ${d.label}',
          icon: Icon(
            Icons.delete_outline,
            size: 21,
            color: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: remove,
        ),
      ],
    );
    final large = MediaQuery.textScalerOf(context).scale(16) > 21;
    final count = Text('Count · ${_store.countFor(d.id)}');
    return Material(
      color: p.surfaceRaised,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: () {
          _store.select(d.id);
          Navigator.pop(ctx);
        },
        contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 4),
        title: Text(
          d.label,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            fontFamilyFallback: ['NotoNaskh'],
          ),
        ),
        subtitle: large
            ? Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [count, actions],
              )
            : count,
        trailing: large ? null : actions,
      ),
    );
  }

  Widget _choice(BuildContext ctx, AppPalette p, Dhikr d) {
    final selected = _store.selected.id == d.id;
    const emerald = Color(0xff19473e);
    final ink = selected ? const Color(0xfffffbf2) : p.surfaceText;
    final accent = selected ? const Color(0xffefd39e) : p.accent;
    final count = _store.countFor(d.id);
    return Material(
      color: selected ? emerald : p.surfaceRaised,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        selected: selected,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 10,
        title: Row(
          children: [
            Expanded(
              child: Text(
                d.label,
                style: TextStyle(
                  color: ink,
                  fontFamilyFallback: ['NotoNaskh'],
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
            if (selected)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(Icons.check_rounded, size: 20, color: accent),
              ),
            if (count > BigInt.zero) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 85),
                child: Text(
                  'Count $count',
                  semanticsLabel: 'Count $count',
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: d.custom
            ? null
            : Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  Text(
                    d.meaning,
                    style: TextStyle(
                      fontSize: 13,
                      color: ink.withValues(alpha: .82),
                    ),
                  ),
                  Text(
                    d.arabic,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'NotoNaskh',
                      fontSize: 22,
                      color: ink,
                    ),
                  ),
                ],
              ),
        onTap: () {
          _store.select(d.id);
          Navigator.pop(ctx);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: _count,
    child: AdaptiveSurface(child: Builder(builder: _buildScaffold)),
  );

  Widget _restoreStatus(AppPalette p) {
    final error = _store.saveError;
    if (error == null) return const Center(child: CircularProgressIndicator());
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: GlassPanel(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline_rounded, color: p.accent, size: 28),
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.text, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                    onPressed: _store.restore,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final p = AppPalette.of(context);
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) => Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(
          context,
          'Tasbeeh',
          actions: [
            IconButton(
              tooltip: 'Manage dhikr',
              onPressed: _store.ready ? () => _sheet(manage: true) : null,
              icon: const Icon(Icons.edit_note_rounded),
            ),
          ],
        ),
        body: !_store.ready
            ? _restoreStatus(p)
            : LayoutBuilder(
                builder: (context, box) {
                  final wide =
                      box.maxWidth >= 530 && box.maxWidth > box.maxHeight;
                  final compact = box.maxHeight < 620 && !wide;
                  final width =
                      ((box.maxHeight -
                                  (wide
                                      ? 18
                                      : compact
                                      ? 214
                                      : 270)) *
                              340 /
                              460)
                          .clamp(wide ? 180.0 : 228.0, 360.0)
                          .clamp(
                            0.0,
                            (wide ? box.maxWidth / 2 : box.maxWidth) - 36,
                          );
                  final device = SizedBox(
                    width: width,
                    child: TasbeehCounter(
                      value: _store.display,
                      onCount: _count,
                      onUndo: _store.undo,
                      onReset: () => _confirm(_store.selected),
                    ),
                  );
                  final d = _store.selected;
                  final phrase = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          backgroundColor: p.surfaceRaised,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                        ),
                        onPressed: () => _sheet(manage: false),
                        iconAlignment: IconAlignment.end,
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                        ),
                        label: Text(
                          d.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.surfaceText,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            fontFamilyFallback: const ['NotoNaskh'],
                          ),
                        ),
                      ),
                      if (!d.custom) ...[
                        SizedBox(height: compact ? 6 : 16),
                        Text(
                          d.arabic,
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.isDark
                                ? p.accent
                                : const Color(0xff19473e),
                            fontFamily: 'NotoNaskh',
                            fontSize: compact ? 34 : 42,
                            height: 1.45,
                          ),
                        ),
                        Text(
                          d.meaning,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.text,
                            fontSize: 15,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  );
                  final hint = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (MediaQuery.textScalerOf(context).scale(16) > 20 ||
                          _store.display.length > 8) ...[
                        Text(
                          'Count ${_store.count}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            color: p.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        'Tap anywhere to count',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.text.withValues(alpha: .78),
                          fontSize: 14,
                        ),
                      ),
                      if (_store.saveError != null)
                        TextButton(
                          onPressed: _store.flush,
                          child: Text(_store.saveError!),
                        ),
                    ],
                  );
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: box.maxHeight,
                        minWidth: (box.maxWidth - 32).clamp(
                          0.0,
                          double.infinity,
                        ),
                      ),
                      child: wide
                          ? Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    children: [
                                      phrase,
                                      const SizedBox(height: 22),
                                      hint,
                                    ],
                                  ),
                                ),
                                Expanded(child: Center(child: device)),
                              ],
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const SizedBox(height: 8),
                                phrase,
                                SizedBox(height: compact ? 10 : 26),
                                device,
                                SizedBox(height: compact ? 16 : 28),
                                hint,
                                const SizedBox(height: 20),
                              ],
                            ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _DhikrEditor extends StatefulWidget {
  const _DhikrEditor({
    required this.initial,
    required this.existing,
    required this.submit,
    required this.cancel,
  });
  final Dhikr? initial;
  final List<Dhikr> existing;
  final ValueChanged<String> submit;
  final VoidCallback cancel;

  @override
  State<_DhikrEditor> createState() => _DhikrEditorState();
}

class _DhikrEditorState extends State<_DhikrEditor> {
  late final TextEditingController input = TextEditingController(
    text: widget.initial?.label,
  );

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  bool _duplicate(String name) => widget.existing.any(
    (d) =>
        d.id != widget.initial?.id &&
        d.label.toLowerCase() == name.toLowerCase(),
  );

  void _save() {
    final name = input.text.trim();
    if (name.isNotEmpty && !_duplicate(name)) widget.submit(name);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: ValueListenableBuilder(
      valueListenable: input,
      builder: (context, value, _) {
        final name = value.text.trim();
        final duplicate = _duplicate(name);
        final allowed = name.isNotEmpty && !duplicate;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.initial == null ? 'Add custom dhikr' : 'Rename dhikr',
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w600,
                letterSpacing: -.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.initial == null
                  ? 'Save a phrase in any language and start counting.'
                  : 'Your saved count will stay the same.',
            ),
            const SizedBox(height: 22),
            TextField(
              controller: input,
              autofocus: true,
              maxLength: 80,
              maxLines: 2,
              minLines: 1,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              style: const TextStyle(fontFamilyFallback: ['NotoNaskh']),
              decoration: InputDecoration(
                labelText: 'Dhikr name',
                counterText: '',
                errorMaxLines: 3,
                errorText: duplicate
                    ? 'This phrase already has a counter. Choose a different name.'
                    : null,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Text(
                  '${value.text.characters.length}/80',
                  style: const TextStyle(fontSize: 12),
                ),
                TextButton(
                  onPressed: widget.cancel,
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: allowed ? _save : null,
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
