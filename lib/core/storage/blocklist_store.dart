import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MutedAuthor {
  const MutedAuthor({required this.mid, required this.name, this.faceUrl});

  final int mid;
  final String name;
  final String? faceUrl;

  Map<String, dynamic> toJson() => {'mid': mid, 'name': name, 'faceUrl': faceUrl};

  factory MutedAuthor.fromJson(Map<String, dynamic> json) => MutedAuthor(
        mid: (json['mid'] as num?)?.toInt() ?? 0,
        name: (json['name'] ?? '').toString(),
        faceUrl: json['faceUrl']?.toString(),
      );
}

class BlocklistStore extends ChangeNotifier {
  static final BlocklistStore shared = BlocklistStore._();
  BlocklistStore._();

  static const String _mutedAuthorsKey = 'blocklist.mutedAuthors';

  final Set<int> _mutedMids = {};
  final Set<int> _blockedMids = {};
  List<MutedAuthor> _mutedAuthors = [];

  Set<int> get mutedMids => Set.unmodifiable(_mutedMids);
  Set<int> get blockedMids => Set.unmodifiable(_blockedMids);
  List<MutedAuthor> get mutedAuthors => List.unmodifiable(_mutedAuthors);

  bool isHidden(int? mid) {
    if (mid == null || mid <= 0) return false;
    return _mutedMids.contains(mid) || _blockedMids.contains(mid);
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_mutedAuthorsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _mutedAuthors = decoded
              .whereType<Map<String, dynamic>>()
              .map(MutedAuthor.fromJson)
              .where((a) => a.mid > 0)
              .toList();
          _mutedMids
            ..clear()
            ..addAll(_mutedAuthors.map((a) => a.mid));
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  void replaceBlockedMids(Iterable<int> mids) {
    _blockedMids
      ..clear()
      ..addAll(mids.where((m) => m > 0));
    notifyListeners();
  }

  void addBlockedMid(int mid) {
    if (mid <= 0) return;
    _blockedMids.add(mid);
    notifyListeners();
  }

  void removeBlockedMid(int mid) {
    _blockedMids.remove(mid);
    notifyListeners();
  }

  Future<void> muteAuthor(MutedAuthor author) async {
    if (author.mid <= 0) return;
    _mutedAuthors.removeWhere((a) => a.mid == author.mid);
    _mutedAuthors.insert(0, author);
    _mutedMids.add(author.mid);
    notifyListeners();
    await _persist();
  }

  Future<void> unmuteAuthor(int mid) async {
    _mutedAuthors.removeWhere((a) => a.mid == mid);
    _mutedMids.remove(mid);
    notifyListeners();
    await _persist();
  }

  void resetOnLogout() {
    _blockedMids.clear();
    notifyListeners();
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _mutedAuthorsKey,
      jsonEncode(_mutedAuthors.map((a) => a.toJson()).toList()),
    );
  }
}
