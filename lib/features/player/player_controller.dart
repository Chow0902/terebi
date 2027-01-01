import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' hide SubtitleTrack;
import 'package:media_kit_video/media_kit_video.dart';
import '../../core/models/media_models.dart';
import '../../core/models/social_models.dart';
import '../../core/models/video_models.dart';
import '../../core/network/bili_api_feed.dart';
import '../../core/network/bili_api_interactions.dart';
import '../../core/network/bili_api_media.dart';
import '../../core/network/bili_api_social.dart';
import '../../core/network/bili_http.dart';
import '../../core/storage/history_store.dart';
import '../../core/storage/settings_store.dart';
import '../../state/auth_store.dart';
import '../../state/playback_queue.dart';
import 'danmaku_parser.dart';

class TerebiPlayerController extends ChangeNotifier {
  TerebiPlayerController(
    VideoCard initialCard, {
    BangumiPlaybackContext? bangumiContext,
    int? startPage,
    this.onToast,
  })  : _card = initialCard,
        _bangumiContext = bangumiContext,
        _pendingStartPage = startPage,
        _currentEpisodeIndex = bangumiContext?.currentIndex ?? 0,
        _playbackRate = SettingsStore.shared.rememberPlaybackRate
            ? SettingsStore.shared.defaultPlaybackRate
            : 1.0 {
    player = Player(
      configuration: const PlayerConfiguration(title: 'Terebi'),
    );
    videoController = VideoController(player);
    _attachStreams();
  }

  late final Player player;
  late final VideoController videoController;
  final void Function(String message)? onToast;

  final List<StreamSubscription<dynamic>> _subs = [];
  bool _disposed = false;
  int _loadGen = 0;
  int _handledCompletionGen = -1;
  int? _pendingStartPage;

  VideoCard _card;
  VideoDetail? _detail;
  PlayURL? _playUrl;
  List<VideoCard> _related = const [];
  BangumiPlaybackContext? _bangumiContext;
  int _currentPageIndex = 0;
  int _currentEpisodeIndex = 0;
  int _currentQn = 80;

  bool _isLoading = true;
  String? _error;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffered = Duration.zero;
  double _playbackRate;

  bool _isFollowing = false;
  bool _isLiked = false;
  int _coinCount = 0;
  bool _isFavorited = false;
  bool _isInWatchLater = false;
  String? _onlineCount;
  double _videoAspectRatio = 16 / 9;

  List<CommentItem> _previewComments = const [];
  int _commentTotal = 0;
  bool _commentsLoading = false;
  bool _isLoadingAiSummary = false;

  List<DanmakuItem> _danmakuItems = const [];
  final Set<int> _loadedDanmakuSegments = {};
  final Set<int> _inFlightDanmakuSegments = {};
  int _danmakuAid = 0;
  int _danmakuCid = 0;

  List<SubtitleTrack> _subtitles = const [];
  int? _selectedSubtitleIndex;
  List<SubtitleCue> _subtitleCues = const [];
  String? _activeSubtitleText;

  List<ViewPoint> _viewPoints = const [];
  AISummary? _aiSummary;
  List<double> _energyCurve = const [];
  List<SponsorSegment> _sponsorSegments = const [];
  final Set<String> _skippedSponsorIds = {};

  String? _toastMessage;
  int? _resumeHintSec;

  bool _usingDash = false;
  bool _didFallbackToDurl = false;
  Duration _openStartPos = Duration.zero;
  DateTime _lastOpenAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _currentOpenCid = 0;
  int _lastHistoryReportSec = -100;

  // ---- Public Getters ----
  VideoCard get card => _card;
  VideoDetail? get detail => _detail;
  PlayURL? get playUrl => _playUrl;
  List<VideoCard> get related => _related;
  BangumiPlaybackContext? get bangumiContext => _bangumiContext;
  int get currentPageIndex => _currentPageIndex;
  int get currentEpisodeIndex => _currentEpisodeIndex;
  int get currentQn => _currentQn;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isPlaying => _isPlaying;
  Duration get position => _position;
  Duration get duration => _duration;
  Duration get buffered => _buffered;
  double get playbackRate => _playbackRate;
  bool get isFollowing => _isFollowing;
  bool get isLiked => _isLiked;
  int get coinCount => _coinCount;
  bool get isFavorited => _isFavorited;
  bool get isInWatchLater => _isInWatchLater;
  String? get onlineCount => _onlineCount;
  double get videoAspectRatio => _videoAspectRatio;
  List<CommentItem> get previewComments => _previewComments;
  int get commentTotal => _commentTotal;
  bool get commentsLoading => _commentsLoading;
  bool get isLoadingAiSummary => _isLoadingAiSummary;
  List<DanmakuItem> get danmakuItems => _danmakuItems;
  List<SubtitleTrack> get subtitles => _subtitles;
  int? get selectedSubtitleIndex => _selectedSubtitleIndex;
  String? get activeSubtitleText => _activeSubtitleText;
  List<ViewPoint> get viewPoints => _viewPoints;
  AISummary? get aiSummary => _aiSummary;
  List<double> get energyCurve => _energyCurve;
  List<SponsorSegment> get sponsorSegments => _sponsorSegments;
  String? get toastMessage => _toastMessage;
  int? get resumeHintSec => _resumeHintSec;

