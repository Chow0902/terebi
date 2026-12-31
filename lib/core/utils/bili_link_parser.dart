import 'package:dio/dio.dart';

enum BiliLinkKind {
  video,
  videoPage,
  bangumiEpisode,
  bangumiSeason,
  liveRoom,
  user,
}

class BiliLinkTarget {
  const BiliLinkTarget({
    required this.kind,
    this.bvid,
    this.page,
    this.id,
  });

  final BiliLinkKind kind;
  final String? bvid;
  final int? page;
  final int? id;
}

class BiliLinkParser {
  BiliLinkParser._();

  static const int _xorCode = 23442827791579;
  static const int _maskCode = (1 << 51) - 1;
  static const String _alphabet =
      'FcwAPNKTMug3GV5Lj7EJnHpWsx4tb8haYeviqBz6rkCy12mUSDQX9RdoZf';

  static final Set<String> _allowedHosts = {
    'bilibili.com',
    'www.bilibili.com',
    'm.bilibili.com',
    'live.bilibili.com',
    'space.bilibili.com',
    'b23.tv',
    'www.b23.tv',
  };

  static final RegExp _bvRe = RegExp(r'^(BV1[0-9A-Za-z]{9})$');
  static final RegExp _avRe = RegExp(r'^av(\d+)$', caseSensitive: false);
  static final RegExp _ssRe = RegExp(r'^ss(\d+)$', caseSensitive: false);
  static final RegExp _epRe = RegExp(r'^ep(\d+)$', caseSensitive: false);
  static final RegExp _liveRe = RegExp(r'^live(\d+)$', caseSensitive: false);
  static final RegExp _uidRe = RegExp(r'^uid:?(\d+)$', caseSensitive: false);
  static final RegExp _urlRe = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);

  static String? avToBV(int aid) {
    if (aid <= 0 || aid > _maskCode) return null;
    final bytes = 'BV1000000000'.split('');
    var tmp = (BigInt.from(aid) | BigInt.from(1 << 51)) ^ BigInt.from(_xorCode);
    var idx = 11;
    final base = BigInt.from(58);
    while (tmp > BigInt.zero && idx >= 3) {
      bytes[idx] = _alphabet[(tmp % base).toInt()];
      tmp ~/= base;
      idx--;
    }
    var t = bytes[3];
    bytes[3] = bytes[9];
    bytes[9] = t;
    t = bytes[4];
    bytes[4] = bytes[7];
    bytes[7] = t;
    return bytes.join();
  }

  static BiliLinkTarget? parse(String rawInput) {
    final raw = rawInput.trim();
    if (raw.isEmpty) return null;

    final bvMatch = _bvRe.firstMatch(raw);
    if (bvMatch != null) {
      return BiliLinkTarget(kind: BiliLinkKind.video, bvid: bvMatch.group(1));
    }
    final avMatch = _avRe.firstMatch(raw);
    if (avMatch != null) {
      final aid = int.tryParse(avMatch.group(1)!);
      final bv = aid != null ? avToBV(aid) : null;
      if (bv != null) return BiliLinkTarget(kind: BiliLinkKind.video, bvid: bv);
    }
    final ssMatch = _ssRe.firstMatch(raw);
    if (ssMatch != null) {
      return BiliLinkTarget(
        kind: BiliLinkKind.bangumiSeason,
        id: int.tryParse(ssMatch.group(1)!),
      );
    }
    final epMatch = _epRe.firstMatch(raw);
    if (epMatch != null) {
      return BiliLinkTarget(
        kind: BiliLinkKind.bangumiEpisode,
        id: int.tryParse(epMatch.group(1)!),
      );
    }
    final liveMatch = _liveRe.firstMatch(raw);
    if (liveMatch != null) {
      return BiliLinkTarget(
        kind: BiliLinkKind.liveRoom,
        id: int.tryParse(liveMatch.group(1)!),
      );
    }
    final uidMatch = _uidRe.firstMatch(raw);
    if (uidMatch != null) {
      return BiliLinkTarget(
        kind: BiliLinkKind.user,
        id: int.tryParse(uidMatch.group(1)!),
      );
    }

    final urlText = _urlRe.firstMatch(raw)?.group(0) ?? raw;
    final uri = Uri.tryParse(urlText);
    if (uri == null || !uri.hasScheme) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    final host = uri.host.toLowerCase();
    if (!_allowedHosts.contains(host)) return null;

    final segments = uri.pathSegments.where((e) => e.isNotEmpty).toList();
    if (host == 'live.bilibili.com' && segments.isNotEmpty) {
      final id = int.tryParse(segments.first);
      if (id != null && id > 0) {
        return BiliLinkTarget(kind: BiliLinkKind.liveRoom, id: id);
      }
    }
    if (host == 'space.bilibili.com' && segments.isNotEmpty) {
      final id = int.tryParse(segments.first);
      if (id != null && id > 0) {
        return BiliLinkTarget(kind: BiliLinkKind.user, id: id);
      }
    }
    if (segments.length >= 2 && segments[0] == 'video') {
      final target = parse(segments[1]);
      if (target != null && target.kind == BiliLinkKind.video) {
        final p = int.tryParse(uri.queryParameters['p'] ?? '');
        if (p != null && p > 1) {
          return BiliLinkTarget(
            kind: BiliLinkKind.videoPage,
            bvid: target.bvid,
            page: p,
          );
        }
        return target;
      }
    }
    if (segments.length >= 3 &&
        segments[0] == 'bangumi' &&
        segments[1] == 'play') {
      return parse(segments[2]);
    }
    return null;
  }

  static Future<BiliLinkTarget?> resolve(String rawInput) async {
    final direct = parse(rawInput);
    if (direct != null) return direct;

    final urlText = _urlRe.firstMatch(rawInput)?.group(0);
    if (urlText == null) return null;
    var current = Uri.tryParse(urlText);
    if (current == null) return null;
    final host = current.host.toLowerCase();
    if (host != 'b23.tv' && host != 'www.b23.tv') return null;
    if (current.scheme == 'http') {
      current = current.replace(scheme: 'https');
    }

    final dio = Dio(BaseOptions(
      followRedirects: false,
      validateStatus: (status) => status != null && status < 500,
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
    ));

    try {
      for (var hop = 0; hop < 5; hop++) {
        final h = current!.host.toLowerCase();
        if (!_allowedHosts.contains(h)) return null;
        final res = await dio.get<String>(current.toString());
        final status = res.statusCode ?? 0;
        if (const {301, 302, 303, 307, 308}.contains(status)) {
          final loc = res.headers.value('location');
          if (loc == null || loc.isEmpty) return null;
          final next = current.resolve(loc);
          final parsed = parse(next.toString());
          if (parsed != null) return parsed;
          current = next;
          continue;
        }
        return parse(current.toString());
      }
    } catch (_) {
      return null;
    } finally {
      dio.close();
    }
    return null;
  }
}
