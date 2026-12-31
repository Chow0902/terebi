import 'dart:convert';
import 'dart:math';
import '../models/social_models.dart';
import '../models/video_models.dart';
import '../utils/bili_url.dart';
import '../utils/formatters.dart';
import 'bili_http.dart';

class VideoRelation {
  const VideoRelation({
    this.favorite = false,
    this.like = false,
    this.coin = 0,
  });

  final bool favorite;
  final bool like;
  final int coin;
}

class BiliApiInteractions {
  BiliApiInteractions._();

  static Future<VideoRelation> videoRelation({
    required String bvid,
    required int aid,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/archive/relation',
      query: {'aid': '$aid', 'bvid': bvid},
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    return VideoRelation(
      favorite: map['favorite'] == true,
      like: map['like'] == true,
      coin: Formatters.flexibleInt(map['coin']),
    );
  }

  static Future<void> setLike(String bvid, {required bool like}) async {
    await BiliHttp.shared.postForm(
      '/x/web-interface/archive/like',
      fields: {'bvid': bvid, 'like': like ? '1' : '2'},
      allowEmptyData: true,
    );
  }

  static Future<void> addCoins(String bvid, {int multiply = 1}) async {
    await BiliHttp.shared.postForm(
      '/x/web-interface/coin/add',
      fields: {'bvid': bvid, 'multiply': '$multiply', 'select_like': '0'},
      allowEmptyData: true,
    );
  }

  static Future<Map<String, bool>> triple(String bvid) async {
    final data = await BiliHttp.shared.postForm(
      '/x/web-interface/archive/like/triple',
      fields: {'bvid': bvid},
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    return {
      'like': map['like'] == true,
      'coin': map['coin'] == true,
      'fav': map['fav'] == true,
    };
  }

  static Future<void> reportShare(String bvid) async {
    try {
      await BiliHttp.shared.postForm(
        '/x/web-interface/share/add',
        fields: {'bvid': bvid},
        allowEmptyData: true,
      );
    } catch (_) {}
  }

  static Future<bool> isFollowing(int mid) async {
    try {
      final data = await BiliHttp.shared.getData(
        '/x/relation',
        query: {'fid': '$mid'},
      );
      final attr = data is Map<String, dynamic>
          ? Formatters.flexibleInt(data['attribute'])
          : 0;
      return attr == 2 || attr == 6;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setFollowing(int mid, {required bool follow}) async {
    await BiliHttp.shared.postForm(
      '/x/relation/modify',
      fields: {'fid': '$mid', 'act': follow ? '1' : '2', 're_src': '11'},
      allowEmptyData: true,
    );
  }

  static Future<void> setBlocked(int mid, {required bool blocked}) async {
    await BiliHttp.shared.postForm(
      '/x/relation/modify',
      fields: {'fid': '$mid', 'act': blocked ? '5' : '6', 're_src': '11'},
      allowEmptyData: true,
    );
  }

  static Future<List<FollowingUser>> followings({
    required int mid,
    int page = 1,
    int pageSize = 20,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/relation/followings',
      query: {
        'vmid': '$mid',
        'pn': '$page',
        'ps': '$pageSize',
        'order': 'desc',
        'order_type': 'attention',
      },
    );
    final list = data is Map<String, dynamic> ? data['list'] : null;
    if (list is! List) return const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(FollowingUser.fromJson)
        .toList();
  }

  static Future<List<FollowingUser>> followers({
    required int mid,
    int page = 1,
    int pageSize = 20,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/relation/followers',
      query: {
        'vmid': '$mid',
        'pn': '$page',
        'ps': '${pageSize.clamp(1, 50)}',
        'order': 'desc',
      },
    );
    final list = data is Map<String, dynamic> ? data['list'] : null;
    if (list is! List) return const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(FollowingUser.fromJson)
        .toList();
  }

  static Future<List<FollowingUser>> blacklist({int page = 1}) async {
    final data = await BiliHttp.shared.getData(
      '/x/relation/blacks',
      query: {'pn': '$page', 'ps': '50', 're_version': '0'},
    );
    final list = data is Map<String, dynamic> ? data['list'] : null;
    if (list is! List) return const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(FollowingUser.fromJson)
        .toList();
  }

  // ---- Favorites ----

  static Future<List<FavoriteFolder>> favoriteFolders({
    required int mid,
    int? aid,
  }) async {
    final query = <String, String>{'up_mid': '$mid'};
    if (aid != null && aid > 0) {
      query['rid'] = '$aid';
      query['type'] = '2';
    }
    final data = await BiliHttp.shared.getData(
      '/x/v3/fav/folder/created/list-all',
      query: query,
    );
    final list = data is Map<String, dynamic> ? data['list'] : null;
    if (list is! List) return const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(FavoriteFolder.fromJson)
        .toList();
  }

  static Future<SearchPage<FavoriteFolder>> collectedFolders({
    required int mid,
    int page = 1,
    int pageSize = 20,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/v3/fav/folder/collected/list',
      query: {
        'up_mid': '$mid',
        'pn': '$page',
        'ps': '$pageSize',
        'platform': 'web',
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final list = map['list'] is List ? map['list'] as List : const [];
    return SearchPage(
      items: list
          .whereType<Map<String, dynamic>>()
          .map(FavoriteFolder.fromJson)
          .toList(),
      page: page,
      hasMore: map['has_more'] == true,
    );
  }

  static Future<SearchPage<VideoCard>> favoriteMedias({
    required int mediaId,
    bool isSeason = false,
    int page = 1,
    int pageSize = 20,
    String keyword = '',
  }) async {
    final data = isSeason
        ? await BiliHttp.shared.getData(
            '/x/v3/fav/season/list',
            query: {'season_id': '$mediaId', 'pn': '$page', 'ps': '$pageSize'},
          )
        : await BiliHttp.shared.getData(
            '/x/v3/fav/resource/list',
            query: {
              'media_id': '$mediaId',
              'pn': '$page',
              'ps': '$pageSize',
              'keyword': keyword,
              'order': 'mtime',
              'type': '0',
              'tid': '0',
              'platform': 'web',
            },
          );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final medias = map['medias'];
    final out = <VideoCard>[];
    if (medias is List) {
      for (final raw in medias) {
        if (raw is Map<String, dynamic>) {
          final card = VideoCard.fromFavoriteJson(raw);
          if (card != null) out.add(card);
        }
      }
    }
    return SearchPage(
      items: out,
      page: page,
      hasMore: map['has_more'] == true,
    );
  }

  static Future<void> dealFavorite({
    required int aid,
    List<int> addIds = const [],
    List<int> delIds = const [],
  }) async {
    await BiliHttp.shared.postForm(
      '/x/v3/fav/resource/deal',
      fields: {
        'rid': '$aid',
        'type': '2',
        'add_media_ids': addIds.join(','),
        'del_media_ids': delIds.join(','),
      },
      allowEmptyData: true,
    );
  }

  static Future<void> createFavoriteFolder(String title,
      {bool isPrivate = false}) async {
    await BiliHttp.shared.postForm(
      '/x/v3/fav/folder/add',
      fields: {'title': title, 'privacy': isPrivate ? '1' : '0'},
      allowEmptyData: true,
    );
  }

  static Future<void> renameFavoriteFolder(
    int mediaId,
    String title, {
    bool isPrivate = false,
  }) async {
    await BiliHttp.shared.postForm(
      '/x/v3/fav/folder/edit',
      fields: {
        'media_id': '$mediaId',
        'title': title,
        'privacy': isPrivate ? '1' : '0',
      },
      allowEmptyData: true,
    );
  }

  static Future<void> deleteFavoriteFolder(int mediaId) async {
    await BiliHttp.shared.postForm(
      '/x/v3/fav/folder/del',
      fields: {'media_ids': '$mediaId'},
      allowEmptyData: true,
    );
  }

  static Future<void> batchDeleteFavorites(int mediaId, List<int> aids) async {
    await BiliHttp.shared.postForm(
      '/x/v3/fav/resource/batch-del',
      fields: {
        'media_id': '$mediaId',
        'resources': aids.map((id) => '$id:2').join(','),
        'platform': 'web',
      },
      allowEmptyData: true,
    );
  }

  // ---- Watch Later ----

  static Future<SearchPage<WatchLaterItem>> watchLater({
    int page = 1,
    int pageSize = 20,
    int viewed = 0, // 0 all/watched, 2 unwatched/inProgress
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/v2/history/toview/web',
      signWbi: true,
      query: {
        'pn': '$page',
        'ps': '${pageSize.clamp(1, 100)}',
        'viewed': '$viewed',
        'key': '',
        'asc': 'false',
        'need_split': '1',
        'web_location': '333.881',
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final list = map['list'];
    final out = <WatchLaterItem>[];
    if (list is List) {
      for (final raw in list) {
        if (raw is Map<String, dynamic>) {
          final card = VideoCard.fromItemJson(raw);
          if (card != null) {
            out.add(WatchLaterItem(
              card: card,
              progress: Formatters.flexibleInt(raw['progress']),
              addAt: Formatters.flexibleInt(raw['add_at']),
            ));
          }
        }
      }
    }
    return SearchPage(items: out, page: page, hasMore: out.isNotEmpty && list is List && list.length >= pageSize);
  }

  static Future<void> addWatchLater(String bvid) async {
    await BiliHttp.shared.postForm(
      '/x/v2/history/toview/add',
      fields: {'bvid': bvid},
      allowEmptyData: true,
    );
  }

  static Future<void> removeWatchLater(int aid) async {
    await BiliHttp.shared.postForm(
      '/x/v2/history/toview/del',
      fields: {'aid': '$aid'},
      allowEmptyData: true,
    );
  }

  static Future<void> removeViewedWatchLater() async {
    await BiliHttp.shared.postForm(
      '/x/v2/history/toview/del',
      fields: {'viewed': 'true'},
      allowEmptyData: true,
    );
  }

  static Future<void> clearWatchLater() async {
    await BiliHttp.shared.postForm('/x/v2/history/toview/clear',
        allowEmptyData: true);
  }

  // ---- History ----

  static Future<Map<String, dynamic>> cloudHistory({
    int max = 0,
    int viewAt = 0,
    int pageSize = 20,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/web-interface/history/cursor',
      query: {
        'max': '$max',
        'view_at': '$viewAt',
        'ps': '$pageSize',
        'type': 'archive',
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final cursor = map['cursor'] as Map<String, dynamic>? ?? const {};
    final list = map['list'] is List ? map['list'] as List : const [];
    final entries = <HistoryEntry>[];
    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final hist = raw['history'] as Map<String, dynamic>? ?? const {};
      final bvid = (hist['bvid'] ?? '').toString();
      if (bvid.isEmpty) continue;
      final business = (hist['business'] ?? 'archive').toString();
      final kid = Formatters.flexibleInt(raw['kid']);
      entries.add(HistoryEntry(
        bvid: bvid,
        aid: Formatters.flexibleIntOrNull(hist['oid']),
        cid: Formatters.flexibleIntOrNull(hist['cid']),
        title: (raw['title'] ?? '').toString(),
        coverUrl: BiliUrl.image(raw['cover']?.toString(), thumbnailWidth: 640),
        ownerName: (raw['author_name'] ?? '').toString(),
        ownerMid: Formatters.flexibleIntOrNull(raw['author_mid']),
        duration: Formatters.flexibleInt(raw['duration']),
        progress: Formatters.flexibleInt(raw['progress']),
        updatedAt: Formatters.flexibleInt(raw['view_at']),
        deleteKid: kid > 0 ? '${business}_$kid' : null,
      ));
    }
    return {
      'entries': entries,
      'max': Formatters.flexibleInt(cursor['max']),
      'viewAt': Formatters.flexibleInt(cursor['view_at']),
      'hasMore': Formatters.flexibleInt(cursor['max']) > 0 && entries.isNotEmpty,
    };
  }

  static Future<void> reportHistory({
    required int aid,
    required int cid,
    required int progress,
  }) async {
    try {
      await BiliHttp.shared.postForm(
        '/x/v2/history/report',
        fields: {
          'aid': '$aid',
          'cid': '$cid',
          'progress': '${progress < 0 ? 0 : progress}',
          'platform': 'ios',
        },
        allowEmptyData: true,
      );
    } catch (_) {}
  }

  static Future<void> deleteHistoryItem(String kid) async {
    await BiliHttp.shared.postForm(
      '/x/v2/history/delete',
      fields: {'kid': kid},
      allowEmptyData: true,
    );
  }

  static Future<void> clearCloudHistory() async {
    await BiliHttp.shared.postForm('/x/v2/history/clear', allowEmptyData: true);
  }

  // ---- Notifications & Private Messages ----

  static Future<UnreadCounts> unreadCounts() async {
    try {
      final data = await BiliHttp.shared.getData(
        '/x/msgfeed/unread',
        query: {'build': '0', 'mobi_app': 'web'},
        headers: {
          'Referer': 'https://message.bilibili.com/',
          'Origin': 'https://message.bilibili.com',
        },
      );
      final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
      return UnreadCounts(
        reply: Formatters.flexibleInt(map['reply']),
        at: Formatters.flexibleInt(map['at']),
        like: Formatters.flexibleInt(map['like']),
        sysMsg: Formatters.flexibleInt(map['sys_msg']),
      );
    } catch (_) {
      return const UnreadCounts();
    }
  }

  static Future<List<NotificationItem>> notifications(String kind) async {
    final headers = {
      'Referer': 'https://message.bilibili.com/',
      'Origin': 'https://message.bilibili.com',
    };
    if (kind == 'sys') {
      final query = <String, String>{
        'page_size': '20',
        'build': '0',
        'mobi_app': 'web',
        'data_type': '1',
      };
      final jct = BiliHttp.shared.csrf;
      if (jct != null && jct.isNotEmpty) query['csrf'] = jct;
      final data = await BiliHttp.shared.getData(
        '/x/sys-msg/query_user_notify',
        base: BiliHttp.messageBase,
        query: query,
        headers: headers,
      );
      final list = data is Map<String, dynamic> ? data['system_notify_list'] : null;
      if (list is! List) return const [];
      return list.whereType<Map<String, dynamic>>().map((raw) {
        return NotificationItem(
          id: (raw['id'] ?? '').toString(),
          title: (raw['title'] ?? '系统通知').toString(),
          content: (raw['content'] ?? '').toString(),
          timeText: (raw['time_at'] ?? '').toString(),
        );
      }).toList();
    }

    final data = await BiliHttp.shared.getData(
      '/x/msgfeed/$kind',
      query: {'build': '0', 'mobi_app': 'web'},
      headers: headers,
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final rawItems = <dynamic>[];
    if (kind == 'like') {
      final latest = (map['latest'] as Map<String, dynamic>?)?['items'];
      final total = (map['total'] as Map<String, dynamic>?)?['items'];
      if (latest is List) rawItems.addAll(latest);
      if (total is List) rawItems.addAll(total);
    } else if (map['items'] is List) {
      rawItems.addAll(map['items'] as List);
    }

    final out = <NotificationItem>[];
    final seen = <String>{};
    for (final raw in rawItems) {
      if (raw is! Map<String, dynamic>) continue;
      final id = (raw['id'] ?? '').toString();
      if (id.isNotEmpty && !seen.add(id)) continue;
      final user = raw['user'] as Map<String, dynamic>? ??
          ((raw['users'] is List && (raw['users'] as List).isNotEmpty)
              ? (raw['users'] as List).first as Map<String, dynamic>
              : const <String, dynamic>{});
      final item = raw['item'] as Map<String, dynamic>? ?? const {};
      final timeEpoch = Formatters.flexibleInt(
        raw['reply_time'] ?? raw['at_time'] ?? raw['like_time'],
      );
      String content = (item['source_content'] ?? item['title'] ?? '').toString();
      if (kind == 'like' && content.isEmpty) content = '赞了你的内容';
      out.add(NotificationItem(
        id: id,
        title: (user['nickname'] ?? '用户').toString(),
        content: content,
        timeText: Formatters.relativeEpoch(timeEpoch),
        avatarUrl: BiliUrl.image(user['avatar']?.toString(), thumbnailWidth: 96),
        targetTitle: item['title']?.toString(),
      ));
    }
    return out;
  }

  static Future<List<PrivateSession>> privateSessions() async {
    final data = await BiliHttp.shared.getData(
      '/session_svr/v1/session_svr/get_sessions',
      base: BiliHttp.vcBase,
      query: {
        'session_type': '4',
        'group_fold': '1',
        'unfollow_fold': '0',
        'sort_rule': '2',
        'size': '30',
        'build': '0',
        'mobi_app': 'web',
      },
      headers: {'Referer': 'https://message.bilibili.com/'},
    );
    final list = data is Map<String, dynamic> ? data['session_list'] : null;
    if (list is! List) return const [];
    final out = <PrivateSession>[];
    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      if (Formatters.flexibleInt(raw['session_type']) != 1) continue;
      final talkerId = Formatters.flexibleInt(raw['talker_id']);
      if (talkerId <= 0) continue;
      final lastMsg = raw['last_msg'] as Map<String, dynamic>? ?? const {};
      String preview = '';
      try {
        final decoded = jsonDecode((lastMsg['content'] ?? '').toString());
        if (decoded is Map<String, dynamic>) {
          preview = (decoded['content'] ?? decoded['title'] ?? '[消息]').toString();
        }
      } catch (_) {
        preview = (lastMsg['content'] ?? '').toString();
      }
      out.add(PrivateSession(
        talkerId: talkerId,
        name: 'UID $talkerId',
        lastText: preview,
        sessionTs: Formatters.flexibleInt(raw['session_ts']),
        unreadCount: Formatters.flexibleInt(raw['unread_count']),
      ));
    }
    return out;
  }

  static Future<List<PrivateMessage>> fetchPrivateMessages(int talkerId) async {
    final env = await BiliHttp.shared.getEnvelope(
      '/svr_sync/v1/svr_sync/fetch_session_msgs',
      base: BiliHttp.vcBase,
      query: {
        'talker_id': '$talkerId',
        'session_type': '1',
        'size': '30',
        'sender_device_id': '1',
        'build': '0',
        'mobi_app': 'web',
      },
      headers: {'Referer': 'https://message.bilibili.com/'},
    );
    final code = Formatters.flexibleInt(env['code']);
    if (code == 1000004) return const [];
    if (code != 0) throw APIError(code, (env['message'] ?? '').toString());
    final messages = (env['data'] as Map<String, dynamic>?)?['messages'];
    if (messages is! List) return const [];
    final out = <PrivateMessage>[];
    for (final raw in messages) {
      if (raw is! Map<String, dynamic>) continue;
      final msgType = Formatters.flexibleInt(raw['msg_type']);
      final withdrawn = msgType == 5 || Formatters.flexibleInt(raw['msg_status']) == 1;
      String text = '';
      String? imgUrl;
      try {
        final c = jsonDecode((raw['content'] ?? '').toString());
        if (c is Map<String, dynamic>) {
          if (msgType == 2) {
            imgUrl = BiliUrl.secure(c['url']?.toString());
            text = '[图片]';
          } else {
            text = (c['content'] ?? '[暂不支持的消息类型]').toString();
          }
        }
      } catch (_) {
        text = (raw['content'] ?? '').toString();
      }
      out.add(PrivateMessage(
        seqno: Formatters.flexibleInt(raw['msg_seqno']),
        senderUid: Formatters.flexibleInt(raw['sender_uid']),
        msgType: msgType,
        text: withdrawn ? '[消息已撤回]' : text,
        imageUrl: withdrawn ? null : imgUrl,
        timestamp: Formatters.flexibleInt(raw['timestamp']),
        withdrawn: withdrawn,
      ));
    }
    out.sort((a, b) => a.seqno.compareTo(b.seqno));
    return out;
  }

  static Future<void> sendPrivateMessage({
    required int receiverId,
    required String text,
  }) async {
    final senderUid = BiliHttp.shared.currentUid;
    if (senderUid <= 0) throw const APIError(-101, '请先登录');
    final devId =
        '${Random().nextInt(0xFFFFFF).toRadixString(16)}-${DateTime.now().millisecondsSinceEpoch}';
    await BiliHttp.shared.postForm(
      '/web_im/v1/web_im/send_msg',
      base: BiliHttp.vcBase,
      fields: {
        'msg[sender_uid]': '$senderUid',
        'msg[receiver_id]': '$receiverId',
        'msg[receiver_type]': '1',
        'msg[msg_type]': '1',
        'msg[msg_status]': '0',
        'msg[dev_id]': devId,
        'msg[timestamp]': '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
        'msg[new_face_version]': '1',
        'msg[content]': jsonEncode({'content': text}),
        'build': '0',
        'mobi_app': 'web',
      },
      headers: {'Referer': 'https://message.bilibili.com/'},
    );
  }
}