  int get _activeCid {
    if (_bangumiContext != null &&
        _currentEpisodeIndex >= 0 &&
        _currentEpisodeIndex < _bangumiContext!.episodes.length) {
      return _bangumiContext!.episodes[_currentEpisodeIndex].cid;
    }
    final d = _detail;
    if (d != null && d.pages.isNotEmpty) {
      final idx = _currentPageIndex.clamp(0, d.pages.length - 1);
      return d.pages[idx].cid;
    }
    return d?.cid ?? _currentOpenCid;
  }

  int get _activeAid {
    if (_bangumiContext != null &&
        _currentEpisodeIndex >= 0 &&
        _currentEpisodeIndex < _bangumiContext!.episodes.length) {
      final epAid = _bangumiContext!.episodes[_currentEpisodeIndex].aid;
      if (epAid > 0) return epAid;
    }
    return _detail?.aid ?? _card.aid ?? 0;
  }

  void clearToast() {
    if (_toastMessage == null) return;
    _toastMessage = null;
    _notify();
  }

  void _emitToast(String message) {
    _toastMessage = message;
    onToast?.call(message);
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _attachStreams() {
    _subs.add(player.stream.playing.listen((playing) {
      if (_disposed) return;
      final wasPlaying = _isPlaying;
      _isPlaying = playing;
      if (wasPlaying && !playing) {
        _reportHistoryIfNeeded(force: true);
      }
      _notify();
    }));

    _subs.add(player.stream.position.listen((pos) {
      if (_disposed) return;
      _position = pos;
      _updateActiveSubtitle(pos);
      _checkSponsorSkip(pos);
      _prefetchDanmakuAround(pos.inSeconds);
      _reportHistoryIfNeeded(force: false);
      _notify();
    }));

    _subs.add(player.stream.duration.listen((dur) {
      if (_disposed) return;
      if (dur > Duration.zero) {
        _duration = dur;
        _notify();
      }
    }));

    _subs.add(player.stream.buffer.listen((buf) {
      if (_disposed) return;
      _buffered = buf;
      _notify();
    }));

    _subs.add(player.stream.rate.listen((rate) {
      if (_disposed) return;
      if ((rate - _playbackRate).abs() > 0.001) {
        _playbackRate = rate;
        _notify();
      }
    }));

    _subs.add(player.stream.completed.listen((completed) {
      if (_disposed || !completed) return;
      handleVideoCompleted();
    }));

    _subs.add(player.stream.error.listen((err) {
      if (_disposed || err.trim().isEmpty) return;
      final nearOpen = DateTime.now().difference(_lastOpenAt) <
              const Duration(seconds: 8) &&
          _position < _openStartPos + const Duration(seconds: 2);
      if (_usingDash && !_didFallbackToDurl && nearOpen) {
        _fallbackToProgressive(
          _loadGen,
          startAt: _openStartPos > Duration.zero ? _openStartPos : _position,
        );
      }
    }));

    _subs.add(player.stream.videoParams.listen((params) {
      if (_disposed) return;
      final w = params.dw ?? params.w ?? 0;
      final h = params.dh ?? params.h ?? 0;
      if (w > 0 && h > 0) {
        final ratio = (w / h).clamp(0.45, 2.4).toDouble();
        if ((ratio - _videoAspectRatio).abs() > 0.02) {
          _videoAspectRatio = ratio;
          _notify();
        }
      }
    }));
  }

  Future<void> _ensureNativeHeaders() async {
    final platform = player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty('referrer', BiliHeaders.referer);
        await platform.setProperty('user-agent', BiliHeaders.userAgent);
        await platform.setProperty(
            'http-header-fields', 'Origin: ${BiliHeaders.origin}');
        await platform.setProperty('cache', 'yes');
        await platform.setProperty('demuxer-max-bytes', '67108864');
        await platform.setProperty('demuxer-max-back-bytes', '33554432');
        await platform.setProperty(
          'demuxer-lavf-o',
          'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5',
        );
        await platform.setProperty('video-sync', 'audio');
        await platform.setProperty('hr-seek', 'no');
      } catch (_) {}
    }
  }

  // ---- Lifecycle / Loading ----

  Future<void> load() async {
    final gen = ++_loadGen;
    _handledCompletionGen = -1;
    _isLoading = true;
    _error = null;
    _resumeHintSec = null;
    _activeSubtitleText = null;
    _subtitleCues = const [];
    _selectedSubtitleIndex = null;
    _subtitles = const [];
    _viewPoints = const [];
    _aiSummary = null;
    _energyCurve = const [];
    _sponsorSegments = const [];
    _skippedSponsorIds.clear();
    _danmakuItems = const [];
    _loadedDanmakuSegments.clear();
    _inFlightDanmakuSegments.clear();
    _onlineCount = null;
    _isFollowing = false;
    _isLiked = false;
    _coinCount = 0;
    _isFavorited = false;
    _isInWatchLater = false;
    _videoAspectRatio = 16 / 9;
    _previewComments = const [];
    _commentTotal = 0;
    _commentsLoading = true;
    _isLoadingAiSummary = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _buffered = Duration.zero;
    _lastHistoryReportSec = -100;
    _notify();

    try {
      PlaybackQueue.shared.syncCurrent(_card.bvid);

      // Load video detail (for regular video or bangumi metadata).
      VideoDetail? fetchedDetail;
      if (_card.bvid.isNotEmpty) {
        try {
          fetchedDetail = await BiliApiFeed.detail(_card.bvid);
        } catch (e) {
          if (_bangumiContext == null) rethrow;
        }
      }
      if (_disposed || gen != _loadGen) return;

      _detail = fetchedDetail;
      if (fetchedDetail != null) {
        _card = fetchedDetail.toVideoCard();
      }

      // Resolve initial page index (startPage is 1-indexed when supplied).
      if (_bangumiContext == null && fetchedDetail != null) {
        final pages = fetchedDetail.pages;
        if (_pendingStartPage != null &&
            _pendingStartPage! >= 1 &&
            _pendingStartPage! <= pages.length) {
          _currentPageIndex = _pendingStartPage! - 1;
        } else {
          _currentPageIndex = 0;
        }
        _pendingStartPage = null;
      }

      final cid = _activeCid;
      final aid = _activeAid;
      if (cid <= 0) {
        throw const APIError(-1, '未找到可播放的视频分P');
      }

      // Check local resume hint before opening.
      final localEntry = HistoryStore.shared.entryFor(_card.bvid);
      if (localEntry != null &&
          localEntry.progress >= 5 &&
          !localEntry.isFinished) {
        _resumeHintSec = localEntry.progress;
      }

      final targetQn = _preferredInitialQn();
      await _openStreamForCurrent(
        gen: gen,
        cid: cid,
        targetQn: targetQn,
        startAt: Duration.zero,
        allowFallback: true,
      );
      if (_disposed || gen != _loadGen) return;

      _isLoading = false;
      _notify();

      // Fetch sidecar data concurrently without blocking playback start.
      unawaited(_loadSidecars(gen: gen, aid: aid, cid: cid));
    } catch (e) {
      if (_disposed || gen != _loadGen) return;
      _isLoading = false;
      _error = e.toString();
      _notify();
    }
  }

  Future<void> playVideo(
    VideoCard card, {
    BangumiPlaybackContext? bangumiContext,
  }) async {
    _reportHistoryIfNeeded(force: true);
    _card = card;
    _bangumiContext = bangumiContext;
    _currentEpisodeIndex = bangumiContext?.currentIndex ?? 0;
    _currentPageIndex = 0;
    _pendingStartPage = null;
    await load();
  }

  Future<void> switchPage(int pageIndex) async {
    final d = _detail;
    if (d == null || pageIndex < 0 || pageIndex >= d.pages.length) return;
    if (pageIndex == _currentPageIndex && !_isLoading) return;
    _reportHistoryIfNeeded(force: true);
    _currentPageIndex = pageIndex;
    final gen = ++_loadGen;
    _handledCompletionGen = -1;
    _isLoading = true;
    _error = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    _buffered = Duration.zero;
    _activeSubtitleText = null;
    _subtitleCues = const [];
    _selectedSubtitleIndex = null;
    _danmakuItems = const [];
    _loadedDanmakuSegments.clear();
    _inFlightDanmakuSegments.clear();
    _lastHistoryReportSec = -100;
    _notify();

    try {
      final page = d.pages[pageIndex];
      await _openStreamForCurrent(
        gen: gen,
        cid: page.cid,
        targetQn: _preferredInitialQn(),
        startAt: Duration.zero,
        allowFallback: true,
      );
      if (_disposed || gen != _loadGen) return;
      _isLoading = false;
      _notify();
      unawaited(_loadSidecars(gen: gen, aid: d.aid, cid: page.cid));
    } catch (e) {
      if (_disposed || gen != _loadGen) return;
      _isLoading = false;
      _error = e.toString();
      _notify();
    }
  }

  Future<void> switchEpisode(int index) async {
    final ctx = _bangumiContext;
    if (ctx == null || index < 0 || index >= ctx.episodes.length) return;
    _reportHistoryIfNeeded(force: true);
    _currentEpisodeIndex = index;
    _bangumiContext = BangumiPlaybackContext(
      seasonId: ctx.seasonId,
      seasonTitle: ctx.seasonTitle,
      episodes: ctx.episodes,
      currentIndex: index,
    );
    final ep = ctx.episodes[index];
    _card = VideoCard(
      bvid: ep.bvid,
      aid: ep.aid > 0 ? ep.aid : null,
      title: ep.displayTitle,
      coverUrl: ep.coverUrl,
      ownerName: ctx.seasonTitle,
    );
    _currentPageIndex = 0;
    _pendingStartPage = null;
    await load();
  }

  Future<void> switchQuality(int qn) async {
    if (_disposed) return;
    final cid = _activeCid;
    if (cid <= 0) return;
    final resumeAt = _position;
    final gen = _loadGen;
    try {
      await _openStreamForCurrent(
        gen: gen,
        cid: cid,
        targetQn: qn,
        startAt: resumeAt,
        allowFallback: true,
      );
      if (_disposed || gen != _loadGen) return;
      _emitToast('已切换至 ${QualityOption.labelFor(_currentQn)}');
    } catch (e) {
      if (_disposed || gen != _loadGen) return;
      _emitToast('清晰度切换失败：$e');
    }
  }

  int _preferredInitialQn() {
    final pref = SettingsStore.shared.preferredQn;
    if (pref > 0) return pref;
    return AuthStore.shared.isLoggedIn ? 80 : 64;
  }

  Future<PlayURL> _fetchPlayUrl({
    required int cid,
    required int qn,
    int fnval = 4048,
    String? platform,
  }) {
    final ctx = _bangumiContext;
    if (ctx != null &&
        _currentEpisodeIndex >= 0 &&
        _currentEpisodeIndex < ctx.episodes.length) {
      final ep = ctx.episodes[_currentEpisodeIndex];
      return BiliApiMedia.pgcPlayUrl(
        epId: ep.episodeId,
        cid: cid,
        qn: qn,
        fnval: fnval,
      );
    }
    return BiliApiFeed.playUrl(
      bvid: _card.bvid,
      cid: cid,
      qn: qn,
      fnval: fnval,
      platform: platform,
    );
  }

  Future<void> _openStreamForCurrent({
    required int gen,
    required int cid,
    required int targetQn,
    required Duration startAt,
    required bool allowFallback,
  }) async {
    _currentOpenCid = cid;
    _didFallbackToDurl = false;
    _openStartPos = startAt;
    _lastOpenAt = DateTime.now();

    PlayURL fetched;
    try {
      fetched = await _fetchPlayUrl(cid: cid, qn: targetQn, fnval: 4048);
    } catch (e) {
      if (!allowFallback) rethrow;
      await _fallbackToProgressive(gen, startAt: startAt, requestedQn: targetQn);
      return;
    }
    if (_disposed || gen != _loadGen) return;
    _playUrl = fetched;

    final videos = fetched.sortedVideos;
    if (videos.isNotEmpty) {
      DASHStream chosen = videos.first;
      for (final v in videos) {
        if (v.id == targetQn) {
          chosen = v;
          break;
        }
      }
      _currentQn = chosen.id > 0 ? chosen.id : fetched.quality;
      final videoUrl =
          SettingsStore.shared.rewriteVideoUrl(chosen.baseUrl, chosen.backupUrls);
      final audio = fetched.bestAudio;
      final audioUrl = audio != null
          ? SettingsStore.shared.rewriteVideoUrl(audio.baseUrl, audio.backupUrls)
          : null;

      _usingDash = true;
      try {
        await _ensureNativeHeaders();
        // Open paused first so external DASH audio attaches cleanly before playback starts.
        await player.open(
          Media(
            videoUrl,
            httpHeaders: BiliHeaders.mediaHeaders,
            start: startAt > Duration.zero ? startAt : null,
          ),
          play: false,
        );
        if (_disposed || gen != _loadGen) return;
        if (audioUrl != null && audioUrl.isNotEmpty) {
          await player.setAudioTrack(
            AudioTrack.uri(audioUrl, title: 'audio', language: 'zh'),
          );
        }
        if (startAt > Duration.zero) {
          await player.seek(startAt);
        }
        await player.setRate(_playbackRate);
        await player.play();
        if (fetched.isPreview) {
          _emitToast('当前为试看片段');
        }
        return;
      } catch (_) {
        if (!allowFallback) rethrow;
        await _fallbackToProgressive(gen, startAt: startAt, requestedQn: targetQn);
        return;
      }
    }

    if (fetched.durl.isNotEmpty) {
      final seg = fetched.durl.first;
      final url = SettingsStore.shared.rewriteVideoUrl(seg.url, seg.backupUrls);
      _currentQn = fetched.quality > 0 ? fetched.quality : targetQn;
      _usingDash = false;
      await _ensureNativeHeaders();
      await player.open(
        Media(
          url,
          httpHeaders: BiliHeaders.mediaHeaders,
          start: startAt > Duration.zero ? startAt : null,
        ),
        play: true,
      );
      if (_disposed || gen != _loadGen) return;
      await player.setRate(_playbackRate);
      return;
    }

    if (allowFallback) {
      await _fallbackToProgressive(gen, startAt: startAt, requestedQn: targetQn);
      return;
    }
    throw const APIError(-1, '未获取到有效播放地址');
  }

  Future<void> _fallbackToProgressive(
    int gen, {
    Duration startAt = Duration.zero,
    int? requestedQn,
  }) async {
    if (_disposed || gen != _loadGen || _didFallbackToDurl) return;
    _didFallbackToDurl = true;
    _usingDash = false;

    final cid = _currentOpenCid > 0 ? _currentOpenCid : _activeCid;
    if (cid <= 0) return;
    final qn = math.min(requestedQn ?? _currentQn, 80);

    try {
      PlayURL prog;
      if (_bangumiContext != null) {
        try {
          prog = await _fetchPlayUrl(cid: cid, qn: qn, fnval: 1);
        } catch (_) {
          prog = await BiliApiFeed.playUrl(
            bvid: _card.bvid,
            cid: cid,
            qn: qn,
            fnval: 1,
            platform: 'html5',
          );
        }
      } else {
        prog = await BiliApiFeed.playUrl(
          bvid: _card.bvid,
          cid: cid,
          qn: qn,
          fnval: 1,
          platform: 'html5',
        );
      }
      if (_disposed || gen != _loadGen) return;
      if (prog.durl.isEmpty) {
        _error = '播放失败：未找到兼容的播放流';
        _isLoading = false;
        _notify();
        return;
      }
      _playUrl = prog;
      _currentQn = prog.quality > 0 ? prog.quality : qn;
      final seg = prog.durl.first;
      final url = SettingsStore.shared.rewriteVideoUrl(seg.url, seg.backupUrls);
      await _ensureNativeHeaders();
      await player.open(
        Media(
          url,
          httpHeaders: BiliHeaders.mediaHeaders,
          start: startAt > Duration.zero ? startAt : null,
        ),
        play: true,
      );
      if (_disposed || gen != _loadGen) return;
      await player.setRate(_playbackRate);
      _isLoading = false;
      _error = null;
      _notify();
    } catch (e) {
      if (_disposed || gen != _loadGen) return;
      _error = '播放失败：$e';
      _isLoading = false;
      _notify();
    }
  }

  // ---- Sidecar Data ----

  Future<void> _loadSidecars({
    required int gen,
    required int aid,
    required int cid,
  }) async {
    _danmakuAid = aid;
    _danmakuCid = cid;
    _loadedDanmakuSegments.clear();
    _inFlightDanmakuSegments.clear();
    _danmakuItems = const [];

    unawaited(_fetchDanmakuSegment(gen: gen, aid: aid, cid: cid, segmentIndex: 1));

    final bvid = _card.bvid;

    final futures = <Future<void>>[
      if (bvid.isNotEmpty)
        BiliApiFeed.related(bvid).then((list) {
          if (_disposed || gen != _loadGen) return;
          _related = list;
          _notify();
        }).catchError((_) {}),
      if (bvid.isNotEmpty)
        BiliApiMedia.playerExtras(bvid: bvid, cid: cid).then((extras) {
          if (_disposed || gen != _loadGen) return;
          _subtitles = extras.subtitles;
          _viewPoints = extras.viewPoints;
          if (_resumeHintSec == null &&
              extras.lastPlayTimeSec >= 5 &&
              (extras.lastPlayCid == 0 || extras.lastPlayCid == cid) &&
              (_duration.inSeconds == 0 ||
                  extras.lastPlayTimeSec < _duration.inSeconds - 10)) {
            _resumeHintSec = extras.lastPlayTimeSec;
          }
          _notify();
        }).catchError((_) {}),
      if (bvid.isNotEmpty)
        BiliApiMedia.onlineCount(bvid: bvid, cid: cid).then((count) {
          if (_disposed || gen != _loadGen) return;
          _onlineCount = count;
          _notify();
        }).catchError((_) {}),
      if (aid > 0)
        BiliApiSocial.comments(oid: aid, type: 1, sort: 2).then((res) {
          if (_disposed || gen != _loadGen) return;
          final merged = <CommentItem>[];
          final seen = <int>{};
          if (res.topComment != null && seen.add(res.topComment!.rpid)) {
            merged.add(res.topComment!);
          }
          for (final item in res.items) {
            if (seen.add(item.rpid)) {
              merged.add(item);
              if (merged.length >= 6) break;
            }
          }
          _previewComments = merged;
          _commentTotal =
              res.totalCount > 0 ? res.totalCount : (_detail?.stat.reply ?? 0);
          _commentsLoading = false;
          _notify();
        }).catchError((_) {
          if (_disposed || gen != _loadGen) return;
          _commentsLoading = false;
          _notify();
        }),
      BiliApiMedia.highEnergyCurve(cid).then((curve) {
        if (_disposed || gen != _loadGen) return;
        _energyCurve = curve;
        _notify();
      }).catchError((_) {}),
      if (bvid.isNotEmpty && SettingsStore.shared.allowsSponsorBlockLookup)
        BiliApiMedia.sponsorSegments(bvid).then((segs) {
          if (_disposed || gen != _loadGen) return;
          _sponsorSegments = segs;
          _notify();
        }).catchError((_) {}),
      refreshRelation(),
    ];

    await Future.wait(futures);
  }

  void _prefetchDanmakuAround(int posSec) {
    if (_danmakuCid <= 0 || _danmakuAid <= 0) return;
    final seg = (posSec ~/ 360) + 1;
    final gen = _loadGen;
    _fetchDanmakuSegment(
      gen: gen,
      aid: _danmakuAid,
      cid: _danmakuCid,
      segmentIndex: seg,
    );
    final durSec = _duration.inSeconds;
    if (durSec <= 0 || seg * 360 < durSec) {
      _fetchDanmakuSegment(
        gen: gen,
        aid: _danmakuAid,
        cid: _danmakuCid,
        segmentIndex: seg + 1,
      );
    }
  }

  Future<void> _fetchDanmakuSegment({
    required int gen,
    required int aid,
    required int cid,
    required int segmentIndex,
  }) async {
    if (segmentIndex < 1 || aid <= 0 || cid <= 0) return;
    if (_loadedDanmakuSegments.contains(segmentIndex) ||
        _inFlightDanmakuSegments.contains(segmentIndex)) {
      return;
    }
    _inFlightDanmakuSegments.add(segmentIndex);
    try {
      final bytes = await BiliApiMedia.danmakuSegmentBytes(
        aid: aid,
        cid: cid,
        segmentIndex: segmentIndex,
      );
      if (_disposed || gen != _loadGen || cid != _danmakuCid) return;
      _loadedDanmakuSegments.add(segmentIndex);
      final parsed = DanmakuParser.parseSegment(bytes);
      if (parsed.isEmpty) return;

      final seenIds = <int>{};
      final merged = <DanmakuItem>[];
      for (final item in _danmakuItems) {
        if (item.isSelf || item.id == 0 || seenIds.add(item.id)) {
          merged.add(item);
        }
      }
      for (final item in parsed) {
        if (item.id == 0 || seenIds.add(item.id)) {
          merged.add(item);
        }
      }
      merged.sort((a, b) => a.progressMs.compareTo(b.progressMs));
      _danmakuItems = merged;
      _notify();
    } catch (_) {
      // Allow retry later if transient failure.
    } finally {
      _inFlightDanmakuSegments.remove(segmentIndex);
    }
  }

  // ---- Subtitles ----

  Future<void> selectSubtitle(int? index) async {
    if (index == null || index < 0 || index >= _subtitles.length) {
      _selectedSubtitleIndex = null;
      _subtitleCues = const [];
      _activeSubtitleText = null;
      _notify();
      return;
    }
    final gen = _loadGen;
    _selectedSubtitleIndex = index;
    _activeSubtitleText = null;
    _notify();
    try {
      final cues = await BiliApiMedia.subtitleCues(_subtitles[index].url);
      if (_disposed || gen != _loadGen || _selectedSubtitleIndex != index) {
        return;
      }
      cues.sort((a, b) => a.from.compareTo(b.from));
      _subtitleCues = cues;
      _updateActiveSubtitle(_position);
      _notify();
    } catch (_) {
      if (_disposed || gen != _loadGen) return;
      _emitToast('字幕加载失败');
    }
  }

  void _updateActiveSubtitle(Duration pos) {
    if (_subtitleCues.isEmpty) {
      if (_activeSubtitleText != null) _activeSubtitleText = null;
      return;
    }
    final sec = pos.inMilliseconds / 1000.0;
    String? found;
    // Binary search for the last cue with from <= sec.
    var lo = 0;
    var hi = _subtitleCues.length - 1;
    var candidate = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (_subtitleCues[mid].from <= sec) {
        candidate = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    if (candidate >= 0) {
      for (var i = candidate; i >= 0 && i >= candidate - 2; i--) {
        final cue = _subtitleCues[i];
        if (sec >= cue.from && sec <= cue.to) {
          found = cue.content;
          break;
        }
      }
    }
    if (found != _activeSubtitleText) {
      _activeSubtitleText = found;
    }
  }

  // ---- SponsorBlock ----

  void _checkSponsorSkip(Duration pos) {
    if (_sponsorSegments.isEmpty ||
        !SettingsStore.shared.allowsSponsorBlockLookup) {
      return;
    }
    final sec = pos.inMilliseconds / 1000.0;
    for (final seg in _sponsorSegments) {
      if (_skippedSponsorIds.contains(seg.id)) continue;
      if (sec >= seg.start && sec < seg.end - 0.5) {
        _skippedSponsorIds.add(seg.id);
        final target = Duration(milliseconds: (seg.end * 1000).round());
        unawaited(seek(target));
        _emitToast('已跳过${seg.label}');
        break;
      }
    }
  }

  // ---- Playback Controls ----

  Future<void> togglePlay() async {
    if (_disposed) return;
    await player.playOrPause();
  }

  Future<void> seek(Duration pos) async {
    if (_disposed) return;
    var target = pos;
    if (target < Duration.zero) target = Duration.zero;
    if (_duration > Duration.zero && target > _duration) {
      target = _duration;
    }
    _position = target;
    _updateActiveSubtitle(target);
    _prefetchDanmakuAround(target.inSeconds);
    _notify();
    await player.seek(target);
  }

  Future<void> seekRelative(int seconds) async {
    await seek(_position + Duration(seconds: seconds));
  }

  Future<void> setRate(double rate) async {
    final clamped = rate.clamp(0.25, 4.0);
    _playbackRate = clamped;
    _notify();
    await player.setRate(clamped);
    if (SettingsStore.shared.rememberPlaybackRate) {
      await SettingsStore.shared.update(() {
        SettingsStore.shared.defaultPlaybackRate = clamped;
      });
    }
  }

  Future<void> handleVideoCompleted() async {
    if (_disposed || _handledCompletionGen == _loadGen) return;
    _handledCompletionGen = _loadGen;
    _reportHistoryIfNeeded(force: true);

    final mode = SettingsStore.shared.endOfPlaybackMode;
    switch (mode) {
      case EndOfPlaybackMode.pause:
        return;
      case EndOfPlaybackMode.loop:
        _handledCompletionGen = -1;
        await seek(Duration.zero);
        await player.play();
        return;
      case EndOfPlaybackMode.autoNext:
        await _playNextInSequence(allowRelated: false);
        return;
      case EndOfPlaybackMode.autoRelated:
        await _playNextInSequence(allowRelated: true);
        return;
    }
  }

  Future<void> _playNextInSequence({required bool allowRelated}) async {
    final d = _detail;
    if (_bangumiContext == null &&
        d != null &&
        _currentPageIndex + 1 < d.pages.length) {
      await switchPage(_currentPageIndex + 1);
      return;
    }
    final ctx = _bangumiContext;
    if (ctx != null && _currentEpisodeIndex + 1 < ctx.episodes.length) {
      await switchEpisode(_currentEpisodeIndex + 1);
      return;
    }
    final nextQueue = PlaybackQueue.shared.nextVideo();
    if (nextQueue != null) {
      await playVideo(nextQueue);
      return;
    }
    if (allowRelated && _related.isNotEmpty) {
      await playVideo(_related.first);
    }
  }

  // ---- History Reporting ----

  void _reportHistoryIfNeeded({required bool force}) {
    if (SettingsStore.shared.incognitoMode) return;
    final bvid = _card.bvid;
    if (bvid.isEmpty) return;
    final sec = _position.inSeconds;
    if (sec < 3) return;
    if (!force && (sec - _lastHistoryReportSec).abs() < 10) return;
    _lastHistoryReportSec = sec;

    final cid = _activeCid;
    final aid = _activeAid;
    final dur = _duration.inSeconds > 0
        ? _duration.inSeconds
        : (_detail?.duration ?? _card.duration);

    unawaited(HistoryStore.shared.record(HistoryEntry(
      bvid: bvid,
      aid: aid > 0 ? aid : null,
      cid: cid > 0 ? cid : null,
      title: _detail?.title ?? _card.title,
      coverUrl: _detail?.pic ?? _card.coverUrl,
      ownerName: _detail?.owner.name ?? _card.ownerName,
      ownerMid: (_detail?.owner.mid ?? _card.ownerMid),
      duration: dur,
      progress: sec,
      updatedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    )));

    if (AuthStore.shared.isLoggedIn &&
        SettingsStore.shared.cloudHistorySync &&
        aid > 0 &&
        cid > 0) {
      unawaited(BiliApiInteractions.reportHistory(
        aid: aid,
        cid: cid,
        progress: sec,
      ));
    }
  }

  // ---- Interactions & Social ----

  Future<void> refreshRelation() async {
    if (!AuthStore.shared.isLoggedIn) return;
    final bvid = _card.bvid;
    final aid = _activeAid;
    final upMid = _detail?.owner.mid ?? _card.ownerMid ?? 0;
    final gen = _loadGen;

    try {
      if (bvid.isNotEmpty && aid > 0) {
        final rel = await BiliApiInteractions.videoRelation(bvid: bvid, aid: aid);
        if (_disposed || gen != _loadGen) return;
        _isLiked = rel.like;
        _coinCount = rel.coin;
        _isFavorited = rel.favorite;
      }
      if (upMid > 0) {
        final following = await BiliApiInteractions.isFollowing(upMid);
        if (_disposed || gen != _loadGen) return;
        _isFollowing = following;
      }
      _notify();
    } catch (_) {}
  }

  Future<void> toggleLike() async {
    if (!AuthStore.shared.isLoggedIn) {
      _emitToast('请先登录');
      return;
    }
    final next = !_isLiked;
    _isLiked = next;
    _notify();
    try {
      await BiliApiInteractions.setLike(_card.bvid, like: next);
      _emitToast(next ? '已点赞' : '已取消点赞');
    } catch (e) {
      _isLiked = !next;
      _emitToast('操作失败：$e');
    }
  }

  Future<void> addCoin(int count) async {
    if (!AuthStore.shared.isLoggedIn) {
      _emitToast('请先登录');
      return;
    }
    if (_coinCount >= 2) {
      _emitToast('已投满 2 枚硬币');
      return;
    }
    final multiply = count.clamp(1, 2 - _coinCount);
    try {
      await BiliApiInteractions.addCoins(_card.bvid, multiply: multiply);
      _coinCount = (_coinCount + multiply).clamp(0, 2);
      _emitToast('已投 $multiply 枚硬币');
    } catch (e) {
      _emitToast('投币失败：$e');
    }
  }

  Future<void> doTriple() async {
    if (!AuthStore.shared.isLoggedIn) {
      _emitToast('请先登录');
      return;
    }
    try {
      final res = await BiliApiInteractions.triple(_card.bvid);
      if (res['like'] == true) _isLiked = true;
      if (res['coin'] == true) _coinCount = math.max(_coinCount, 2);
      if (res['fav'] == true) _isFavorited = true;
      _emitToast('一键三连成功');
    } catch (e) {
      _emitToast('三连失败：$e');
    }
  }

  Future<void> toggleFollow() async {
    if (!AuthStore.shared.isLoggedIn) {
      _emitToast('请先登录');
      return;
    }
    final upMid = _detail?.owner.mid ?? _card.ownerMid ?? 0;
    if (upMid <= 0) return;
    final next = !_isFollowing;
    _isFollowing = next;
    _notify();
    try {
      await BiliApiInteractions.setFollowing(upMid, follow: next);
      _emitToast(next ? '已关注 UP 主' : '已取消关注');
    } catch (e) {
      _isFollowing = !next;
      _emitToast('操作失败：$e');
    }
  }

  Future<void> addToWatchLater() async {
    if (!AuthStore.shared.isLoggedIn) {
      _emitToast('请先登录');
      return;
    }
    try {
      await BiliApiInteractions.addWatchLater(_card.bvid);
      _isInWatchLater = true;
      _emitToast('已添加到稍后再看');
    } catch (e) {
      _emitToast('添加失败：$e');
    }
  }

  Future<void> toggleWatchLater() async {
    if (!AuthStore.shared.isLoggedIn) {
      _emitToast('请先登录');
      return;
    }
    if (_isInWatchLater) {
      final aid = _activeAid;
      if (aid <= 0) return;
      try {
        await BiliApiInteractions.removeWatchLater(aid);
        _isInWatchLater = false;
        _emitToast('已从稍后再看移除');
      } catch (e) {
        _emitToast('操作失败：$e');
      }
    } else {
      await addToWatchLater();
    }
  }

  Future<void> loadAiSummaryIfNeeded() async {
    if (_aiSummary != null || _isLoadingAiSummary) return;
    final bvid = _card.bvid;
    final cid = _activeCid;
    final upMid = _detail?.owner.mid ?? _card.ownerMid ?? 0;
    if (bvid.isEmpty || cid <= 0 || upMid <= 0) return;
    final gen = _loadGen;
    _isLoadingAiSummary = true;
    _notify();
    try {
      final s = await BiliApiMedia.aiSummary(bvid: bvid, cid: cid, upMid: upMid);
      if (_disposed || gen != _loadGen) return;
      _aiSummary = s;
    } catch (_) {
    } finally {
      if (!_disposed && gen == _loadGen) {
        _isLoadingAiSummary = false;
        _notify();
      }
    }
  }

  Future<bool> sendDanmaku(
    String msg, {
    int mode = 1,
    int color = 0xFFFFFF,
  }) async {
    final text = msg.trim();
    if (text.isEmpty) return false;
    if (!AuthStore.shared.isLoggedIn) {
      _emitToast('请先登录');
      return false;
    }
    final cid = _activeCid;
    if (cid <= 0 || _card.bvid.isEmpty) {
      _emitToast('当前视频暂不支持发送弹幕');
      return false;
    }
    final progressMs = _position.inMilliseconds.clamp(0, 0x7FFFFFFF);
    try {
      await BiliApiMedia.postDanmaku(
        bvid: _card.bvid,
        cid: cid,
        msg: text,
        progressMs: progressMs,
        mode: mode,
        color: color,
      );
      final local = DanmakuItem(
        id: -DateTime.now().microsecondsSinceEpoch,
        progressMs: progressMs,
        mode: mode,
        fontSize: 25,
        color: color & 0xFFFFFF,
        midHash: '',
        content: text,
        weight: 10,
        isSelf: true,
      );
      final updated = [..._danmakuItems, local]
        ..sort((a, b) => a.progressMs.compareTo(b.progressMs));
      _danmakuItems = updated;
      _emitToast('弹幕已发送');
      return true;
    } catch (e) {
      _emitToast('发送失败：$e');
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _reportHistoryIfNeeded(force: true);
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    player.dispose();
    super.dispose();
  }
}
