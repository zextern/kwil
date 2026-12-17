import 'dart:io';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/settings_service.dart';
import '../services/file_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class FilesPage extends StatefulWidget {
  final SettingsService settings;
  final String? currentFolder;
  final void Function(OpenFile) onOpenFile;
  final void Function(String) onFolderChanged;

  const FilesPage({
    super.key,
    required this.settings,
    required this.currentFolder,
    required this.onOpenFile,
    required this.onFolderChanged,
  });

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  List<FsEntry> _entries = [];
  bool _loading = false;
  String? _error;
  final List<String> _trail = []; // breadcrumb stack
  final List<String> _trailNames = [];

  @override
  void initState() {
    super.initState();
    if (widget.currentFolder != null) {
      _trail.add(widget.currentFolder!);
      _trailNames.add(widget.currentFolder!.split(Platform.pathSeparator).last);
      _loadDir(widget.currentFolder!);
    }
  }

  @override
  void didUpdateWidget(FilesPage old) {
    super.didUpdateWidget(old);
    if (widget.currentFolder != old.currentFolder &&
        widget.currentFolder != null) {
      _trail
        ..clear()
        ..add(widget.currentFolder!);
      _trailNames
        ..clear()
        ..add(widget.currentFolder!.split(Platform.pathSeparator).last);
      _loadDir(widget.currentFolder!);
    }
  }

  String get _currentPath =>
      _trail.isNotEmpty ? _trail.last : (widget.currentFolder ?? '');

  Future<void> _loadDir(String path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await FileService.listDirectory(path);
      if (mounted) {
        setState(() {
          _entries = entries;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _navigate(String path) {
    _trail.add(path);
    _trailNames.add(_entries.firstWhere((e) => e.path == path).name);
    widget.onFolderChanged(path);
    _loadDir(path);
  }

  void _navigateUp() {
    if (_trail.length > 1) {
      _trail.removeLast();
      _trailNames.removeLast();
      _loadDir(_trail.last);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppTheme.getPalette(widget.settings.theme);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: _buildAppBar(p),
      body: _buildBody(p),
      floatingActionButton: _currentPath.isNotEmpty
          ? FloatingActionButton(
              backgroundColor: p.accent,
              foregroundColor: Colors.white,
              onPressed: () => _showNewItemDialog(p),
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  PreferredSizeWidget _buildAppBar(KwilPalette p) {
    final folderName = _currentPath.isNotEmpty
        ? (_trailNames.isNotEmpty
            ? _trailNames.last
            : _currentPath.split(Platform.pathSeparator).last)
        : 'Files';

    return AppBar(
      backgroundColor: p.bgSecondary,
      leading: _trail.length > 1
          ? IconButton(
              icon: Icon(Icons.arrow_back_ios_new, color: p.accent, size: 18),
              onPressed: _navigateUp,
            )
          : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(folderName,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary)),
          if (_trail.length > 1)
            Text(
              _breadcrumb(),
              style: TextStyle(fontSize: 10, color: p.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
      actions: [
        IconButton(
          icon: Icon(Icons.refresh, color: p.textSecondary),
          onPressed: () => _loadDir(_currentPath),
        ),
        IconButton(
          icon: Icon(Icons.folder_open, color: p.accent),
          onPressed: () => _pickNewFolder(p),
        ),
      ],
      elevation: 0,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: p.border),
      ),
    );
  }

  Widget _buildBody(KwilPalette p) {
    if (_currentPath.isEmpty) return _buildRecentFolders(p);
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: p.accent));
    }
    if (_error != null) {
      return EmptyState(
          emoji: '⚠️',
          title: 'Cannot Read Folder',
          subtitle: _error!,
          palette: p);
    }
    if (_entries.isEmpty) {
      return EmptyState(
          emoji: '📂',
          title: 'Empty Folder',
          subtitle: 'Tap + to create a new file or folder.',
          palette: p);
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _entries.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, color: p.border, indent: 56),
      itemBuilder: (_, i) => _buildEntry(_entries[i], p),
    );
  }

  Widget _buildRecentFolders(KwilPalette p) {
    final folders = widget.settings.getRecentFolders();
    final files = widget.settings.getRecentFiles();
    return ListView(padding: const EdgeInsets.all(18), children: [
      FilledButton.icon(
        onPressed: () => _pickNewFolder(p),
        icon: const Icon(Icons.folder_open),
        label: const Text('Choose folder'),
      ),
      const SizedBox(height: 22),
      if (files.isNotEmpty) ...[
        Text('Recent files', style: TextStyle(color: p.textSecondary)),
        const SizedBox(height: 8),
        for (final file in files)
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(file['name'] as String? ?? 'File'),
            subtitle: Text(file['uri'] as String? ?? '',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => _openRecentFile(file),
            trailing: IconButton(
              tooltip: 'Remove from recent',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => widget.settings
                  .removeRecentFile(file['uri'] as String)
                  .then((_) {
                if (mounted) setState(() {});
              }),
            ),
          ),
        const SizedBox(height: 16),
      ],
      Text('Recent folders', style: TextStyle(color: p.textSecondary)),
      const SizedBox(height: 8),
      if (folders.isEmpty && files.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: Text('Choose a folder to browse files.')),
        ),
      for (final folder in folders)
        ListTile(
          leading: const Icon(Icons.folder_outlined),
          title: Text(folder['name'] as String? ?? 'Folder'),
          subtitle: Text(folder['uri'] as String? ?? '',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () {
            final path = folder['uri'] as String;
            _trail
              ..clear()
              ..add(path);
            _trailNames
              ..clear()
              ..add(folder['name'] as String? ?? 'Folder');
            widget.onFolderChanged(path);
            _loadDir(path);
          },
          trailing: IconButton(
            tooltip: 'Remove from recent',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => widget.settings
                .removeRecentFolder(folder['uri'] as String)
                .then((_) {
              if (mounted) setState(() {});
            }),
          ),
        ),
    ]);
  }

  Future<void> _openRecentFile(Map<String, dynamic> recent) async {
    final uri = recent['uri'] as String?;
    final name = recent['name'] as String?;
    if (uri == null || name == null) return;
    try {
      widget.onOpenFile(await FileService.readFile(uri, name));
    } catch (error) {
      if (mounted) _showError('Could not reopen this file: $error');
    }
  }

  Widget _buildEntry(FsEntry entry, KwilPalette p) {
    final icon = entry.isDirectory ? '📁' : _fileIcon(entry.name);
    return InkWell(
      onTap: () => _onEntryTap(entry),
      onLongPress: () => _showEntryOptions(entry, p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Text(icon, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.name,
                      style: TextStyle(
                          fontSize: 14,
                          color: entry.isDirectory ? p.accent : p.textPrimary,
                          fontWeight: entry.isDirectory
                              ? FontWeight.w500
                              : FontWeight.normal)),
                  if (!entry.isDirectory)
                    Text(_langLabel(entry.name),
                        style: TextStyle(fontSize: 11, color: p.textSecondary)),
                ],
              ),
            ),
            if (!entry.isDirectory)
              Icon(Icons.chevron_right, color: p.textSecondary, size: 16),
          ],
        ),
      ),
    );
  }

  // ── Actions ────────────────────────────────────────────────────────────────
  void _onEntryTap(FsEntry entry) {
    if (entry.isDirectory) {
      _navigate(entry.path);
    } else {
      _openFile(entry);
    }
  }

  Future<void> _openFile(FsEntry entry) async {
    try {
      final file = await FileService.readFile(entry.path, entry.name);
      widget.onOpenFile(file);
    } catch (e) {
      if (mounted) _showError(e.toString());
    }
  }

  Future<void> _pickNewFolder(KwilPalette p) async {
    final picked = await FileService.pickFolder();
    if (picked != null) {
      final path = picked['uri']!;
      final name = picked['name'] ?? 'Folder';
      await widget.settings.addRecentFolder(path, name);
      _trail
        ..clear()
        ..add(path);
      _trailNames
        ..clear()
        ..add(name);
      widget.onFolderChanged(path);
      _loadDir(path);
    }
  }

  void _showEntryOptions(FsEntry entry, KwilPalette p) {
    showModalBottomSheet(
      context: context,
      backgroundColor: p.bgSecondary,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                    color: p.border, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(entry.name,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary)),
            ),
            const SizedBox(height: 4),
            if (!entry.isDirectory)
              ListTile(
                leading: Icon(Icons.edit_outlined, color: p.accent),
                title: Text('Open', style: TextStyle(color: p.textPrimary)),
                onTap: () {
                  Navigator.pop(context);
                  _openFile(entry);
                },
              ),
            ListTile(
              leading: Icon(Icons.drive_file_rename_outline, color: p.accent),
              title: Text('Rename', style: TextStyle(color: p.textPrimary)),
              onTap: () {
                Navigator.pop(context);
                _showRenameDialog(entry, p);
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: const Text('Delete',
                  style: TextStyle(color: Colors.redAccent)),
              onTap: () {
                Navigator.pop(context);
                _confirmDelete(entry, p);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showNewItemDialog(KwilPalette p) {
    final ctrl = TextEditingController();
    bool isDir = false;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('New Item'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(
                    hintText: 'filename.py or folder name'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Checkbox(
                      value: isDir,
                      activeColor: p.accent,
                      onChanged: (v) => setDlg(() => isDir = v!)),
                  Text('Create as folder',
                      style: TextStyle(color: p.textPrimary)),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child:
                    Text('Cancel', style: TextStyle(color: p.textSecondary))),
            ElevatedButton(
              onPressed: () async {
                final name = ctrl.text.trim();
                if (name.isEmpty) return;
                Navigator.pop(ctx);
                try {
                  await FileService.createItem(_currentPath, name,
                      isDirectory: isDir);
                  _loadDir(_currentPath);
                } catch (e) {
                  if (mounted) _showError(e.toString());
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showRenameDialog(FsEntry entry, KwilPalette p) {
    final ctrl = TextEditingController(text: entry.name);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'New name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: TextStyle(color: p.textSecondary))),
          ElevatedButton(
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isEmpty || name == entry.name) {
                Navigator.pop(context);
                return;
              }
              Navigator.pop(context);
              try {
                await FileService.renameItem(entry.path, name);
                _loadDir(_currentPath);
              } catch (e) {
                if (mounted) _showError(e.toString());
              }
            },
            child: const Text('Rename'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(FsEntry entry, KwilPalette p) {
    if (!widget.settings.confirmDelete) {
      _doDelete(entry);
      return;
    }
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Confirm Delete'),
        content:
            Text('Permanently delete "${entry.name}"? This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: TextStyle(color: p.textSecondary))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              Navigator.pop(context);
              _doDelete(entry);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _doDelete(FsEntry entry) async {
    try {
      await FileService.deleteItem(entry.path);
      _loadDir(_currentPath);
    } catch (e) {
      if (mounted) _showError(e.toString());
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  String _breadcrumb() {
    if (_trail.length <= 1) return '';
    return _trailNames.join(' › ');
  }

  String _fileIcon(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    const m = {
      'py': '🐍',
      'js': '🟨',
      'ts': '🔷',
      'html': '🌐',
      'css': '🎨',
      'json': '📋',
      'md': '📝',
      'java': '☕',
      'cpp': '⚙️',
      'c': '⚙️',
      'go': '🐹',
      'rs': '🦀',
      'kt': '🎯',
      'swift': '🍎',
      'rb': '💎',
      'sh': '🖥️',
      'dart': '🎯',
    };
    return m[ext] ?? '📄';
  }

  String _langLabel(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    const m = {
      'py': 'Python',
      'js': 'JavaScript',
      'ts': 'TypeScript',
      'html': 'HTML',
      'css': 'CSS',
      'json': 'JSON',
      'md': 'Markdown',
      'java': 'Java',
      'cpp': 'C++',
      'c': 'C',
      'go': 'Go',
      'rs': 'Rust',
      'kt': 'Kotlin',
      'swift': 'Swift',
      'rb': 'Ruby',
      'sh': 'Shell',
      'dart': 'Dart',
    };
    return m[ext] ?? ext.toUpperCase();
  }

  void _showError(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}
