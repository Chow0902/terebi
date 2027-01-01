import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../core/models/media_models.dart';
import '../../core/network/bili_api_interactions.dart';
import '../../core/network/bili_api_media.dart';
import '../../core/network/bili_http.dart';
import '../../core/storage/settings_store.dart';
import '../../core/utils/formatters.dart';
import '../../state/auth_store.dart';
import '../profile/user_space_screen.dart';
import 'live_danmaku_client.dart';

class LivePlayerScreen extends StatefulWidget {
  const LivePlayerScreen({
    super.key,
    required this.roomId,
    this.title = '',
  });

  final int roomId;
  final String title;

  @override
  State<LivePlayerScreen> createState() => _LivePlayerScreenState();
}

class _LivePlayerScreenState extends State<LivePlayerScreen> {
  static const int _maxChatMessages = 300;
  static const Map<String, String> _liveHeaders = {
    'Referer': 'https://live.bilibili.com/',
    'Origin': 'https://live.bilibili.com',
    'User-Agent': BiliHeaders.userAgent,
  };

  late final Player _player;
  late final VideoController _videoController;
  StreamSubscription<String>? _errorSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _bufferingSub;

  LiveDanmakuClient? _danmakuClient;
  final _LiveDanmakuFeedController _overlayController =
      _LiveDanmakuFeedController();

  final ScrollController _chatScroll = ScrollController();
  final TextEditingController _chatInput = TextEditingController();
  final FocusNode _chatFocus = FocusNode();

  LiveRoomDetail? _detail;
  List<LiveQualityOption> _qualities = const [];
  List<String> _candidateUrls = const [];
  int _currentQn = 10000;
  int _currentLineIndex = 0;
  int _errorRotations = 0;
  bool _switchingStream = false;

  bool _isLoading = true;
  bool _isBuffering = true;
  bool _isPlaying = false;
  bool _isPreparing = false;
  String? _streamError;

  int _popularity = 0;
  bool _isFollowing = false;
  bool _followBusy = false;
  int _likeClicks = 0;

  bool _isFullscreen = false;
  bool _showControls = true;
  bool _sending = false;
  bool _stickToBottom = true;
  bool _hasUnreadChat = false;
  Timer? _hideControlsTimer;
  Timer? _rotateDebounce;

  final List<LiveChatMessage> _messages = [];
  final Set<String> _seenMessageIds = {};

  int get _effectiveRoomId =>
      (_detail != null && _detail!.roomId > 0) ? _detail!.roomId : widget.roomId;

  String get _displayTitle {
    final t = _detail?.title.trim() ?? '';
    if (t.isNotEmpty) return t;
    if (widget.title.trim().isNotEmpty) return widget.title.trim();
    return '直播间 ${widget.roomId}';
  }

  @override
  void initState() {
    super.initState();
    _player = Player();
    _videoController = VideoController(_player);

    _playingSub = _player.stream.playing.listen((playing) {
      if (!mounted) return;
      setState(() => _isPlaying = playing);
      if (playing && _showControls) _scheduleHideControls();
    });
    _bufferingSub = _player.stream.buffering.listen((buffering) {
      if (!mounted) return;
      setState(() => _isBuffering = buffering);
    });
    _errorSub = _player.stream.error.listen((err) {
      if (!mounted || err.trim().isEmpty || _switchingStream) return;
      _handlePlaybackError(err);
    });

    _chatScroll.addListener(_onChatScroll);
    SettingsStore.shared.addListener(_onSettingsChanged);
    _loadRoom();
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _rotateDebounce?.cancel();
    SettingsStore.shared.removeListener(_onSettingsChanged);
    _chatScroll.removeListener(_onChatScroll);
    _chatScroll.dispose();
    _chatInput.dispose();
    _chatFocus.dispose();
    _danmakuClient?.dispose();
    _overlayController.dispose();
    _errorSub?.cancel();
    _playingSub?.cancel();
    _bufferingSub?.cancel();
    _player.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    super.dispose();
  }

  void _onSettingsChanged() {
    if (mounted) setState(() {});
  }

