import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../components/video_cards.dart';
import '../../core/models/media_models.dart';
import '../../core/models/social_models.dart';
import '../../core/models/video_models.dart';
import '../../core/network/bili_api_interactions.dart';
import '../../core/network/bili_http.dart';
import '../../core/storage/settings_store.dart';
import '../../core/utils/formatters.dart';
import '../../state/auth_store.dart';
import '../../state/playback_queue.dart';
import '../profile/user_space_screen.dart';
import 'comment_section.dart';
import 'danmaku_canvas.dart';
import 'player_controller.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.card,
    this.bangumiContext,
    this.startPage,
  });

  final VideoCard card;
  final BangumiPlaybackContext? bangumiContext;
  final int? startPage;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final TerebiPlayerController _controller;

  bool _isFullscreen = false;
  bool _showControls = true;
  bool _descExpanded = false;
  bool _aiExpanded = false;
  bool _resumeDismissed = false;
  bool _isLongPressSpeed = false;
  double _rateBeforeLongPress = 1.0;

  Duration? _dragSeekTarget;
  Duration? _dragSeekStart;
  double _dragAccumDx = 0;

  String? _tapFeedbackText;
  IconData? _tapFeedbackIcon;
  Timer? _tapFeedbackTimer;
  Timer? _hideControlsTimer;

  @override
  void initState() {
    super.initState();
    _controller = TerebiPlayerController(
      widget.card,
      bangumiContext: widget.bangumiContext,
      startPage: widget.startPage,
      onToast: (msg) {
        if (mounted) TerebiToast.show(context, msg);
      },
    );
    _controller.addListener(_onControllerChanged);
    SettingsStore.shared.addListener(_onSettingsChanged);
    PlaybackQueue.shared.syncCurrent(widget.card.bvid);
    unawaited(_controller.load());
    _scheduleHideControls();
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _tapFeedbackTimer?.cancel();
    SettingsStore.shared.removeListener(_onSettingsChanged);
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  void _onSettingsChanged() {
    if (mounted) setState(() {});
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
      if (mounted && _controller.isPlaying && _dragSeekTarget == null) {
        setState(() => _showControls = false);
      }
    });
  }

  void _showTapFeedback(String text, IconData icon) {
    _tapFeedbackTimer?.cancel();
    setState(() {
      _tapFeedbackText = text;
      _tapFeedbackIcon = icon;
    });
    _tapFeedbackTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _tapFeedbackText = null;
          _tapFeedbackIcon = null;
        });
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

  void _openVideo(VideoCard nextCard, {BangumiPlaybackContext? bangumiContext}) {
    if (nextCard.bvid.isEmpty) return;
    Navigator.of(context).pushReplacement(
      GlassPageRoute<void>(
        builder: (_) => PlayerScreen(
          card: nextCard,
          bangumiContext: bangumiContext,
        ),
      ),
    );
  }

  void _openUserSpace() {
    final mid = _controller.detail?.owner.mid ?? _controller.card.ownerMid ?? 0;
    if (mid <= 0) return;
    Navigator.of(context).push(
      GlassPageRoute<void>(builder: (_) => UserSpaceScreen(mid: mid)),
    );
  }

  Future<bool> _ensureLogin() async {
    if (AuthStore.shared.isLoggedIn) return true;
    final ok = await showQrLoginSheet(context);
    return ok == true || AuthStore.shared.isLoggedIn;
  }

  Future<void> _handleLike() async {
    if (!await _ensureLogin()) return;
    try {
      await _controller.toggleLike();
    } catch (e) {
      if (mounted) {
        TerebiToast.show(context, '$e',
            icon: CupertinoIcons.exclamationmark_circle);
      }
    }
  }

  Future<void> _handleTriple() async {
    if (!await _ensureLogin()) return;
    HapticFeedback.mediumImpact();
    try {
      await _controller.doTriple();
      if (mounted) {
        TerebiToast.show(context, '已一键三连',
            icon: CupertinoIcons.hand_thumbsup_fill);
      }
    } catch (e) {
      if (mounted) {
        TerebiToast.show(context, '$e',
            icon: CupertinoIcons.exclamationmark_circle);
      }
    }
  }

  Future<void> _handleCoin() async {
    if (!await _ensureLogin()) return;
    if (_controller.coinCount >= 2) {
      TerebiToast.show(context, '已投满 2 枚硬币',
          icon: CupertinoIcons.checkmark_circle);
      return;
    }
    await showGlassConfirmationDialog<void>(
      context: context,
      title: '给视频投币',
      message: _controller.coinCount == 1 ? '已投 1 枚，可再投 1 枚' : '选择投币数量',
      actions: [
        GlassConfirmationDialogAction(
          label: '投 1 枚硬币',
          onPressed: () async {
            try {
              await _controller.addCoin(1);
              if (mounted) {
                TerebiToast.show(context, '投币成功',
                    icon: CupertinoIcons.money_dollar_circle_fill);
              }
            } catch (e) {
              if (mounted) {
                TerebiToast.show(context, '$e',
                    icon: CupertinoIcons.exclamationmark_circle);
              }
            }
          },
        ),
        if (_controller.coinCount == 0)
          GlassConfirmationDialogAction(
            label: '投 2 枚硬币',
            onPressed: () async {
              try {
                await _controller.addCoin(2);
                if (mounted) {
                  TerebiToast.show(context, '已投 2 枚硬币',
                      icon: CupertinoIcons.money_dollar_circle_fill);
                }
              } catch (e) {
                if (mounted) {
                  TerebiToast.show(context, '$e',
                      icon: CupertinoIcons.exclamationmark_circle);
                }
              }
            },
          ),
        GlassConfirmationDialogAction(
          label: '一键三连',
          onPressed: _handleTriple,
        ),
      ],
    );
  }

  Future<void> _handleFavorite() async {
    if (!await _ensureLogin()) return;
    final aid = _controller.detail?.aid ?? _controller.card.aid ?? 0;
    if (aid <= 0) {
      TerebiToast.show(context, '视频信息尚未加载完成');
      return;
    }
    await GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) => _FavoritePickerSheet(
        aid: aid,
        onSaved: () => _controller.refreshRelation(),
      ),
    );
  }

  Future<void> _handleFollow() async {
    if (!await _ensureLogin()) return;
    try {
      await _controller.toggleFollow();
      if (mounted) {
        TerebiToast.show(
          context,
          _controller.isFollowing ? '已关注 UP 主' : '已取消关注',
          icon: _controller.isFollowing
              ? CupertinoIcons.checkmark_circle
              : CupertinoIcons.person_badge_minus,
        );
      }
    } catch (e) {
      if (mounted) {
        TerebiToast.show(context, '$e',
            icon: CupertinoIcons.exclamationmark_circle);
      }
    }
  }

  Future<void> _handleWatchLater() async {
    if (!await _ensureLogin()) return;
    try {
      await _controller.addToWatchLater();
      if (mounted) {
        TerebiToast.show(context, '已加入稍后再看', icon: CupertinoIcons.clock_fill);
      }
    } catch (e) {
      if (mounted) {
        TerebiToast.show(context, '$e',
            icon: CupertinoIcons.exclamationmark_circle);
      }
    }
  }

  Future<void> _handleShare() async {
    final bvid = _controller.detail?.bvid ?? _controller.card.bvid;
    final url = 'https://www.bilibili.com/video/$bvid';
    await Clipboard.setData(ClipboardData(text: url));
    unawaited(BiliApiInteractions.reportShare(bvid));
    if (mounted) {
      TerebiToast.show(context, '已复制视频链接', icon: CupertinoIcons.link);
    }
  }

  void _openDanmakuComposer() {
    _hideControlsTimer?.cancel();
    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) => _DanmakuComposerSheet(
        onSend: (msg, mode, color) async {
          if (!AuthStore.shared.isLoggedIn) {
            final ok = await showQrLoginSheet(context);
            if (ok != true && !AuthStore.shared.isLoggedIn) return;
          }
          await _controller.sendDanmaku(msg, mode: mode, color: color);
        },
        onOpenSettings: () {
          Navigator.of(ctx).pop();
          _openDanmakuSettings();
        },
      ),
    );
  }

  void _openDanmakuSettings() {
    _hideControlsTimer?.cancel();
    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) => const _QuickDanmakuSettingsSheet(),
    );
  }

  void _openQueueSheet() {
    _hideControlsTimer?.cancel();
    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) => _QueueSheet(
        currentBvid: _controller.detail?.bvid ?? _controller.card.bvid,
        onSelect: (card) {
          Navigator.of(ctx).pop();
          _openVideo(card);
        },
      ),
    );
  }

  void _openQualitySheet() {
    final opts = _controller.playUrl?.acceptQualities ?? const [];
    if (opts.isEmpty) {
      TerebiToast.show(context, '暂无可切换画质');
      return;
    }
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
                '选择画质',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 14),
              ...opts.map((q) {
                final active = q.qn == _controller.currentQn;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _controller.switchQuality(q.qn);
                    TerebiToast.show(context, '正在切换至 ${q.label}');
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: active
                          ? accent.withValues(alpha: 0.16)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.05)),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: active ? accent : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            q.label,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w500,
                              color: active
                                  ? accent
                                  : (isDark ? Colors.white : Colors.black87),
                            ),
                          ),
                        ),
                        if (active)
                          Icon(CupertinoIcons.checkmark_alt,
                              color: accent, size: 18),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _openSpeedSheet() {
    const rates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0];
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '播放倍速',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: rates.map((r) {
                final active = (_controller.playbackRate - r).abs() < 0.01;
                final label = r == 1.0 ? '正常' : '${r}x';
                return GestureDetector(
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _controller.setRate(r);
                  },
                  child: Container(
                    width: 72,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active
                          ? accent.withValues(alpha: 0.2)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.07)
                              : Colors.black.withValues(alpha: 0.06)),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: active ? accent : Colors.transparent,
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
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
        ),
      ),
    );
  }

  void _openSubtitleSheet() {
    final subs = _controller.subtitles;
    if (subs.isEmpty) {
      TerebiToast.show(context, '当前视频无 CC 字幕');
      return;
    }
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
                'CC 字幕',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 12),
              _subtitleOptionRow(
                label: '关闭字幕',
                active: _controller.selectedSubtitleIndex == null,
                accent: accent,
                isDark: isDark,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _controller.selectSubtitle(null);
                },
              ),
              ...List.generate(subs.length, (i) {
                return _subtitleOptionRow(
                  label: subs[i].lanDoc,
                  active: _controller.selectedSubtitleIndex == i,
                  accent: accent,
                  isDark: isDark,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _controller.selectSubtitle(i);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _subtitleOptionRow({
    required String label,
    required bool active,
    required Color accent,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: active
              ? accent.withValues(alpha: 0.16)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? accent : Colors.transparent),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active
                      ? accent
                      : (isDark ? Colors.white : Colors.black87),
                ),
              ),
            ),
            if (active)
              Icon(CupertinoIcons.checkmark_alt, color: accent, size: 18),
          ],
        ),
      ),
    );
  }

  void _openCommentsSheet() {
    final aid = _controller.detail?.aid ?? _controller.card.aid ?? 0;
    if (aid <= 0) {
      TerebiToast.show(context, '视频信息加载中…');
      return;
    }
    final sheetHeight = MediaQuery.sizeOf(context).height * 0.78;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) => SizedBox(
        height: sheetHeight,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Text(
                    '评论 (${Formatters.count(_controller.detail?.stat.reply ?? 0)})',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      CupertinoIcons.xmark_circle_fill,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: CommentSection(
                oid: aid,
                type: 1,
                onSeekTimestamp: (sec) {
                  Navigator.of(ctx).pop();
                  _controller.seek(Duration(seconds: sec));
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _currentQualityLabel() {
    final qn = _controller.currentQn;
    final opts = _controller.playUrl?.acceptQualities ?? const [];
    for (final o in opts) {
      if (o.qn == qn) return o.label;
    }
    return qn > 0 ? QualityOption.labelFor(qn) : '画质';
  }

  SponsorSegment? _activeSponsorSegment() {
    final sec = _controller.position.inMilliseconds / 1000.0;
    for (final seg in _controller.sponsorSegments) {
      if (sec >= seg.start && sec < seg.end - 0.5) return seg;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.paddingOf(context).top;

    return PopScope(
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
                  Expanded(child: _buildOverviewPane(isDark)),
                ],
              ),
      ),
    );
  }

  Widget _buildPlayerStage({required bool isFullscreen}) {
    final c = _controller;
    final settings = SettingsStore.shared;
    final subtitle = c.activeSubtitleText;
    final hasSubtitle = subtitle != null && subtitle.trim().isNotEmpty;
    final activeSponsor = _activeSponsorSegment();

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final stageWidth = constraints.maxWidth;
        return ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Video surface
              Video(
                controller: c.videoController,
                controls: NoVideoControls,
                fill: Colors.black,
              ),

              // Danmaku layer
              if (settings.danmakuEnabled)
                IgnorePointer(
                  child: DanmakuCanvas(
                    items: c.danmakuItems,
                    positionSec: c.position.inMilliseconds / 1000.0,
                    isPlaying: c.isPlaying,
                    playbackRate: c.playbackRate,
                    compact: !isFullscreen,
                    hasSubtitle: hasSubtitle,
                  ),
                ),

              // CC Subtitle overlay
              if (hasSubtitle)
                Positioned(
                  left: isFullscreen ? 48 : 16,
                  right: isFullscreen ? 48 : 16,
                  bottom: _showControls ? (isFullscreen ? 94 : 52) : 16,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: isFullscreen ? 17 : 13,
                            height: 1.25,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Gesture detector layer (single tap, double tap, long press, horizontal seek)
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _toggleControls,
                onDoubleTapDown: (details) {
                  final dx = details.localPosition.dx;
                  if (dx < stageWidth * 0.35) {
                    c.seekRelative(-10);
                    _showTapFeedback('-10s', CupertinoIcons.gobackward_10);
                  } else if (dx > stageWidth * 0.65) {
                    c.seekRelative(10);
                    _showTapFeedback('+10s', CupertinoIcons.goforward_10);
                  } else {
                    c.togglePlay();
                    _showTapFeedback(
                      c.isPlaying ? '播放' : '暂停',
                      c.isPlaying
                          ? CupertinoIcons.play_fill
                          : CupertinoIcons.pause_fill,
                    );
                  }
                },
                onLongPressStart: (_) {
                  _rateBeforeLongPress = c.playbackRate;
                  setState(() => _isLongPressSpeed = true);
                  c.setRate(2.0);
                  HapticFeedback.selectionClick();
                },
                onLongPressEnd: (_) {
                  setState(() => _isLongPressSpeed = false);
                  c.setRate(_rateBeforeLongPress);
                },
                onLongPressCancel: () {
                  if (_isLongPressSpeed) {
                    setState(() => _isLongPressSpeed = false);
                    c.setRate(_rateBeforeLongPress);
                  }
                },
                onHorizontalDragStart: (details) {
                  if (c.duration.inMilliseconds <= 0) return;
                  _hideControlsTimer?.cancel();
                  _dragAccumDx = 0;
                  _dragSeekStart = c.position;
                  setState(() => _dragSeekTarget = c.position);
                },
                onHorizontalDragUpdate: (details) {
                  final start = _dragSeekStart;
                  if (start == null || c.duration.inMilliseconds <= 0) return;
                  _dragAccumDx += details.delta.dx;
                  final maxMs = c.duration.inMilliseconds;
                  final deltaSec =
                      (_dragAccumDx / stageWidth) * math.min(maxMs / 1000.0, 180.0);
                  final targetMs =
                      (start.inMilliseconds + (deltaSec * 1000).round())
                          .clamp(0, maxMs)
                          .toInt();
                  setState(() => _dragSeekTarget = Duration(milliseconds: targetMs));
                },
                onHorizontalDragEnd: (_) {
                  final target = _dragSeekTarget;
                  setState(() {
                    _dragSeekTarget = null;
                    _dragSeekStart = null;
                  });
                  if (target != null) {
                    c.seek(target);
                  }
                  _scheduleHideControls();
                },
                onHorizontalDragCancel: () {
                  setState(() {
                    _dragSeekTarget = null;
                    _dragSeekStart = null;
                  });
                },
                child: const SizedBox.expand(),
              ),

              // Loading / Error states
              if (c.error != null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(CupertinoIcons.exclamationmark_triangle,
                            color: Colors.white70, size: 32),
                        const SizedBox(height: 8),
                        Text(
                          c.error!,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13),
                        ),
                        const SizedBox(height: 12),
                        GlassButton.custom(
                          style: GlassButtonStyle.prominent,
                          height: 36,
                          onTap: c.load,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16),
                            child: Text('重试'),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (c.isLoading)
                const Center(
                  child: CupertinoActivityIndicator(
                      radius: 14, color: Colors.white),
                ),

              // Long-press 2× speed indicator
              if (_isLongPressSpeed)
                Positioned(
                  top: isFullscreen ? MediaQuery.paddingOf(context).top + 14 : 10,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: GlassContainer(
                        shape:
                            const LiquidRoundedSuperellipse(borderRadius: 18),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CupertinoIcons.forward_fill,
                                color: Colors.white, size: 14),
                            SizedBox(width: 6),
                            Text(
                              '2.0× 倍速播放中',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Horizontal drag seek preview
              if (_dragSeekTarget != null)
                Center(
                  child: IgnorePointer(
                    child: GlassContainer(
                      shape: const LiquidRoundedSuperellipse(borderRadius: 16),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 10),
                      child: Text(
                        '${Formatters.duration(_dragSeekTarget!.inSeconds)} / ${Formatters.duration(c.duration.inSeconds)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),

              // Double-tap seek feedback
              if (_tapFeedbackText != null && _dragSeekTarget == null)
                Center(
                  child: IgnorePointer(
                    child: GlassContainer(
                      shape: const LiquidRoundedSuperellipse(borderRadius: 18),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_tapFeedbackIcon != null) ...[
                            Icon(_tapFeedbackIcon,
                                color: Colors.white, size: 18),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            _tapFeedbackText!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // SponsorBlock skip pill
              if (activeSponsor != null)
                Positioned(
                  right: isFullscreen ? 24 : 12,
                  bottom: _showControls ? (isFullscreen ? 104 : 58) : 14,
                  child: GestureDetector(
                    onTap: () => c.seek(
                        Duration(milliseconds: (activeSponsor.end * 1000).round())),
                    child: GlassContainer(
                      shape: const LiquidRoundedSuperellipse(borderRadius: 16),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(CupertinoIcons.forward_end_fill,
                              size: 13, color: Color(0xFFFFD60A)),
                          const SizedBox(width: 5),
                          Text(
                            '跳过${activeSponsor.label}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Overlay controls
              if (_showControls) ...[
                // Top gradient
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: isFullscreen ? 86 : 56,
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
                // Bottom gradient
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: isFullscreen ? 116 : 68,
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Colors.black87, Colors.transparent],
                        ),
                      ),
                    ),
                  ),
                ),

                // Top bar
                Positioned(
                  top: isFullscreen ? MediaQuery.paddingOf(context).top + 10 : 6,
                  left: isFullscreen ? 18 : 6,
                  right: isFullscreen ? 18 : 6,
                  child: Row(
                    children: [
                      _stageIconButton(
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
                        child: Text(
                          c.detail?.title ?? c.card.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: isFullscreen ? 15.5 : 13.5,
                            fontWeight: FontWeight.w600,
                            shadows: const [
                              Shadow(blurRadius: 4, color: Colors.black87)
                            ],
                          ),
                        ),
                      ),
                      if (c.subtitles.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        _stageTextPill(
                          label: c.selectedSubtitleIndex != null ? 'CC开' : 'CC',
                          active: c.selectedSubtitleIndex != null,
                          onTap: _openSubtitleSheet,
                        ),
                      ],
                      if (!isFullscreen) ...[
                        const SizedBox(width: 6),
                        _stageIconButton(
                          icon: CupertinoIcons.ellipsis,
                          onTap: _openDanmakuSettings,
                        ),
                      ],
                    ],
                  ),
                ),

                // Bottom controls
                if (isFullscreen)
                  _buildFullscreenBottomControls(c, settings)
                else
                  _buildPortraitBottomControls(c, settings),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildPortraitBottomControls(
      TerebiPlayerController c, SettingsStore settings) {
    final pos = _dragSeekTarget ?? c.position;
    final dur = c.duration;
    return Positioned(
      left: 8,
      right: 8,
      bottom: 4,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _VideoProgressBar(
            position: pos,
            duration: dur,
            buffered: c.buffered,
            energyCurve: c.energyCurve,
            sponsorSegments: c.sponsorSegments,
            height: 24,
            onSeekStart: () => _hideControlsTimer?.cancel(),
            onSeekEnd: (d) {
              c.seek(d);
              _scheduleHideControls();
            },
          ),
          Row(
            children: [
              _plainIconTap(
                icon: c.isPlaying
                    ? CupertinoIcons.pause_fill
                    : CupertinoIcons.play_fill,
                size: 18,
                onTap: () {
                  c.togglePlay();
                  _scheduleHideControls();
                },
              ),
              const SizedBox(width: 6),
              Text(
                '${Formatters.duration(pos.inSeconds)} / ${Formatters.duration(dur.inSeconds)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              _plainIconTap(
                icon: settings.danmakuEnabled
                    ? CupertinoIcons.captions_bubble_fill
                    : CupertinoIcons.captions_bubble,
                size: 17,
                onTap: () {
                  settings.update(() {
                    settings.danmakuEnabled = !settings.danmakuEnabled;
                  });
                },
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _openQualitySheet,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Text(
                    _currentQualityLabel(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _plainIconTap(
                icon: CupertinoIcons.arrow_up_left_arrow_down_right,
                size: 17,
                onTap: () => _setFullscreen(true),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFullscreenBottomControls(
      TerebiPlayerController c, SettingsStore settings) {
    final pos = _dragSeekTarget ?? c.position;
    final dur = c.duration;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final sidePad = math.max(MediaQuery.paddingOf(context).left, 20.0);

    return Positioned(
      left: sidePad,
      right: sidePad,
      bottom: bottomPad + 12,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Floating progress pill with high-energy curve + SponsorBlock markers
          GlassContainer(
            shape: const LiquidRoundedSuperellipse(borderRadius: 18),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                Text(
                  Formatters.duration(pos.inSeconds),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _VideoProgressBar(
                    position: pos,
                    duration: dur,
                    buffered: c.buffered,
                    energyCurve: c.energyCurve,
                    sponsorSegments: c.sponsorSegments,
                    height: 30,
                    onSeekStart: () => _hideControlsTimer?.cancel(),
                    onSeekEnd: (d) {
                      c.seek(d);
                      _scheduleHideControls();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  Formatters.duration(dur.inSeconds),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Floating Liquid Glass control pills row (plain widgets inside GlassContainer!)
          Row(
            children: [
              // Transport pill
              GlassContainer(
                shape: const LiquidRoundedSuperellipse(borderRadius: 22),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _plainIconTap(
                      icon: c.isPlaying
                          ? CupertinoIcons.pause_fill
                          : CupertinoIcons.play_fill,
                      size: 20,
                      onTap: () {
                        c.togglePlay();
                        _scheduleHideControls();
                      },
                    ),
                    const SizedBox(width: 14),
                    _plainIconTap(
                      icon: CupertinoIcons.gobackward_10,
                      size: 18,
                      onTap: () {
                        c.seekRelative(-10);
                        _scheduleHideControls();
                      },
                    ),
                    const SizedBox(width: 12),
                    _plainIconTap(
                      icon: CupertinoIcons.goforward_10,
                      size: 18,
                      onTap: () {
                        c.seekRelative(10);
                        _scheduleHideControls();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Danmaku pill: toggle / compose / settings
              GlassContainer(
                shape: const LiquidRoundedSuperellipse(borderRadius: 22),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _plainIconTap(
                      icon: settings.danmakuEnabled
                          ? CupertinoIcons.captions_bubble_fill
                          : CupertinoIcons.captions_bubble,
                      size: 19,
                      color: settings.danmakuEnabled
                          ? Theme.of(context).colorScheme.primary
                          : Colors.white70,
                      onTap: () {
                        settings.update(() {
                          settings.danmakuEnabled = !settings.danmakuEnabled;
                        });
                      },
                    ),
                    const SizedBox(width: 14),
                    GestureDetector(
                      onTap: _openDanmakuComposer,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(CupertinoIcons.pencil,
                              size: 15, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            '发弹幕',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    _plainIconTap(
                      icon: CupertinoIcons.slider_horizontal_3,
                      size: 18,
                      onTap: _openDanmakuSettings,
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // Quality / Speed / Exit fullscreen pill
              GlassContainer(
                shape: const LiquidRoundedSuperellipse(borderRadius: 22),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: _openQualitySheet,
                      child: Text(
                        _currentQualityLabel(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    GestureDetector(
                      onTap: _openSpeedSheet,
                      child: Text(
                        c.playbackRate == 1.0
                            ? '倍速'
                            : '${c.playbackRate}x',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    _plainIconTap(
                      icon: CupertinoIcons.arrow_down_right_arrow_up_left,
                      size: 18,
                      onTap: () => _setFullscreen(false),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stageIconButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: GlassContainer(
        shape: const LiquidRoundedSuperellipse(borderRadius: 18),
        padding: const EdgeInsets.all(7),
        child: Icon(icon, size: 17, color: Colors.white),
      ),
    );
  }

  Widget _stageTextPill({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onTap: onTap,
      child: GlassContainer(
        shape: const LiquidRoundedSuperellipse(borderRadius: 14),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Text(
          label,
          style: TextStyle(
            color: active ? accent : Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _plainIconTap({
    required IconData icon,
    required double size,
    required VoidCallback onTap,
    Color color = Colors.white,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(icon, size: size, color: color),
      ),
    );
  }

  // ---- Portrait Overview Pane ----

  Widget _buildOverviewPane(bool isDark) {
    final c = _controller;
    final detail = c.detail;
    final accent = Theme.of(context).colorScheme.primary;
    final metaColor = isDark ? Colors.white60 : Colors.black54;
    final pad = AppMetrics.horizontalPadding(context);
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    final title = detail?.title ?? c.card.title;
    final views = detail?.stat.view ?? c.card.views;
    final danmakus = detail?.stat.danmaku ?? c.card.danmakus;
    final pubDateText =
        detail != null && detail.pubdate > 0 ? Formatters.relativeEpoch(detail.pubdate) : '';
    final ownerName = detail?.owner.name.isNotEmpty == true
        ? detail!.owner.name
        : c.card.ownerName;
    final ownerFace = detail?.owner.face ?? c.card.ownerFaceUrl;

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 14, pad, bottomPad + 28),
      children: [
        // Title + expand toggle
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _descExpanded = !_descExpanded),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: _descExpanded ? 6 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    height: 1.32,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF111114),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Icon(
                  _descExpanded
                      ? CupertinoIcons.chevron_up
                      : CupertinoIcons.chevron_down,
                  size: 16,
                  color: metaColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Meta line: views / danmaku / online / date / location
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _metaStat(CupertinoIcons.play_rectangle, Formatters.count(views), metaColor),
            _metaStat(CupertinoIcons.text_bubble, Formatters.count(danmakus), metaColor),
            if (c.onlineCount != null && c.onlineCount!.isNotEmpty)
              _metaStat(CupertinoIcons.person_2, '${c.onlineCount} 人在看', metaColor),
            if (pubDateText.isNotEmpty)
              Text(pubDateText, style: TextStyle(fontSize: 12, color: metaColor)),
            if (detail?.pubLocation != null && detail!.pubLocation!.isNotEmpty)
              Text(detail.pubLocation!, style: TextStyle(fontSize: 12, color: metaColor)),
          ],
        ),

        // Expandable description
        if (_descExpanded && detail != null && detail.desc.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          SelectableText(
            detail.desc.trim(),
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],

        // Resume hint pill
        if (!_resumeDismissed &&
            c.resumeHintSec != null &&
            c.resumeHintSec! > 3) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(CupertinoIcons.clock, size: 15, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '上次看到 ${Formatters.duration(c.resumeHintSec!)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    c.seek(Duration(seconds: c.resumeHintSec!));
                    setState(() => _resumeDismissed = true);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    child: Text(
                      '跳转',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _resumeDismissed = true),
                  child: Icon(CupertinoIcons.xmark, size: 14, color: metaColor),
                ),
              ],
            ),
          ),
        ],

        // UP主 row (outside glass cards so + 关注 can be a prominent GlassButton.custom)
        if (c.bangumiContext == null && ownerName.isNotEmpty) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              GestureDetector(
                onTap: _openUserSpace,
                child: BiliAvatar(url: ownerFace, size: 42),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openUserSpace,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ownerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : const Color(0xFF111114),
                        ),
                      ),
                      if (detail != null && detail.bvid.isNotEmpty)
                        Text(
                          detail.bvid,
                          style: TextStyle(fontSize: 11.5, color: metaColor),
                        ),
                    ],
                  ),
                ),
              ),
              GlassButton.custom(
                style: c.isFollowing
                    ? GlassButtonStyle.clear
                    : GlassButtonStyle.prominent,
                tintColor: c.isFollowing ? null : accent,
                height: 36,
                onTap: _handleFollow,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    c.isFollowing ? '已关注' : '+ 关注',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: c.isFollowing
                          ? (isDark ? Colors.white70 : Colors.black87)
                          : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],

        // Horizontal action strip: 赞 / 币 / 收藏 / 稍后再看 / 弹幕 / 队列 / 分享
        const SizedBox(height: 16),
        _buildActionStrip(isDark, accent, detail),

        // AI summary card
        if (c.aiSummary != null) ...[
          const SizedBox(height: 16),
          _buildAiSummaryCard(c.aiSummary!, isDark, accent, metaColor),
        ],

        // Bangumi episodes
        if (c.bangumiContext != null && c.bangumiContext!.episodes.length > 1) ...[
          const SizedBox(height: 16),
          _sectionHeader(
            '${c.bangumiContext!.seasonTitle} (${c.bangumiContext!.episodes.length}集)',
            isDark,
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: c.bangumiContext!.episodes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final ep = c.bangumiContext!.episodes[i];
                final active = i == c.currentEpisodeIndex;
                return _selectionPill(
                  label: ep.displayTitle,
                  active: active,
                  accent: accent,
                  isDark: isDark,
                  onTap: () => c.switchEpisode(i),
                );
              },
            ),
          ),
        ],

        // Multi-page (分P)
        if (detail != null && detail.pages.length > 1) ...[
          const SizedBox(height: 16),
          _sectionHeader('分P选集 (${detail.pages.length})', isDark),
          const SizedBox(height: 8),
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: detail.pages.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final page = detail.pages[i];
                final active = i == c.currentPageIndex;
                return _selectionPill(
                  label: 'P${page.page} ${page.part}',
                  active: active,
                  accent: accent,
                  isDark: isDark,
                  onTap: () => c.switchPage(i),
                );
              },
            ),
          ),
        ],

        // UGC Season (合集)
        if (detail?.ugcSeason != null &&
            detail!.ugcSeason!.episodes.length > 1) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _sectionHeader(
                  '合集 · ${detail.ugcSeason!.title}',
                  isDark,
                ),
              ),
              GestureDetector(
                onTap: () {
                  final eps = detail.ugcSeason!.episodes;
                  final idx = eps
                      .indexWhere((e) => e.bvid == detail.bvid)
                      .clamp(0, eps.length - 1)
                      .toInt();
                  PlaybackQueue.shared.start(
                    videos: eps.map((e) => e.toVideoCard()).toList(),
                    title: detail.ugcSeason!.title,
                    startIndex: idx,
                  );
                  TerebiToast.show(context, '已将合集加入播放队列',
                      icon: CupertinoIcons.list_bullet);
                },
                child: Text(
                  '加入队列',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: detail.ugcSeason!.episodes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final ep = detail.ugcSeason!.episodes[i];
                final active = ep.bvid == detail.bvid;
                return _selectionPill(
                  label: ep.title,
                  active: active,
                  accent: accent,
                  isDark: isDark,
                  onTap: () {
                    if (!active) _openVideo(ep.toVideoCard());
                  },
                );
              },
            ),
          ),
        ],

        // Chapter pills (viewPoints)
        if (c.viewPoints.isNotEmpty) ...[
          const SizedBox(height: 16),
          _sectionHeader('章节看点', isDark),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: c.viewPoints.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final vp = c.viewPoints[i];
                final curSec = c.position.inMilliseconds / 1000.0;
                final active = curSec >= vp.from && curSec < vp.to;
                return _selectionPill(
                  label: '${Formatters.duration(vp.from.round())} ${vp.content}',
                  active: active,
                  accent: accent,
                  isDark: isDark,
                  onTap: () => c.seek(
                      Duration(milliseconds: (vp.from * 1000).round())),
                );
              },
            ),
          ),
        ],

        // Comment preview card
        const SizedBox(height: 16),
        GestureDetector(
          onTap: _openCommentsSheet,
          child: GlassContainer.card(
            surfaceStyle: GlassSurfaceStyle.solid,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(CupertinoIcons.bubble_left_bubble_right,
                    size: 18, color: accent),
                const SizedBox(width: 10),
                Text(
                  '评论',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  Formatters.count(detail?.stat.reply ?? 0),
                  style: TextStyle(fontSize: 13, color: metaColor),
                ),
                const Spacer(),
                Text(
                  '查看全部',
                  style: TextStyle(fontSize: 12.5, color: metaColor),
                ),
                const SizedBox(width: 4),
                Icon(CupertinoIcons.chevron_right, size: 14, color: metaColor),
              ],
            ),
          ),
        ),

        // Related videos list
        if (c.related.isNotEmpty) ...[
          const SizedBox(height: 20),
          _sectionHeader('相关推荐', isDark),
          const SizedBox(height: 6),
          ...c.related.map(
            (rel) => RowVideoCard(
              card: rel,
              onTap: () => _openVideo(rel),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActionStrip(bool isDark, Color accent, VideoDetail? detail) {
    final c = _controller;
    final dmEnabled = SettingsStore.shared.danmakuEnabled;
    final items = <_ActionItem>[
      _ActionItem(
        icon: c.isLiked
            ? CupertinoIcons.hand_thumbsup_fill
            : CupertinoIcons.hand_thumbsup,
        label: detail != null && detail.stat.like > 0
            ? Formatters.count(detail.stat.like + (c.isLiked ? 1 : 0))
            : '赞',
        active: c.isLiked,
        onTap: _handleLike,
        onLongPress: _handleTriple,
      ),
      _ActionItem(
        icon: c.coinCount > 0
            ? CupertinoIcons.money_dollar_circle_fill
            : CupertinoIcons.money_dollar_circle,
        label: detail != null && detail.stat.coin > 0
            ? Formatters.count(detail.stat.coin)
            : '投币',
        active: c.coinCount > 0,
        onTap: _handleCoin,
      ),
      _ActionItem(
        icon: c.isFavorited ? CupertinoIcons.star_fill : CupertinoIcons.star,
        label: detail != null && detail.stat.favorite > 0
            ? Formatters.count(detail.stat.favorite)
            : '收藏',
        active: c.isFavorited,
        onTap: _handleFavorite,
      ),
      _ActionItem(
        icon: CupertinoIcons.clock,
        label: '稍后再看',
        onTap: _handleWatchLater,
      ),
      _ActionItem(
        icon: dmEnabled
            ? CupertinoIcons.captions_bubble_fill
            : CupertinoIcons.captions_bubble,
        label: '弹幕',
        active: dmEnabled,
        onTap: _openDanmakuComposer,
        onLongPress: () {
          SettingsStore.shared.update(() {
            SettingsStore.shared.danmakuEnabled = !dmEnabled;
          });
        },
      ),
      _ActionItem(
        icon: CupertinoIcons.list_bullet,
        label: PlaybackQueue.shared.isEmpty
            ? '队列'
            : '队列(${PlaybackQueue.shared.length})',
        onTap: _openQueueSheet,
      ),
      _ActionItem(
        icon: CupertinoIcons.share,
        label: '分享',
        onTap: _handleShare,
      ),
    ];

    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          final item = items[i];
          final color = item.active
              ? accent
              : (isDark ? Colors.white70 : Colors.black87);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: item.onTap,
            onLongPress: item.onLongPress,
            child: Container(
              constraints: const BoxConstraints(minWidth: 62),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: item.active
                    ? accent.withValues(alpha: 0.14)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.05)),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(item.icon, size: 20, color: color),
                  const SizedBox(height: 4),
                  Text(
                    item.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight:
                          item.active ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAiSummaryCard(
    AISummary ai,
    bool isDark,
    Color accent,
    Color metaColor,
  ) {
    return GlassContainer.card(
      surfaceStyle: GlassSurfaceStyle.solid,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _aiExpanded = !_aiExpanded),
            child: Row(
              children: [
                Icon(CupertinoIcons.sparkles, size: 17, color: accent),
                const SizedBox(width: 6),
                Text(
                  'AI 视频总结',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                if (ai.outlines.isNotEmpty)
                  Icon(
                    _aiExpanded
                        ? CupertinoIcons.chevron_up
                        : CupertinoIcons.chevron_down,
                    size: 15,
                    color: metaColor,
                  ),
              ],
            ),
          ),
          if (ai.summary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              ai.summary,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ],
          if (_aiExpanded && ai.outlines.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...ai.outlines.map((outline) {
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () =>
                          _controller.seek(Duration(seconds: outline.timestamp)),
                      child: Text(
                        '${Formatters.duration(outline.timestamp)}  ${outline.title}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                    ...outline.parts.map((p) {
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () =>
                            _controller.seek(Duration(seconds: p.timestamp)),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4, left: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                Formatters.duration(p.timestamp),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: accent,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  p.content,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    color:
                                        isDark ? Colors.white70 : Colors.black87,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _metaStat(IconData icon, String text, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12.5, color: color),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }

  Widget _sectionHeader(String text, bool isDark) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: isDark ? Colors.white : const Color(0xFF111114),
      ),
    );
  }

  Widget _selectionPill({
    required String label,
    required bool active,
    required Color accent,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 210),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? accent.withValues(alpha: 0.18)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? accent : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? accent : (isDark ? Colors.white : Colors.black87),
          ),
        ),
      ),
    );
  }
}

class _ActionItem {
  const _ActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool active;
}

// ---- Progress Bar with High-Energy Curve & SponsorBlock Markers ----

class _VideoProgressBar extends StatefulWidget {
  const _VideoProgressBar({
    required this.position,
    required this.duration,
    required this.buffered,
    required this.energyCurve,
    required this.sponsorSegments,
    this.height = 28,
    this.onSeekStart,
    required this.onSeekEnd,
  });

  final Duration position;
  final Duration duration;
  final Duration buffered;
  final List<double> energyCurve;
  final List<SponsorSegment> sponsorSegments;
  final double height;
  final VoidCallback? onSeekStart;
  final void Function(Duration) onSeekEnd;

  @override
  State<_VideoProgressBar> createState() => _VideoProgressBarState();
}

class _VideoProgressBarState extends State<_VideoProgressBar> {
  double? _scrubFraction;

  double get _playedFraction {
    if (_scrubFraction != null) return _scrubFraction!;
    final dur = widget.duration.inMilliseconds;
    if (dur <= 0) return 0;
    return (widget.position.inMilliseconds / dur).clamp(0.0, 1.0).toDouble();
  }

  double get _bufferedFraction {
    final dur = widget.duration.inMilliseconds;
    if (dur <= 0) return 0;
    return (widget.buffered.inMilliseconds / dur).clamp(0.0, 1.0).toDouble();
  }

  void _updateScrub(double localX, double width) {
    if (width <= 0 || widget.duration.inMilliseconds <= 0) return;
    setState(() => _scrubFraction = (localX / width).clamp(0.0, 1.0).toDouble());
  }

  void _commitScrub() {
    final f = _scrubFraction;
    setState(() => _scrubFraction = null);
    if (f != null && widget.duration.inMilliseconds > 0) {
      final ms = (f * widget.duration.inMilliseconds).round();
      widget.onSeekEnd(Duration(milliseconds: ms));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            widget.onSeekStart?.call();
            _updateScrub(d.localPosition.dx, w);
          },
          onTapUp: (_) => _commitScrub(),
          onHorizontalDragStart: (d) {
            widget.onSeekStart?.call();
            _updateScrub(d.localPosition.dx, w);
          },
          onHorizontalDragUpdate: (d) => _updateScrub(d.localPosition.dx, w),
          onHorizontalDragEnd: (_) => _commitScrub(),
          onHorizontalDragCancel: () => setState(() => _scrubFraction = null),
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: CustomPaint(
              painter: _ProgressBarPainter(
                played: _playedFraction,
                buffered: _bufferedFraction,
                durationSec: widget.duration.inMilliseconds / 1000.0,
                energyCurve: widget.energyCurve,
                sponsorSegments: widget.sponsorSegments,
                accent: accent,
                dragging: _scrubFraction != null,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ProgressBarPainter extends CustomPainter {
  const _ProgressBarPainter({
    required this.played,
    required this.buffered,
    required this.durationSec,
    required this.energyCurve,
    required this.sponsorSegments,
    required this.accent,
    required this.dragging,
  });

  final double played;
  final double buffered;
  final double durationSec;
  final List<double> energyCurve;
  final List<SponsorSegment> sponsorSegments;
  final Color accent;
  final bool dragging;

  Color _sponsorColor(String category) {
    switch (category) {
      case 'sponsor':
        return const Color(0xFF34C759);
      case 'intro':
      case 'outro':
        return const Color(0xFF0A84FF);
      case 'selfpromo':
        return const Color(0xFFFFD60A);
      default:
        return const Color(0xFFFF9F0A);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final trackY = size.height * 0.66;
    final trackHeight = dragging ? 4.5 : 3.2;
    final trackRect = Rect.fromLTWH(0, trackY - trackHeight / 2, size.width, trackHeight);

    // High-energy curve above track
    if (energyCurve.length >= 2) {
      final curveMaxH = (trackY - trackHeight / 2 - 2).clamp(4.0, 14.0).toDouble();
      final baseY = trackY - trackHeight / 2;
      final path = Path()..moveTo(0, baseY);
      for (var i = 0; i < energyCurve.length; i++) {
        final x = (i / (energyCurve.length - 1)) * size.width;
        final v = energyCurve[i].clamp(0.0, 1.0).toDouble();
        path.lineTo(x, baseY - v * curveMaxH);
      }
      path
        ..lineTo(size.width, baseY)
        ..close();

      canvas.drawPath(
        path,
        Paint()..color = Colors.white.withValues(alpha: 0.24),
      );
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, size.width * played, size.height));
      canvas.drawPath(
        path,
        Paint()..color = accent.withValues(alpha: 0.45),
      );
      canvas.restore();
    }

    // Background track
    final r = Radius.circular(trackHeight / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(trackRect, r),
      Paint()..color = Colors.white.withValues(alpha: 0.25),
    );

    // Buffered track
    if (buffered > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, trackRect.top, size.width * buffered, trackHeight),
          r,
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.48),
      );
    }

    // SponsorBlock markers
    if (durationSec > 0 && sponsorSegments.isNotEmpty) {
      for (final seg in sponsorSegments) {
        final s = (seg.start / durationSec).clamp(0.0, 1.0).toDouble();
        final e = (seg.end / durationSec).clamp(0.0, 1.0).toDouble();
        if (e <= s) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            size.width * s,
            trackRect.top,
            math.max(2.0, size.width * (e - s)),
            trackHeight,
          ),
          Paint()..color = _sponsorColor(seg.category).withValues(alpha: 0.9),
        );
      }
    }

    // Played track
    if (played > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, trackRect.top, size.width * played, trackHeight),
          r,
        ),
        Paint()..color = accent,
      );
    }

    // Thumb
    final thumbX = (size.width * played).clamp(0.0, size.width).toDouble();
    canvas.drawCircle(
      Offset(thumbX, trackY),
      dragging ? 7.5 : 5.5,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _ProgressBarPainter old) {
    return old.played != played ||
        old.buffered != buffered ||
        old.dragging != dragging ||
        old.energyCurve.length != energyCurve.length ||
        old.sponsorSegments.length != sponsorSegments.length ||
        old.accent != accent;
  }
}

// ---- Favorite Picker Modal Sheet ----

class _FavoritePickerSheet extends StatefulWidget {
  const _FavoritePickerSheet({required this.aid, required this.onSaved});

  final int aid;
  final VoidCallback onSaved;

  @override
  State<_FavoritePickerSheet> createState() => _FavoritePickerSheetState();
}

class _FavoritePickerSheetState extends State<_FavoritePickerSheet> {
  List<FavoriteFolder> _folders = const [];
  final Set<int> _initialIds = {};
  final Set<int> _selectedIds = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await BiliApiInteractions.favoriteFolders(
        mid: BiliHttp.shared.currentUid,
        aid: widget.aid,
      );
      if (!mounted) return;
      _initialIds.clear();
      _selectedIds.clear();
      for (final f in list) {
        if (f.isFavorited) {
          _initialIds.add(f.id);
          _selectedIds.add(f.id);
        }
      }
      setState(() {
        _folders = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final addIds = _selectedIds.difference(_initialIds).toList();
    final delIds = _initialIds.difference(_selectedIds).toList();
    if (addIds.isEmpty && delIds.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = true);
    try {
      await BiliApiInteractions.dealFavorite(
        aid: widget.aid,
        addIds: addIds,
        delIds: delIds,
      );
      widget.onSaved();
      if (!mounted) return;
      TerebiToast.show(context, '已更新收藏夹', icon: CupertinoIcons.star_fill);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      TerebiToast.show(context, '$e',
          icon: CupertinoIcons.exclamationmark_circle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final maxH = MediaQuery.sizeOf(context).height * 0.65;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.paddingOf(context).bottom + 18,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '选择收藏夹',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CupertinoActivityIndicator(radius: 12)),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(_error!, style: const TextStyle(fontSize: 13)),
              )
            else if (_folders.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('暂无收藏夹', style: TextStyle(fontSize: 13.5)),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _folders.length,
                  itemBuilder: (ctx, i) {
                    final f = _folders[i];
                    final checked = _selectedIds.contains(f.id);
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        setState(() {
                          if (checked) {
                            _selectedIds.remove(f.id);
                          } else {
                            _selectedIds.add(f.id);
                          }
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    f.title,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                  Text(
                                    '${f.mediaCount} 个内容 · ${f.isPrivate ? "私密" : "公开"}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              checked
                                  ? CupertinoIcons.checkmark_circle_fill
                                  : CupertinoIcons.circle,
                              color: checked
                                  ? accent
                                  : (isDark ? Colors.white38 : Colors.black26),
                              size: 22,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: GlassButton.custom(
                    style: GlassButtonStyle.clear,
                    height: 44,
                    onTap: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlassButton.custom(
                    style: GlassButtonStyle.prominent,
                    height: 44,
                    onTap: _save,
                    child: _saving
                        ? const CupertinoActivityIndicator(radius: 9)
                        : const Text('完成'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Playback Queue Sheet ----

class _QueueSheet extends StatefulWidget {
  const _QueueSheet({required this.currentBvid, required this.onSelect});

  final String currentBvid;
  final void Function(VideoCard) onSelect;

  @override
  State<_QueueSheet> createState() => _QueueSheetState();
}

class _QueueSheetState extends State<_QueueSheet> {
  @override
  void initState() {
    super.initState();
    PlaybackQueue.shared.addListener(_onQueue);
  }

  void _onQueue() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    PlaybackQueue.shared.removeListener(_onQueue);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final queue = PlaybackQueue.shared;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final maxH = MediaQuery.sizeOf(context).height * 0.68;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.paddingOf(context).bottom + 18,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  '${queue.title} (${queue.length})',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                if (!queue.isEmpty) ...[
                  TextButton(
                    onPressed: queue.reverseOrder,
                    child: const Text('倒序'),
                  ),
                  TextButton(
                    onPressed: queue.clear,
                    child: const Text('清空'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            if (queue.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  '播放队列为空，可在合集或收藏夹中添加',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: queue.items.length,
                  itemBuilder: (ctx, i) {
                    final v = queue.items[i];
                    final active = v.bvid == widget.currentBvid;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        queue.jump(i);
                        widget.onSelect(v);
                      },
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: active
                              ? accent.withValues(alpha: 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 84,
                              child: VideoCover(
                                coverUrl: v.coverUrl,
                                duration: v.duration,
                                borderRadius: 8,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: active
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: active
                                          ? accent
                                          : (isDark
                                              ? Colors.white
                                              : Colors.black87),
                                    ),
                                  ),
                                  if (v.ownerName.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      v.ownerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: isDark
                                            ? Colors.white54
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                CupertinoIcons.xmark,
                                size: 16,
                                color: isDark ? Colors.white38 : Colors.black38,
                              ),
                              onPressed: () => queue.removeAt(i),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---- Danmaku Composer Sheet ----

class _DanmakuComposerSheet extends StatefulWidget {
  const _DanmakuComposerSheet({
    required this.onSend,
    required this.onOpenSettings,
  });

  final Future<void> Function(String msg, int mode, int color) onSend;
  final VoidCallback onOpenSettings;

  @override
  State<_DanmakuComposerSheet> createState() => _DanmakuComposerSheetState();
}

class _DanmakuComposerSheetState extends State<_DanmakuComposerSheet> {
  static const List<int> _palette = [
    0xFFFFFF,
    0xFE0302,
    0xFF7204,
    0xFFD302,
    0x00CD00,
    0x00A1D6,
    0xCC0273,
    0xFF87AD,
  ];

  final TextEditingController _ctrl = TextEditingController();
  int _mode = 1; // 1 scroll, 5 top, 4 bottom
  int _color = 0xFFFFFF;
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.onSend(text, _mode, _color);
      if (!mounted) return;
      TerebiToast.show(context, '弹幕已发送', icon: CupertinoIcons.paperplane_fill);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      TerebiToast.show(context, '发送失败：$e',
          icon: CupertinoIcons.exclamationmark_circle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        bottomInset + MediaQuery.paddingOf(context).bottom + 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '发送弹幕',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: widget.onOpenSettings,
                icon: const Icon(CupertinoIcons.slider_horizontal_3, size: 16),
                label: const Text('弹幕设置'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GlassTextField(
            controller: _ctrl,
            placeholder: '发个友善的弹幕见证当下',
            maxLines: 1,
            autofocus: true,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _modeChip('滚动', 1, accent, isDark),
              const SizedBox(width: 8),
              _modeChip('顶部', 5, accent, isDark),
              const SizedBox(width: 8),
              _modeChip('底部', 4, accent, isDark),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: _palette.map((c) {
              final active = _color == c;
              return GestureDetector(
                onTap: () => setState(() => _color = c),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Color(c | 0xFF000000),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: active
                          ? accent
                          : (isDark ? Colors.white30 : Colors.black26),
                      width: active ? 2.5 : 1,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: GlassButton.custom(
                  style: GlassButtonStyle.clear,
                  height: 44,
                  onTap: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassButton.custom(
                  style: GlassButtonStyle.prominent,
                  height: 44,
                  onTap: _submit,
                  child: _sending
                      ? const CupertinoActivityIndicator(radius: 9)
                      : const Text('发送'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _modeChip(String label, int mode, Color accent, bool isDark) {
    final active = _mode == mode;
    return GestureDetector(
      onTap: () => setState(() => _mode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? accent.withValues(alpha: 0.2)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? accent : Colors.transparent),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? accent : (isDark ? Colors.white : Colors.black87),
          ),
        ),
      ),
    );
  }
}

// ---- Quick Danmaku Settings Sheet ----

class _QuickDanmakuSettingsSheet extends StatefulWidget {
  const _QuickDanmakuSettingsSheet();

  @override
  State<_QuickDanmakuSettingsSheet> createState() =>
      _QuickDanmakuSettingsSheetState();
}

class _QuickDanmakuSettingsSheetState extends State<_QuickDanmakuSettingsSheet> {
  void _update(void Function(SettingsStore s) mutator) {
    SettingsStore.shared.update(() => mutator(SettingsStore.shared));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = SettingsStore.shared;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final maxH = MediaQuery.sizeOf(context).height * 0.72;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.paddingOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '弹幕快速设置',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 12),
              _switchRow(
                label: '显示弹幕',
                value: s.danmakuEnabled,
                accent: accent,
                isDark: isDark,
                onChanged: (v) => _update((st) => st.danmakuEnabled = v),
              ),
              _sliderRow(
                label: '不透明度',
                valueText: '${(s.danmakuOpacity * 100).round()}%',
                value: s.danmakuOpacity,
                min: 0.1,
                max: 1.0,
                accent: accent,
                isDark: isDark,
                onChanged: (v) => _update((st) => st.danmakuOpacity = v),
              ),
              _sliderRow(
                label: '字体缩放',
                valueText: '${(s.danmakuFontScale * 100).round()}%',
                value: s.danmakuFontScale,
                min: 0.6,
                max: 1.6,
                accent: accent,
                isDark: isDark,
                onChanged: (v) => _update((st) => st.danmakuFontScale = v),
              ),
              _sliderRow(
                label: '显示区域',
                valueText: '${(s.danmakuArea * 100).round()}%',
                value: s.danmakuArea,
                min: 0.25,
                max: 1.0,
                divisions: 3,
                accent: accent,
                isDark: isDark,
                onChanged: (v) => _update((st) => st.danmakuArea = v),
              ),
              const SizedBox(height: 6),
              _switchRow(
                label: '滚动弹幕',
                value: s.danmakuShowScroll,
                accent: accent,
                isDark: isDark,
                onChanged: (v) => _update((st) => st.danmakuShowScroll = v),
              ),
              _switchRow(
                label: '顶部弹幕',
                value: s.danmakuShowTop,
                accent: accent,
                isDark: isDark,
                onChanged: (v) => _update((st) => st.danmakuShowTop = v),
              ),
              _switchRow(
                label: '底部弹幕',
                value: s.danmakuShowBottom,
                accent: accent,
                isDark: isDark,
                onChanged: (v) => _update((st) => st.danmakuShowBottom = v),
              ),
              _switchRow(
                label: '防止遮挡字幕',
                value: s.danmakuPreventSubtitleOverlap,
                accent: accent,
                isDark: isDark,
                onChanged: (v) =>
                    _update((st) => st.danmakuPreventSubtitleOverlap = v),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _switchRow({
    required String label,
    required bool value,
    required Color accent,
    required bool isDark,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
          GlassSwitch(
            value: value,
            activeColor: accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    int? divisions,
    required Color accent,
    required bool isDark,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const Spacer(),
              Text(
                valueText,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white60 : Colors.black54,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          GlassSlider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            activeColor: accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
