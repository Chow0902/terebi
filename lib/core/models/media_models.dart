import '../utils/bili_url.dart';
import '../utils/formatters.dart';

class BangumiCard {
  const BangumiCard({
    required this.seasonId,
    required this.title,
    this.coverUrl,
    this.indexShow = '',
    this.score,
    this.badge = '',
    this.progress = '',
  });

  final int seasonId;
  final String title;
  final String? coverUrl;
  final String indexShow;
  final String? score;
  final String badge;
  final String progress;

  factory BangumiCard.fromJson(Map<String, dynamic> json) {
    String? score;
    final rawScore = json['score'];
    if (rawScore != null && rawScore.toString().trim().isNotEmpty) {
      score = rawScore.toString().trim();
    }
    String indexShow = (json['index_show'] ?? '').toString();
    if (indexShow.isEmpty && json['new_ep'] is Map<String, dynamic>) {
      indexShow = ((json['new_ep'] as Map<String, dynamic>)['index_show'] ?? '').toString();
    }
    return BangumiCard(
      seasonId: Formatters.flexibleInt(json['season_id']),
      title: Formatters.stripHtml(json['title']?.toString()),
      coverUrl: BiliUrl.image(json['cover']?.toString(), thumbnailWidth: 480),
      indexShow: indexShow,
      score: score,
      badge: (json['badge'] ?? '').toString(),
      progress: (json['progress'] ?? '').toString(),
    );
  }
}

class BangumiSeasonRef {
  const BangumiSeasonRef({required this.seasonId, required this.title});

  final int seasonId;
  final String title;
}

class BangumiEpisode {
  const BangumiEpisode({
    required this.episodeId,
    required this.aid,
    required this.cid,
    required this.bvid,
    required this.title,
    this.longTitle = '',
    this.badge = '',
    this.coverUrl,
  });

  final int episodeId;
  final int aid;
  final int cid;
  final String bvid;
  final String title;
  final String longTitle;
  final String badge;
  final String? coverUrl;

  String get displayTitle {
    if (longTitle.isEmpty) return title;
    return '$title · $longTitle';
  }
}

class BangumiDetail {
  const BangumiDetail({
    required this.seasonId,
    required this.title,
    this.coverUrl,
    this.evaluate = '',
    this.score,
    this.scoreCount = 0,
    this.indexShow = '',
    this.seasons = const [],
    this.episodes = const [],
    this.isFollowed = false,
  });

  final int seasonId;
  final String title;
  final String? coverUrl;
  final String evaluate;
  final String? score;
  final int scoreCount;
  final String indexShow;
  final List<BangumiSeasonRef> seasons;
  final List<BangumiEpisode> episodes;
  final bool isFollowed;
}

class BangumiPlaybackContext {
  const BangumiPlaybackContext({
    required this.seasonId,
    required this.seasonTitle,
    required this.episodes,
    required this.currentIndex,
  });

  final int seasonId;
  final String seasonTitle;
  final List<BangumiEpisode> episodes;
  final int currentIndex;

  BangumiEpisode get currentEpisode => episodes[currentIndex];
}

class BangumiTimelineEpisode {
  const BangumiTimelineEpisode({
    required this.seasonId,
    required this.episodeId,
    required this.title,
    this.coverUrl,
    this.pubIndex = '',
    this.pubTime = '',
  });

  final int seasonId;
  final int episodeId;
  final String title;
  final String? coverUrl;
  final String pubIndex;
  final String pubTime;
}

class BangumiTimelineDay {
  const BangumiTimelineDay({
    required this.date,
    required this.dayOfWeek,
    required this.isToday,
    required this.episodes,
  });

  final String date;
  final int dayOfWeek;
  final bool isToday;
  final List<BangumiTimelineEpisode> episodes;

  String get weekdayLabel {
    const names = ['', '周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final label = (dayOfWeek >= 1 && dayOfWeek <= 7) ? names[dayOfWeek] : '';
    return isToday ? '今天 · $date $label' : '$date $label';
  }
}

class LiveAreaGroup {
  const LiveAreaGroup({required this.id, required this.name});

  final int id;
  final String name;
}

class LiveRoomCard {
  const LiveRoomCard({
    required this.roomId,
    required this.uid,
    required this.title,
    this.coverUrl,
    this.areaName = '',
    this.uname = '',
    this.faceUrl,
    this.online = 0,
  });

  final int roomId;
  final int uid;
  final String title;
  final String? coverUrl;
  final String areaName;
  final String uname;
  final String? faceUrl;
  final int online;