  void _onChatScroll() {
    if (!_chatScroll.hasClients) return;
    final pos = _chatScroll.position;
    final atBottom = pos.maxScrollExtent - pos.pixels < 48;
    if (atBottom != _stickToBottom || (atBottom && _hasUnreadChat)) {
      setState(() {
        _stickToBottom = atBottom;
        if (atBottom) _hasUnreadChat = false;
      });
    }
  }

  Future<void> _loadRoom() async {
    setState(() {
      _isLoading = true;
      _streamError = null;
      _isPreparing = false;
    });

    try {
      final detail = await BiliApiMedia.liveRoomInfo(widget.roomId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _popularity = detail.online;
        _isPreparing = detail.liveStatus != 1;
      });

      final roomId = detail.roomId > 0 ? detail.roomId : widget.roomId;

      if (detail.uid > 0 && BiliHttp.shared.hasLoginCookie) {
        BiliApiInteractions.isFollowing(detail.uid).then((followed) {
          if (mounted) setState(() => _isFollowing = followed);
        });
      }

      unawaited(_loadChatHistory(roomId));
      _startDanmakuClient(roomId);

      if (detail.liveStatus == 1) {
        await _loadStream(qn: _currentQn, resetRotations: true);
      } else {
        setState(() {
          _isLoading = false;
          _isBuffering = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isBuffering = false;
        _streamError = '$e';
      });
    }
  }

  Future<void> _loadChatHistory(int roomId) async {
    final history = await BiliApiMedia.liveChatHistory(roomId);
    if (!mounted || history.isEmpty) return;
    setState(() {
      for (final msg in history) {
        if (_seenMessageIds.add(msg.id)) {
          _messages.add(msg);
        }
      }
      _trimMessages();
    });
    _scrollToBottom(force: true);
  }

  void _startDanmakuClient(int roomId) {
    _danmakuClient?.dispose();
    final client = LiveDanmakuClient(
      roomId: roomId,
      onMessage: (msg) {
        if (!mounted) return;
        if (!_seenMessageIds.add(msg.id)) return;
        setState(() {
          _messages.add(msg);
          _trimMessages();
          if (!_stickToBottom) _hasUnreadChat = true;
        });
        _overlayController.push(msg);
        if (_stickToBottom) _scrollToBottom();
      },
      onPopularity: (count) {
        if (!mounted || count <= 0) return;
        setState(() => _popularity = count);
      },
      onPreparing: () {
        if (!mounted) return;
        setState(() {
          _isPreparing = true;
          _streamError = null;
        });
      },
    );
    _danmakuClient = client;
    unawaited(client.start());
  }

  void _trimMessages() {
    if (_messages.length > _maxChatMessages) {
      final drop = _messages.length - _maxChatMessages;
      for (var i = 0; i < drop; i++) {
        _seenMessageIds.remove(_messages[i].id);
      }
      _messages.removeRange(0, drop);
    }
  }

