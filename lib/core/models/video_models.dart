import '../utils/bili_url.dart';
import '../utils/formatters.dart';

class OwnerDTO {
  const OwnerDTO({this.mid = 0, this.name = '', this.face});

  final int mid;
  final String name;
  final String? face;

  factory OwnerDTO.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OwnerDTO();
    return OwnerDTO(
      mid: Formatters.flexibleInt(json['mid']),
      name: (json['name'] ?? '').toString(),
      face: BiliUrl.image(json['face']?.toString(), thumbnailWidth: 96),
    );
  }
}

class StatDTO {
  const StatDTO({
    this.view = 0,
    this.danmaku = 0,
    this.like = 0,
    this.reply = 0,
    this.favorite = 0,
    this.coin = 0,
    this.share = 0,
  });

  final int view;
  final int danmaku;
  final int like;
  final int reply;
  final int favorite;
  final int coin;
  final int share;

  factory StatDTO.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const StatDTO();
    return StatDTO(
      view: Formatters.flexibleInt(json['view']),
      danmaku: Formatters.flexibleInt(json['danmaku']),
      like: Formatters.flexibleInt(json['like']),
      reply: Formatters.flexibleInt(json['reply']),
      favorite: Formatters.flexibleInt(json['favorite']),
      coin: Formatters.flexibleInt(json['coin']),
      share: Formatters.flexibleInt(json['share']),
    );
  }
}

class VideoCard {
  const VideoCard({
    required this.bvid,
    required this.title,
    this.coverUrl,
    this.duration = 0,
    this.ownerName = '',
    this.ownerFaceUrl,
    this.views = 0,
    this.danmakus = 0,
    this.aid,
    this.ownerMid,
    this.dislikeTrackId,
    this.dislikeGoto,
  });

  final String bvid;
  final String title;
  final String? coverUrl;
  final int duration;
  final String ownerName;
  final String? ownerFaceUrl;
  final int views;
  final int danmakus;
  final int? aid;
  final int? ownerMid;
  final String? dislikeTrackId;
  final String? dislikeGoto;

  static VideoCard? fromItemJson(Map<String, dynamic> json) {
    final bvid = (json['bvid'] ?? '').toString().trim();
    final title = (json['title'] ?? '').toString().trim();
    if (bvid.isEmpty || title.isEmpty) return null;
    final owner =
        OwnerDTO.fromJson(json['owner'] is Map<String, dynamic> ? json['owner'] : null);
    final stat =
        StatDTO.fromJson(json['stat'] is Map<String, dynamic> ? json['stat'] : null);
    return VideoCard(
      bvid: bvid,
      title: title,
      coverUrl: BiliUrl.image(json['pic']?.toString(), thumbnailWidth: 640),
      duration: Formatters.flexibleInt(json['duration']),
      ownerName: owner.name,
      ownerFaceUrl: owner.face,
      views: stat.view,
      danmakus: stat.danmaku,
      aid: Formatters.flexibleIntOrNull(json['aid']),
      ownerMid: owner.mid > 0 ? owner.mid : null,
      dislikeGoto: json['goto']?.toString(),
    );
  }

  static VideoCard? fromSearchJson(Map<String, dynamic> json) {
    if ((json['type'] ?? '').toString() != 'video') return null;
    final bvid = (json['bvid'] ?? '').toString().trim();
    final title = Formatters.stripHtml(json['title']?.toString()).trim();
    if (bvid.isEmpty || title.isEmpty) return null;
    return VideoCard(
      bvid: bvid,
      title: title,
      coverUrl: BiliUrl.image(json['pic']?.toString(), thumbnailWidth: 640),
      duration: Formatters.parseMediaDuration(json['duration']?.toString()),
      ownerName: (json['author'] ?? '').toString(),
      views: Formatters.flexibleInt(json['play']),
      danmakus: Formatters.flexibleInt(json['danmaku']),
    );
  }

