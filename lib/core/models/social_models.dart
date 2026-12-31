import '../utils/bili_url.dart';
import '../utils/formatters.dart';
import 'video_models.dart';

class UserProfile {
  const UserProfile({
    required this.mid,
    required this.uname,
    this.face,
    this.money = 0,
    this.vipLabel,
    this.follower = 0,
    this.following = 0,
    this.level = 0,
  });

  final int mid;
  final String uname;
  final String? face;
  final double money;
  final String? vipLabel;
  final int follower;
  final int following;
  final int level;
}

class SpaceInfo {
  const SpaceInfo({
    required this.mid,
    required this.name,
    this.face,
    this.bannerUrl,
    this.sign = '',
    this.level = 0,
    this.officialTitle,
    this.vipLabel,
    this.follower = 0,
    this.following = 0,
    this.isLive = false,
    this.liveRoomId,
    this.liveTitle,
  });

  final int mid;
  final String name;
  final String? face;
  final String? bannerUrl;
  final String sign;
  final int level;
  final String? officialTitle;
  final String? vipLabel;
  final int follower;
  final int following;
  final bool isLive;
  final int? liveRoomId;
  final String? liveTitle;
}

class FollowingUser {
  const FollowingUser({
    required this.mid,
    required this.uname,
    this.face,
    this.sign = '',
  });

  final int mid;
  final String uname;
  final String? face;
  final String sign;

  factory FollowingUser.fromJson(Map<String, dynamic> json) => FollowingUser(
        mid: Formatters.flexibleInt(json['mid']),
        uname: (json['uname'] ?? json['name'] ?? '').toString(),
        face: BiliUrl.image(
          (json['face'] ?? json['upic'])?.toString(),
          thumbnailWidth: 160,
        ),
        sign: (json['sign'] ?? json['usign'] ?? '').toString(),
      );
}

class FavoriteFolder {
  const FavoriteFolder({
    required this.id,
    required this.title,
    this.coverUrl,
    this.mediaCount = 0,
    this.favState = 0,
    this.attr = 0,
    this.isSeason = false,
    this.ownerName = '',
  });

  final int id;
  final String title;
  final String? coverUrl;
  final int mediaCount;
  final int favState;
  final int attr;
  final bool isSeason;
  final String ownerName;

  bool get isPrivate => (attr & 1) == 1;
  bool get isFavorited => favState == 1;

  factory FavoriteFolder.fromJson(Map<String, dynamic> json) {
    final upper = json['upper'] is Map<String, dynamic>
        ? json['upper'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return FavoriteFolder(
      id: Formatters.flexibleInt(json['id']),
      title: (json['title'] ?? '').toString(),
      coverUrl: BiliUrl.image(json['cover']?.toString(), thumbnailWidth: 640),
      mediaCount: Formatters.flexibleInt(json['media_count']),
      favState: Formatters.flexibleInt(json['fav_state']),
      attr: Formatters.flexibleInt(json['attr']),
      isSeason: Formatters.flexibleInt(json['type']) == 21,
      ownerName: (upper['name'] ?? '').toString(),
    );
  }
}

class WatchLaterItem {
  const WatchLaterItem({
    required this.card,
    this.progress = 0,
    this.addAt = 0,
  });

  final VideoCard card;
  final int progress;
  final int addAt;

  bool get isWatched {
    final dur = card.duration;
    if (progress < 0) return true;
    if (dur <= 0) return false;
    final threshold = (dur - 5).clamp((dur * 0.95).floor(), dur);
    return progress >= threshold;
  }
}

class HistoryEntry {
  const HistoryEntry({
    required this.bvid,
    required this.title,
    this.aid,
    this.cid,
    this.coverUrl,
    this.ownerName = '',
    this.ownerMid,
    this.duration = 0,
    this.progress = 0,
    this.updatedAt = 0,
    this.deleteKid,
  });

  final String bvid;
  final String title;
  final int? aid;
  final int? cid;
  final String? coverUrl;
  final String ownerName;
  final int? ownerMid;
  final int duration;
  final int progress;
  final int updatedAt; // epoch seconds
  final String? deleteKid;

  bool get isFinished => duration > 0 && progress >= duration - 10;

  double get fraction =>
      duration > 0 ? (progress / duration).clamp(0.0, 1.0) : 0.0;

  VideoCard toVideoCard() => VideoCard(
        bvid: bvid,
        title: title,
        coverUrl: coverUrl,
        duration: duration,
        ownerName: ownerName,
        aid: aid,
        ownerMid: ownerMid,
      );

