import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/models.dart';
import '../services/file_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';

class _SupportedFileNameDialog extends StatefulWidget {
  final String suggestedName;

  const _SupportedFileNameDialog({required this.suggestedName});

  @override
  State<_SupportedFileNameDialog> createState() =>
      _SupportedFileNameDialogState();
}

class _SupportedFileNameDialogState extends State<_SupportedFileNameDialog> {
  late final TextEditingController _controller;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.suggestedName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    final dot = name.lastIndexOf('.');
    final hasExtension = dot > 0 && dot < name.length - 1;
    if (name.contains('/') ||
        name.contains('\\') ||
        !hasExtension ||
        !FileService.supportsFileName(name)) {
      setState(() => _validationError =
          'Enter a supported file name with an extension, such as notes.txt.');
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Name this file'),
        content: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: 'File name',
            hintText: 'example.txt',
            errorText: _validationError,
            helperText:
                'Use a supported extension such as .txt, .md, .py, or .json.',
          ),
          onChanged: (_) => setState(() => _validationError = null),
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Continue')),
        ],
      );
}

class EditorPage extends StatefulWidget {
  final SettingsService settings;
  final List<OpenFile> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelectTab;
  final ValueChanged<OpenFile> onAddTab;
  final Future<void> Function(int) onCloseTab;
  final void Function(int, String) onTextChanged;
  final void Function(int, String, String, String) onFileSaved;
  final Future<String> Function(int, String) onRenameTab;
  final VoidCallback onNewBlank;

  const EditorPage({
    super.key,
    required this.settings,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelectTab,
    required this.onAddTab,
    required this.onCloseTab,
    required this.onTextChanged,
    required this.onFileSaved,
    required this.onRenameTab,
    required this.onNewBlank,
  });

  @override
  State<EditorPage> createState() => EditorPageState();
}

