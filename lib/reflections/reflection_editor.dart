part of 'reflections_page.dart';

enum _EditResult { saved, deleted }

/// Open the same journal entry directly from a verse in Study.
Future<void> editReflection(
  BuildContext context, {
  required String mushaf,
  required int surah,
  required int ayah,
}) async {
  final result = await _openEditor(context, mushaf, surah, ayah);
  if (!context.mounted || result == null) return;
  final action = result == _EditResult.saved ? 'saved' : 'deleted';
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('Reflection $action for $surah:$ayah'),
      duration: const Duration(seconds: 2),
    ),
  );
}

Future<_EditResult?> _openEditor(
  BuildContext context,
  String mushaf,
  int surah,
  int ayah,
) => Navigator.of(context, rootNavigator: true).push<_EditResult>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _ReflectionEditor(mushaf, surah, ayah),
  ),
);

class _ReflectionEditor extends StatefulWidget {
  const _ReflectionEditor(this.mushaf, this.surah, this.ayah);

  final String mushaf;
  final int surah, ayah;

  @override
  State<_ReflectionEditor> createState() => _ReflectionEditorState();
}

class _ReflectionEditorState extends State<_ReflectionEditor> {
  final _text = TextEditingController();
  final _fieldKey = GlobalKey();
  final _previewKey = GlobalKey();
  Reflection? _entry;
  bool _loading = true, _failed = false, _busy = false;

