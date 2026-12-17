import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import '../models/models.dart';

/// Handles local filesystem operations — open/read/write/create/delete/list.
class FileService {
  static const _documentChannel = MethodChannel('app.kwil.flutter/documents');

  static Future<void> openFolderInTermux(String uri) async {
    await _documentChannel.invokeMethod<void>('openFolderInTermux', {
      'uri': uri,
    });
  }

  static const int maxFileBytes = 2 * 1024 * 1024; // 2 MB
  static const supportedExtensions = <String>{
    'txt',
    'text',
    'log',
    'md',
    'markdown',
    'html',
    'htm',
    'css',
    'js',
    'mjs',
    'cjs',
    'json',
    'xml',
    'py',
    'java',
    'c',
    'h',
    'cc',
    'cpp',
    'cxx',
    'hpp',
    'hxx',
    'kt',
    'kts',
    'sh',
    'bash',
    'yml',
    'yaml',
    'toml',
    'sql',
    'dart',
    'ini',
    'cfg',
    'conf',
    'properties',
    'env',
    'gitignore',
    'editorconfig',
  };
  static const _supportedExtensionlessNames = {
    'dockerfile',
    'makefile',
    'license',
    'readme',
  };

  static bool supportsFileName(String name) {
    final lower = name.toLowerCase();
    if (_supportedExtensionlessNames.contains(lower)) return true;
    final dot = lower.lastIndexOf('.');
    final extension = dot < 0
        ? ''
        : (dot == 0 ? lower.substring(1) : lower.substring(dot + 1));
    return supportedExtensions.contains(extension);
  }