  Map<String, dynamic> toJson() => {
        'bvid': bvid,
        'title': title,
        'aid': aid,
        'cid': cid,
        'coverUrl': coverUrl,
        'ownerName': ownerName,
        'ownerMid': ownerMid,
        'duration': duration,
        'progress': progress,
        'updatedAt': updatedAt,
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
        bvid: (json['bvid'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        aid: Formatters.flexibleIntOrNull(json['aid']),
        cid: Formatters.flexibleIntOrNull(json['cid']),
        coverUrl: json['coverUrl']?.toString(),
        ownerName: (json['ownerName'] ?? '').toString(),
        ownerMid: Formatters.flexibleIntOrNull(json['ownerMid']),
        duration: Formatters.flexibleInt(json['duration']),
        progress: Formatters.flexibleInt(json['progress']),
        updatedAt: Formatters.flexibleInt(json['updatedAt']),
      );
}

class CommentItem {
  CommentItem({
    required this.rpid,
    required this.oid,
    required this.type,
    required this.mid,
    required this.uname,
    this.avatarUrl,
    required this.message,
    this.like = 0,
    this.liked = false,
    this.disliked = false,
    this.ctime = 0,
    this.replyCount = 0,
    this.location,
    this.root = 0,
    this.parent = 0,
    this.pictures = const [],
    this.emotes = const {},
    this.previewReplies = const [],
    this.isTop = false,
  });

  final int rpid;
  final int oid;
  final int type;
  final int mid;
  final String uname;
  final String? avatarUrl;
  final String message;
  int like;
  bool liked;
  bool disliked;
  final int ctime;
  final int replyCount;
  final String? location;
  final int root;
  final int parent;
  final List<String> pictures;
  final Map<String, String> emotes;
  final List<CommentItem> previewReplies;
  final bool isTop;

  static CommentItem fromJson(Map<String, dynamic> json,
      {int oid = 0, int type = 1, bool isTop = false}) {
    final member = json['member'] is Map<String, dynamic>
        ? json['member'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final content = json['content'] is Map<String, dynamic>
        ? json['content'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rc = json['reply_control'] is Map<String, dynamic>
        ? json['reply_control'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final pics = <String>[];
    if (content['pictures'] is List) {
      for (final p in content['pictures'] as List) {
        if (p is Map<String, dynamic>) {
          final url = BiliUrl.image(p['img_src']?.toString(), thumbnailWidth: 720);
          if (url != null) pics.add(url);
        }
      }
    }
    final emotes = <String, String>{};
    if (content['emote'] is Map<String, dynamic>) {
      (content['emote'] as Map<String, dynamic>).forEach((k, v) {
        if (v is Map<String, dynamic>) {
          final url = BiliUrl.secure(v['url']?.toString());
          if (url != null) emotes[k] = url;
        }
      });
    }
    final replies = <CommentItem>[];
    if (json['replies'] is List) {
      for (final r in json['replies'] as List) {
        if (r is Map<String, dynamic>) {
          replies.add(CommentItem.fromJson(r, oid: oid, type: type));
        }
      }
    }
    final action = Formatters.flexibleInt(json['action']);
    return CommentItem(
      rpid: Formatters.flexibleInt(json['rpid']),
      oid: oid,
      type: type,
      mid: Formatters.flexibleInt(member['mid']),
      uname: (member['uname'] ?? '').toString(),
      avatarUrl: BiliUrl.image(member['avatar']?.toString(), thumbnailWidth: 96),
      message: (content['message'] ?? '').toString(),
      like: Formatters.flexibleInt(json['like']),
      liked: action == 1,
      disliked: action == 2,
      ctime: Formatters.flexibleInt(json['ctime']),
      replyCount: Formatters.flexibleInt(json['rcount']),
      location: Formatters.ipLocation(rc['location']?.toString()),
      root: Formatters.flexibleInt(json['root']),
      parent: Formatters.flexibleInt(json['parent']),
      pictures: pics,
      emotes: emotes,
      previewReplies: replies,
      isTop: isTop,
    );
  }
}

class CommentPageResult {
  const CommentPageResult({
    required this.items,
    required this.totalCount,
    required this.nextOffset,
    required this.isEnd,
    this.topComment,
  });

  final List<CommentItem> items;
  final int totalCount;
  final String nextOffset;
  final bool isEnd;
  final CommentItem? topComment;
}

class DynamicPortalUP {
  const DynamicPortalUP({
    required this.mid,
    required this.uname,
    this.face,
    this.hasUpdate = false,
    this.liveRoomId,
  });

  final int mid;
  final String uname;
  final String? face;
  final bool hasUpdate;
  final int? liveRoomId;

  bool get isLive => liveRoomId != null && liveRoomId! > 0;
}

class DynamicPost {
  DynamicPost({
    required this.idStr,
    required this.type,
    required this.authorMid,
    required this.authorName,
    this.authorFace,
    this.pubTime = '',
    this.pubAction = '',
    this.pubLocation,
    this.text = '',
    this.pictures = const [],
    this.video,
    this.articleId,
    this.articleTitle,
    this.articleSummary,
    this.articleCover,
    this.opusId,
    this.commentIdStr,
    this.commentType = 17,
    this.likeCount = 0,
    this.liked = false,
    this.commentCount = 0,
    this.forwardCount = 0,
    this.isCommerce = false,
    this.orig,
  });

  final String idStr;
  final String type;
  final int authorMid;
  final String authorName;
  final String? authorFace;
  final String pubTime;
  final String pubAction;
  final String? pubLocation;
  final String text;
  final List<String> pictures;
  final VideoCard? video;
  final String? articleId;
  final String? articleTitle;
  final String? articleSummary;
  final String? articleCover;
  final String? opusId;
  final String? commentIdStr;
  final int commentType;
  int likeCount;
  bool liked;
  final int commentCount;
  final int forwardCount;
  final bool isCommerce;
  final DynamicPost? orig;

  bool get hasReadableArticle =>
      (opusId != null && opusId!.isNotEmpty) ||
      (articleId != null && articleId!.isNotEmpty);

  static DynamicPost? fromJson(Map<String, dynamic> json) {
    final idStr = (json['id_str'] ?? '').toString();
    if (idStr.isEmpty) return null;
    final type = (json['type'] ?? '').toString();
    final basic = json['basic'] is Map<String, dynamic>
        ? json['basic'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final modules = json['modules'] is Map<String, dynamic>
        ? json['modules'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final author = modules['module_author'] is Map<String, dynamic>
        ? modules['module_author'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final dyn = modules['module_dynamic'] is Map<String, dynamic>
        ? modules['module_dynamic'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final stat = modules['module_stat'] is Map<String, dynamic>
        ? modules['module_stat'] as Map<String, dynamic>
        : const <String, dynamic>{};

    final desc = dyn['desc'] is Map<String, dynamic>
        ? dyn['desc'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final major = dyn['major'] is Map<String, dynamic>
        ? dyn['major'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final additional = dyn['additional'] is Map<String, dynamic>
        ? dyn['additional'] as Map<String, dynamic>
        : const <String, dynamic>{};

    final addType = (additional['type'] ?? '').toString().toUpperCase();
    var isCommerce = addType.contains('GOODS') || addType.contains('COMMON');

    VideoCard? video;
    final pics = <String>[];
    String text = (desc['text'] ?? '').toString();
    String? articleId;
    String? articleTitle;
    String? articleSummary;
    String? articleCover;
    String? opusId;

    if (major['archive'] is Map<String, dynamic>) {
      final a = major['archive'] as Map<String, dynamic>;
      final bvid = (a['bvid'] ?? '').toString();
      final aStat = a['stat'] is Map<String, dynamic>
          ? a['stat'] as Map<String, dynamic>
          : const <String, dynamic>{};
      if (bvid.isNotEmpty) {
        video = VideoCard(
          bvid: bvid,
          title: (a['title'] ?? '').toString(),
          coverUrl: BiliUrl.image(a['cover']?.toString(), thumbnailWidth: 640),
          duration: Formatters.parseMediaDuration(a['duration_text']?.toString()),
          ownerName: (author['name'] ?? '').toString(),
          ownerMid: Formatters.flexibleIntOrNull(author['mid']),
          views: Formatters.parseCompactCount(aStat['play']),
          danmakus: Formatters.parseCompactCount(aStat['danmaku']),
          aid: Formatters.flexibleIntOrNull(a['aid']),
        );
      }
    }

    if (major['draw'] is Map<String, dynamic>) {
      final items = (major['draw'] as Map<String, dynamic>)['items'];
      if (items is List) {
        for (final it in items) {
          if (it is Map<String, dynamic>) {
            final url = BiliUrl.image(it['src']?.toString(), thumbnailWidth: 720);
            if (url != null) pics.add(url);
          }
        }
      }
    }

    if (major['opus'] is Map<String, dynamic>) {
      final opus = major['opus'] as Map<String, dynamic>;
      final jump = (opus['jump_url'] ?? '').toString();
      final m = RegExp(r'/opus/(\d+)').firstMatch(jump);
      if (m != null) opusId = m.group(1);
      final title = (opus['title'] ?? '').toString();
      final summary = opus['summary'] is Map<String, dynamic>
          ? ((opus['summary'] as Map<String, dynamic>)['text'] ?? '').toString()
          : '';
      if (title.isNotEmpty) {
        articleTitle = title;
        articleSummary = summary;
      }
      if (text.isEmpty && summary.isNotEmpty) text = summary;
      if (pics.isEmpty && opus['pics'] is List) {
        for (final p in opus['pics'] as List) {
          if (p is Map<String, dynamic>) {
            final url = BiliUrl.image(p['url']?.toString(), thumbnailWidth: 720);
            if (url != null) pics.add(url);
          }
        }
      }
      if (articleCover == null && pics.isNotEmpty) articleCover = pics.first;
    }

    if (major['article'] is Map<String, dynamic>) {
      final art = major['article'] as Map<String, dynamic>;
      final id = art['id']?.toString();
      if (id != null && id.isNotEmpty) articleId = id;
      articleTitle ??= art['title']?.toString();
      articleSummary ??= art['desc']?.toString();
      if (text.isEmpty && (articleSummary?.isNotEmpty ?? false)) {
        text = articleSummary!;
      }
      if (pics.isEmpty && art['covers'] is List) {
        for (final c in art['covers'] as List) {
          final url = BiliUrl.image(c?.toString(), thumbnailWidth: 720);
          if (url != null) pics.add(url);
        }
      }
      if (articleCover == null && pics.isNotEmpty) articleCover = pics.first;
    }

    DynamicPost? orig;
    if (json['orig'] is Map<String, dynamic>) {
      orig = DynamicPost.fromJson(json['orig'] as Map<String, dynamic>);
      if (orig != null && orig.isCommerce) isCommerce = true;
    }

    final likeMap = stat['like'] is Map<String, dynamic>
        ? stat['like'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final commentMap = stat['comment'] is Map<String, dynamic>
        ? stat['comment'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final forwardMap = stat['forward'] is Map<String, dynamic>
        ? stat['forward'] as Map<String, dynamic>
        : const <String, dynamic>{};

    return DynamicPost(
      idStr: idStr,
      type: type,
      authorMid: Formatters.flexibleInt(author['mid']),
      authorName: (author['name'] ?? '').toString(),
      authorFace: BiliUrl.image(author['face']?.toString(), thumbnailWidth: 96),
      pubTime: (author['pub_time'] ?? '').toString(),
      pubAction: (author['pub_action'] ?? '').toString(),
      pubLocation: Formatters.ipLocation(author['pub_location_text']?.toString()),
      text: text,
      pictures: pics,
      video: video,
      articleId: articleId,
      articleTitle: articleTitle,
      articleSummary: articleSummary,
      articleCover: articleCover,
      opusId: opusId,
      commentIdStr: basic['comment_id_str']?.toString(),
      commentType: Formatters.flexibleInt(basic['comment_type']) == 0
          ? 17
          : Formatters.flexibleInt(basic['comment_type']),
      likeCount: Formatters.parseCompactCount(likeMap['count']),
      liked: likeMap['status'] == true,
      commentCount: Formatters.parseCompactCount(commentMap['count']),
      forwardCount: Formatters.parseCompactCount(forwardMap['count']),
      isCommerce: isCommerce,
      orig: orig,
    );
  }
}

class DynamicsPage {
  const DynamicsPage({
    required this.items,
    required this.offset,
    required this.hasMore,
  });

  final List<DynamicPost> items;
  final String offset;
  final bool hasMore;
}

enum ArticleBlockKind { heading, paragraph, quote, image, divider, code }

class ArticleBlock {
  const ArticleBlock({
    required this.kind,
    this.text = '',
    this.imageUrl,
  });

  final ArticleBlockKind kind;
  final String text;
  final String? imageUrl;
}

class ArticleDocument {
  const ArticleDocument({
    required this.title,
    this.authorName = '',
    this.coverUrl,
    this.blocks = const [],
    this.likeCount = 0,
    this.replyCount = 0,
  });

  final String title;
  final String authorName;
  final String? coverUrl;
  final List<ArticleBlock> blocks;
  final int likeCount;
  final int replyCount;
}

class UnreadCounts {
  const UnreadCounts({
    this.reply = 0,
    this.at = 0,
    this.like = 0,
    this.sysMsg = 0,
  });

  final int reply;
  final int at;
  final int like;
  final int sysMsg;

  int get total => reply + at + like + sysMsg;
}

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.title,
    required this.content,
    required this.timeText,
    this.avatarUrl,
    this.targetTitle,
    this.bvid,
  });

  final String id;
  final String title;
  final String content;
  final String timeText;
  final String? avatarUrl;
  final String? targetTitle;
  final String? bvid;
}

class PrivateSession {
  const PrivateSession({
    required this.talkerId,
    required this.name,
    this.avatarUrl,
    this.lastText = '',
    this.sessionTs = 0,
    this.unreadCount = 0,
  });

  final int talkerId;
  final String name;
  final String? avatarUrl;
  final String lastText;
  final int sessionTs;
  final int unreadCount;
}

class PrivateMessage {
  const PrivateMessage({
    required this.seqno,
    required this.senderUid,
    required this.msgType,
    required this.text,
    this.imageUrl,
    this.timestamp = 0,
    this.withdrawn = false,
  });

  final int seqno;
  final int senderUid;
  final int msgType;
  final String text;
  final String? imageUrl;
  final int timestamp;
  final bool withdrawn;
}
