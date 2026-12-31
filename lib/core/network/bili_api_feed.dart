import 'dart:convert';
import 'dart:math';
import '../models/video_models.dart';
import '../models/social_models.dart';
import '../models/media_models.dart';
import '../utils/bili_url.dart';
import '../utils/formatters.dart';
import 'bili_http.dart';

class BiliApiFeed {
  BiliApiFeed._();

  static final Random _rand = Random.secure();

  static String _randomDmStr(int minBytes, int maxBytes) {
    final len = minBytes + _rand.nextInt(maxBytes - minBytes + 1);
    final bytes = List<int>.generate(len, (_) => _rand.nextInt(256));
    final b64 = base64Encode(bytes);
    return b64.length > 2 ? b64.substring(0, b64.length - 2) : b64;
  }

  static Map<String, String> dmImgParams() => {
        'dm_img_list': '[]',
        'dm_img_str': _randomDmStr(16, 64),
        'dm_cover_img_str': _randomDmStr(32, 128),
        'dm_img_inter': '{"ds":[],"wh":[0,0,0],"of":[0,0,0]}',
      };

  static Future<List<VideoCard>> recommend({int freshIdx = 1}) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/wbi/index/top/feed/rcmd',
      signWbi: true,
      query: {
        'version': '1',
        'feed_version': 'V8',
        'homepage_ver': '1',
        'ps': '20',
        'fresh_idx': '$freshIdx',
        'brush': '$freshIdx',
        'fresh_type': '4',
      },
    );
    final list = (data is Map<String, dynamic>) ? data['item'] : null;
    final out = <VideoCard>[];
    if (list is List) {
      for (final raw in list) {
        if (raw is Map<String, dynamic> && (raw['goto'] ?? '') == 'av') {
          final card = VideoCard.fromItemJson(raw);
          if (card != null) out.add(card);
        }
      }
    }
    return out;
  }

  static Future<SearchPage<VideoCard>> popular({int page = 1}) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/popular',
      query: {'ps': '20', 'pn': '$page'},
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final list = map['list'];
    final out = <VideoCard>[];
    if (list is List) {
      for (final raw in list) {
        if (raw is Map<String, dynamic>) {
          final card = VideoCard.fromItemJson(raw);
          if (card != null) out.add(card);
        }
      }
    }
    final noMore = map['no_more'] == true;
    return SearchPage(items: out, page: page, hasMore: !noMore && out.isNotEmpty);
  }

  static Future<List<VideoCard>> ranking() async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/ranking/v2',
      signWbi: true,
      query: {'rid': '0', 'type': 'all'},
    );
    final list = data is Map<String, dynamic> ? data['list'] : null;
    final out = <VideoCard>[];
    if (list is List) {
      for (final raw in list) {
        if (raw is Map<String, dynamic>) {
          final card = VideoCard.fromItemJson(raw);
          if (card != null) out.add(card);
        }
      }
    }
    return out;
  }

  static Future<VideoDetail> detail(String bvid) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/view',
      query: {'bvid': bvid},
    );
    if (data is! Map<String, dynamic>) throw APIError.emptyData;
    return VideoDetail.fromJson(data);
  }

  static Future<List<VideoCard>> related(String bvid) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/archive/related',
      query: {'bvid': bvid},
    );
    final out = <VideoCard>[];
    if (data is List) {
      for (final raw in data) {
        if (raw is Map<String, dynamic>) {
          final card = VideoCard.fromItemJson(raw);
          if (card != null) out.add(card);
        }
      }
    }
    return out;
  }

  static Future<PlayURL> playUrl({
    required String bvid,
    required int cid,
    int qn = 80,
    int fnval = 4048,
    String? platform,
  }) async {
    final query = <String, String>{
      'bvid': bvid,
      'cid': '$cid',
      'qn': '$qn',
      'fnval': '$fnval',
      'fnver': '0',
      'fourk': '1',
      'gaia_source': 'pre-load',
      'isGaiaAvoided': 'true',
      'web_location': '1315873',
      ...dmImgParams(),
    };
    if (platform != null) {
      query['platform'] = platform;
      query['high_quality'] = '1';
    }
    final data = await BiliHttp.shared.getPlayUrlData(
      '/x/player/wbi/playurl',
      query: query,
    );
    if (data is! Map<String, dynamic>) throw APIError.emptyData;
    return PlayURL.fromJson(data);
  }

  static Future<SearchPage<VideoCard>> searchVideos({
    required String keyword,
    int page = 1,
    String order = 'totalrank',
    int duration = 0,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/wbi/search/type',
      signWbi: true,
      query: {
        'search_type': 'video',
        'keyword': keyword,
        'page': '$page',
        'page_size': '20',
        'order': order,
        'duration': '$duration',
        'tids': '0',
        'platform': 'pc',
        'web_location': '1430654',
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final result = map['result'];
    final out = <VideoCard>[];
    if (result is List) {
      for (final raw in result) {
        if (raw is Map<String, dynamic>) {
          final card = VideoCard.fromSearchJson(raw);
          if (card != null) out.add(card);
        }
      }
    }
    final cur = Formatters.flexibleInt(map['page']);
    final numPages = Formatters.flexibleInt(map['numPages']);
    return SearchPage(
      items: out,
      page: cur > 0 ? cur : page,
      hasMore: (cur > 0 ? cur : page) < numPages,
    );
  }

  static Future<SearchPage<FollowingUser>> searchUsers({
    required String keyword,
    int page = 1,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/wbi/search/type',
      signWbi: true,
      query: {
        'search_type': 'bili_user',
        'keyword': keyword,
        'page': '$page',
        'page_size': '20',
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final result = map['result'];
    final out = <FollowingUser>[];
    if (result is List) {
      for (final raw in result) {
        if (raw is Map<String, dynamic>) {
          out.add(FollowingUser.fromJson(raw));
        }
      }
    }
    final cur = Formatters.flexibleInt(map['page']);
    final numPages = Formatters.flexibleInt(map['numPages']);
    return SearchPage(
      items: out,
      page: cur > 0 ? cur : page,
      hasMore: (cur > 0 ? cur : page) < numPages,
    );
  }

  static Future<SearchPage<LiveRoomCard>> searchLive({
    required String keyword,
    int page = 1,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/wbi/search/type',
      signWbi: true,
      query: {
        'search_type': 'live_room',
        'keyword': keyword,
        'page': '$page',
        'page_size': '20',
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final result = map['result'];
    final out = <LiveRoomCard>[];
    if (result is List) {
      for (final raw in result) {
        if (raw is Map<String, dynamic>) {
          out.add(LiveRoomCard.fromJson(raw));
        }
      }
    }
    final cur = Formatters.flexibleInt(map['page']);
    final numPages = Formatters.flexibleInt(map['numPages']);
    return SearchPage(
      items: out,
      page: cur > 0 ? cur : page,
      hasMore: (cur > 0 ? cur : page) < numPages,
    );
  }

  static Future<SearchPage<BangumiCard>> searchBangumi({
    required String keyword,
    bool isFilm = false,
    int page = 1,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/wbi/search/type',
      signWbi: true,
      query: {
        'search_type': isFilm ? 'media_ft' : 'media_bangumi',
        'keyword': keyword,
        'page': '$page',
        'page_size': '20',
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final result = map['result'];
    final out = <BangumiCard>[];
    if (result is List) {
      for (final raw in result) {
        if (raw is Map<String, dynamic>) {
          out.add(BangumiCard.fromJson(raw));
        }
      }
    }
    final cur = Formatters.flexibleInt(map['page']);
    final numPages = Formatters.flexibleInt(map['numPages']);
    return SearchPage(
      items: out,
      page: cur > 0 ? cur : page,
      hasMore: (cur > 0 ? cur : page) < numPages,
    );
  }

  static Future<List<HotSearchItem>> hotSearch() async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/search/square',
      query: {'limit': '10'},
    );
    final trending =
        data is Map<String, dynamic> ? data['trending'] : null;
    final list =
        trending is Map<String, dynamic> ? trending['list'] : null;
    final seen = <String>{};
    final out = <HotSearchItem>[];
    if (list is List) {
      for (final raw in list) {
        if (raw is Map<String, dynamic>) {
          final kw = (raw['keyword'] ?? '').toString().trim();
          if (kw.isEmpty || !seen.add(kw)) continue;
          out.add(HotSearchItem(
            keyword: kw,
            showName: (raw['show_name'] ?? kw).toString(),
            iconUrl: BiliUrl.secure(raw['icon']?.toString()),
          ));
        }
      }
    }
    return out;
  }

  static Future<String> searchDefaultPrompt() async {
    try {
      final data = await BiliHttp.shared.getData(
        '/x/web-interface/wbi/search/default',
        signWbi: true,
      );
      if (data is Map<String, dynamic>) {
        final s = (data['show_name'] ?? '').toString().trim();
        if (s.isNotEmpty) return s;
      }
    } catch (_) {}
    return '搜索视频、UP主、番剧、直播或粘贴链接';
  }

  static Future<List<String>> searchSuggestions(String term) async {
    final trimmed = term.trim();
    if (trimmed.isEmpty) return const [];
    try {
      final raw = await BiliHttp.shared.getRawJson(
        'https://s.search.bilibili.com/main/suggest?term=${Uri.encodeQueryComponent(trimmed)}',
        sendCookie: false,
      );
      if (raw is Map<String, dynamic>) {
        final result = raw['result'];
        if (result is Map<String, dynamic> && result['tag'] is List) {
          return (result['tag'] as List)
              .whereType<Map<String, dynamic>>()
              .map((e) => (e['value'] ?? '').toString())
              .where((s) => s.isNotEmpty)
              .toList();
        }
      }
    } catch (_) {}
    return const [];
  }
}