  /// Opens one or more files and validates each as text.
  static Future<List<OpenFile>> pickAndOpenFiles() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: supportedExtensions.toList(),
      allowMultiple: true,
      withData: false,
      withReadStream: false,
    );
    if (result == null) return [];
    final files = <OpenFile>[];
    for (final selected in result.files) {
      final identifier = selected.identifier;
      final path = identifier?.startsWith('content://') == true
          ? identifier
          : selected.path;
      if (path == null) continue;
      files.add(await readFile(path, selected.name));
    }
    return files;
  }

  static Future<Map<String, String>?> createDocument(String fileName) async {
    if (Platform.isAndroid) {
      final result = await _documentChannel.invokeMapMethod<String, String>(
        'createDocument',
        {'name': fileName.isEmpty ? 'Blank.txt' : fileName},
      );
      return result;
    }
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save file to…',
      fileName: fileName.isEmpty ? 'Blank.txt' : fileName,
    );
    return path == null
        ? null
        : {'uri': path, 'name': path.split(Platform.pathSeparator).last};
  }

  // ── Read a file by absolute path ─────────────────────────────────────────
  static Future<OpenFile> readFile(String path, String name) async {
    if (!supportsFileName(name)) {
      throw Exception('Unsupported file type: $name');
    }
    if (Platform.isAndroid && path.startsWith('content://')) {
      final bytes = await _documentChannel
          .invokeMethod<Uint8List>('readDocument', {'uri': path});
      if (bytes == null || bytes.length > maxFileBytes) {
        throw Exception('File is empty or over 2 MB.');
      }
      if (!_hasUtf16Bom(bytes) && _isBinary(bytes.take(4096).toList())) {
        throw Exception('This file does not look like text.');
      }
      return OpenFile(uri: path, name: name, text: _decodeText(bytes));
    }
    final file = File(path);
    if (!await file.exists()) throw Exception('File not found: $path');

    final stat = await file.stat();
    if (stat.size > maxFileBytes) {
      throw Exception('File is over 2 MB and cannot be edited.');
    }

    final bytes = await file.readAsBytes();
    if (bytes.length > maxFileBytes) {
      throw Exception('File is over 2 MB and cannot be edited.');
    }

    // UTF-16 text contains zero bytes by design, so check its BOM before the
    // binary sniff. Other files still get rejected before decoding.
    if (!_hasUtf16Bom(bytes) && _isBinary(bytes.take(4096).toList())) {
      throw Exception('BINARY_FILE_DETECTED: File appears to be binary.');
    }

    final content = _decodeText(bytes);
    final writable = await _isWritable(file);
    return OpenFile(uri: path, name: name, text: content, readOnly: !writable);
  }

  // ── Write a file ──────────────────────────────────────────────────────────
  static Future<void> writeFile(String path, String content) async {
    if (Platform.isAndroid && path.startsWith('content://')) {
      await _documentChannel.invokeMethod<void>('writeDocument', {
        'uri': path,
        'bytes': Uint8List.fromList(utf8.encode(content)),
      });
      return;
    }
    await File(path).writeAsString(content);
  }

  static Future<String> renameDocument(String uri, String name) async {
    final result = await _documentChannel.invokeMethod<String>(
      'renameDocument',
      {'uri': uri, 'name': name},
    );
    if (result == null) {
      throw Exception('The document provider could not rename this file.');
    }
    return result;
  }

  static Future<Map<String, String>?> pickFolder() async {
    if (Platform.isAndroid) {
      return _documentChannel.invokeMapMethod<String, String>('pickFolder');
    }
    final path = await FilePicker.platform.getDirectoryPath();
    if (path == null) return null;
    return {'uri': path, 'name': path.split(Platform.pathSeparator).last};
  }

  // ── List directory children ───────────────────────────────────────────────
  static Future<List<FsEntry>> listDirectory(String dirPath) async {
    if (Platform.isAndroid && dirPath.startsWith('content://')) {
      final raw = await _documentChannel
          .invokeListMethod<Map<dynamic, dynamic>>(
              'listDirectory', {'uri': dirPath});
      return (raw ?? [])
          .map((item) => FsEntry(
                path: item['uri'] as String,
                name: item['name'] as String,
                isDirectory: item['isDirectory'] as bool,
              ))
          .where((entry) => entry.isDirectory || supportsFileName(entry.name))
          .toList();
    }
    final dir = Directory(dirPath);
    if (!await dir.exists()) return [];

    final entries = <FsEntry>[];
    await for (final entity in dir.list(followLinks: false)) {
      final name = entity.path.split(Platform.pathSeparator).last;
      if (name.startsWith('.')) continue; // hide hidden files
      final isDirectory = entity is Directory;
      if (!isDirectory && !supportsFileName(name)) continue;
      entries.add(FsEntry(
        path: entity.path,
        name: name,
        isDirectory: isDirectory,
      ));
    }

    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  // ── Pick a folder ─────────────────────────────────────────────────────────
  // ── Create a new file or folder ───────────────────────────────────────────
  static Future<void> createItem(String parentPath, String name,
      {bool isDirectory = false}) async {
    _validateChildName(name);
    if (Platform.isAndroid && parentPath.startsWith('content://')) {
      await _documentChannel.invokeMethod<String>('createItem', {
        'uri': parentPath,
        'name': name,
        'isDirectory': isDirectory,
      });
      return;
    }
    if (parentPath.trim().isEmpty) {
      throw ArgumentError.value(parentPath, 'parentPath', 'Cannot be empty.');
    }
    final newPath = '$parentPath${Platform.pathSeparator}$name';
    if (await FileSystemEntity.type(newPath) != FileSystemEntityType.notFound) {
      throw FileSystemException(
          'An item with that name already exists.', newPath);
    }
    if (isDirectory) {
      await Directory(newPath).create(recursive: true);
    } else {
      await File(newPath).create(recursive: true);
    }
  }

  // ── Delete ────────────────────────────────────────────────────────────────
  static Future<void> deleteItem(String path) async {
    if (Platform.isAndroid && path.startsWith('content://')) {
      await _documentChannel.invokeMethod<bool>('deleteItem', {'uri': path});
      return;
    }
    final type = await FileSystemEntity.type(path);
    switch (type) {
      case FileSystemEntityType.directory:
        await Directory(path).delete(recursive: true);
      case FileSystemEntityType.file:
        await File(path).delete();
      case FileSystemEntityType.link:
        await Link(path).delete();
      case FileSystemEntityType.notFound:
        throw FileSystemException('Item not found.', path);
      default:
        throw FileSystemException('Unsupported filesystem item.', path);
    }
  }

  // ── Rename ────────────────────────────────────────────────────────────────
  static Future<String> renameItem(String path, String newName) async {
    _validateChildName(newName);
    if (Platform.isAndroid && path.startsWith('content://')) {
      return renameDocument(path, newName);
    }
    final type = await FileSystemEntity.type(path);
    if (type == FileSystemEntityType.notFound) {
      throw FileSystemException('Item not found.', path);
    }
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.directory &&
        type != FileSystemEntityType.link) {
      throw FileSystemException('Unsupported filesystem item.', path);
    }
    final parent = Directory(path).parent.path;
    final newPath = '$parent${Platform.pathSeparator}$newName';
    final currentName = path.replaceAll('\\', '/').split('/').last;
    if (newName == currentName) return path;
    if (await FileSystemEntity.type(newPath) != FileSystemEntityType.notFound) {
      throw FileSystemException(
          'An item with that name already exists.', newPath);
    }
    final renamed = switch (type) {
      FileSystemEntityType.directory => await Directory(path).rename(newPath),
      FileSystemEntityType.link => await Link(path).rename(newPath),
      _ => await File(path).rename(newPath),
    };
    await renamed.stat();
    return newPath;
  }

  // ── App documents dir (for scratchpads) ───────────────────────────────────
  // ── Helpers ───────────────────────────────────────────────────────────────
  static bool _isBinary(List<int> bytes) {
    if (bytes.contains(0)) return true;
    int ctrl = 0;
    final check = bytes.length < 4096 ? bytes : bytes.sublist(0, 4096);
    for (final b in check) {
      if ((b >= 0 && b < 7) || (b > 13 && b < 27) || (b > 27 && b < 32)) {
        ctrl++;
      }
    }
    return ctrl > check.length ~/ 20;
  }

  static bool _hasUtf16Bom(List<int> bytes) =>
      bytes.length >= 2 &&
      ((bytes[0] == 0xFF && bytes[1] == 0xFE) ||
          (bytes[0] == 0xFE && bytes[1] == 0xFF));

  static String _decodeText(List<int> bytes) {
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return _decodeUtf16(bytes.sublist(2), littleEndian: true);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return _decodeUtf16(bytes.sublist(2), littleEndian: false);
    }
    final offset = bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF
        ? 3
        : 0;
    return utf8.decode(bytes.skip(offset).toList());
  }

  static String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
    if (bytes.length.isOdd) {
      throw const FormatException('Invalid UTF-16 file: incomplete code unit.');
    }
    final units = <int>[];
    for (var i = 0; i < bytes.length; i += 2) {
      units.add(littleEndian
          ? bytes[i] | (bytes[i + 1] << 8)
          : (bytes[i] << 8) | bytes[i + 1]);
    }
    return String.fromCharCodes(units);
  }

  static void _validateChildName(String name) {
    if (name.trim().isEmpty ||
        name == '.' ||
        name == '..' ||
        name.contains('/') ||
        name.contains('\\') ||
        name.contains('\u0000')) {
      throw ArgumentError.value(name, 'name',
          'Use a non-empty file or folder name without path separators.');
    }
  }

  static Future<bool> _isWritable(File file) async {
    try {
      final raf = await file.open(mode: FileMode.append);
      await raf.close();
      return true;
    } catch (_) {
      return false;
    }
  }
}