class EditorPageState extends State<EditorPage> {
  final Map<String, TextEditingController> _controllers = {};
  final _findController = TextEditingController();
  final _replaceController = TextEditingController();
  final _scrollController = ScrollController();
  final _editorFocusNode = FocusNode();
  Timer? _autosaveTimer;
  int? _renaming;
  TextEditingController? _renameController;
  bool _findOpen = false;
  String? _findStatus;

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onSettingsChanged);
  }

  void _onSettingsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant EditorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      oldWidget.settings.removeListener(_onSettingsChanged);
      widget.settings.addListener(_onSettingsChanged);
    }
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) _scrollController.jumpTo(0);
      });
    }
    final openUris = widget.tabs.map((file) => file.uri).toSet();
    for (final uri
        in _controllers.keys.where((uri) => !openUris.contains(uri)).toList()) {
      _controllers.remove(uri)?.dispose();
    }
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettingsChanged);
    _autosaveTimer?.cancel();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _findController.dispose();
    _replaceController.dispose();
    _scrollController.dispose();
    _editorFocusNode.dispose();
    _renameController?.dispose();
    super.dispose();
  }

  OpenFile? get _file =>
      widget.selectedIndex >= 0 && widget.selectedIndex < widget.tabs.length
          ? widget.tabs[widget.selectedIndex]
          : null;

  TextEditingController _controllerFor(OpenFile file) => _controllers
      .putIfAbsent(file.uri, () => TextEditingController(text: file.text));

  Future<String?> _requestSupportedName(String suggestedName) async {
    return showDialog<String>(
      context: context,
      builder: (_) => _SupportedFileNameDialog(suggestedName: suggestedName),
    );
  }

  Future<bool> saveTab(int index,
      {bool saveAs = false, bool showFeedback = false}) async {
    if (index < 0 || index >= widget.tabs.length) return false;
    final file = widget.tabs[index];
    if (file.readOnly && !saveAs) return false;
    final text = index == widget.selectedIndex
        ? (_controllers[file.uri]?.text ?? file.text)
        : file.text;
    try {
      var uri = file.uri;
      var name = file.name;
      if (saveAs || file.readOnly || uri.startsWith('blank://')) {
        final isBlank = uri.startsWith('blank://');
        final suggestedName =
            isBlank ? await _requestSupportedName(file.name) : file.name;
        if (suggestedName == null) return false;
        final destination = await FileService.createDocument(suggestedName);
        if (destination == null) return false;
        uri = destination['uri']!;
        name = destination['name']!;
        if (!FileService.supportsFileName(name)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Choose a supported file extension to save this document.'),
            ));
          }
          return false;
        }
      }
      await FileService.writeFile(uri, text);
      final controller = _controllers.remove(file.uri);
      if (controller != null) _controllers[uri] = controller;
      widget.onFileSaved(index, uri, name, text);
      if (showFeedback && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Saved $name')));
      }
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Save failed: $error')));
      }
      return false;
    }
  }

  Future<void> _openFiles() async {
    try {
      for (final file in await FileService.pickAndOpenFiles()) {
        widget.onAddTab(file);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Open failed: $error')));
      }
    }
  }

  void _startRename(int index) {
    _renameController?.dispose();
    final current = widget.tabs[index];
    _renameController = TextEditingController(
        text: current.name.isEmpty ? 'Blank' : current.name);
    setState(() => _renaming = index);
  }

  Future<void> _finishRename(int index) async {
    final controller = _renameController;
    if (controller == null) {
      return;
    }
    final name = controller.text.trim();
    _renameController = null;
    controller.dispose();
    if (mounted) setState(() => _renaming = null);
    if (index >= widget.tabs.length) {
      return;
    }
    final current = widget.tabs[index];
    if (name.isEmpty ||
        name == current.name ||
        name.contains('/') ||
        name.contains('\\')) {
      return;
    }
    try {
      await widget.onRenameTab(index, name);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Rename failed: $error')));
      }
    }
  }

  void _scheduleAutosave() {
    if (!widget.settings.autosave ||
        _file?.uri.startsWith('blank://') == true) {
      return;
    }
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(const Duration(seconds: 3), () {
      saveTab(widget.selectedIndex);
    });
  }

  void _findNext({bool reverse = false}) {
    final controller = _file == null ? null : _controllerFor(_file!);
    final query = _findController.text;
    if (controller == null || query.isEmpty) return;
    final text = controller.text;
    final matches = <int>[];
    var offset = 0;
    while (offset <= text.length - query.length) {
      final found = text.indexOf(query, offset);
      if (found < 0) break;
      matches.add(found);
      offset = found + query.length;
    }
    if (matches.isEmpty) {
      setState(() => _findStatus = 'No matches');
      return;
    }
    final selection = controller.selection;
    final current = (reverse ? selection.baseOffset : selection.extentOffset)
        .clamp(0, text.length)
        .toInt();
    final found = reverse
        ? (matches.lastWhere((position) => position < current,
            orElse: () => matches.last))
        : (matches.firstWhere((position) => position >= current,
            orElse: () => matches.first));
    controller.selection =
        TextSelection(baseOffset: found, extentOffset: found + query.length);
    _editorFocusNode.requestFocus();
    setState(
        () => _findStatus = '${matches.indexOf(found) + 1}/${matches.length}');
  }

  void _replaceOne() {
    final file = _file;
    final query = _findController.text;
    if (file == null || file.readOnly || query.isEmpty) return;
    final controller = _controllerFor(file);
    var selection = controller.selection;
    if (!selection.isValid ||
        selection.start < 0 ||
        selection.end > controller.text.length ||
        controller.text.substring(selection.start, selection.end) != query) {
      final found = controller.text.indexOf(query);
      if (found < 0) {
        setState(() => _findStatus = 'No matches');
        return;
      }
      selection =
          TextSelection(baseOffset: found, extentOffset: found + query.length);
    }
    final replacement = _replaceController.text;
    final updated = controller.text
        .replaceRange(selection.start, selection.end, replacement);
    final next = selection.start + replacement.length;
    controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: next),
    );
    widget.onTextChanged(widget.selectedIndex, updated);
    _scheduleAutosave();
    _findNext();
  }

  void _replaceAll() {
    final file = _file;
    if (file == null || file.readOnly || _findController.text.isEmpty) return;
    final controller = _controllerFor(file);
    final query = _findController.text;
    final count = query.allMatches(controller.text).length;
    if (count == 0) {
      setState(() => _findStatus = 'No matches');
      return;
    }
    final updated = controller.text.replaceAll(query, _replaceController.text);
    controller.value = TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: updated.length));
    widget.onTextChanged(widget.selectedIndex, updated);
    _scheduleAutosave();
    setState(() => _findStatus = 'Replaced $count');
  }

  void _insertShortcut(String value, {String? closing}) {
    final file = _file;
    if (file == null || file.readOnly) return;
    final controller = _controllerFor(file);
    final text = controller.text;
    final selection = controller.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final selectedText = text.substring(start, end);
    final insertion = closing == null ? value : '$value$selectedText$closing';
    final updated = text.replaceRange(start, end, insertion);
    final nextSelection = closing != null && selectedText.isNotEmpty
        ? TextSelection(
            baseOffset: start + value.length,
            extentOffset: start + value.length + selectedText.length,
          )
        : TextSelection.collapsed(
            offset: start + (closing == null ? insertion.length : value.length),
          );
    controller.value = TextEditingValue(
      text: updated,
      selection: nextSelection,
    );
    widget.onTextChanged(widget.selectedIndex, updated);
    _scheduleAutosave();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.getPalette(widget.settings.theme);
    final file = _file;
    final activeController = file == null ? null : _controllerFor(file);
    final fontSize = widget.settings.fontSize.toDouble();
    final lineHeight = fontSize * 1.45;
    final lineCount = activeController == null
        ? 1
        : '\n'.allMatches(activeController.text).length + 1;
    final gutterWidth = (lineCount.toString().length * fontSize * 0.72 + 12)
        .clamp(28.0, 72.0)
        .toDouble();
    return Scaffold(
      backgroundColor: palette.bg,
      appBar: AppBar(
        title: Text(
            file == null
                ? 'Editor'
                : '${file.name.isEmpty ? 'Blank' : file.name}${file.dirty ? ' *' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
              tooltip: 'Open files',
              onPressed: _openFiles,
              icon: const Icon(Icons.folder_open_outlined)),
          IconButton(
              tooltip: 'Find',
              onPressed: () => setState(() => _findOpen = !_findOpen),
              icon: const Icon(Icons.search)),
          IconButton(
              tooltip: 'Save',
              onPressed: file == null || file.readOnly
                  ? null
                  : () => saveTab(widget.selectedIndex, showFeedback: true),
              icon: const Icon(Icons.save_outlined)),
          IconButton(
              tooltip: 'Save To…',
              onPressed: file == null
                  ? null
                  : () => saveTab(widget.selectedIndex,
                      saveAs: true, showFeedback: true),
              icon: const Icon(Icons.save_as_outlined)),
          IconButton(
            tooltip: 'Open file folder in Termux',
            onPressed: file == null || file.uri.startsWith('blank://')
                ? null
                : () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('Termux setup and access'),
                        content: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: 360),
                          child: SingleChildScrollView(
                            child: const Text(
                              'Before using this feature:\n\n'
                              '1. In Termux, set allow-external-apps=true in ~/.termux/termux.properties, then restart Termux.\n\n'
                              '2. In Android Settings, grant Kwil “Run commands in Termux environment”.\n\n'
                              '3. For shared-storage files, allow Termux storage access. If needed, run termux-setup-storage in Termux.\n\n'
                              'Only if you tap Open in Termux, Kwil sends the folder path and asks Termux to start a bash shell there. This permission can run commands in Termux; Kwil does not send file contents or run the file.',
                            ),
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(dialogContext, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dialogContext, true),
                            child: const Text('Open in Termux'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true || !mounted) return;
                    try {
                      await FileService.openFolderInTermux(file.uri);
                    } on PlatformException catch (error) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(error.message ??
                              'Could not open this file folder in Termux.'),
                          duration: const Duration(seconds: 7),
                        ),
                      );
                    }
                  },
            icon: const Icon(Icons.terminal),
          ),
        ],
      ),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: Row(children: [
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: widget.tabs.length,
                itemBuilder: (context, index) {
                  final tab = widget.tabs[index];
                  final active = index == widget.selectedIndex;
                  return GestureDetector(
                    onTap: () => widget.onSelectTab(index),
                    onDoubleTap: () => _startRename(index),
                    onLongPress: () => _startRename(index),
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(6, 6, 3, 6),
                      padding: const EdgeInsets.only(left: 12, right: 5),
                      decoration: BoxDecoration(
                        color: active ? palette.card : palette.bgSecondary,
                        border: Border.all(
                            color: active ? palette.accent : palette.border),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (_renaming == index)
                          SizedBox(
                            width: 112,
                            child: TextField(
                              controller: _renameController,
                              autofocus: true,
                              onSubmitted: (_) => _finishRename(index),
                              style: TextStyle(
                                  color: palette.textPrimary, fontSize: 13),
                              decoration: const InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  contentPadding:
                                      EdgeInsets.symmetric(horizontal: 4)),
                            ),
                          )
                        else
                          Text(
                              '${tab.name.isEmpty ? 'Blank' : tab.name}${tab.dirty ? ' *' : ''}',
                              style: TextStyle(
                                  color: active
                                      ? palette.accent
                                      : palette.textSecondary,
                                  fontSize: 13)),
                        if (_renaming == index)
                          IconButton(
                            tooltip: 'Finish rename',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _finishRename(index),
                            icon: const Icon(Icons.check, size: 16),
                          ),
                        IconButton(
                            tooltip: 'Close tab',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => widget.onCloseTab(index),
                            icon: Icon(Icons.close,
                                color: palette.textSecondary, size: 18)),
                      ]),
                    ),
                  );
                },
              ),
            ),
            IconButton(
                tooltip: 'New blank tab',
                onPressed: widget.onNewBlank,
                icon: Icon(Icons.add, color: palette.textPrimary)),
          ]),
        ),
        if (_findOpen) _buildFind(palette),
        Expanded(
          child: file == null || activeController == null
              ? const SizedBox.shrink()
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: gutterWidth,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.bgSecondary,
                          border:
                              Border(right: BorderSide(color: palette.border)),
                        ),
                        child: AnimatedBuilder(
                          animation: _scrollController,
                          builder: (context, _) => CustomPaint(
                            painter: _LineNumberPainter(
                              lineCount: lineCount,
                              fontSize: fontSize,
                              lineHeight: lineHeight,
                              scrollOffset: _scrollController.hasClients
                                  ? _scrollController.offset
                                  : 0,
                              color: palette.textSecondary.withOpacity(0.65),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        key: ValueKey(file.uri),
                        controller: activeController,
                        focusNode: _editorFocusNode,
                        scrollController: _scrollController,
                        onChanged: (value) {
                          widget.onTextChanged(widget.selectedIndex, value);
                          _scheduleAutosave();
                        },
                        readOnly: file.readOnly,
                        expands: true,
                        minLines: null,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        textAlignVertical: TextAlignVertical.top,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: fontSize,
                          color: palette.textPrimary,
                          height: 1.45,
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: palette.bg,
                          contentPadding:
                              const EdgeInsets.fromLTRB(8, 16, 16, 16),
                          border: InputBorder.none,
                          hintText: 'Start typing…',
                          hintStyle: TextStyle(color: palette.textSecondary),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        Container(
          height: 34,
          decoration: BoxDecoration(
            color: palette.bgSecondary,
            border: Border(top: BorderSide(color: palette.border)),
          ),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            children: [
              _shortcutButton('Tab', '\t', null, file),
              _shortcutButton('()', '(', ')', file),
              _shortcutButton('{}', '{', '}', file),
              _shortcutButton('[]', '[', ']', file),
              _shortcutButton('<>', '<', '>', file),
              _shortcutButton(r'${}', r'${', '}', file),
              _shortcutButton(r'$()', r'$(', ')', file),
              _shortcutButton("''", "'", "'", file),
              _shortcutButton('""', '"', '"', file),
              _shortcutButton('``', '`', '`', file),
              _shortcutButton(';', ';', null, file),
              _shortcutButton(':', ':', null, file),
              _shortcutButton('=', '=', null, file),
              _shortcutButton('=>', '=>', null, file),
              _shortcutButton('//', '//', null, file),
              _shortcutButton('#', '#', null, file),
              _shortcutButton('\\', '\\', null, file),
              _shortcutButton('|', '|', null, file),
              _shortcutButton('&&', '&&', null, file),
              _shortcutButton('||', '||', null, file),
              _shortcutButton(r'$', r'$', null, file),
              _shortcutButton('~', '~', null, file),
              _shortcutButton('*', '*', null, file),
              _shortcutButton('!', '!', null, file),
              _shortcutButton('?', '?', null, file),
              _shortcutButton('>>', '>>', null, file),
              _shortcutButton('2>', '2>', null, file),
              _shortcutButton(',', ',', null, file),
              _shortcutButton('.', '.', null, file),
              _shortcutButton('_', '_', null, file),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildFind(KwilPalette palette) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        color: palette.bgSecondary,
        child: Column(children: [
          Row(children: [
            Expanded(
                child: TextField(
                    controller: _findController,
                    decoration:
                        const InputDecoration(isDense: true, hintText: 'Find'),
                    onChanged: (_) => setState(() => _findStatus = null),
                    onSubmitted: (_) => _findNext())),
            if (_findStatus != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(_findStatus!,
                    style:
                        TextStyle(color: palette.textSecondary, fontSize: 11)),
              ),
            IconButton(
                onPressed: () => _findNext(reverse: true),
                icon: const Icon(Icons.keyboard_arrow_up)),
            IconButton(
                onPressed: () => _findNext(),
                icon: const Icon(Icons.keyboard_arrow_down)),
            IconButton(
                onPressed: () => setState(() => _findOpen = false),
                icon: const Icon(Icons.close)),
          ]),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: _replaceController,
                    decoration: const InputDecoration(
                        isDense: true, hintText: 'Replace with'))),
            TextButton(onPressed: _replaceOne, child: const Text('Replace')),
            TextButton(
                onPressed: _replaceAll, child: const Text('Replace all')),
          ]),
        ]),
      );

  Widget _shortcutButton(
    String label,
    String value,
    String? closing,
    OpenFile? file,
  ) =>
      Tooltip(
          message: switch (label) {
            'Tab' => 'Insert a tab character',
            '()' => 'Parentheses',
            '{}' => 'Braces',
            '[]' => 'Square brackets',
            '<>' => 'Angle brackets',
            r'${}' => 'Shell or template variable',
            r'$()' => 'Shell command substitution',
            "''" => 'Single quotes',
            '""' => 'Double quotes',
            '``' => 'Backticks',
            _ => 'Insert $label',
          },
          child: TextButton(
            onPressed: file == null || file.readOnly
                ? null
                : () => _insertShortcut(value, closing: closing),
            style: TextButton.styleFrom(
              minimumSize: const Size(32, 28),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
            ),
            child: Text(
              label,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ));
}

