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
            content: Text(
              delete
                  ? 'Your reflection on $_labelText will be removed from this device. This can’t be undone.'
                  : 'Your changes to $_labelText haven’t been saved.',
            ),
            actions: [
              TextButton(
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
        maxWidth: 680,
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
                TextButton(
                  onPressed: _busy || !_dirty || _text.text.trim().isEmpty
                      ? null
                      : _commit,
                  child: const Text('Save'),
                ),
              const SizedBox(width: 6),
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
              : ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  children: [
                    GlassPanel(
                      radius: 20,
                      child: ExpansionTile(
                        shape: const Border(),
                        collapsedShape: const Border(),
                        leading: Icon(Icons.menu_book_rounded, color: p.accent),
                        title: Text(
                          _labelText,
                          style: TextStyle(
                            color: p.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onExpansionChanged: (open) {
                          if (open) FocusScope.of(context).unfocus();
                        },
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          16,
                        ),
                        children: [_AyahPreview(widget.surah, widget.ayah)],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _text,
                      autofocus: !editing,
                      readOnly: _busy,
                      autocorrect: false,
                      enableIMEPersonalizedLearning: false,
                      enableSuggestions: false,
                      onChanged: (_) => setState(() {}),
                      textDirection: _direction(_text.text),
                      textCapitalization: TextCapitalization.sentences,
                      keyboardType: TextInputType.multiline,
                      textAlignVertical: TextAlignVertical.top,
                      minLines: 7,
                      maxLines: null,
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.6,
                        color: p.surfaceText,
                      ),
                      decoration: const InputDecoration(
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        labelText: 'My reflection',
                        hintText: 'What stood out to you?',
                        alignLabelWithHint: true,
                        contentPadding: EdgeInsets.all(20),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Saved on this device when you tap Save.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: p.text),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _AyahPreview extends StatefulWidget {
  const _AyahPreview(this.surah, this.ayah);
  final int surah, ayah;

  @override
  State<_AyahPreview> createState() => _AyahPreviewState();
}

class _AyahPreviewState extends State<_AyahPreview> {
  late final _content = _load();

  Future<({String text, String script, String size})> _load() async {
    final prefs = await QuranArabicStyle.loadPrefs();
    final verses = await ArabicTextManager.getSurah(
      widget.surah,
      source: prefs.script,
    );
    return (
      text: verses[widget.ayah] ?? '',
      script: prefs.script,
      size: prefs.fontSize,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _content,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      final content = snapshot.data;
      if (content == null || content.text.isEmpty) {
        return const Text('Ayah preview unavailable.');
      }
      return SizedBox(
        width: double.infinity,
        child: Text(
          content.text,
          textDirection: TextDirection.rtl,
          style: QuranArabicStyle.ayah(
            script: content.script,
            fontSize: content.size,
            color: AppPalette.of(context).text,
          ),
        ),
      );
    },
  );
}