  void _scrollToBottom({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chatScroll.hasClients) return;
      if (!force && !_stickToBottom) return;
      _chatScroll.animateTo(
        _chatScroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
      if (force && _hasUnreadChat) {
        setState(() => _hasUnreadChat = false);
      }
    });
  }

  Future<void> _loadStream({required int qn, bool resetRotations = false}) async {
    setState(() {
      _isLoading = true;
      _isBuffering = true;
      _streamError = null;
      if (resetRotations) _errorRotations = 0;
    });
    try {
      final res = await BiliApiMedia.livePlayInfo(_effectiveRoomId, qn: qn);
      if (!mounted) return;
      if (res.candidateUrls.isEmpty) {
        setState(() {
          _isLoading = false;
          _isBuffering = false;
          _candidateUrls = const [];
          _qualities = res.qualities;
          _currentQn = res.currentQn;
          _streamError = _isPreparing ? null : '未获取到可用的 HLS 直播流';
        });
        return;
      }
      setState(() {
        _qualities = res.qualities;
        _currentQn = res.currentQn;
        _candidateUrls = res.candidateUrls;
        _currentLineIndex = 0;
        _isPreparing = false;
        _isLoading = false;
      });
      await _openLine(0);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isBuffering = false;
        _streamError = '拉流失败：$e';
      });
    }
  }

  Future<void> _openLine(int index) async {
    if (_candidateUrls.isEmpty) return;
    final clamped = index.clamp(0, _candidateUrls.length - 1).toInt();
    final url = _candidateUrls[clamped];
    _switchingStream = true;
    setState(() {
      _currentLineIndex = clamped;
      _isBuffering = true;
      _streamError = null;
    });
    try {
      await _player.open(
        Media(url, httpHeaders: _liveHeaders),
        play: true,
      );
      _scheduleHideControls();
    } catch (e) {
      if (!mounted) return;
      _switchingStream = false;
      _handlePlaybackError('$e');
      return;
    }
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      _switchingStream = false;
    });
  }

  void _handlePlaybackError(String message) {
    if (_isPreparing) return;
    if (_candidateUrls.length > 1 &&
        _errorRotations < _candidateUrls.length - 1) {
      _rotateDebounce?.cancel();
      _rotateDebounce = Timer(const Duration(milliseconds: 500), () {
        if (!mounted || _switchingStream) return;
        _errorRotations++;
        final next = (_currentLineIndex + 1) % _candidateUrls.length;
        TerebiToast.show(
          context,
          '线路异常，正在切换线路 ${next + 1}/${_candidateUrls.length}',
          icon: CupertinoIcons.arrow_2_circlepath,
        );
        unawaited(_openLine(next));
      });
    } else {
      setState(() {
        _isBuffering = false;
        _streamError = '播放失败：$message';
      });
    }
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _scheduleHideControls();
    } else {
      _hideControlsTimer?.cancel();
    }
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _isPlaying && !_chatFocus.hasFocus) {
        setState(() => _showControls = false);
      }
    });
  }

  Future<void> _setFullscreen(bool fullscreen) async {
    if (_isFullscreen == fullscreen) return;
    setState(() {
      _isFullscreen = fullscreen;
      _showControls = true;
    });
    if (fullscreen) {
      _chatFocus.unfocus();
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(
          const [DeviceOrientation.portraitUp]);
    }
    _scheduleHideControls();
  }

  Future<void> _toggleFollow() async {
    final uid = _detail?.uid ?? 0;
    if (uid <= 0 || _followBusy) return;
    if (!AuthStore.shared.isLoggedIn) {
      await showQrLoginSheet(context);
      return;
    }
    setState(() => _followBusy = true);
    final next = !_isFollowing;
    try {
      await BiliApiInteractions.setFollowing(uid, follow: next);
      if (!mounted) return;
      setState(() => _isFollowing = next);
      TerebiToast.show(
        context,
        next ? '已关注主播' : '已取消关注',
        icon: next ? CupertinoIcons.checkmark_circle : CupertinoIcons.person_badge_minus,
      );
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '$e', icon: CupertinoIcons.exclamationmark_circle);
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _likeRoom() async {
    final anchorId = _detail?.uid ?? 0;
    setState(() => _likeClicks++);
    HapticFeedback.lightImpact();
    await BiliApiMedia.likeLiveRoom(
      roomId: _effectiveRoomId,
      anchorId: anchorId,
    );
    if (!mounted) return;
    TerebiToast.show(context, '点赞成功', icon: CupertinoIcons.heart_fill);
  }

  Future<void> _sendDanmaku() async {
    final msg = _chatInput.text.trim();
    if (msg.isEmpty || _sending) return;
    if (!AuthStore.shared.isLoggedIn) {
      await showQrLoginSheet(context);
      return;
    }
    setState(() => _sending = true);
    try {
      await BiliApiMedia.sendLiveDanmaku(roomId: _effectiveRoomId, msg: msg);
      if (!mounted) return;
      _chatInput.clear();
      _chatFocus.unfocus();
      final localMsg = LiveChatMessage(
        id: 'self_${DateTime.now().microsecondsSinceEpoch}',
        user: AuthStore.shared.profile?.uname ?? '我',
        text: msg,
        color: 0xFFFFD60A,
      );
      if (_seenMessageIds.add(localMsg.id)) {
        setState(() {
          _messages.add(localMsg);
          _trimMessages();
        });
        _overlayController.push(localMsg);
        _scrollToBottom(force: true);
      }
      TerebiToast.show(context, '弹幕已发送', icon: CupertinoIcons.paperplane_fill);
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '发送失败：$e',
          icon: CupertinoIcons.exclamationmark_circle);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _openQualityAndLineSheet() {
    _hideControlsTimer?.cancel();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.paddingOf(ctx).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '清晰度与线路',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              if (_qualities.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  '画质',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _qualities.map((q) {
                    final active = q.qn == _currentQn;
                    return GestureDetector(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _loadStream(qn: q.qn, resetRotations: true);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: active
                              ? accent.withValues(alpha: 0.2)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.black.withValues(alpha: 0.06)),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: active ? accent : Colors.transparent,
                            width: 1.2,
                          ),
                        ),
                        child: Text(
                          q.desc,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                            color: active
                                ? accent
                                : (isDark ? Colors.white : Colors.black87),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              if (_candidateUrls.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'HLS 线路',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(_candidateUrls.length, (i) {
                    final active = i == _currentLineIndex;
                    return GestureDetector(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _errorRotations = 0;
                        _openLine(i);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: active
                              ? accent.withValues(alpha: 0.2)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.black.withValues(alpha: 0.06)),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: active ? accent : Colors.transparent,
                            width: 1.2,
                          ),
                        ),
                        child: Text(
                          '线路 ${i + 1}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                            color: active
                                ? accent
                                : (isDark ? Colors.white : Colors.black87),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
              if (_qualities.isEmpty && _candidateUrls.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    '当前暂无可选线路',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _currentQualityLabel() {
    for (final q in _qualities) {
      if (q.qn == _currentQn) return q.desc;
    }
    return _candidateUrls.isNotEmpty ? '线路 ${_currentLineIndex + 1}' : '画质';
  }

  void _openAnchorSpace() {
    final uid = _detail?.uid ?? 0;
    if (uid <= 0) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => UserSpaceScreen(mid: uid)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            (_isFullscreen || isDark) ? Brightness.light : Brightness.dark,
      ),
      child: PopScope(
        canPop: !_isFullscreen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _isFullscreen) {
            _setFullscreen(false);
          }
        },
        child: GlassScaffold(
          background: _isFullscreen
              ? const ColoredBox(color: Colors.black)
              : AppMetrics.buildBackground(context),
          body: _isFullscreen
              ? _buildPlayerStage(isFullscreen: true)
              : Column(
                  children: [
                    Container(
                      color: Colors.black,
                      padding: EdgeInsets.only(top: topPad),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: _buildPlayerStage(isFullscreen: false),
                      ),
                    ),
                    _buildAnchorHeader(isDark),
                    Expanded(child: _buildChatArea(isDark)),
                    _buildSendBar(isDark),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildPlayerStage({required bool isFullscreen}) {
    final settings = SettingsStore.shared;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!_isPreparing && _candidateUrls.isNotEmpty)
            Video(
              controller: _videoController,
              controls: NoVideoControls,
              fill: Colors.black,
            )
          else if (_detail?.coverUrl != null)
            Opacity(
              opacity: 0.4,
              child: BiliImage(url: _detail!.coverUrl, fit: BoxFit.cover),
            ),

          if (settings.danmakuEnabled && !_isPreparing)
            IgnorePointer(
              child: _LiveFloatingDanmakuOverlay(
                controller: _overlayController,
                compact: !isFullscreen,
              ),
            ),

          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _toggleControls,
            child: const SizedBox.expand(),
          ),

          if (_isPreparing)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(CupertinoIcons.moon_zzz,
                      color: Colors.white70, size: 36),
                  const SizedBox(height: 8),
                  const Text(
                    '主播未开播 / 休息中',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  GlassButton.custom(
                    shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
                    style: GlassButtonStyle.clear,
                    height: 36,
                    onTap: _loadRoom,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14),
                      child: Text('刷新状态', style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ],
              ),
            )
          else if (_streamError != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(CupertinoIcons.exclamationmark_triangle,
                        color: Colors.white70, size: 34),
                    const SizedBox(height: 8),
                    Text(
                      _streamError!,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    GlassButton.custom(
                      shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
                      style: GlassButtonStyle.prominent,
                      height: 36,
                      onTap: () =>
                          _loadStream(qn: _currentQn, resetRotations: true),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text('重试'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (_isLoading || _isBuffering)
            const Center(
              child: CupertinoActivityIndicator(radius: 14, color: Colors.white),
            ),

          if (_showControls) ...[
            // Top gradient
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: isFullscreen ? 84 : 64,
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black87, Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            // Top bar
            Positioned(
              top: isFullscreen ? MediaQuery.paddingOf(context).top + 10 : 8,
              left: isFullscreen ? 18 : 8,
              right: isFullscreen ? 18 : 8,
              child: Row(
                children: [
                  _stageIconPill(
                    icon: CupertinoIcons.chevron_back,
                    onTap: () {
                      if (_isFullscreen) {
                        _setFullscreen(false);
                      } else {
                        Navigator.of(context).maybePop();
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            shadows: [
                              Shadow(blurRadius: 4, color: Colors.black87)
                            ],
                          ),
                        ),
                        const SizedBox(height: 1),
                        Row(
                          children: [
                            if (!_isPreparing)
                              Container(
                                margin: const EdgeInsets.only(right: 6),
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFF3B30),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            Text(
                              _popularity > 0
                                  ? '${Formatters.count(_popularity)} 人气'
                                  : (_isPreparing ? '未开播' : '直播中'),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _stageIconPill(
                    icon: settings.danmakuEnabled
                        ? CupertinoIcons.captions_bubble_fill
                        : CupertinoIcons.captions_bubble,
                    onTap: () {
                      settings.update(() {
                        settings.danmakuEnabled = !settings.danmakuEnabled;
                      });
                    },
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: _openQualityAndLineSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                          width: 0.5,
                        ),
                      ),
                      child: Text(
                        _currentQualityLabel(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _stageIconPill(
                    icon: isFullscreen
                        ? CupertinoIcons.arrow_down_right_arrow_up_left
                        : CupertinoIcons.arrow_up_left_arrow_down_right,
                    onTap: () => _setFullscreen(!isFullscreen),
                  ),
                ],
              ),
            ),

            // Bottom quick bar
            Positioned(
              bottom: isFullscreen ? MediaQuery.paddingOf(context).bottom + 14 : 8,
              left: isFullscreen ? 20 : 10,
              right: isFullscreen ? 20 : 10,
              child: Row(
                children: [
                  if (!_isPreparing && _candidateUrls.isNotEmpty)
                    _stageIconPill(
                      icon: _isPlaying
                          ? CupertinoIcons.pause_fill
                          : CupertinoIcons.play_fill,
                      onTap: () {
                        if (_isPlaying) {
                          _player.pause();
                        } else {
                          _player.play();
                        }
                        _scheduleHideControls();
                      },
                    ),
                  const SizedBox(width: 8),
                  _stageIconPill(
                    icon: CupertinoIcons.refresh,
                    onTap: () =>
                        _loadStream(qn: _currentQn, resetRotations: true),
                  ),
                  const Spacer(),
                  if (_candidateUrls.length > 1)
                    GestureDetector(
                      onTap: () {
                        final next =
                            (_currentLineIndex + 1) % _candidateUrls.length;
                        _errorRotations = 0;
                        _openLine(next);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.42),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                            width: 0.5,
                          ),
                        ),
                        child: Text(
                          '切线 ${_currentLineIndex + 1}/${_candidateUrls.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stageIconPill({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.16),
            width: 0.5,
          ),
        ),
        child: Icon(icon, size: 17, color: Colors.white),
      ),
    );
  }

  Widget _buildAnchorHeader(bool isDark) {
    final accent = Theme.of(context).colorScheme.primary;
    final detail = _detail;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : Colors.black.withValues(alpha: 0.08),
            width: AppMetrics.hairline,
          ),
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: _openAnchorSpace,
            child: BiliAvatar(url: detail?.anchorFace, size: 40),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _openAnchorSpace,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (detail?.anchorName.isNotEmpty ?? false)
                        ? detail!.anchorName
                        : '主播',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF111114),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (detail?.areaName.isNotEmpty ?? false) detail!.areaName,
                      if (_popularity > 0) '${Formatters.count(_popularity)} 人气',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GlassButton.custom(
            shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
            style: GlassButtonStyle.clear,
            height: 36,
            onTap: _likeRoom,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _likeClicks > 0
                        ? CupertinoIcons.heart_fill
                        : CupertinoIcons.heart,
                    size: 16,
                    color: _likeClicks > 0
                        ? const Color(0xFFFF4D8D)
                        : (isDark ? Colors.white70 : Colors.black87),
                  ),
                  if (_likeClicks > 0) ...[
                    const SizedBox(width: 4),
                    Text(
                      '$_likeClicks',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GlassButton.custom(
            shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
            style: _isFollowing
                ? GlassButtonStyle.clear
                : GlassButtonStyle.prominent,
            tintColor: _isFollowing ? null : accent,
            height: 36,
            onTap: _toggleFollow,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                _isFollowing ? '已关注' : '+ 关注',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _isFollowing
                      ? (isDark ? Colors.white70 : Colors.black87)
                      : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatArea(bool isDark) {
    return Stack(
      children: [
        if (_messages.isEmpty)
          Center(
            child: Text(
              '等待直播间弹幕…',
              style: TextStyle(
                fontSize: 13.5,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
          )
        else
          ListView.builder(
            controller: _chatScroll,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            itemCount: _messages.length,
            itemBuilder: (ctx, i) {
              final msg = _messages[i];
              if (msg.isSuperChat) {
                return _SuperChatCard(message: msg);
              }
              return _ChatRow(message: msg, isDark: isDark);
            },
          ),
        if (_hasUnreadChat)
          Positioned(
            bottom: 12,
            right: 16,
            child: GlassButton.custom(
              shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
              style: GlassButtonStyle.prominent,
              height: 34,
              onTap: () => _scrollToBottom(force: true),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(CupertinoIcons.chevron_down, size: 13),
                    SizedBox(width: 4),
                    Text('新消息', style: TextStyle(fontSize: 12.5)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSendBar(bool isDark) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(14, 8, 14, bottomPad + 10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.black.withValues(alpha: 0.45)
            : Colors.white.withValues(alpha: 0.72),
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : Colors.black.withValues(alpha: 0.08),
            width: AppMetrics.hairline,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GlassTextField(
              controller: _chatInput,
              placeholder: '发送弹幕互动…',
              maxLines: 1,
              onSubmitted: (_) => _sendDanmaku(),
            ),
          ),
          const SizedBox(width: 10),
          GlassButton.custom(
            shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
            style: GlassButtonStyle.prominent,
            height: 42,
            onTap: _sendDanmaku,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _sending
                  ? const CupertinoActivityIndicator(radius: 9)
                  : const Text(
                      '发送',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({required this.message, required this.isDark});

  final LiveChatMessage message;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final hasCustomColor =
        message.color != 0xFFFFFFFF && message.color != 0x00FFFFFF;
    final bodyColor = hasCustomColor
        ? Color(message.color | 0xFF000000)
        : (isDark ? Colors.white : const Color(0xFF1A1A1F));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text.rich(
        TextSpan(
          children: [
            if (message.user.isNotEmpty)
              TextSpan(
                text: '${message.user}：',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            TextSpan(
              text: message.text,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.32,
                color: bodyColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuperChatCard extends StatelessWidget {
  const _SuperChatCard({required this.message});

  final LiveChatMessage message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          colors: [Color(0xFFFFA726), Color(0xFFFF7043)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF7043).withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    message.user.isNotEmpty ? message.user : '观众',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'SC ¥${message.price}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.16),
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(14)),
            ),
            child: Text(
              message.text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveDanmakuEntry {
  _LiveDanmakuEntry({
    required this.text,
    required this.color,
    required this.lane,
    required this.startMs,
    required this.durationMs,
  });

  final String text;
  final Color color;
  final int lane;
  final int startMs;
  final int durationMs;
}

class _LiveDanmakuFeedController extends ChangeNotifier {
  static const int _maxEntries = 24;
  static const int _lanes = 6;
  final List<_LiveDanmakuEntry> _entries = [];
  final List<int> _laneLastStartMs = List<int>.filled(_lanes, -100000);
  int _elapsedMs = 0;

  List<_LiveDanmakuEntry> get entries => _entries;
  int get elapsedMs => _elapsedMs;

  void tick(int elapsedMs) {
    _elapsedMs = elapsedMs;
    _entries.removeWhere((e) => elapsedMs - e.startMs > e.durationMs);
  }

  void push(LiveChatMessage msg) {
    final settings = SettingsStore.shared;
    if (!settings.danmakuEnabled) return;
    final text = msg.text.trim();
    if (text.isEmpty) return;
    final lower = text.toLowerCase();
    for (final w in settings.danmakuBlockWords) {
      if (w.isNotEmpty && lower.contains(w.toLowerCase())) return;
    }

    var bestLane = 0;
    var oldest = _laneLastStartMs[0];
    for (var i = 1; i < _lanes; i++) {
      if (_laneLastStartMs[i] < oldest) {
        oldest = _laneLastStartMs[i];
        bestLane = i;
      }
    }
    _laneLastStartMs[bestLane] = _elapsedMs;
    final durationMs = (7200 / settings.danmakuSpeed.clamp(0.5, 2.0)).round();
    final color = settings.danmakuShowColor && msg.color != 0
        ? Color(msg.color | 0xFF000000)
        : Colors.white;
    _entries.add(_LiveDanmakuEntry(
      text: text,
      color: color,
      lane: bestLane,
      startMs: _elapsedMs,
      durationMs: durationMs,
    ));
    if (_entries.length > _maxEntries) {
      _entries.removeAt(0);
    }
    notifyListeners();
  }
}

class _LiveFloatingDanmakuOverlay extends StatefulWidget {
  const _LiveFloatingDanmakuOverlay({
    required this.controller,
    this.compact = false,
  });

  final _LiveDanmakuFeedController controller;
  final bool compact;

  @override
  State<_LiveFloatingDanmakuOverlay> createState() =>
      _LiveFloatingDanmakuOverlayState();
}

class _LiveFloatingDanmakuOverlayState
    extends State<_LiveFloatingDanmakuOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      widget.controller.tick(elapsed.inMilliseconds);
      if (widget.controller.entries.isNotEmpty) {
        setState(() {});
      }
    });
    _ticker.start();
    widget.controller.addListener(_onFeed);
  }

  void _onFeed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onFeed);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsStore.shared;
    final entries = widget.controller.entries;
    if (entries.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight * settings.danmakuArea.clamp(0.25, 1.0);
        final fontSize =
            (widget.compact ? 13.5 : 17.0) * settings.danmakuFontScale;
        final laneH = (h / _LiveDanmakuFeedController._lanes)
            .clamp(fontSize + 6, 48.0)
            .toDouble();
        final now = widget.controller.elapsedMs;

        return ClipRect(
          child: Opacity(
            opacity: settings.danmakuOpacity.clamp(0.1, 1.0).toDouble(),
            child: Stack(
              children: entries.map((e) {
                final t = ((now - e.startMs) / e.durationMs).clamp(0.0, 1.0).toDouble();
                final estWidth = e.text.length * fontSize * 1.05 + 24;
                final x = w - (w + estWidth) * t;
                final y = 8 + e.lane * laneH;
                return Positioned(
                  left: x,
                  top: y,
                  child: Text(
                    e.text,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w600,
                      color: e.color,
                      shadows: const [
                        Shadow(
                          blurRadius: 2.5,
                          color: Colors.black87,
                          offset: Offset(1, 1),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }
}