class _LineNumberPainter extends CustomPainter {
  final int lineCount;
  final double fontSize;
  final double lineHeight;
  final double scrollOffset;
  final Color color;

  const _LineNumberPainter({
    required this.lineCount,
    required this.fontSize,
    required this.lineHeight,
    required this.scrollOffset,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final firstLine =
        (scrollOffset / lineHeight).floor().clamp(0, lineCount - 1);
    final lastLine = ((scrollOffset + size.height) / lineHeight)
        .ceil()
        .clamp(firstLine + 1, lineCount);
    final painter = TextPainter(textDirection: TextDirection.ltr);
    for (var index = firstLine; index < lastLine; index++) {
      painter.text = TextSpan(
        text: '${index + 1}',
        style: TextStyle(
          color: color,
          fontSize: fontSize * 0.82,
          fontFamily: 'monospace',
        ),
      );
      painter.layout(maxWidth: size.width - 10);
      final y = 16 +
          index * lineHeight -
          scrollOffset +
          (lineHeight - painter.height) / 2;
      painter.paint(canvas, Offset(size.width - painter.width - 7, y));
    }
  }

  @override
  bool shouldRepaint(covariant _LineNumberPainter oldDelegate) =>
      oldDelegate.lineCount != lineCount ||
      oldDelegate.fontSize != fontSize ||
      oldDelegate.scrollOffset != scrollOffset ||
      oldDelegate.color != color;
}
