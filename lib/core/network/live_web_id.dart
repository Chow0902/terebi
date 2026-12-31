import 'bili_http.dart';

class LiveWebId {
  static final LiveWebId shared = LiveWebId._();
  LiveWebId._();

  static final RegExp _accessIdRe =
      RegExp(r'"access_id"\s*:\s*"([A-Za-z0-9._~-]{1,4096})"');
  static final RegExp _renderDataRe = RegExp(
    r'<script[^>]*id="__RENDER_DATA__"[^>]*>([\s\S]*?)</script>',
    caseSensitive: false,
  );

  String? _cached;
  DateTime? _cachedAt;
  Future<String?>? _inFlight;

  void invalidate(String? bad) {
    if (bad == null || bad == _cached) {
      _cached = null;
      _cachedAt = null;
    }
  }

  Future<String?> get() async {
    if (_cached != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < const Duration(seconds: 600)) {
      return _cached;
    }
    return _inFlight ??= _fetch();
  }

  Future<String?> _fetch() async {
    try {
      final bytes = await BiliHttp.shared.getBytes(
        'https://live.bilibili.com/p/eden/area-tags',
        headers: {'Referer': 'https://live.bilibili.com/'},
      );
      final html = String.fromCharCodes(bytes);
      final direct = _accessIdRe.firstMatch(html)?.group(1);
      if (direct != null && direct.isNotEmpty) {
        _cached = direct;
        _cachedAt = DateTime.now();
        return direct;
      }
      final script = _renderDataRe.firstMatch(html)?.group(1);
      if (script != null && script.isNotEmpty) {
        final decoded = Uri.decodeComponent(script.trim());
        final match = _accessIdRe.firstMatch(decoded)?.group(1);
        if (match != null && match.isNotEmpty) {
          _cached = match;
          _cachedAt = DateTime.now();
          return match;
        }
      }
    } catch (_) {
    } finally {
      _inFlight = null;
    }
    return _cached;
  }
}
