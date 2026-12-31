import 'package:flutter/foundation.dart';
import '../core/models/video_models.dart';

class PlaybackQueue extends ChangeNotifier {
  static final PlaybackQueue shared = PlaybackQueue._();
  PlaybackQueue._();

  final List<VideoCard> _items = [];
  String _title = '播放列表';
  int _currentIndex = -1;

  List<VideoCard> get items => List.unmodifiable(_items);
  String get title => _title;
  int get currentIndex => _currentIndex;
  bool get isEmpty => _items.isEmpty;
  int get length => _items.length;

  void start({
    required List<VideoCard> videos,
    String title = '播放列表',
    int startIndex = 0,
    bool reversed = false,
  }) {
    final seen = <String>{};
    final deduped = <VideoCard>[];
    for (final v in videos) {
      if (v.bvid.isNotEmpty && seen.add(v.bvid)) {
        deduped.add(v);
      }
    }
    _items
      ..clear()
      ..addAll(reversed ? deduped.reversed : deduped);
    _title = title;
    _currentIndex =
        _items.isEmpty ? -1 : startIndex.clamp(0, _items.length - 1);
    notifyListeners();
  }

  VideoCard? nextVideo() {
    if (_items.isEmpty || _currentIndex + 1 >= _items.length) return null;
    _currentIndex++;
    notifyListeners();
    return _items[_currentIndex];
  }

  VideoCard? previousVideo() {
    if (_items.isEmpty || _currentIndex <= 0) return null;
    _currentIndex--;
    notifyListeners();
    return _items[_currentIndex];
  }

  VideoCard? jump(int index) {
    if (index < 0 || index >= _items.length) return null;
    _currentIndex = index;
    notifyListeners();
    return _items[_currentIndex];
  }

  void removeAt(int index) {
    if (index < 0 || index >= _items.length) return;
    _items.removeAt(index);
    if (_items.isEmpty) {
      _currentIndex = -1;
    } else if (index < _currentIndex) {
      _currentIndex--;
    } else if (_currentIndex >= _items.length) {
      _currentIndex = _items.length - 1;
    }
    notifyListeners();
  }

  void reverseOrder() {
    final cur = (_currentIndex >= 0 && _currentIndex < _items.length)
        ? _items[_currentIndex].bvid
        : null;
    final rev = _items.reversed.toList();
    _items
      ..clear()
      ..addAll(rev);
    if (cur != null) {
      _currentIndex = _items.indexWhere((e) => e.bvid == cur);
    }
    notifyListeners();
  }

  void syncCurrent(String bvid) {
    final idx = _items.indexWhere((e) => e.bvid == bvid);
    if (idx >= 0) {
      _currentIndex = idx;
      notifyListeners();
    }
  }

  void clear() {
    _items.clear();
    _currentIndex = -1;
    notifyListeners();
  }
}
