import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../core/models/media_models.dart';
import '../../core/models/video_models.dart';
import '../../core/network/bili_api_media.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/load_state.dart';
import '../../state/auth_store.dart';
import '../player/player_screen.dart';

class BangumiDetailScreen extends StatefulWidget {
  const BangumiDetailScreen({super.key, this.seasonId, this.epId});

  final int? seasonId;
  final int? epId;

  @override
  State<BangumiDetailScreen> createState() => _BangumiDetailScreenState();
}

class _BangumiDetailScreenState extends State<BangumiDetailScreen> {
  final ScrollController _scrollController = ScrollController();

  int? _seasonId;
  int? _epId;
  BangumiDetail? _detail;
  bool _isFollowed = false;
  bool _followBusy = false;
  bool _expandSynopsis = false;
  LoadState _state = const LoadState.idle();

  @override
  void initState() {
    super.initState();
    _seasonId = widget.seasonId;
    _epId = widget.epId;
    _loadDetail();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() => _state = const LoadState.loading());
    try {
      final detail = await BiliApiMedia.bangumiDetail(
        seasonId: _seasonId,
        epId: _epId,
      );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _isFollowed = detail.isFollowed;
        _expandSynopsis = false;
        _state = const LoadState.loaded();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _state = LoadState.failed('$e'));
    }
  }

  void _switchSeason(int seasonId) {
    final detail = _detail;
    if (detail == null || seasonId == detail.seasonId) return;
    setState(() {
      _seasonId = seasonId;
      _epId = null;
    });
    _loadDetail();
  }

  Future<void> _toggleFollow() async {
    final detail = _detail;
    if (detail == null || _followBusy) return;
    if (!AuthStore.shared.isLoggedIn) {
      final loggedIn = await showQrLoginSheet(context);
      if (loggedIn == true && mounted) {
        _loadDetail();
      }
      return;
    }
    final nextFollow = !_isFollowed;
    setState(() => _followBusy = true);
    try {
      await BiliApiMedia.setBangumiFollow(detail.seasonId, follow: nextFollow);
      if (!mounted) return;
      setState(() {
        _isFollowed = nextFollow;
        _followBusy = false;
      });
      TerebiToast.show(
        context,
        nextFollow ? '已追番' : '已取消追番',
        icon: nextFollow
            ? CupertinoIcons.heart_fill
            : CupertinoIcons.heart_slash,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _followBusy = false);
      TerebiToast.show(context, '操作失败：$e');
    }
  }

  int _initialPlayIndex() {
    final detail = _detail;
    if (detail == null || detail.episodes.isEmpty) return 0;
    if (_epId != null && _epId! > 0) {
      final idx = detail.episodes.indexWhere((ep) => ep.episodeId == _epId);
      if (idx >= 0) return idx;
    }
    return 0;
  }

  void _playEpisode(int index) {
    final detail = _detail;
    if (detail == null || index < 0 || index >= detail.episodes.length) return;
    final ep = detail.episodes[index];
    final card = VideoCard(
      bvid: ep.bvid,
      title: '${detail.title} ${ep.displayTitle}'.trim(),
      coverUrl: ep.coverUrl ?? detail.coverUrl,
      aid: ep.aid > 0 ? ep.aid : null,
    );
    final ctx = BangumiPlaybackContext(
      seasonId: detail.seasonId,
      seasonTitle: detail.title,
      episodes: detail.episodes,
      currentIndex: index,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          card: card,
          bangumiContext: ctx,
        ),
      ),
    );
  }

  int _episodeColumns(double width) {
    if (width >= 900) return 4;
    if (width >= 600) return 3;
    return 2;
  }

  Widget _buildHero(BuildContext context, BangumiDetail detail) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final topPad = MediaQuery.paddingOf(context).top + 64;
    final pad = AppMetrics.horizontalPadding(context);
    final fadeColor = isDark ? const Color(0xFF0A0A0E) : const Color(0xFFF6F7FC);
    final showScore = detail.score != null &&
        detail.score!.trim().isNotEmpty &&
        detail.score!.trim() != '0';

    return Stack(
      children: [
        Positioned.fill(
          child: ClipRect(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: BiliImage(
                url: detail.coverUrl,
                fit: BoxFit.cover,
                cacheWidth: 480,
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: isDark ? 0.45 : 0.30),
                  fadeColor.withValues(alpha: isDark ? 0.78 : 0.72),
                  fadeColor,
                ],
                stops: const [0.0, 0.72, 1.0],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, topPad, pad, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.32),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: BiliImage(
                  url: detail.coverUrl,
                  width: 112,
                  height: 150,
                  borderRadius: BorderRadius.circular(12),
                  cacheWidth: 480,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      detail.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF111114),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (showScore)
                      Row(
                        children: [
                          const Icon(
                            CupertinoIcons.star_fill,
                            size: 14,
                            color: Color(0xFFFFB800),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            detail.score!,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFFB800),
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          if (detail.scoreCount > 0) ...[
                            const SizedBox(width: 6),
                            Text(
                              '${Formatters.count(detail.scoreCount)}人评',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ],
                      ),
                    if (detail.indexShow.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        detail.indexShow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (detail.episodes.isNotEmpty)
                          GlassButton.custom(
                            shape: AppMetrics.capsuleShape,
                            surfaceStyle: GlassSurfaceStyle.glass,
                            style: GlassButtonStyle.prominent,
                            tintColor: accent.withValues(alpha: isDark ? 0.56 : 0.78),
                            settings: AppMetrics.tintedGlassSettings(accent, isDark),
                            height: 38,
                            onTap: () => _playEpisode(_initialPlayIndex()),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 14),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(CupertinoIcons.play_fill, size: 14),
                                  SizedBox(width: 5),
                                  Text(
                                    '立即观看',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        GlassButton.custom(
                          shape: AppMetrics.capsuleShape,
                          surfaceStyle: GlassSurfaceStyle.glass,
                          style: GlassButtonStyle.clear,
                          settings: AppMetrics.clearGlassSettings(isDark),
                          height: 38,
                          tintColor: _isFollowed
                              ? accent.withValues(alpha: 0.25)
                              : null,
                          onTap: _toggleFollow,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _isFollowed
                                      ? CupertinoIcons.heart_fill
                                      : CupertinoIcons.heart,
                                  size: 15,
                                  color: _isFollowed ? accent : null,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _isFollowed ? '已追番' : '追番',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _isFollowed ? accent : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSeasonSwitcher(BuildContext context, BangumiDetail detail) {
    if (detail.seasons.length <= 1) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    final pad = AppMetrics.horizontalPadding(context);

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: pad),
        itemCount: detail.seasons.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final season = detail.seasons[index];
          final active = season.seasonId == detail.seasonId;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _switchSeason(season.seasonId),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? accent
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.06)),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                season.title.isNotEmpty ? season.title : '第${index + 1}季',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active
                      ? onPrimary
                      : (isDark ? Colors.white70 : Colors.black87),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSynopsis(BuildContext context, BangumiDetail detail) {
    final text = detail.evaluate.trim();
    if (text.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final pad = AppMetrics.horizontalPadding(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 14, pad, 0),
      child: GlassContainer.card(
        surfaceStyle: GlassSurfaceStyle.solid,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '简介',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF111114),
                  ),
                ),
                const Spacer(),
                if (text.length > 90)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        setState(() => _expandSynopsis = !_expandSynopsis),
                    child: Text(
                      _expandSynopsis ? '收起' : '展开',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: accent,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              text,
              maxLines: _expandSynopsis ? null : 4,
              overflow:
                  _expandSynopsis ? TextOverflow.visible : TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEpisodeTile(
    BuildContext context,
    BangumiEpisode ep,
    int index, {
    required bool highlighted,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final bg = highlighted
        ? accent.withValues(alpha: isDark ? 0.22 : 0.14)
        : (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.05));

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _playEpisode(index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppMetrics.compactRadius),
          border: highlighted
              ? Border.all(color: accent.withValues(alpha: 0.7), width: 1)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ep.title.isNotEmpty ? ep.title : '第${index + 1}话',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: highlighted
                          ? accent
                          : (isDark ? Colors.white : const Color(0xFF111114)),
                    ),
                  ),
                ),
                if (ep.badge.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      ep.badge,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (ep.longTitle.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                ep.longTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pad = AppMetrics.horizontalPadding(context);
    final detail = _detail;

    return GlassScaffold(
      background: AppMetrics.buildBackground(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: _scrollController,
        leading: Navigator.of(context).canPop()
            ? GlassButton.custom(
                width: 36,
                height: 36,
                surfaceStyle: GlassSurfaceStyle.glass,
                style: GlassButtonStyle.clear,
                settings: AppMetrics.clearGlassSettings(isDark),
                onTap: () => Navigator.of(context).maybePop(),
                child: Icon(
                  CupertinoIcons.chevron_back,
                  size: 20,
                  color: isDark ? Colors.white : const Color(0xFF111114),
                ),
              )
            : null,
        title: Text(
          detail?.title ?? '番剧详情',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _state.isLoading && detail == null
          ? const Center(child: CupertinoActivityIndicator(radius: 14))
          : (_state.isFailed && detail == null)
              ? ErrorStateView(
                  message: _state.errorMessage ?? '番剧详情加载失败',
                  onRetry: _loadDetail,
                )
              : detail == null
                  ? const EmptyStateView(title: '未找到番剧信息')
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = _episodeColumns(constraints.maxWidth);
                        final textScale = MediaQuery.textScalerOf(context)
                            .scale(1.0)
                            .clamp(1.0, 1.35);

                        return CustomScrollView(
                          controller: _scrollController,
                          slivers: [
                            SliverToBoxAdapter(
                              child: _buildHero(context, detail),
                            ),
                            if (detail.seasons.length > 1)
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: _buildSeasonSwitcher(context, detail),
                                ),
                              ),
                            SliverToBoxAdapter(
                              child: _buildSynopsis(context, detail),
                            ),
                            SliverToBoxAdapter(
                              child: Padding(
                                padding:
                                    EdgeInsets.fromLTRB(pad, 20, pad, 10),
                                child: Row(
                                  children: [
                                    Text(
                                      '选集',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF111114),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '共 ${detail.episodes.length} 话',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: isDark
                                            ? Colors.white54
                                            : Colors.black45,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (detail.episodes.isEmpty)
                              const SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: 32),
                                  child: EmptyStateView(
                                    icon: CupertinoIcons.film,
                                    title: '暂无可播放剧集',
                                  ),
                                ),
                              )
                            else
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(
                                  pad,
                                  0,
                                  pad,
                                  MediaQuery.paddingOf(context).bottom + 36,
                                ),
                                sliver: SliverGrid(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final ep = detail.episodes[index];
                                      final highlighted =
                                          _epId != null &&
                                              _epId! > 0 &&
                                              ep.episodeId == _epId;
                                      return _buildEpisodeTile(
                                        context,
                                        ep,
                                        index,
                                        highlighted: highlighted,
                                      );
                                    },
                                    childCount: detail.episodes.length,
                                  ),
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: cols,
                                    mainAxisSpacing: 10,
                                    crossAxisSpacing: 10,
                                    mainAxisExtent: 62 * textScale,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
    );
  }
}
