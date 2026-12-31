import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/social_models.dart';
import 'settings_store.dart';

class HistoryStore extends ChangeNotifier {
  static final HistoryStore shared = HistoryStore._();
  HistoryStore._();

  static const String _key = 'watch.history';
  static const int _maxItems = 200;

  List<HistoryEntry> _entries = [];
  List<HistoryEntry> get entries => List.unmodifiable(_entries);

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw);
      if (list is List) {
        _entries = list
            .whereType<Map<String, dynamic>>()
            .map(HistoryEntry.fromJson)
            .where((e) => e.bvid.isNotEmpty)
            .toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> record(HistoryEntry entry) async {
    if (SettingsStore.shared.incognitoMode) return;
    if (entry.bvid.isEmpty || entry.progress < 3) return;
    _entries.removeWhere((e) => e.bvid == entry.bvid);
    _entries.insert(0, entry);
    if (_entries.length > _maxItems) {
      _entries = _entries.sublist(0, _maxItems);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String bvid) async {
    _entries.removeWhere((e) => e.bvid == bvid);
    notifyListeners();
    await _persist();
  }

  Future<void> clear() async {
    _entries.clear();
    notifyListeners();
    await _persist();
  }

  HistoryEntry? entryFor(String bvid) {
    for (final e in _entries) {
      if (e.bvid == bvid) return e;
    }
    return null;
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(_entries.map((e) => e.toJson()).toList()));
  }
}
