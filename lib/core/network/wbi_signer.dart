import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'bili_http.dart';

class WBISigner {
  static final WBISigner shared = WBISigner._();
  WBISigner._();

  static const List<int> _mixinKeyEncTab = [
    46, 47, 18, 2, 53, 8, 23, 32, 15, 50, 10, 31, 58, 3, 45, 35,
    27, 43, 5, 49, 33, 9, 42, 19, 29, 28, 14, 39, 12, 38, 41, 13,
  ];

  static final RegExp _filterRe = RegExp(r"[!'()*]");

  String? _cachedKey;
  String? _cachedDay;
  Future<String?>? _inFlight;

  void invalidate() {
    _cachedKey = null;
    _cachedDay = null;
    _inFlight = null;
  }

  String _shanghaiDayKey() {
    final nowUtc = DateTime.now().toUtc().add(const Duration(hours: 8));
    return '${nowUtc.year}-${nowUtc.month}-${nowUtc.day}';
  }

  Future<String?> _mixinKey() async {
    final day = _shanghaiDayKey();
    if (_cachedKey != null && _cachedDay == day) {
      return _cachedKey;
    }
    return _inFlight ??= _fetchKey(day);
  }

  Future<String?> _fetchKey(String day) async {
    try {
      final env = await BiliHttp.shared.getEnvelope(
        '/x/web-interface/nav',
        skipBootstrap: false,
      );
      final data = env['data'];
      if (data is Map<String, dynamic>) {
        final wbi = data['wbi_img'];
        if (wbi is Map<String, dynamic>) {
          final imgUrl = (wbi['img_url'] ?? '').toString();
          final subUrl = (wbi['sub_url'] ?? '').toString();
          final imgKey = _extractKey(imgUrl);
          final subKey = _extractKey(subUrl);
          if (imgKey.isNotEmpty && subKey.isNotEmpty) {
            final combined = imgKey + subKey;
            final buf = StringBuffer();
            for (final i in _mixinKeyEncTab) {
              if (i < combined.length) buf.write(combined[i]);
            }
            _cachedKey = buf.toString();
            _cachedDay = day;
            return _cachedKey;
          }
        }
      }
    } catch (_) {
      // Fallback to prior cached key if available
    } finally {
      _inFlight = null;
    }
    return _cachedKey;
  }

  String _extractKey(String url) {
    final slash = url.lastIndexOf('/');
    if (slash < 0) return '';
    var name = url.substring(slash + 1);
    final dot = name.lastIndexOf('.');
    if (dot > 0) name = name.substring(0, dot);
    return name;
  }

  Future<String> sign(Map<String, String> params) async {
    final mixin = await _mixinKey();
    if (mixin == null || mixin.isEmpty) {
      return BiliHttp.encodeSortedQuery(params);
    }
    final signed = Map<String, String>.from(params);
    signed['wts'] = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
    final keys = signed.keys.toList()..sort();
    final query = keys.map((k) {
      final cleaned = (signed[k] ?? '').replaceAll(_filterRe, '');
      return '${Uri.encodeQueryComponent(k)}=${Uri.encodeQueryComponent(cleaned)}';
    }).join('&');
    final wRid = md5.convert(utf8.encode('$query$mixin')).toString();
    return '$query&w_rid=$wRid';
  }
}
