import '../models/social_models.dart';
import '../models/video_models.dart';
import '../utils/bili_url.dart';
import '../utils/formatters.dart';
import 'bili_api_feed.dart';
import 'bili_http.dart';

class BiliApiSocial {
  BiliApiSocial._();

  static Future<List<DynamicPortalUP>> dynamicPortal() async {
    final data = await BiliHttp.shared.getData(
      '/x/polymer/web-dynamic/v1/portal',
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final out = <DynamicPortalUP>[];
    final seen = <int>{};

    final liveUsers = map['live_users'];
    if (liveUsers is Map<String, dynamic> && liveUsers['items'] is List) {
      for (final raw in liveUsers['items'] as List) {
        if (raw is Map<String, dynamic>) {
          final mid = Formatters.flexibleInt(raw['mid']);
          if (mid <= 0 || !seen.add(mid)) continue;
          out.add(DynamicPortalUP(
            mid: mid,
            uname: (raw['uname'] ?? '').toString(),
            face: BiliUrl.image(raw['face']?.toString(), thumbnailWidth: 96),
            liveRoomId: Formatters.flexibleIntOrNull(raw['room_id']),
          ));
        }
      }
    }

    if (map['up_list'] is List) {
      for (final raw in map['up_list'] as List) {
        if (raw is Map<String, dynamic>) {
          final mid = Formatters.flexibleInt(raw['mid']);
          if (mid <= 0 || !seen.add(mid)) continue;
          out.add(DynamicPortalUP(
            mid: mid,
            uname: (raw['uname'] ?? '').toString(),
            face: BiliUrl.image(raw['face']?.toString(), thumbnailWidth: 96),
            hasUpdate: raw['has_update'] == true,
          ));
        }
      }
    }
    return out;
  }

  static Future<DynamicsPage> dynamicsFeed({
    String type = 'all',
    int? hostMid,
    String offset = '',
  }) async {
    final query = <String, String>{
      'type': type,
      'timezone_offset': '-480',
      'features': 'itemOpusStyle',
    };
    if (hostMid != null && hostMid > 0) query['host_mid'] = '$hostMid';
    if (offset.isNotEmpty) query['offset'] = offset;
    final data = await BiliHttp.shared.getData(
      '/x/polymer/web-dynamic/v1/feed/all',
      query: query,
    );
    return _parseDynamicsPage(data);
  }

  static Future<DynamicsPage> spaceDynamics({
    required int hostMid,
    String offset = '',
  }) async {
    final query = <String, String>{
      'host_mid': '$hostMid',
      'timezone_offset': '-480',
      'features': 'itemOpusStyle',
    };
    if (offset.isNotEmpty) query['offset'] = offset;
    final data = await BiliHttp.shared.getData(
      '/x/polymer/web-dynamic/v1/feed/space',
      signWbi: true,
      query: query,
    );
    return _parseDynamicsPage(data);
  }

  static DynamicsPage _parseDynamicsPage(dynamic data) {
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final items = <DynamicPost>[];
    if (map['items'] is List) {
      for (final raw in map['items'] as List) {
        if (raw is Map<String, dynamic>) {
          final parsed = DynamicPost.fromJson(raw);
          if (parsed != null) items.add(parsed);
        }
      }
    }
    return DynamicsPage(
      items: items,
      offset: (map['offset'] ?? '').toString(),
      hasMore: map['has_more'] == true,
    );
  }

  static Future<DynamicPost> dynamicDetail(String id) async {
    final data = await BiliHttp.shared.getData(
      '/x/polymer/web-dynamic/v1/detail',
      query: {
        'id': id,
        'timezone_offset': '-480',
        'features': 'itemOpusStyle',
      },
    );
    final item = data is Map<String, dynamic> ? data['item'] : null;
    if (item is Map<String, dynamic>) {
      final parsed = DynamicPost.fromJson(item);
      if (parsed != null) return parsed;
    }
    throw APIError.emptyData;
  }

  static Future<void> likeDynamic(String dynIdStr, {required bool like}) async {
    await BiliHttp.shared.postForm(
      '/x/dynamic/feed/dyn/thumb',
      fields: {
        'dyn_id_str': dynIdStr,
        'up': like ? '1' : '2',
      },
      allowEmptyData: true,
    );
  }

  static Future<void> publishTextDynamic(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw const APIError(-1, '内容不能为空');
    await BiliHttp.shared.postJson(
      '/x/dynamic/feed/create/dyn',
      body: {
        'dyn_req': {
          'content': {
            'contents': [
              {'raw_text': trimmed, 'type': 1, 'biz_id': ''},
            ],
          },
          'scene': 1,
          'meta': {
            'app_meta': {
              'from': 'create.dynamic.web',
              'mobi_app': 'web',
            },
          },
        },
      },
      allowEmptyData: true,
    );
  }

  static Future<void> repostDynamic(String targetId, {String text = ''}) async {
    final content = text.trim().isEmpty ? '转发动态' : text.trim();
    await BiliHttp.shared.postJson(
      '/x/dynamic/feed/create/dyn',
      body: {
        'dyn_req': {
          'content': {
            'contents': [
              {'raw_text': content, 'type': 1, 'biz_id': ''},
            ],
          },
          'scene': 4,
          'web_repost_src': {'dyn_id_str': targetId},
          'meta': {
            'app_meta': {
              'from': 'create.dynamic.web',
              'mobi_app': 'web',
            },
          },
        },
      },
      allowEmptyData: true,
    );
  }

  static Future<void> deleteDynamic(String targetId) async {
    await BiliHttp.shared.postJson(
      '/x/dynamic/feed/remove/dyn',
      body: {'dyn_id_str': targetId},
      allowEmptyData: true,
    );
  }

  static Future<ArticleDocument> opusDetail(String opusId) async {
    final id = opusId.trim();
    final data = await BiliHttp.shared.getData(
      '/x/polymer/web-dynamic/v1/opus/detail',
      query: {
        'id': id,
        'timezone_offset': '-480',
        'features': 'itemOpusStyle,opusBigCover',
      },
      headers: {'Referer': 'https://www.bilibili.com/opus/$id'},
    );
    final item = data is Map<String, dynamic> ? data['item'] : null;
    if (item is! Map<String, dynamic>) throw APIError.emptyData;
    String title = '';
    String author = '';
    String? cover;
    int likes = 0;
    int replies = 0;
    final blocks = <ArticleBlock>[];
    if (item['modules'] is List) {
      for (final m in item['modules'] as List) {
        if (m is! Map<String, dynamic>) continue;
        final mType = (m['module_type'] ?? '').toString();
        if (mType == 'MODULE_TYPE_TITLE') {
          title = ((m['module_title'] as Map<String, dynamic>?)?['text'] ?? '')
              .toString();
        } else if (mType == 'MODULE_TYPE_AUTHOR') {
          author =
              ((m['module_author'] as Map<String, dynamic>?)?['name'] ?? '')
                  .toString();
        } else if (mType == 'MODULE_TYPE_STAT') {
          final st = m['module_stat'] as Map<String, dynamic>? ?? const {};
          likes = Formatters.parseCompactCount(
              (st['like'] as Map<String, dynamic>?)?['count']);
          replies = Formatters.parseCompactCount(
              (st['comment'] as Map<String, dynamic>?)?['count']);
        } else if (mType == 'MODULE_TYPE_CONTENT') {
          final paras = (m['module_content'] as Map<String, dynamic>?)?['paragraphs'];
          if (paras is List) {
            for (final p in paras) {
              if (p is! Map<String, dynamic>) continue;
              final pType = Formatters.flexibleInt(p['para_type']);
              if (pType == 2 && p['pic'] is Map<String, dynamic>) {
                final pics = (p['pic'] as Map<String, dynamic>)['pics'];
                if (pics is List) {
                  for (final pic in pics) {
                    if (pic is Map<String, dynamic>) {
                      final url = BiliUrl.image(pic['url']?.toString(),
                          thumbnailWidth: 960);
                      if (url != null) {
                        cover ??= url;
                        blocks.add(ArticleBlock(
                          kind: ArticleBlockKind.image,
                          imageUrl: url,
                        ));
                      }
                    }
                  }
                }
              } else if (pType == 3) {
                blocks.add(const ArticleBlock(kind: ArticleBlockKind.divider));
              } else if (pType == 7 && p['code'] is Map<String, dynamic>) {
                final code = (p['code']['content'] ?? '').toString();
                if (code.isNotEmpty) {
                  blocks.add(ArticleBlock(
                    kind: ArticleBlockKind.code,
                    text: code,
                  ));
                }
              } else {
                final textNodes =
                    (p['text'] as Map<String, dynamic>?)?['nodes'];
                final buf = StringBuffer();
                if (textNodes is List) {
                  for (final node in textNodes) {
                    if (node is Map<String, dynamic>) {
                      final word = node['word'] as Map<String, dynamic>?;
                      if (word != null) {
                        buf.write((word['words'] ?? '').toString());
                      }
                    }
                  }
                }
                final txt = buf.toString().trim();
                if (txt.isNotEmpty) {
                  blocks.add(ArticleBlock(
                    kind: pType == 4
                        ? ArticleBlockKind.quote
                        : ArticleBlockKind.paragraph,
                    text: txt,
                  ));
                }
              }
            }
          }
        }
      }
    }
    return ArticleDocument(
      title: title,
      authorName: author,
      coverUrl: cover,
      blocks: blocks,
      likeCount: likes,
      replyCount: replies,
    );
  }

  static Future<ArticleDocument> articleDetail(String cvid) async {
    try {
      return await opusDetail('cv$cvid');
    } catch (_) {
      final data = await BiliHttp.shared.getData(
        '/x/article/viewinfo',
        query: {'id': cvid},
      );
      final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
      final stats = map['stats'] is Map<String, dynamic>
          ? map['stats'] as Map<String, dynamic>
          : const <String, dynamic>{};
      return ArticleDocument(
        title: (map['title'] ?? '').toString(),
        authorName: (map['author_name'] ?? '').toString(),
        coverUrl: BiliUrl.image(map['banner_url']?.toString(), thumbnailWidth: 960),
        blocks: [
          if ((map['summary'] ?? '').toString().isNotEmpty)
            ArticleBlock(
              kind: ArticleBlockKind.paragraph,
              text: map['summary'].toString(),
            ),
        ],
        likeCount: Formatters.flexibleInt(stats['like']),
        replyCount: Formatters.flexibleInt(stats['reply']),
      );
    }
  }

  // ---- Comments ----

  static Future<CommentPageResult> comments({
    required int oid,
    int type = 1,
    int sort = 2, // 2 = hot -> API mode 3, 0 = newest -> API mode 2
    String offset = '',
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/v2/reply/wbi/main',
      signWbi: true,
      query: {
        'oid': '$oid',
        'type': '$type',
        'mode': sort == 0 ? '2' : '3',
        'pagination_str': '{"offset":"$offset"}',
        'plat': '1',
        'seek_rpid': '',
        'web_location': '1315875',
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final cursor = map['cursor'] is Map<String, dynamic>
        ? map['cursor'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final pagReply = cursor['pagination_reply'] is Map<String, dynamic>
        ? cursor['pagination_reply'] as Map<String, dynamic>
        : const <String, dynamic>{};
    CommentItem? topComment;
    final top = map['top'];
    if (top is Map<String, dynamic>) {
      final rawTop = top['upper'] ?? top['admin'];
      if (rawTop is Map<String, dynamic>) {
        topComment = CommentItem.fromJson(rawTop, oid: oid, type: type, isTop: true);
      }
    }
    final items = <CommentItem>[];
    if (map['replies'] is List) {
      for (final raw in map['replies'] as List) {
        if (raw is Map<String, dynamic>) {
          items.add(CommentItem.fromJson(raw, oid: oid, type: type));
        }
      }
    }
    return CommentPageResult(
      items: items,
      totalCount: Formatters.flexibleInt(cursor['all_count']),
      nextOffset: (pagReply['next_offset'] ?? '').toString(),
      isEnd: cursor['is_end'] == true,
      topComment: topComment,
    );
  }

  static Future<List<CommentItem>> subReplies({
    required int oid,
    int type = 1,
    required int root,
    int page = 1,
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/v2/reply/reply',
      query: {
        'oid': '$oid',
        'type': '$type',
        'root': '$root',
        'pn': '$page',
        'ps': '20',
      },
    );
    final list = data is Map<String, dynamic> ? data['replies'] : null;
    final out = <CommentItem>[];
    if (list is List) {
      for (final raw in list) {
        if (raw is Map<String, dynamic>) {
          out.add(CommentItem.fromJson(raw, oid: oid, type: type));
        }
      }
    }
    return out;
  }

  static Future<int?> addComment({
    required int oid,
    int type = 1,
    required String message,
    int? root,
    int? parent,
  }) async {
    final fields = <String, String>{
      'oid': '$oid',
      'type': '$type',
      'message': message,
      'plat': '1',
    };
    if (root != null && root > 0) fields['root'] = '$root';
    if (parent != null && parent > 0) fields['parent'] = '$parent';
    final data = await BiliHttp.shared.postForm('/x/v2/reply/add', fields: fields);
    if (data is Map<String, dynamic>) {
      return Formatters.flexibleIntOrNull(
        data['rpid'] ?? (data['reply'] as Map<String, dynamic>?)?['rpid'],
      );
    }
    return null;
  }

  static Future<void> deleteComment({
    required int oid,
    int type = 1,
    required int rpid,
  }) async {
    await BiliHttp.shared.postForm(
      '/x/v2/reply/del',
      fields: {'oid': '$oid', 'type': '$type', 'rpid': '$rpid'},
      allowEmptyData: true,
    );
  }

  static Future<void> likeComment({
    required int oid,
    int type = 1,
    required int rpid,
    required bool like,
  }) async {
    await BiliHttp.shared.postForm(
      '/x/v2/reply/action',
      fields: {
        'oid': '$oid',
        'type': '$type',
        'rpid': '$rpid',
        'action': like ? '1' : '0',
      },
      allowEmptyData: true,
    );
  }

  static Future<void> dislikeComment({
    required int oid,
    int type = 1,
    required int rpid,
    required bool dislike,
  }) async {
    await BiliHttp.shared.postForm(
      '/x/v2/reply/hate',
      fields: {
        'oid': '$oid',
        'type': '$type',
        'rpid': '$rpid',
        'action': dislike ? '1' : '0',
      },
      allowEmptyData: true,
    );
  }

  // ---- Space / User Profile ----

  static Future<SpaceInfo> spaceInfo(int mid) async {
    Map<String, dynamic>? info;
    try {
      final raw = await BiliHttp.shared.getData(
        '/x/space/wbi/acc/info',
        signWbi: true,
        query: {'mid': '$mid', ...BiliApiFeed.dmImgParams()},
      );
      if (raw is Map<String, dynamic>) info = raw;
    } catch (_) {}

    int follower = 0;
    int following = 0;
    try {
      final stat = await BiliHttp.shared.getData(
        '/x/relation/stat',
        query: {'mid': '$mid', 'vmid': '$mid'},
      );
      if (stat is Map<String, dynamic>) {
        follower = Formatters.flexibleInt(stat['follower']);
        following = Formatters.flexibleInt(stat['following']);
      }
    } catch (_) {}

    if (info != null) {
      final v2 = info['top_photo_v2'] as Map<String, dynamic>?;
      final banner = BiliUrl.image(
        (v2?['l_img'] ?? v2?['l_200h_img'] ?? info['top_photo'])?.toString(),
        thumbnailWidth: 1080,
      );
      final official = info['official'] as Map<String, dynamic>?;
      final vip = info['vip'] as Map<String, dynamic>?;
      final vipLabel = (vip?['label'] as Map<String, dynamic>?)?['text']?.toString();
      final live = info['live_room'] as Map<String, dynamic>?;
      return SpaceInfo(
        mid: Formatters.flexibleInt(info['mid']) > 0
            ? Formatters.flexibleInt(info['mid'])
            : mid,
        name: (info['name'] ?? '').toString(),
        face: BiliUrl.image(info['face']?.toString(), thumbnailWidth: 240),
        bannerUrl: banner,
        sign: (info['sign'] ?? '').toString(),
        level: Formatters.flexibleInt(info['level']),
        officialTitle: (official?['title'] ?? '').toString().isNotEmpty
            ? official!['title'].toString()
            : null,
        vipLabel: (vipLabel != null && vipLabel.isNotEmpty) ? vipLabel : null,
        follower: follower,
        following: following,
        isLive: Formatters.flexibleInt(live?['liveStatus']) == 1,
        liveRoomId: Formatters.flexibleIntOrNull(live?['roomid']),
        liveTitle: live?['title']?.toString(),
      );
    }

    // Fallback to card API
    final cardData = await BiliHttp.shared.getData(
      '/x/web-interface/card',
      query: {'mid': '$mid', 'photo': 'true'},
    );
    final map = cardData is Map<String, dynamic> ? cardData : const <String, dynamic>{};
    final card = map['card'] is Map<String, dynamic>
        ? map['card'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final space = map['space'] is Map<String, dynamic>
        ? map['space'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return SpaceInfo(
      mid: mid,
      name: (card['name'] ?? '').toString(),
      face: BiliUrl.image(card['face']?.toString(), thumbnailWidth: 240),
      bannerUrl: BiliUrl.image(
        (space['l_img'] ?? space['s_img'])?.toString(),
        thumbnailWidth: 1080,
      ),
      sign: (card['sign'] ?? '').toString(),
      follower: follower > 0 ? follower : Formatters.flexibleInt(card['fans']),
      following: following > 0 ? following : Formatters.flexibleInt(card['friend']),
    );
  }

  static Future<SearchPage<VideoCard>> spaceVideos({
    required int mid,
    int page = 1,
    int pageSize = 20,
    String order = 'pubdate',
  }) async {
    final data = await BiliHttp.shared.getData(
      '/x/space/wbi/arc/search',
      signWbi: true,
      query: {
        'mid': '$mid',
        'ps': '$pageSize',
        'pn': '$page',
        'order': order,
        'web_location': '1550101',
        ...BiliApiFeed.dmImgParams(),
      },
    );
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final list = (map['list'] as Map<String, dynamic>?)?['vlist'];
    final pageMap = map['page'] as Map<String, dynamic>? ?? const {};
    final total = Formatters.flexibleInt(pageMap['count']);
    final out = <VideoCard>[];
    if (list is List) {
      for (final raw in list) {
        if (raw is Map<String, dynamic>) {
          final bvid = (raw['bvid'] ?? '').toString();
          if (bvid.isEmpty) continue;
          final dur = Formatters.flexibleInt(raw['duration']);
          out.add(VideoCard(
            bvid: bvid,
            aid: Formatters.flexibleIntOrNull(raw['aid']),
            title: (raw['title'] ?? '').toString(),
            coverUrl: BiliUrl.image(raw['pic']?.toString(), thumbnailWidth: 640),
            duration: dur > 0
                ? dur
                : Formatters.parseMediaDuration(raw['length']?.toString()),
            ownerName: (raw['author'] ?? '').toString(),
            ownerMid: mid,
            views: Formatters.flexibleInt(raw['play']),
            danmakus: Formatters.flexibleInt(raw['video_review']),
          ));
        }
      }
    }
    return SearchPage(
      items: out,
      page: page,
      hasMore: page * pageSize < total && out.isNotEmpty,
    );
  }
}
