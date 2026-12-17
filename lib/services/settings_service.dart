import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService extends ChangeNotifier {
  SettingsService(this._prefs) : _fontSize = _prefs.getInt('font') ?? 15;
  final SharedPreferences _prefs;
  int _fontSize;

  String get theme => _prefs.getString('theme') ?? 'kwil_dark';
  int get fontSize => _fontSize;
  bool get autosave => _prefs.getBool('autosave') ?? true;
  bool get confirmDelete => true;

  Future<void> setTheme(String value) async {
    await _prefs.setString('theme', value);
    notifyListeners();
  }

  Future<void> setFontSize(int value) async {
    final next = value.clamp(11, 24).toInt();
    if (_fontSize == next) return;
    // Update the editor immediately while the preference is written locally.
    _fontSize = next;
    notifyListeners();
    await _prefs.setInt('font', next);
  }

  Future<void> setAutosave(bool value) async {
    await _prefs.setBool('autosave', value);
    notifyListeners();
  }

  Map<String, dynamic> getSession() {
    try {
      final json = jsonDecode(_prefs.getString('session') ?? '{}') as Map;
      return {
        'tabs': (json['tabs'] as List? ?? const [])
            .whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList(),
        'selected': json['selected'] as int? ?? 0,
      };
    } catch (_) {
      return {'tabs': <Map<String, dynamic>>[], 'selected': 0};
    }
  }

  Future<void> saveSession(List<Map<String, String>> tabs, int selected) async {
    const maxSnapshotChars = 1800000;
    var remaining = maxSnapshotChars;
    final compact = <Map<String, String>>[];
    for (final tab in tabs) {
      final text = tab['text'] ?? '';
      final saved = tab['savedText'] ?? '';
      final cost = text.length + saved.length;
      if (cost > remaining) {
        compact.add({'uri': tab['uri']!, 'name': tab['name']!});
      } else {
        compact.add(tab);
        remaining -= cost;
      }
    }
    await _prefs.setString(
        'session',
        jsonEncode({
          'tabs': compact,
          'selected': tabs.isEmpty ? 0 : selected.clamp(0, tabs.length - 1),
        }));
  }

  List<Map<String, dynamic>> getRecentFolders() {
    try {
      final list =
          jsonDecode(_prefs.getString('recent_folders') ?? '[]') as List;
      return list.whereType<Map>().map(Map<String, dynamic>.from).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addRecentFolder(String uri, String name) async {
    final list = getRecentFolders()..removeWhere((item) => item['uri'] == uri);
    list.insert(0, {
      'uri': uri,
      'name': name,
      'time': DateTime.now().millisecondsSinceEpoch
    });
    if (list.length > 8) list.removeRange(8, list.length);
    await _prefs.setString('recent_folders', jsonEncode(list));
  }

  Future<void> removeRecentFolder(String uri) async {
    final list = getRecentFolders()..removeWhere((item) => item['uri'] == uri);
    await _prefs.setString('recent_folders', jsonEncode(list));
  }

  List<Map<String, dynamic>> getRecentFiles() {
    try {
      final list = jsonDecode(_prefs.getString('recent_files') ?? '[]') as List;
      return list.whereType<Map>().map(Map<String, dynamic>.from).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addRecentFile(String uri, String name) async {
    final list = getRecentFiles()..removeWhere((item) => item['uri'] == uri);
    list.insert(0, {'uri': uri, 'name': name});
    if (list.length > 8) list.removeRange(8, list.length);
    await _prefs.setString('recent_files', jsonEncode(list));
  }

  Future<void> removeRecentFile(String uri) async {
    final list = getRecentFiles()..removeWhere((item) => item['uri'] == uri);
    await _prefs.setString('recent_files', jsonEncode(list));
  }
}