  static VideoCard? fromFavoriteJson(Map<String, dynamic> json) {
    final bvid = (json['bvid'] ?? '').toString().trim();
    final title = (json['title'] ?? '').toString().trim();
    if (bvid.isEmpty || title.isEmpty) return null;
    final upper =
        OwnerDTO.fromJson(json['upper'] is Map<String, dynamic> ? json['upper'] : null);
    final cnt = json['cnt_info'] is Map<String, dynamic>
        ? json['cnt_info'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return VideoCard(
      bvid: bvid,
      title: title,
      coverUrl: BiliUrl.image(json['cover']?.toString(), thumbnailWidth: 640),
      duration: Formatters.flexibleInt(json['duration']),
      ownerName: upper.name,
      ownerFaceUrl: upper.face,
      views: Formatters.flexibleInt(cnt['play']),
      danmakus: Formatters.flexibleInt(cnt['danmaku']),
      aid: Formatters.flexibleIntOrNull(json['id']),
      ownerMid: upper.mid > 0 ? upper.mid : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'bvid': bvid,
        'title': title,
        'coverUrl': coverUrl,
        'duration': duration,
        'ownerName': ownerName,
        'ownerFaceUrl': ownerFaceUrl,
        'views': views,
        'danmakus': danmakus,
        'aid': aid,
        'ownerMid': ownerMid,
      };

  factory VideoCard.fromJson(Map<String, dynamic> json) => VideoCard(
        bvid: (json['bvid'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        coverUrl: json['coverUrl']?.toString(),
        duration: Formatters.flexibleInt(json['duration']),
        ownerName: (json['ownerName'] ?? '').toString(),
        ownerFaceUrl: json['ownerFaceUrl']?.toString(),
        views: Formatters.flexibleInt(json['views']),
        danmakus: Formatters.flexibleInt(json['danmakus']),
        aid: Formatters.flexibleIntOrNull(json['aid']),
        ownerMid: Formatters.flexibleIntOrNull(json['ownerMid']),
      );
}

class VideoPageDTO {
  const VideoPageDTO({
    required this.cid,
    required this.page,
    required this.part,
    this.duration = 0,
    this.width = 0,
    this.height = 0,
  });

  final int cid;
  final int page;
  final String part;
  final int duration;
  final int width;
  final int height;

  factory VideoPageDTO.fromJson(Map<String, dynamic> json) {
    final dim = json['dimension'] is Map<String, dynamic>
        ? json['dimension'] as Map<String, dynamic>
        : const <String, dynamic>{};
    var w = Formatters.flexibleInt(dim['width']);
    var h = Formatters.flexibleInt(dim['height']);
    if (Formatters.flexibleInt(dim['rotate']) == 1) {
      final t = w;
      w = h;
      h = t;
    }
    return VideoPageDTO(
      cid: Formatters.flexibleInt(json['cid']),
      page: Formatters.flexibleInt(json['page']),
      part: (json['part'] ?? '').toString(),
      duration: Formatters.flexibleInt(json['duration']),
      width: w,
      height: h,
    );
  }
}

class UGCSeasonEpisodeDTO {
  const UGCSeasonEpisodeDTO({
    required this.id,
    required this.bvid,
    required this.title,
    this.aid,
    this.cid,
    this.coverUrl,
    this.duration = 0,
    this.views = 0,
    this.danmakus = 0,
  });

  final int id;
  final String bvid;
  final String title;
  final int? aid;
  final int? cid;
  final String? coverUrl;
  final int duration;
  final int views;
  final int danmakus;

  VideoCard toVideoCard() => VideoCard(
        bvid: bvid,
        title: title,
        coverUrl: coverUrl,
        duration: duration,
        views: views,
        danmakus: danmakus,
        aid: aid,
      );

  factory UGCSeasonEpisodeDTO.fromJson(Map<String, dynamic> json) {
    final arc = json['arc'] is Map<String, dynamic>
        ? json['arc'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final stat = arc['stat'] is Map<String, dynamic>
        ? arc['stat'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return UGCSeasonEpisodeDTO(
      id: Formatters.flexibleInt(json['id']),
      aid: Formatters.flexibleIntOrNull(json['aid']),
      cid: Formatters.flexibleIntOrNull(json['cid']),
      bvid: (json['bvid'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      coverUrl: BiliUrl.image(arc['pic']?.toString(), thumbnailWidth: 640),
      duration: Formatters.flexibleInt(arc['duration']),
      views: Formatters.flexibleInt(stat['view']),
      danmakus: Formatters.flexibleInt(stat['danmaku']),
    );
  }
}

class UGCSeasonDTO {
  const UGCSeasonDTO({
    required this.id,
    required this.title,
    this.coverUrl,
    this.epCount = 0,
    this.episodes = const [],
  });

  final int id;
  final String title;
  final String? coverUrl;
  final int epCount;
  final List<UGCSeasonEpisodeDTO> episodes;

  factory UGCSeasonDTO.fromJson(Map<String, dynamic> json) {
    final eps = <UGCSeasonEpisodeDTO>[];
    final sections = json['sections'];
    if (sections is List) {
      for (final sec in sections) {
        if (sec is Map<String, dynamic> && sec['episodes'] is List) {
          for (final ep in sec['episodes'] as List) {
            if (ep is Map<String, dynamic>) {
              eps.add(UGCSeasonEpisodeDTO.fromJson(ep));
            }
          }
        }
      }
    }
    return UGCSeasonDTO(
      id: Formatters.flexibleInt(json['id']),
      title: (json['title'] ?? '').toString(),
      coverUrl: BiliUrl.image(json['cover']?.toString(), thumbnailWidth: 640),
      epCount: Formatters.flexibleInt(json['ep_count']),
      episodes: eps,
    );
  }
}

class VideoDetail {
  const VideoDetail({
    required this.bvid,
    required this.aid,
    required this.cid,
    required this.title,
    this.pic,
    this.desc = '',
    this.pubdate = 0,
    this.duration = 0,
    this.owner = const OwnerDTO(),
    this.stat = const StatDTO(),
    this.pages = const [],
    this.ugcSeason,
    this.pubLocation,
  });

  final String bvid;
  final int aid;
  final int cid;
  final String title;
  final String? pic;
  final String desc;
  final int pubdate;
  final int duration;
  final OwnerDTO owner;
  final StatDTO stat;
  final List<VideoPageDTO> pages;
  final UGCSeasonDTO? ugcSeason;
  final String? pubLocation;

  VideoCard toVideoCard() => VideoCard(
        bvid: bvid,
        title: title,
        coverUrl: pic,
        duration: duration,
        ownerName: owner.name,
        ownerFaceUrl: owner.face,
        views: stat.view,
        danmakus: stat.danmaku,
        aid: aid,
        ownerMid: owner.mid > 0 ? owner.mid : null,
      );

  factory VideoDetail.fromJson(Map<String, dynamic> json) {
    final pagesJson = json['pages'];
    final pages = <VideoPageDTO>[];
    if (pagesJson is List) {
      for (final p in pagesJson) {
        if (p is Map<String, dynamic>) {
          pages.add(VideoPageDTO.fromJson(p));
        }
      }
    }
    final seasonJson = json['ugc_season'];
    return VideoDetail(
      bvid: (json['bvid'] ?? '').toString(),
      aid: Formatters.flexibleInt(json['aid']),
      cid: Formatters.flexibleInt(json['cid']),
      title: (json['title'] ?? '').toString(),
      pic: BiliUrl.image(json['pic']?.toString(), thumbnailWidth: 960),
      desc: (json['desc'] ?? '').toString(),
      pubdate: Formatters.flexibleInt(json['pubdate']),
      duration: Formatters.flexibleInt(json['duration']),
      owner: OwnerDTO.fromJson(
          json['owner'] is Map<String, dynamic> ? json['owner'] : null),
      stat: StatDTO.fromJson(
          json['stat'] is Map<String, dynamic> ? json['stat'] : null),
      pages: pages,
      ugcSeason: seasonJson is Map<String, dynamic>
          ? UGCSeasonDTO.fromJson(seasonJson)
          : null,
      pubLocation: Formatters.ipLocation(json['pub_location']?.toString()),
    );
  }
}

class QualityOption {
  const QualityOption({required this.qn, required this.label});

  final int qn;
  final String label;

  static String labelFor(int qn) {
    switch (qn) {
      case 129:
        return 'HDR Vivid';
      case 127:
        return '8K 超高清';
      case 126:
        return '杜比视界';
      case 125:
        return 'HDR 真彩';
      case 120:
        return '4K 超清';
      case 116:
        return '1080P60';
      case 112:
        return '1080P+';
      case 100:
        return '智能修复';
      case 80:
        return '1080P 高清';
      case 74:
        return '720P60';
      case 64:
        return '720P 高清';
      case 32:
        return '480P 清晰';
      case 16:
        return '360P 流畅';
      default:
        return '$qn';
    }
  }
}

class DASHStream {
  const DASHStream({
    required this.id,
    required this.baseUrl,
    this.backupUrls = const [],
    this.bandwidth = 0,
    this.codecid = 0,
    this.width = 0,
    this.height = 0,
    this.codecs = '',
    this.frameRate,
    this.source = 'standard',
  });

  final int id;
  final String baseUrl;
  final List<String> backupUrls;
  final int bandwidth;
  final int codecid;
  final int width;
  final int height;
  final String codecs;
  final double? frameRate;
  final String source;

  static double? _parseFrameRate(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      final d = raw.toDouble();
      return (d.isFinite && d >= 0.001 && d <= 1000) ? d : null;
    }
    final s = raw.toString().trim();
    if (s.isEmpty || s.length > 48) return null;
    if (s.contains('/')) {
      final parts = s.split('/');
      if (parts.length == 2) {
        final n = double.tryParse(parts[0]);
        final d = double.tryParse(parts[1]);
        if (n != null && d != null && d > 0) {
          final v = n / d;
          return (v.isFinite && v >= 0.001 && v <= 1000) ? v : null;
        }
      }
      return null;
    }
    final v = double.tryParse(s);
    return (v != null && v.isFinite && v >= 0.001 && v <= 1000) ? v : null;
  }

  static DASHStream? fromJson(Map<String, dynamic> json,
      {String source = 'standard'}) {
    final base = (json['baseUrl'] ?? json['base_url'] ?? '').toString();
    if (base.isEmpty) return null;
    final rawBackups = json['backupUrl'] ?? json['backup_url'];
    final backups = <String>[];
    if (rawBackups is List) {
      for (final b in rawBackups) {
        final s = b?.toString() ?? '';
        if (s.isNotEmpty) backups.add(s);
      }
    }
    return DASHStream(
      id: Formatters.flexibleInt(json['id']),
      baseUrl: base,
      backupUrls: backups,
      bandwidth: Formatters.flexibleInt(json['bandwidth']),
      codecid: Formatters.flexibleInt(json['codecid']),
      width: Formatters.flexibleInt(json['width']),
      height: Formatters.flexibleInt(json['height']),
      codecs: (json['codecs'] ?? '').toString(),
      frameRate: _parseFrameRate(json['frameRate'] ?? json['frame_rate']),
      source: source,
    );
  }
}

class DURLSegment {
  const DURLSegment({
    required this.order,
    required this.lengthMs,
    required this.url,
    this.backupUrls = const [],
  });

  final int order;
  final int lengthMs;
  final String url;
  final List<String> backupUrls;

  factory DURLSegment.fromJson(Map<String, dynamic> json) {
    final backups = <String>[];
    if (json['backup_url'] is List) {
      for (final b in json['backup_url'] as List) {
        final s = b?.toString() ?? '';
        if (s.isNotEmpty) backups.add(s);
      }
    }
    return DURLSegment(
      order: Formatters.flexibleInt(json['order']),
      lengthMs: Formatters.flexibleInt(json['length']),
      url: (json['url'] ?? '').toString(),
      backupUrls: backups,
    );
  }
}

class ClipInfo {
  const ClipInfo({
    required this.start,
    required this.end,
    required this.clipType,
    this.toastText = '',
  });

  final double start;
  final double end;
  final String clipType;
  final String toastText;

  factory ClipInfo.fromJson(Map<String, dynamic> json) => ClipInfo(
        start: (json['start'] is num ? (json['start'] as num).toDouble() : 0),
        end: (json['end'] is num ? (json['end'] as num).toDouble() : 0),
        clipType: (json['clipType'] ?? '').toString(),
        toastText: (json['toastText'] ?? '').toString(),
      );
}

class PlayURL {
  const PlayURL({
    this.quality = 0,
    this.acceptQualities = const [],
    this.videos = const [],
    this.audios = const [],
    this.durl = const [],
    this.clips = const [],
    this.isPreview = false,
  });

  final int quality;
  final List<QualityOption> acceptQualities;
  final List<DASHStream> videos;
  final List<DASHStream> audios;
  final List<DURLSegment> durl;
  final List<ClipInfo> clips;
  final bool isPreview;

  static int _codecRank(DASHStream s) {
    final c = s.codecs.toLowerCase();
    if (s.id == 126) {
      if (c.startsWith('dvh1')) return 5;
      if (c.startsWith('hvc1')) return 4;
      if (c.startsWith('dvhe') || c.startsWith('hev1')) return 3;
      if (c.startsWith('dav1') || c.startsWith('av01')) return 2;
      return s.codecid == 12 ? 3 : 1;
    }
    if (s.codecid == 7) return 2; // AVC best compatibility
    if (s.codecid == 12) return 1; // HEVC
    if (s.codecid == 13) return 0; // AV1
    return 0;
  }

  List<DASHStream> get sortedVideos {
    final copy = List<DASHStream>.from(videos);
    copy.sort((a, b) {
      final h = b.height.compareTo(a.height);
      if (h != 0) return h;
      final q = b.id.compareTo(a.id);
      if (q != 0) return q;
      final c = _codecRank(b).compareTo(_codecRank(a));
      if (c != 0) return c;
      return b.bandwidth.compareTo(a.bandwidth);
    });
    return copy;
  }

  DASHStream? get bestAudio {
    if (audios.isEmpty) return null;
    final copy = List<DASHStream>.from(audios);
    copy.sort((a, b) {
      // Prefer standard AAC (mp4a) first if bandwidth similar, or dolby/flac if tagged
      int rank(DASHStream s) {
        if (s.source == 'dolby') return 3;
        if (s.source == 'flac') return 2;
        return 1;
      }

      final r = rank(b).compareTo(rank(a));
      if (r != 0) return r;
      return b.bandwidth.compareTo(a.bandwidth);
    });
    return copy.first;
  }

  factory PlayURL.fromJson(Map<String, dynamic> json) {
    final opts = <QualityOption>[];
    final fmtMap = <int, String>{};
    if (json['support_formats'] is List) {
      for (final f in json['support_formats'] as List) {
        if (f is Map<String, dynamic>) {
          final qn = Formatters.flexibleInt(f['quality']);
          final desc = (f['new_description'] ?? f['display_desc'] ?? '').toString();
          if (qn > 0 && desc.isNotEmpty) fmtMap[qn] = desc;
        }
      }
    }
    final aq = json['accept_quality'];
    final ad = json['accept_description'];
    if (aq is List) {
      for (var i = 0; i < aq.length; i++) {
        final qn = Formatters.flexibleInt(aq[i]);
        final label = fmtMap[qn] ??
            (ad is List && i < ad.length ? ad[i].toString() : QualityOption.labelFor(qn));
        opts.add(QualityOption(qn: qn, label: label));
      }
    }

    final videos = <DASHStream>[];
    final audios = <DASHStream>[];
    if (json['dash'] is Map<String, dynamic>) {
      final dash = json['dash'] as Map<String, dynamic>;
      if (dash['video'] is List) {
        for (final v in dash['video'] as List) {
          if (v is Map<String, dynamic>) {
            final parsed = DASHStream.fromJson(v, source: 'video');
            if (parsed != null) videos.add(parsed);
          }
        }
      }
      if (dash['audio'] is List) {
        for (final a in dash['audio'] as List) {
          if (a is Map<String, dynamic>) {
            final parsed = DASHStream.fromJson(a, source: 'standard');
            if (parsed != null) audios.add(parsed);
          }
        }
      }
      if (dash['dolby'] is Map<String, dynamic>) {
        final dolby = dash['dolby'] as Map<String, dynamic>;
        if (dolby['audio'] is List) {
          for (final a in dolby['audio'] as List) {
            if (a is Map<String, dynamic>) {
              final parsed = DASHStream.fromJson(a, source: 'dolby');
              if (parsed != null) audios.add(parsed);
            }
          }
        }
      }
      if (dash['flac'] is Map<String, dynamic>) {
        final flac = dash['flac'] as Map<String, dynamic>;
        if (flac['audio'] is Map<String, dynamic>) {
          final parsed =
              DASHStream.fromJson(flac['audio'] as Map<String, dynamic>, source: 'flac');
          if (parsed != null) audios.add(parsed);
        }
      }
    }

    final durls = <DURLSegment>[];
    if (json['durl'] is List) {
      for (final d in json['durl'] as List) {
        if (d is Map<String, dynamic>) {
          durls.add(DURLSegment.fromJson(d));
        }
      }
    }

    final clips = <ClipInfo>[];
    if (json['clip_info_list'] is List) {
      for (final c in json['clip_info_list'] as List) {
        if (c is Map<String, dynamic>) {
          clips.add(ClipInfo.fromJson(c));
        }
      }
    }

    return PlayURL(
      quality: Formatters.flexibleInt(json['quality']),
      acceptQualities: opts,
      videos: videos,
      audios: audios,
      durl: durls,
      clips: clips,
      isPreview: Formatters.flexibleInt(json['is_preview']) == 1,
    );
  }
}

class SearchPage<T> {
  const SearchPage({
    required this.items,
    required this.page,
    required this.hasMore,
  });

  final List<T> items;
  final int page;
  final bool hasMore;
}

class HotSearchItem {
  const HotSearchItem({
    required this.keyword,
    required this.showName,
    this.iconUrl,
  });

  final String keyword;
  final String showName;
  final String? iconUrl;
}
