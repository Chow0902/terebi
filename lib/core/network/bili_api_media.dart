import '../models/media_models.dart';
import '../models/video_models.dart';
import '../storage/settings_store.dart';
import '../utils/bili_url.dart';
import '../utils/formatters.dart';
import 'bili_http.dart';
import 'live_web_id.dart';

class BiliApiMedia {
  BiliApiMedia._();

  // ---- Bangumi / PGC ----

  static Future<Map<String, dynamic>> bangumiIndex({
    int seasonType = 1,
    int order = 3,
    int page = 1,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/pgc/season/index/result',
      query: {
        'season_type': '$seasonType',
        'type': '1',
        'page': '$page',
        'pagesize': '20',
        'order': '$order',
        'sort': '0',
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final list = map['list'] is List ? map['list'] as List : const [];
    return {
      'items': list
          .whereType<Map<String, dynamic>>()
          .map(BangumiCard.fromJson)
          .toList(),
      'hasMore': Formatters.flexibleInt(map['has_next']) != 0,
    };
  }

  static Future<List<BangumiTimelineDay>> bangumiTimeline() async {
    final data = await BiliHttp.shared.getData(
      '/pgc/web/timeline',
      query: {'types': '1', 'before': '2', 'after': '6'},
    );
    if (data is! List) return const [];
    final out = <BangumiTimelineDay>[];
    for (final raw in data) {
      if (raw is! Map<String, dynamic>) continue;
      final eps = <BangumiTimelineEpisode>[];
      if (raw['episodes'] is List) {
        for (final ep in raw['episodes'] as List) {
          if (ep is! Map<String, dynamic>) continue;
          eps.add(BangumiTimelineEpisode(
            seasonId: Formatters.flexibleInt(ep['season_id']),
            episodeId: Formatters.flexibleInt(ep['episode_id']),
            title: (ep['title'] ?? '').toString(),
            coverUrl: BiliUrl.image(
              (ep['square_cover'] ?? ep['cover'])?.toString(),
              thumbnailWidth: 240,
            ),
            pubIndex: (ep['pub_index'] ?? '').toString(),
            pubTime: (ep['pub_time'] ?? '').toString(),
          ));
        }
      }
      out.add(BangumiTimelineDay(
        date: (raw['date'] ?? '').toString(),
        dayOfWeek: Formatters.flexibleInt(raw['day_of_week']),
        isToday: Formatters.flexibleInt(raw['is_today']) == 1,
        episodes: eps,
      ));
    }
    return out;
  }

  static Future<BangumiDetail> bangumiDetail({int? seasonId, int? epId}) async {
    final query = <String, String>{};
    if (epId != null && epId > 0) {
      query['ep_id'] = '$epId';
    } else if (seasonId != null && seasonId > 0) {
      query['season_id'] = '$seasonId';
    }
    final data = await BiliHttp.shared.getData(
      '/pgc/view/web/season',
      query: query,
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final sid = Formatters.flexibleInt(map['season_id']);
    final rating = map['rating'] as Map<String, dynamic>? ?? const {};
    final newEp = map['new_ep'] as Map<String, dynamic>? ?? const {};

    final seasons = <BangumiSeasonRef>[];
    if (map['seasons'] is List) {
      for (final s in map['seasons'] as List) {
        if (s is Map<String, dynamic>) {
          seasons.add(BangumiSeasonRef(
            seasonId: Formatters.flexibleInt(s['season_id']),
            title: (s['season_title'] ?? '').toString(),
          ));
        }
      }
    }

    final episodes = <BangumiEpisode>[];
    if (map['episodes'] is List) {
      for (final e in map['episodes'] as List) {
        if (e is! Map<String, dynamic>) continue;
        final bvid = (e['bvid'] ?? '').toString();
        final cid = Formatters.flexibleInt(e['cid']);
        if (bvid.isEmpty && cid <= 0) continue;
        episodes.add(BangumiEpisode(
          episodeId: Formatters.flexibleInt(e['id']),
          aid: Formatters.flexibleInt(e['aid']),
          cid: cid,
          bvid: bvid,
          title: (e['title'] ?? '').toString(),
          longTitle: (e['long_title'] ?? '').toString(),
          badge: (e['badge'] ?? '').toString(),
          coverUrl: BiliUrl.image(e['cover']?.toString(), thumbnailWidth: 480),
        ));
      }
    }

    bool followed = false;
    if (BiliHttp.shared.hasLoginCookie && sid > 0) {
      try {
        final st = await BiliHttp.shared.getData(
          '/pgc/view/web/season/user/status',
          query: {'season_id': '$sid'},
        );
        followed = st is Map<String, dynamic> &&
            Formatters.flexibleInt(st['follow']) == 1;
      } catch (_) {}
    }

    return BangumiDetail(
      seasonId: sid,
      title: (map['title'] ?? '').toString(),
      coverUrl: BiliUrl.image(map['cover']?.toString(), thumbnailWidth: 640),
      evaluate: (map['evaluate'] ?? '').toString(),
      score: rating['score']?.toString(),
      scoreCount: Formatters.flexibleInt(rating['count']),
      indexShow: (newEp['desc'] ?? '').toString(),
      seasons: seasons,
      episodes: episodes,
      isFollowed: followed,
    );
  }

  static Future<void> setBangumiFollow(int seasonId, {required bool follow}) async {
    await BiliHttp.shared.postForm(
      follow ? '/pgc/web/follow/add' : '/pgc/web/follow/del',
      fields: {'season_id': '$seasonId'},
      allowEmptyData: true,
    );
  }

  static Future<SearchPage<BangumiCard>> myBangumi({
    required int mid,
    int type = 1, // 1 追番 / 2 追剧
    int page = 1,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/space/bangumi/follow/list',
      query: {'vmid': '$mid', 'type': '$type', 'pn': '$page', 'ps': '20'},
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final list = map['list'] is List ? map['list'] as List : const [];
    final total = Formatters.flexibleInt(map['total']);
    return SearchPage(
      items: list
          .whereType<Map<String, dynamic>>()
          .map(BangumiCard.fromJson)
          .toList(),
      page: page,
      hasMore: page * 20 < total && list.isNotEmpty,
    );
  }

  static Future<PlayURL> pgcPlayUrl({
    required int epId,
    required int cid,
    int qn = 80,
    int fnval = 4048,
  }) async {
    final query = {
      'ep_id': '$epId',
      'cid': '$cid',
      'qn': '$qn',
      'fnval': '$fnval',
      'fnver': '0',
      'fourk': '1',
      'support_multi_audio': 'true',
      'drm_tech_type': '2',
    };
    try {
      final data = await BiliHttp.shared.getData(
        '/pgc/player/web/v2/playurl',
        query: query,
      );
      if (data is Map<String, dynamic> && data['video_info'] is Map<String, dynamic>) {
        return PlayURL.fromJson(data['video_info'] as Map<String, dynamic>);
      }
    } catch (_) {}
    final data = await BiliHttp.shared.getData(
      '/pgc/player/web/playurl',
      query: query,
    );
    if (data is Map<String, dynamic>) return PlayURL.fromJson(data);
    throw APIError.emptyData;
  }

  // ---- Live ----

  static Future<List<LiveAreaGroup>> liveAreas() async {
    try {
      final data = await BiliHttp.shared.getData(
        '/xlive/web-interface/v1/index/getWebAreaList',
        base: BiliHttp.liveBase,
        query: {'source_id': '2'},
        headers: {'Referer': 'https://live.bilibili.com/'},
      );
      final list = data is List
          ? data
          : (data is Map<String, dynamic> ? data['data'] : null);
      if (list is! List) return const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map((e) => LiveAreaGroup(
                id: Formatters.flexibleInt(e['id']),
                name: (e['name'] ?? '').toString(),
              ))
          .where((e) => e.id > 0 && e.name.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<SearchPage<LiveRoomCard>> liveRooms({
    int parentAreaId = 0,
    int page = 1,
  }) async {
    final headers = {'Referer': 'https://live.bilibili.com/'};
    if (parentAreaId == 0) {
      final data = await BiliHttp.shared.getData(
        '/xlive/web-interface/v1/index/getListV2',
        base: BiliHttp.liveBase,
        query: {'platform': 'web', 'page': '$page', 'web_location': '444.7'},
        headers: headers,
      );
      final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
      final list = map['list'] is List ? map['list'] as List : const [];
      return SearchPage(
        items: list
            .whereType<Map<String, dynamic>>()
            .map(LiveRoomCard.fromJson)
            .toList(),
        page: page,
        hasMore: Formatters.flexibleInt(map['has_more']) == 1,
      );
    }

    for (var attempt = 0; attempt < 2; attempt++) {
      final webId = await LiveWebId.shared.get() ?? '';
      try {
        final data = await BiliHttp.shared.getData(
          '/xlive/web-interface/v1/second/getList',
          base: BiliHttp.liveBase,
          signWbi: true,
          query: {
            'platform': 'web',
            'parent_area_id': '$parentAreaId',
            'area_id': '0',
            'sort_type': 'online',
            'page': '$page',
            'vajra_business_key': '',
            'web_location': '444.253',
            if (webId.isNotEmpty) 'w_webid': webId,
          },
          headers: headers,
        );
        final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
        final list = map['list'] is List ? map['list'] as List : const [];
        return SearchPage(
          items: list
              .whereType<Map<String, dynamic>>()
              .map(LiveRoomCard.fromJson)
              .toList(),
          page: page,
          hasMore: Formatters.flexibleInt(map['has_more']) == 1,
        );
      } on APIError catch (e) {
        if (e.code == -352 && attempt == 0) {
          LiveWebId.shared.invalidate(webId);
          continue;
        }
        rethrow;
      }
    }
    return SearchPage(items: const [], page: page, hasMore: false);
  }

  static Future<List<LiveRoomCard>> followingLive() async {
    if (!BiliHttp.shared.hasLoginCookie) return const [];
    try {
      final data = await BiliHttp.shared.getData(
        '/xlive/web-ucenter/v1/xfetter/GetWebList',
        base: BiliHttp.liveBase,
        query: {'page': '1', 'page_size': '20'},
        headers: {'Referer': 'https://live.bilibili.com/'},
      );
      final list = data is Map<String, dynamic> ? data['list'] : null;
      if (list is! List) return const [];
      return list
          .whereType<Map<String, dynamic>>()
          .where((e) => Formatters.flexibleInt(e['live_status']) == 1)
          .map(LiveRoomCard.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<LiveRoomDetail> liveRoomInfo(int roomId) async {
    final data = await BiliHttp.shared.getData(
      '/xlive/web-room/v1/index/getInfoByRoom',
      base: BiliHttp.liveBase,
      query: {'room_id': '$roomId'},
      headers: {'Referer': 'https://live.bilibili.com/'},
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final room = map['room_info'] as Map<String, dynamic>? ?? const {};
    final anchor =
        (map['anchor_info'] as Map<String, dynamic>?)?['base_info'] as Map<String, dynamic>? ??
            const {};
    return LiveRoomDetail(
      roomId: Formatters.flexibleInt(room['room_id']) > 0
          ? Formatters.flexibleInt(room['room_id'])
          : roomId,
      uid: Formatters.flexibleInt(room['uid']),
      title: (room['title'] ?? '').toString(),
      anchorName: (anchor['uname'] ?? '').toString(),
      anchorFace: BiliUrl.image(anchor['face']?.toString(), thumbnailWidth: 160),
      areaName: (room['area_name'] ?? '').toString(),
      online: Formatters.flexibleInt(room['online']),
      liveStatus: Formatters.flexibleInt(room['live_status']),
      coverUrl: BiliUrl.image(room['cover']?.toString(), thumbnailWidth: 640),
    );
  }

  static Future<LiveStreamResult> livePlayInfo(int roomId,
      {int qn = 10000}) async {
    final data = await BiliHttp.shared.getData(
      '/xlive/web-room/v2/index/getRoomPlayInfo',
      base: BiliHttp.liveBase,
      query: {
        'room_id': '$roomId',
        'no_playurl': '0',
        'mask': '0',
        'qn': '$qn',
        'platform': 'web',
        'protocol': '0,1',
        'format': '0,1,2',
        'codec': '0,1',
        'panorama': '1',
      },
      headers: {'Referer': 'https://live.bilibili.com/'},
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final playurlInfo = map['playurl_info'] as Map<String, dynamic>? ?? const {};
    final playurl = playurlInfo['playurl'] as Map<String, dynamic>? ?? const {};

    final descMap = <int, String>{};
    if (playurl['g_qn_desc'] is List) {
      for (final g in playurl['g_qn_desc'] as List) {
        if (g is Map<String, dynamic>) {
          descMap[Formatters.flexibleInt(g['qn'])] =
              (g['desc'] ?? '').toString();
        }
      }
    }

    final urls = <String>[];
    int currentQn = qn;
    final qualities = <LiveQualityOption>[];

    final streams = playurl['stream'];
    if (streams is List) {
      for (final st in streams) {
        if (st is! Map<String, dynamic>) continue;
        if (st['protocol_name'] != 'http_hls') continue;
        final formats = List<Map<String, dynamic>>.from(
          (st['format'] as List? ?? const []).whereType<Map<String, dynamic>>(),
        );
        formats.sort((a, b) {
          int rank(String f) => f == 'fmp4' ? 0 : (f == 'ts' ? 1 : 2);
          return rank((a['format_name'] ?? '').toString())
              .compareTo(rank((b['format_name'] ?? '').toString()));
        });
        for (final fmt in formats) {
          final codecs = List<Map<String, dynamic>>.from(
            (fmt['codec'] as List? ?? const []).whereType<Map<String, dynamic>>(),
          );
          codecs.sort((a, b) {
            int rank(String c) => c == 'avc' ? 0 : (c == 'hevc' ? 1 : 2);
            return rank((a['codec_name'] ?? '').toString())
                .compareTo(rank((b['codec_name'] ?? '').toString()));
          });
          for (final codec in codecs) {
            final baseUrl = (codec['base_url'] ?? '').toString();
            final urlInfo = codec['url_info'];
            if (urlInfo is List) {
              for (final ui in urlInfo) {
                if (ui is Map<String, dynamic>) {
                  final candidate =
                      '${ui['host'] ?? ''}$baseUrl${ui['extra'] ?? ''}';
                  if (candidate.startsWith('http') && !urls.contains(candidate)) {
                    urls.add(candidate);
                  }
                }
              }
            }
            if (urls.isNotEmpty && qualities.isEmpty) {
              currentQn = Formatters.flexibleInt(codec['current_qn']);
              if (codec['accept_qn'] is List) {
                for (final aq in codec['accept_qn'] as List) {
                  final q = Formatters.flexibleInt(aq);
                  qualities.add(LiveQualityOption(
                    qn: q,
                    desc: descMap[q] ?? '$q',
                  ));
                }
              }
            }
          }
        }
      }
    }

    return LiveStreamResult(
      currentQn: currentQn,
      qualities: qualities,
      candidateUrls: urls,
    );
  }

  static Future<LiveDanmakuAuth> liveDanmuInfo(int roomId) async {
    try {
      final data = await BiliHttp.shared.getData(
        '/xlive/web-room/v1/index/getDanmuInfo',
        base: BiliHttp.liveBase,
        signWbi: true,
        query: {'id': '$roomId', 'type': '0'},
        headers: {'Referer': 'https://live.bilibili.com/'},
      );
      final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
      final hosts = <LiveDanmakuHost>[];
      if (map['host_list'] is List) {
        for (final h in map['host_list'] as List) {
          if (h is Map<String, dynamic>) {
            final host = (h['host'] ?? '').toString();
            final port = Formatters.flexibleInt(h['wss_port']);
            if (host.isNotEmpty) {
              hosts.add(LiveDanmakuHost(
                host: host,
                wssPort: port > 0 ? port : 443,
              ));
            }
          }
        }
      }
      if (hosts.isEmpty) {
        hosts.add(const LiveDanmakuHost(
          host: 'broadcastlv.chat.bilibili.com',
          wssPort: 443,
        ));
      }
      return LiveDanmakuAuth(
        token: (map['token'] ?? '').toString(),
        hosts: hosts,
      );
    } catch (_) {
      return const LiveDanmakuAuth(
        token: '',
        hosts: [
          LiveDanmakuHost(host: 'broadcastlv.chat.bilibili.com', wssPort: 443),
        ],
      );
    }
  }

  static Future<List<LiveChatMessage>> liveChatHistory(int roomId) async {
    try {
      final data = await BiliHttp.shared.getData(
        '/xlive/web-room/v1/dM/gethistory',
        base: BiliHttp.liveBase,
        query: {'roomid': '$roomId'},
        headers: {'Referer': 'https://live.bilibili.com/'},
      );
      final room = data is Map<String, dynamic> ? data['room'] : null;
      if (room is! List) return const [];
      return room.whereType<Map<String, dynamic>>().map((raw) {
        return LiveChatMessage(
          id: '${raw['timeline'] ?? ''}_${raw['nickname'] ?? ''}_${raw['text'] ?? ''}',
          user: (raw['nickname'] ?? '').toString(),
          text: (raw['text'] ?? '').toString(),
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> sendLiveDanmaku({
    required int roomId,
    required String msg,
  }) async {
    await BiliHttp.shared.postForm(
      '/msg/send',
      base: BiliHttp.liveBase,
      fields: {
        'bubble': '0',
        'msg': msg,
        'color': '16777215',
        'mode': '1',
        'fontsize': '25',
        'rnd': '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
        'roomid': '$roomId',
      },
      headers: {'Referer': 'https://live.bilibili.com/'},
      allowEmptyData: true,
    );
  }

  static Future<void> likeLiveRoom({
    required int roomId,
    required int anchorId,
  }) async {
    try {
      await BiliHttp.shared.postForm(
        '/xlive/app-ucenter/v1/like_info_v3/like/likeReportV3',
        base: BiliHttp.liveBase,
        fields: {
          'click_time': '1',
          'room_id': '$roomId',
          'uid': '${BiliHttp.shared.currentUid}',
          'anchor_id': '$anchorId',
        },
        headers: {'Referer': 'https://live.bilibili.com/'},
        allowEmptyData: true,
      );
    } catch (_) {}
  }

  // ---- Video Danmaku & Player Extras ----

  static Future<List<int>> danmakuSegmentBytes({
    required int aid,
    required int cid,
    required int segmentIndex,
  }) {
    final url =
        '${BiliHttp.apiBase}/x/v2/dm/web/seg.so?type=1&oid=$cid&pid=$aid&segment_index=$segmentIndex';
    return BiliHttp.shared.getBytes(url);
  }

  static Future<void> postDanmaku({
    required String bvid,
    required int cid,
    required String msg,
    required int progressMs,
    int mode = 1,
    int color = 0xFFFFFF,
    int fontSize = 25,
  }) async {
    await BiliHttp.shared.postForm(
      '/x/v2/dm/post',
      fields: {
        'type': '1',
        'oid': '$cid',
        'bvid': bvid,
        'msg': msg,
        'progress': '${progressMs < 0 ? 0 : progressMs}',
        'mode': '$mode',
        'color': '$color',
        'fontsize': '$fontSize',
        'pool': '0',
        'rnd': '${DateTime.now().microsecondsSinceEpoch}',
      },
      allowEmptyData: true,
    );
  }

  static Future<void> likeDanmaku({
    required int cid,
    required int dmid,
    required bool like,
  }) async {
    await BiliHttp.shared.postForm(
      '/x/v2/dm/thumbup/add',
      fields: {
        'oid': '$cid',
        'dmid': '$dmid',
        'op': like ? '1' : '2',
        'platform': 'web',
      },
      allowEmptyData: true,
    );
  }

  static Future<PlayerExtras> playerExtras({
    required String bvid,
    required int cid,
  }) async {
    try {
      final data = await BiliHttp.shared.getData(
        '/x/player/wbi/v2',
        signWbi: true,
        query: {'bvid': bvid, 'cid': '$cid'},
      );
      final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
      final subs = <SubtitleTrack>[];
      final rawSubs = (map['subtitle'] as Map<String, dynamic>?)?['subtitles'];
      if (rawSubs is List) {
        for (final s in rawSubs) {
          if (s is! Map<String, dynamic>) continue;
          final url = BiliUrl.secure(s['subtitle_url']?.toString());
          if (url == null || url.isEmpty) continue;
          subs.add(SubtitleTrack(
            id: Formatters.flexibleInt(s['id']),
            lan: (s['lan'] ?? '').toString(),
            lanDoc: (s['lan_doc'] ?? s['lan'] ?? '字幕').toString(),
            url: url,
          ));
        }
      }
      final vps = <ViewPoint>[];
      final rawVps = map['view_points'];
      if (rawVps is List) {
        for (final v in rawVps) {
          if (v is! Map<String, dynamic>) continue;
          vps.add(ViewPoint(
            from: (v['from'] is num) ? (v['from'] as num).toDouble() : 0,
            to: (v['to'] is num) ? (v['to'] as num).toDouble() : 0,
            content: (v['content'] ?? '').toString(),
            imgUrl: BiliUrl.image(v['imgUrl']?.toString(), thumbnailWidth: 320),
          ));
        }
      }
      return PlayerExtras(
        subtitles: subs,
        viewPoints: vps,
        lastPlayTimeSec: Formatters.flexibleInt(map['last_play_time']) ~/ 1000,
        lastPlayCid: Formatters.flexibleInt(map['last_play_cid']),
      );
    } catch (_) {
      return const PlayerExtras();
    }
  }

  static Future<List<SubtitleCue>> subtitleCues(String url) async {
    try {
      final raw = await BiliHttp.shared.getRawJson(url, sendCookie: false);
      final body = raw is Map<String, dynamic> ? raw['body'] : null;
      if (body is! List) return const [];
      return body.whereType<Map<String, dynamic>>().map((e) {
        return SubtitleCue(
          from: (e['from'] is num) ? (e['from'] as num).toDouble() : 0,
          to: (e['to'] is num) ? (e['to'] as num).toDouble() : 0,
          content: (e['content'] ?? '').toString(),
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<String?> onlineCount({
    required String bvid,
    required int cid,
  }) async {
    try {
      final data = await BiliHttp.shared.getData(
        '/x/player/online/total',
        query: {'bvid': bvid, 'cid': '$cid'},
      );
      if (data is Map<String, dynamic>) {
        final t = (data['total'] ?? '').toString();
        return t.isNotEmpty ? t : null;
      }
    } catch (_) {}
    return null;
  }

  static Future<AISummary?> aiSummary({
    required String bvid,
    required int cid,
    required int upMid,
  }) async {
    try {
      final data = await BiliHttp.shared.getData(
        '/x/web-interface/wbi/view/conclusion/get',
        signWbi: true,
        query: {'bvid': bvid, 'cid': '$cid', 'up_mid': '$upMid'},
      );
      if (data is! Map<String, dynamic>) return null;
      if (Formatters.flexibleInt(data['code']) != 0) return null;
      final mr = data['model_result'] as Map<String, dynamic>?;
      if (mr == null) return null;
      final summary = (mr['summary'] ?? '').toString().trim();
      final outlines = <AISummaryOutline>[];
      if (mr['outline'] is List) {
        for (final o in mr['outline'] as List) {
          if (o is! Map<String, dynamic>) continue;
          final parts = <AISummaryPart>[];
          if (o['part_outline'] is List) {
            for (final p in o['part_outline'] as List) {
              if (p is Map<String, dynamic>) {
                parts.add(AISummaryPart(
                  timestamp: Formatters.flexibleInt(p['timestamp']),
                  content: (p['content'] ?? '').toString(),
                ));
              }
            }
          }
          outlines.add(AISummaryOutline(
            title: (o['title'] ?? '').toString(),
            timestamp: Formatters.flexibleInt(o['timestamp']),
            parts: parts,
          ));
        }
      }
      if (summary.isEmpty && outlines.isEmpty) return null;
      return AISummary(summary: summary, outlines: outlines);
    } catch (_) {
      return null;
    }
  }

  static Future<List<double>> highEnergyCurve(int cid) async {
    try {
      final raw = await BiliHttp.shared.getRawJson(
        'https://bvc.bilivideo.com/pbp/data?cid=$cid',
        sendCookie: false,
        timeout: const Duration(seconds: 6),
      );
      final events =
          raw is Map<String, dynamic> ? raw['events'] as Map<String, dynamic>? : null;
      final arr = events?['default'];
      if (arr is! List || arr.isEmpty) return const [];
      final vals = arr
          .map((e) => (e is num) ? e.toDouble() : 0.0)
          .toList();
      final maxPts = 100;
      final sampled = <double>[];
      if (vals.length <= maxPts) {
        sampled.addAll(vals);
      } else {
        final step = vals.length / maxPts;
        for (var i = 0; i < maxPts; i++) {
          sampled.add(vals[(i * step).floor().clamp(0, vals.length - 1)]);
        }
      }
      var minV = sampled.first;
      var maxV = sampled.first;
      for (final v in sampled) {
        if (v < minV) minV = v;
        if (v > maxV) maxV = v;
      }
      if (maxV - minV < 1e-6) {
        return List<double>.filled(sampled.length, 0.2);
      }
      return sampled.map((v) => ((v - minV) / (maxV - minV)).clamp(0.0, 1.0)).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<SponsorSegment>> sponsorSegments(String bvid) async {
    if (!SettingsStore.shared.allowsSponsorBlockLookup) return const [];
    try {
      final raw = await BiliHttp.shared.getRawJson(
        'https://bsbsb.top/api/skipSegments?videoID=$bvid',
        sendCookie: false,
        timeout: const Duration(seconds: 5),
      );
      if (raw is! List) return const [];
      final out = <SponsorSegment>[];
      for (final item in raw) {
        if (item is! Map<String, dynamic>) continue;
        final seg = item['segment'];
        if (seg is List && seg.length >= 2) {
          final start = (seg[0] is num) ? (seg[0] as num).toDouble() : 0.0;
          final end = (seg[1] is num) ? (seg[1] as num).toDouble() : 0.0;
          if (end > start + 1.0) {
            out.add(SponsorSegment(
              id: (item['UUID'] ?? '${start}_$end').toString(),
              start: start,
              end: end,
              category: (item['category'] ?? 'sponsor').toString(),
            ));
          }
        }
      }
      out.sort((a, b) => a.start.compareTo(b.start));
      return out;
    } catch (_) {
      return const [];
    }
  }
}