  factory LiveRoomCard.fromJson(Map<String, dynamic> json) {
    final cover = (json['cover'] ?? json['user_cover'] ?? json['system_cover'])
        ?.toString();
    return LiveRoomCard(
      roomId: Formatters.flexibleInt(json['roomid'] ?? json['room_id']),
      uid: Formatters.flexibleInt(json['uid']),
      title: Formatters.stripHtml(json['title']?.toString()),
      coverUrl: BiliUrl.image(cover, thumbnailWidth: 640),
      areaName: (json['area_v2_name'] ?? json['area_name'] ?? json['cate_name'] ?? '')
          .toString(),
      uname: (json['uname'] ?? '').toString(),
      faceUrl: BiliUrl.image(
        (json['face'] ?? json['uface'])?.toString(),
        thumbnailWidth: 96,
      ),
      online: Formatters.flexibleInt(json['online']),
    );
  }
}

class LiveQualityOption {
  const LiveQualityOption({required this.qn, required this.desc});

  final int qn;
  final String desc;
}

class LiveStreamResult {
  const LiveStreamResult({
    required this.currentQn,
    required this.qualities,
    required this.candidateUrls,
  });

  final int currentQn;
  final List<LiveQualityOption> qualities;
  final List<String> candidateUrls;
}

class LiveRoomDetail {
  const LiveRoomDetail({
    required this.roomId,
    required this.uid,
    required this.title,
    required this.anchorName,
    this.anchorFace,
    this.areaName = '',
    this.online = 0,
    this.liveStatus = 0,
    this.coverUrl,
  });

  final int roomId;
  final int uid;
  final String title;
  final String anchorName;
  final String? anchorFace;
  final String areaName;
  final int online;
  final int liveStatus;
  final String? coverUrl;
}

class LiveDanmakuHost {
  const LiveDanmakuHost({
    required this.host,
    required this.wssPort,
  });

  final String host;
  final int wssPort;
}

class LiveDanmakuAuth {
  const LiveDanmakuAuth({
    required this.token,
    required this.hosts,
  });

  final String token;
  final List<LiveDanmakuHost> hosts;
}

class LiveChatMessage {
  const LiveChatMessage({
    required this.id,
    required this.user,
    required this.text,
    this.color = 0xFFFFFFFF,
    this.isSuperChat = false,
    this.price = 0,
  });

  final String id;
  final String user;
  final String text;
  final int color;
  final bool isSuperChat;
  final int price;
}

class DanmakuItem {
  const DanmakuItem({
    required this.id,
    required this.progressMs,
    required this.mode,
    required this.fontSize,
    required this.color,
    required this.midHash,
    required this.content,
    this.weight = 0,
    this.pool = 0,
    this.isSelf = false,
  });

  final int id;
  final int progressMs;
  final int mode; // 1,2,3 scroll RTL; 4 bottom; 5 top; 6 scroll LTR
  final int fontSize;
  final int color;
  final String midHash;
  final String content;
  final int weight;
  final int pool;
  final bool isSelf;
}

class SubtitleTrack {
  const SubtitleTrack({
    required this.id,
    required this.lan,
    required this.lanDoc,
    required this.url,
  });

  final int id;
  final String lan;
  final String lanDoc;
  final String url;
}

class SubtitleCue {
  const SubtitleCue({
    required this.from,
    required this.to,
    required this.content,
  });

  final double from;
  final double to;
  final String content;
}

class ViewPoint {
  const ViewPoint({
    required this.from,
    required this.to,
    required this.content,
    this.imgUrl,
  });

  final double from;
  final double to;
  final String content;
  final String? imgUrl;
}

class AISummaryPart {
  const AISummaryPart({required this.timestamp, required this.content});
  final int timestamp;
  final String content;
}

class AISummaryOutline {
  const AISummaryOutline({
    required this.title,
    required this.timestamp,
    this.parts = const [],
  });
  final String title;
  final int timestamp;
  final List<AISummaryPart> parts;
}

class AISummary {
  const AISummary({required this.summary, this.outlines = const []});
  final String summary;
  final List<AISummaryOutline> outlines;
}

class SponsorSegment {
  const SponsorSegment({
    required this.id,
    required this.start,
    required this.end,
    required this.category,
  });

  final String id;
  final double start;
  final double end;
  final String category;

  String get label {
    switch (category) {
      case 'sponsor':
        return '赞助广告';
      case 'intro':
        return '片头';
      case 'outro':
        return '片尾';
      case 'selfpromo':
        return '自我推广';
      case 'interaction':
        return '三连提醒';
      default:
        return '空降片段';
    }
  }
}

class VideoShot {
  const VideoShot({
    required this.images,
    required this.xLen,
    required this.yLen,
    required this.xSize,
    required this.ySize,
    required this.timestamps,
  });

  final List<String> images;
  final int xLen;
  final int yLen;
  final int xSize;
  final int ySize;
  final List<double> timestamps;
}

class PlayerExtras {
  const PlayerExtras({
    this.subtitles = const [],
    this.viewPoints = const [],
    this.lastPlayTimeSec = 0,
    this.lastPlayCid = 0,
  });

  final List<SubtitleTrack> subtitles;
  final List<ViewPoint> viewPoints;
  final int lastPlayTimeSec;
  final int lastPlayCid;
}
