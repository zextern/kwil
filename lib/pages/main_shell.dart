import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/models.dart';
import '../services/file_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import 'editor_page.dart';
import 'files_page.dart';
import 'settings_page.dart';

class MainShell extends StatefulWidget {
  final SettingsService settings;
  const MainShell({super.key, required this.settings});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  static const _documentChannel = MethodChannel('app.kwil.flutter/documents');
  static const _maxTabs = 10;
  int _screen = 0;
  int _selected = 0;
  String? _folder;
  final List<OpenFile> _tabs = [];
  final _editorKey = GlobalKey<EditorPageState>();
  Timer? _persistTimer;
  bool _restored = false;
  late final Future<void> _ready;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _documentChannel.setMethodCallHandler(_handlePlatformCall);
    _ready = _restore();
    unawaited(_takePendingOpenFile());
  }

  Future<Object?> _handlePlatformCall(MethodCall call) async {
    if (call.method == 'openIncomingFile' && call.arguments is Map) {
      await _openIncomingFile(Map<String, dynamic>.from(call.arguments as Map));
    }
    return null;
  }

  Future<void> _takePendingOpenFile() async {
    try {
      final file = await _documentChannel
          .invokeMapMethod<String, dynamic>('takePendingOpenFile');
      if (file != null) await _openIncomingFile(file);
    } catch (_) {
      // No file was passed to the app on launch.
    }
  }

  Future<void> _openIncomingFile(Map<String, dynamic> incoming) async {
    await _ready;
    if (!mounted) return;
    final uri = incoming['uri'] as String?;
    final name = incoming['name'] as String? ?? '';
    if (uri == null) return;
    try {
      final file = await FileService.readFile(uri, name);
      if (mounted) _openFile(file);
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cannot open in Kwil: $message')),
      );
    }
  }

  Future<void> _restore() async {
    final saved = widget.settings.getSession();
    for (final item
        in (saved['tabs'] as List<Map<String, dynamic>>).take(_maxTabs)) {
      try {
        final uri = item['uri'] as String;
        final name = item['name'] as String? ?? '';
        final text = item['text'] as String?;
        final savedText = item['savedText'] as String?;
        final OpenFile file;
        if (text != null) {
          file = OpenFile(
            uri: uri,
            name: name,
            text: text,
            savedText: savedText ?? text,
            readOnly: item['readOnly'] == true || item['readOnly'] == 'true',
          );
        } else if (uri.startsWith('blank://')) {
          file = OpenFile(uri: uri, name: name, text: '');
        } else {
          file = await FileService.readFile(uri, name);
        }
        _tabs.add(file);
      } catch (_) {}
      if (!_tabs.any((file) => file.uri == item['uri'])) {
        final uri = item['uri'] as String?;
        if (uri != null) {
          _tabs.add(OpenFile(
            uri: uri,
            name: item['name'] as String? ?? '',
            text: item['text'] as String? ?? '',
            savedText:
                item['savedText'] as String? ?? item['text'] as String? ?? '',
            readOnly: item['readOnly'] == true || item['readOnly'] == 'true',
          ));
        }
      }
    }
    if (_tabs.isEmpty) _tabs.add(_blank());
    final savedSelected = saved['selected'] as int? ?? 0;
    _selected = savedSelected.clamp(0, _tabs.length - 1).toInt();
    _restored = true;
    if (mounted) setState(() {});
    _queuePersist();
  }

  OpenFile _blank() => OpenFile(
        uri: 'blank://${DateTime.now().microsecondsSinceEpoch}',
        name: '',
        text: '',
      );

  void _queuePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 450), _persist);
  }

  void _persist() {
    if (!_restored) return;
    widget.settings.saveSession(
      _tabs
          .map((f) => {
                'uri': f.uri,
                'name': f.name,
                'text': f.text,
                'savedText': f.savedText,
                'readOnly': f.readOnly.toString(),
              })
          .toList(),
      _selected,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _persistTimer?.cancel();
      _persist();
    }
  }

  void _openFile(OpenFile file) {
    if (!file.uri.startsWith('blank://')) {
      unawaited(widget.settings.addRecentFile(file.uri, file.name));
    }
    final existing = _tabs.indexWhere((tab) => tab.uri == file.uri);
    if (existing >= 0) {
      setState(() {
        _selected = existing;
        _screen = 1;
      });
      _queuePersist();
      return;
    }
    if (_tabs.length >= _maxTabs) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Close a tab before opening more files.')),
      );
      return;
    }
    setState(() {
      _tabs.add(file);
      _selected = _tabs.length - 1;
      _screen = 1;
    });
    _queuePersist();
  }

  void _newBlank() => _openFile(_blank());

  void _selectTab(int index) {
    setState(() => _selected = index);
    _queuePersist();
  }

  Future<void> _closeTab(int index) async {
    if (index < 0 || index >= _tabs.length) return;
    final file = _tabs[index];
    if (file.dirty) {
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Unsaved changes'),
          content: Text(
              'Save changes to "${file.name.isEmpty ? 'Blank' : file.name}"?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, 'cancel'),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(context, 'discard'),
                child: const Text("Don't Save")),
            FilledButton(
                onPressed: () => Navigator.pop(context, 'save'),
                child: const Text('Save')),
          ],
        ),
      );
      if (choice == null || choice == 'cancel') return;
      if (choice == 'save') {
        final saved = await _editorKey.currentState?.saveTab(
              index,
              saveAs: file.readOnly || file.uri.startsWith('blank://'),
              showFeedback: true,
            ) ??
            false;
        if (!saved || file.dirty) return;
      }
    }
    setState(() {
      _tabs.removeAt(index);
      if (_tabs.isEmpty) {
        _tabs.add(_blank());
        _selected = 0;
      } else if (_selected > index) {
        _selected--;
      } else if (_selected >= _tabs.length) {
        _selected = _tabs.length - 1;
      }
    });
    _queuePersist();
  }

  void _changed(int index, String text) {
    if (index < 0 || index >= _tabs.length) return;
    setState(() => _tabs[index].text = text);
    _queuePersist();
  }

  void _saved(int index, String uri, String name, String text) {
    if (index < 0 || index >= _tabs.length) return;
    setState(() {
      _tabs[index]
        ..uri = uri
        ..name = name
        ..markSaved(text);
    });
    _queuePersist();
  }

  Future<String> _rename(int index, String name) async {
    final file = _tabs[index];
    if (file.uri.startsWith('blank://')) {
      setState(() => file.name = name);
      _queuePersist();
      return file.uri;
    }
    if (file.readOnly) {
      throw Exception('This file cannot be renamed here.');
    }
    final uri = file.uri.startsWith('content://')
        ? await FileService.renameDocument(file.uri, name)
        : await FileService.renameItem(file.uri, name);
    setState(() {
      file
        ..uri = uri
        ..name = name;
    });
    _queuePersist();
    return uri;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _persistTimer?.cancel();
    _documentChannel.setMethodCallHandler(null);
    _persist();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.getPalette(widget.settings.theme);
    return Scaffold(
      backgroundColor: palette.bg,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _screen,
          children: [
            FilesPage(
              settings: widget.settings,
              currentFolder: _folder,
              onOpenFile: _openFile,
              onFolderChanged: (path) => setState(() => _folder = path),
            ),
            EditorPage(
              key: _editorKey,
              settings: widget.settings,
              tabs: _tabs,
              selectedIndex: _selected,
              onSelectTab: _selectTab,
              onAddTab: _openFile,
              onCloseTab: _closeTab,
              onTextChanged: _changed,
              onFileSaved: _saved,
              onRenameTab: _rename,
              onNewBlank: _newBlank,
            ),
            SettingsPage(settings: widget.settings),
          ],
        ),
      ),
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : NavigationBar(
              height: 72,
              selectedIndex: _screen,
              onDestinationSelected: (i) => setState(() => _screen = i),
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.folder_outlined), label: 'Files'),
                NavigationDestination(icon: Icon(Icons.code), label: 'Editor'),
                NavigationDestination(
                    icon: Icon(Icons.settings_outlined), label: 'Settings'),
              ],
            ),
    );
  }
}