  bool get _dirty => _text.text != (_entry?.body ?? '');
  String get _labelText => _label(widget.mushaf, widget.surah, widget.ayah);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final entry = await ReflectionStore.get(widget.surah, widget.ayah);
      if (!mounted) return;
      setState(() {
        _entry = entry;
        _text.text = entry?.body ?? '';
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<bool> _confirm({required bool delete}) async {
    FocusScope.of(context).unfocus();
    return await showDialog<bool>(
          context: context,
          animationStyle: AppMotion.style(context),
          builder: (context) => AlertDialog(
            scrollable: true,
            title: Text(delete ? 'Delete reflection?' : 'Discard changes?'),
            contentTextStyle: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(height: 1.5),
            content: Text(
              delete
                  ? 'Your reflection on $_labelText will be removed from this device. This can’t be undone.'
                  : 'Your changes to $_labelText haven’t been saved.',
            ),
            actions: [
              FilledButton.tonal(
                onPressed: () => Navigator.pop(context, false),
                child: Text(delete ? 'Cancel' : 'Keep writing'),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(delete ? 'Delete' : 'Discard'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _commit({bool delete = false}) async {
    if (_busy) return;
    if (delete && !await _confirm(delete: true)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      if (delete) {
        await ReflectionStore.delete(widget.surah, widget.ayah);
      } else {
        await ReflectionStore.save(widget.surah, widget.ayah, _text.text);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            delete
                ? 'Couldn’t delete your reflection. Please try again.'
                : 'Couldn’t save your reflection. Please try again.',
          ),
        ),
      );
      return;
    }
    if (mounted) {
      Navigator.pop(context, delete ? _EditResult.deleted : _EditResult.saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final editing = _entry != null;
    return PopScope<_EditResult>(
      canPop: !_busy && !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (await _confirm(delete: false) && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: AdaptiveSurface(
        maxWidth: 960,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            leading: const CloseButton(),
            titleSpacing: 0,
            title: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Reflection'),
            ),
            actions: [
              if (editing)
                IconButton(
                  tooltip: 'Delete reflection',
                  onPressed: _busy ? null : () => _commit(delete: true),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              if (!_loading)
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(68, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: _busy || !_dirty || _text.text.trim().isEmpty
                      ? null
                      : _commit,
                  child: const Text('Save'),
                ),
              const SizedBox(width: 12),
            ],
          ),
          body: _failed
              ? _ReadError(
                  retry: () {
                    setState(() => _failed = false);
                    _load();
                  },
                )
              : _loading
              ? const Center(child: CircularProgressIndicator())
              : LayoutBuilder(
                  builder: (context, box) {
                    final wide =
                        box.maxWidth >= 640 &&
                        MediaQuery.textScalerOf(context).scale(14) <= 22;
                    final preview = _AyahPreview(
                      widget.surah,
                      widget.ayah,
                      _labelText,
                      key: _previewKey,
                      compact:
                          !wide &&
                          (box.maxHeight < 500 ||
                              MediaQuery.textScalerOf(context).scale(14) > 19),
                      editorPortrait: !wide,
                    );
                    final editor = [
                      const SizedBox(height: 8),
                      TextField(
                        key: _fieldKey,
                        controller: _text,
                        readOnly: _busy,
                        autocorrect: false,
                        enableIMEPersonalizedLearning: false,
                        enableSuggestions: false,
                        onChanged: (_) => setState(() {}),
                        textDirection: _direction(_text.text),
                        textCapitalization: TextCapitalization.sentences,
                        keyboardType: TextInputType.multiline,
                        textAlignVertical: TextAlignVertical.top,
                        minLines: wide
                            ? ((box.maxHeight - 126) / 28).floor().clamp(3, 12)
                            : 6,
                        maxLines: null,
                        style: TextStyle(
                          fontSize: 17,
                          height: 1.6,
                          color: p.surfaceText,
                        ),
                        decoration: InputDecoration(
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          floatingLabelStyle: TextStyle(
                            color: p.accent,
                            fontWeight: FontWeight.w600,
                            fontSize: 18,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(
                              color: p.accent.withValues(alpha: .5),
                            ),
                          ),
                          labelText: 'My reflection',
                          hintText: 'What stood out to you?',
                          alignLabelWithHint: true,
                          contentPadding: const EdgeInsets.all(20),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _busy
                            ? 'Saving…'
                            : _dirty
                            ? 'Unsaved changes · Tap Save to keep them'
                            : editing
                            ? 'Saved on this device · ${MaterialLocalizations.of(context).formatShortDate(_entry!.updated)}'
                            : 'Tap Save to keep your reflection on this device.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: _dirty ? p.accent : p.muted,
                          fontWeight: _dirty
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ];
                    Widget pane(List<Widget> children) => SingleChildScrollView(
                      primary: false,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.only(top: 8, bottom: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    );
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: pane([preview])),
                                const SizedBox(width: 16),
                                Expanded(child: pane(editor)),
                              ],
                            )
                          : pane([
                              preview,
                              const SizedBox(height: 12),
                              ...editor,
                            ]),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _AyahPreview extends StatefulWidget {
  const _AyahPreview(
    this.surah,
    this.ayah,
    this.label, {
    super.key,
    this.compact = false,
    this.editorPortrait = false,
  });
  final bool compact, editorPortrait;
  final int surah, ayah;
  final String label;

  @override
  State<_AyahPreview> createState() => _AyahPreviewState();
}

typedef _VerseText = ({
  TranslationPreferencesData prefs,
  String arabic,
  String source,
  String translation,
});

class _AyahPreviewState extends State<_AyahPreview> {
  late Future<_VerseText> _content = _load();
  bool? _manual;

  @override
  void didUpdateWidget(_AyahPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.compact != widget.compact ||
        oldWidget.editorPortrait != widget.editorPortrait) {
      _manual = null;
    }
  }

  Future<_VerseText> _load() async {
    final prefs = await TranslationPreferences.load();
    final source = prefs.translations.firstWhere(
      TranslationManager.sources.containsKey,
      orElse: () => 'Saheeh International',
    );
    await TranslationManager.loadSource(source);
    final verses = await ArabicTextManager.getSurah(
      widget.surah,
      source: prefs.arabicScript,
    );
    final arabic = verses[widget.ayah] ?? '';
    final translation =
        TranslationManager.getSurah(
          widget.surah,
          source: source,
        )[widget.ayah] ??
        '';
    if (arabic.isEmpty || translation.isEmpty) {
      throw StateError('Missing verse text');
    }
    return (
      prefs: prefs,
      arabic: arabic,
      source: source,
      translation: translation,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return FutureBuilder(
      future: _content,
      builder: (context, snapshot) {
        final passage = snapshot.data;
        final long =
            passage != null &&
            (passage.arabic.length > 175 || passage.translation.length > 240);
        // Collapsing the entire verse keeps the field reachable without
        // clipping or truncating Quranic text.
        final expanded =
            _manual ?? (!widget.compact && !(widget.editorPortrait && long));
        return Material(
          color: p.surfaceRaised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: p.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                expanded: expanded,
                child: Ink(
                  color: p.accentSoft,
                  child: InkWell(
                    onTap: () => setState(() => _manual = !expanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            color: p.accent,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.label,
                              style: TextStyle(
                                color: p.accent,
                                fontWeight: FontWeight.w700,
                                fontSize: 15.5,
                              ),
                            ),
                          ),
                          if (!expanded)
                            Text(
                              'Show',
                              style: TextStyle(
                                color: p.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          Icon(
                            expanded
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            color: p.accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (expanded)
                Builder(
                  builder: (context) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const SizedBox(height: 20);
                    }
                    final item = snapshot.data;
                    if (item == null) {
                      return TextButton(
                        onPressed: () => setState(() {
                          _content = _load();
                        }),
                        child: const Text('Reload ayah'),
                      );
                    }
                    final urdu = item.source.contains('Urdu');
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 12),
                          Text(
                            item.arabic,
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.right,
                            style: QuranArabicStyle.ayah(
                              script: item.prefs.arabicScript,
                              fontSize: item.prefs.fontSize,
                              color: p.surfaceText,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            item.source,
                            style: TextStyle(
                              color: p.gold,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.translation,
                            textDirection: urdu
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            style: TextStyle(
                              fontSize: urdu ? 19 : 16,
                              letterSpacing: 0,
                              fontFamily: urdu ? 'NotoNaskh' : null,
                              color: p.surfaceText,
                              height: urdu ? 1.75 : 1.55,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
