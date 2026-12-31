import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../app/app_metrics.dart';
import '../../app/app_motion.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../components/video_cards.dart';
import '../../core/models/video_models.dart';
import '../../core/network/bili_api_feed.dart';
import '../../core/network/bili_api_interactions.dart';
import '../../core/storage/blocklist_store.dart';
import '../../core/utils/load_state.dart';
import '../../state/auth_store.dart';
import '../discover/bangumi_index_view.dart';
import '../discover/live_list_view.dart';
import '../player/player_screen.dart';
import '../profile/user_space_screen.dart';

enum _HomeFeed {
  recommend('推荐', CupertinoIcons.sparkles),
  popular('热门', CupertinoIcons.flame),
  ranking('排行', CupertinoIcons.chart_bar),
  live('直播', Icons.sensors_rounded),
  bangumi('番剧', CupertinoIcons.tv);

  const _HomeFeed(this.label, this.icon);
  final String label;
  final IconData icon;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.scrollController});

  final ScrollController scrollController;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  _HomeFeed _feed = _HomeFeed.recommend;

  final List<VideoCard> _rcmdItems = [];
  final Set<String> _rcmdSeen = {};
  final Set<String> _dismissedBvids = {};
  int _freshIdx = 1;
  LoadState _rcmdState = const LoadState.idle();
  bool _rcmdLoadingMore = false;
  bool _rcmdHasMore = true;

  VideoCard? _lastDismissed;
  Timer? _undoTimer;

  final List<VideoCard> _popularItems = [];
  final Set<String> _popularSeen = {};
  int _popularPage = 1;
  LoadState _popularState = const LoadState.idle();
  bool _popularLoadingMore = false;
  bool _popularHasMore = true;

  final List<VideoCard> _rankingItems = [];
  LoadState _rankingState = const LoadState.idle();

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScroll);
    AuthStore.shared.addListener(_onExternalChange);
    BlocklistStore.shared.addListener(_onExternalChange);
    _loadRecommend(reset: true);
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScroll);
      widget.scrollController.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    widget.scrollController.removeListener(_onScroll);
    AuthStore.shared.removeListener(_onExternalChange);
    BlocklistStore.shared.removeListener(_onExternalChange);
    super.dispose();
  }

  void _onExternalChange() {
    if (mounted) setState(() {});
  }

  void _onScroll() {
    if (!widget.scrollController.hasClients) return;
    final pos = widget.scrollController.position;
    if (!pos.hasContentDimensions) return;
    if (pos.pixels < pos.maxScrollExtent - 400) return;
    if (_feed == _HomeFeed.recommend) {
      _loadRecommend(reset: false);
    } else if (_feed == _HomeFeed.popular) {
      _loadPopular(reset: false);
    }
  }

  void _switchFeed(_HomeFeed next) {
    if (_feed == next) return;
    setState(() {
      _feed = next;
      if (next != _HomeFeed.recommend) {
        _clearUndoBanner();
      }
    });
    if (widget.scrollController.hasClients) {
      widget.scrollController.jumpTo(0);
    }
    if (next == _HomeFeed.recommend && _rcmdState.isIdle) {
      _loadRecommend(reset: true);
    } else if (next == _HomeFeed.popular && _popularState.isIdle) {
      _loadPopular(reset: true);
    } else if (next == _HomeFeed.ranking && _rankingState.isIdle) {
      _loadRanking();
    }
  }

  List<VideoCard> get _visibleRcmd => _rcmdItems
      .where((c) =>
          !_dismissedBvids.contains(c.bvid) &&
          !BlocklistStore.shared.isHidden(c.ownerMid))
      .toList();

  List<VideoCard> get _visiblePopular => _popularItems
      .where((c) => !BlocklistStore.shared.isHidden(c.ownerMid))
      .toList();

  List<VideoCard> get _visibleRanking => _rankingItems
      .where((c) => !BlocklistStore.shared.isHidden(c.ownerMid))
      .toList();

  Future<void> _loadRecommend({required bool reset}) async {
    if (reset) {
      if (_rcmdState.isLoading) return;
      _clearUndoBanner();
      setState(() {
        _rcmdState = const LoadState.loading();
        _rcmdHasMore = true;
      });
      _freshIdx = 1;
      try {
        final items = await BiliApiFeed.recommend(freshIdx: _freshIdx);
        if (!mounted) return;
        final fresh = <VideoCard>[];
        final seen = <String>{};
        for (final item in items) {
          if (seen.add(item.bvid)) fresh.add(item);
        }
        setState(() {
          _rcmdItems
            ..clear()
            ..addAll(fresh);
          _rcmdSeen
            ..clear()
            ..addAll(seen);
          _freshIdx = 2;
          _rcmdHasMore = fresh.isNotEmpty;
          _rcmdState = const LoadState.loaded();
        });
      } catch (e) {
        if (!mounted) return;
        setState(() => _rcmdState = LoadState.failed('$e'));
      }
      return;
    }

    if (_rcmdLoadingMore || !_rcmdHasMore || !_rcmdState.isLoaded) return;
    setState(() => _rcmdLoadingMore = true);
    try {
      final items = await BiliApiFeed.recommend(freshIdx: _freshIdx);
      if (!mounted) return;
      final appended = <VideoCard>[];
      for (final item in items) {
        if (_rcmdSeen.add(item.bvid)) appended.add(item);
      }
      setState(() {
        _rcmdItems.addAll(appended);
        _freshIdx++;
        _rcmdHasMore = items.isNotEmpty;
        _rcmdLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _rcmdLoadingMore = false);
      TerebiToast.show(context, '加载更多失败：$e');
    }
  }

  Future<void> _loadPopular({required bool reset}) async {
    if (reset) {
      if (_popularState.isLoading) return;
      setState(() {
        _popularState = const LoadState.loading();
        _popularHasMore = true;
      });
      try {
        final page = await BiliApiFeed.popular(page: 1);
        if (!mounted) return;
        final fresh = <VideoCard>[];
        final seen = <String>{};
        for (final item in page.items) {
          if (seen.add(item.bvid)) fresh.add(item);
        }
        setState(() {
          _popularItems
            ..clear()
            ..addAll(fresh);
          _popularSeen
            ..clear()
            ..addAll(seen);
          _popularPage = 2;
          _popularHasMore = page.hasMore;
          _popularState = const LoadState.loaded();
        });
      } catch (e) {
        if (!mounted) return;
        setState(() => _popularState = LoadState.failed('$e'));
      }
      return;
    }

    if (_popularLoadingMore || !_popularHasMore || !_popularState.isLoaded) {
      return;
    }
    setState(() => _popularLoadingMore = true);
    try {
      final page = await BiliApiFeed.popular(page: _popularPage);
      if (!mounted) return;
      final appended = <VideoCard>[];
      for (final item in page.items) {
        if (_popularSeen.add(item.bvid)) appended.add(item);
      }
      setState(() {
        _popularItems.addAll(appended);
        _popularPage++;
        _popularHasMore = page.hasMore;
        _popularLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _popularLoadingMore = false);
      TerebiToast.show(context, '加载更多失败：$e');
    }
  }

  Future<void> _loadRanking() async {
    if (_rankingState.isLoading) return;
    setState(() => _rankingState = const LoadState.loading());
    try {
      final items = await BiliApiFeed.ranking();
      if (!mounted) return;
      setState(() {
        _rankingItems
          ..clear()
          ..addAll(items);
        _rankingState = const LoadState.loaded();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _rankingState = LoadState.failed('$e'));
    }
  }

  void _openPlayer(VideoCard card) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(card: card),
      ),
    );
  }

  void _openProfileOrLogin() {
    final profile = AuthStore.shared.profile;
    if (profile != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => UserSpaceScreen(mid: profile.mid),
        ),
      );
    } else {
      showQrLoginSheet(context);
    }
  }

  void _clearUndoBanner() {
    _undoTimer?.cancel();
    _undoTimer = null;
    _lastDismissed = null;
  }

  void _dismissCard(VideoCard card) {
    _undoTimer?.cancel();
    setState(() {
      _dismissedBvids.add(card.bvid);
      _lastDismissed = card;
    });
    _undoTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(_clearUndoBanner);
    });
  }

  void _undoDismiss() {
    final card = _lastDismissed;
    if (card == null) return;
    _undoTimer?.cancel();
    setState(() {
      _dismissedBvids.remove(card.bvid);
      _lastDismissed = null;
    });
  }

  Future<void> _addWatchLater(VideoCard card) async {
    if (!AuthStore.shared.isLoggedIn) {
      TerebiToast.show(context, '请先登录后使用稍后再看');
      showQrLoginSheet(context);
      return;
    }
    try {
      await BiliApiInteractions.addWatchLater(card.bvid);
      if (!mounted) return;
      TerebiToast.show(
        context,
        '已加入稍后再看',
        icon: CupertinoIcons.clock,
      );
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '操作失败：$e');
    }
  }

  Future<void> _muteAuthor(VideoCard card) async {
    final mid = card.ownerMid;
    if (mid == null || mid <= 0) return;
    await BlocklistStore.shared.muteAuthor(
      MutedAuthor(
        mid: mid,
        name: card.ownerName,
        faceUrl: card.ownerFaceUrl,
      ),
    );
    if (!mounted) return;
    TerebiToast.show(
      context,
      '不再推荐：${card.ownerName}',
      icon: CupertinoIcons.eye_slash,
    );
  }

  Future<void> _blockAuthor(VideoCard card) async {
    final mid = card.ownerMid;
    if (mid == null || mid <= 0) return;
    if (!AuthStore.shared.isLoggedIn) {
      TerebiToast.show(context, '请先登录后拉黑UP主');
      showQrLoginSheet(context);
      return;
    }
    try {
      await BiliApiInteractions.setBlocked(mid, blocked: true);
      BlocklistStore.shared.addBlockedMid(mid);
      if (!mounted) return;
      TerebiToast.show(
        context,
        '已拉黑UP主：${card.ownerName}',
        icon: CupertinoIcons.nosign,
      );
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '拉黑失败：$e');
    }
  }

  void _copyBvid(VideoCard card) {
    Clipboard.setData(ClipboardData(text: card.bvid));
    TerebiToast.show(
      context,
      '已复制 ${card.bvid}',
      icon: CupertinoIcons.doc_on_doc,
    );
  }

  void _showVideoMenu(VideoCard card, {required bool allowNotInterested}) {
    final hasOwnerMid = card.ownerMid != null && card.ownerMid! > 0;
    final actions = <GlassConfirmationDialogAction>[
      GlassConfirmationDialogAction(
        label: '稍后再看',
        onPressed: () {
          Navigator.of(context).maybePop();
          _addWatchLater(card);
        },
      ),
      if (allowNotInterested)
        GlassConfirmationDialogAction(
          label: '不感兴趣',
          onPressed: () {
            Navigator.of(context).maybePop();
            _dismissCard(card);
          },
        ),
      if (hasOwnerMid)
        GlassConfirmationDialogAction(
          label: '不再推荐该UP主',
          onPressed: () {
            Navigator.of(context).maybePop();
            _muteAuthor(card);
          },
        ),
      if (hasOwnerMid)
        GlassConfirmationDialogAction(
          label: '拉黑UP主',
          isDestructive: true,
          onPressed: () {
            Navigator.of(context).maybePop();
            _blockAuthor(card);
          },
        ),
      GlassConfirmationDialogAction(
        label: '复制BV号',
        onPressed: () {
          Navigator.of(context).maybePop();
          _copyBvid(card);
        },
      ),
      GlassConfirmationDialogAction(
        label: '取消',
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    ];
    showVideoActionMenu(context, card: card, extraActions: actions);
  }

  Widget _buildProfileAction(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profile = AuthStore.shared.profile;
    if (profile != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openProfileOrLogin,
        child: SizedBox(
          width: AppMetrics.minTouchTarget,
          height: AppMetrics.minTouchTarget,
          child: Center(
            child: BiliAvatar(
              url: profile.face,
              size: 32,
              borderColor:
                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.65),
              borderWidth: 1.5,
            ),
          ),
        ),
      );
    }
    return GlassButton.custom(
      width: 36,
      height: 36,
      style: GlassButtonStyle.clear,
      onTap: _openProfileOrLogin,
      child: Icon(
        CupertinoIcons.person_crop_circle,
        size: 21,
        color: isDark ? Colors.white : const Color(0xFF111114),
      ),
    );
  }

  Widget _buildVideoGrid({
    required List<VideoCard> items,
    required Future<void> Function() onRefresh,
    required bool loadingMore,
    required bool allowNotInterested,
    bool showRank = false,
  }) {
    final topPad = MediaQuery.paddingOf(context).top + 56;
    final pad = AppMetrics.horizontalPadding(context);
    final spacing = AppMetrics.gridSpacing(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = AppMetrics.videoColumns(constraints.maxWidth);
        final cardWidth =
            (constraints.maxWidth - pad * 2 - spacing * (cols - 1)) / cols;
        final textScale =
            MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
        final mainAxisExtent =
            cardWidth * 9 / 16 + 8 + 36 * textScale + 4 + 24 * textScale;

        return RefreshIndicator(
          edgeOffset: topPad,
          onRefresh: onRefresh,
          child: CustomScrollView(
            controller: widget.scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, topPad + 8, pad, 0),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final card = items[index];
                      return GridVideoCard(
                        card: card,
                        rank: showRank ? index + 1 : null,
                        onTap: () => _openPlayer(card),
                        onMenuTap: () => _showVideoMenu(
                          card,
                          allowNotInterested: allowNotInterested,
                        ),
                      );
                    },
                    childCount: items.length,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: spacing,
                    mainAxisExtent: mainAxisExtent,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 110),
                  child: loadingMore
                      ? const Center(child: CupertinoActivityIndicator())
                      : const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRankingList(List<VideoCard> items) {
    final topPad = MediaQuery.paddingOf(context).top + 56;
    final pad = AppMetrics.horizontalPadding(context);
    final isRegular = AppMetrics.isRegular(context);
    if (isRegular) {
      return _buildVideoGrid(
        items: items,
        onRefresh: _loadRanking,
        loadingMore: false,
        allowNotInterested: false,
        showRank: true,
      );
    }

    return RefreshIndicator(
      edgeOffset: topPad,
      onRefresh: _loadRanking,
      child: ListView.builder(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(pad, topPad + 8, pad, 110),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final card = items[index];
          return RowVideoCard(
            card: card,
            rank: index + 1,
            onTap: () => _openPlayer(card),
            onMenuTap: () => _showVideoMenu(card, allowNotInterested: false),
          );
        },
      ),
    );
  }

  Widget _buildFeedContent() {
    switch (_feed) {
      case _HomeFeed.recommend:
        final items = _visibleRcmd;
        if (_rcmdState.isLoading && _rcmdItems.isEmpty) {
          return const SkeletonVideoGrid();
        }
        if (_rcmdState.isFailed && _rcmdItems.isEmpty) {
          return Padding(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 56,
              bottom: 110,
            ),
            child: ErrorStateView(
              message: _rcmdState.errorMessage ?? '推荐加载失败',
              onRetry: () => _loadRecommend(reset: true),
            ),
          );
        }
        if (items.isEmpty) {
          return Padding(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 56,
              bottom: 110,
            ),
            child: EmptyStateView(
              icon: CupertinoIcons.play_rectangle,
              title: '暂无推荐内容',
              actionLabel: '换一批',
              onAction: () => _loadRecommend(reset: true),
            ),
          );
        }
        return _buildVideoGrid(
          items: items,
          onRefresh: () => _loadRecommend(reset: true),
          loadingMore: _rcmdLoadingMore,
          allowNotInterested: true,
        );

      case _HomeFeed.popular:
        final items = _visiblePopular;
        if (_popularState.isLoading && _popularItems.isEmpty) {
          return const SkeletonVideoGrid();
        }
        if (_popularState.isFailed && _popularItems.isEmpty) {
          return Padding(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 56,
              bottom: 110,
            ),
            child: ErrorStateView(
              message: _popularState.errorMessage ?? '热门加载失败',
              onRetry: () => _loadPopular(reset: true),
            ),
          );
        }
        if (items.isEmpty) {
          return Padding(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 56,
              bottom: 110,
            ),
            child: EmptyStateView(
              icon: CupertinoIcons.flame,
              title: '暂无热门内容',
              actionLabel: '刷新',
              onAction: () => _loadPopular(reset: true),
            ),
          );
        }
        return _buildVideoGrid(
          items: items,
          onRefresh: () => _loadPopular(reset: true),
          loadingMore: _popularLoadingMore,
          allowNotInterested: false,
        );

      case _HomeFeed.ranking:
        final items = _visibleRanking;
        if (_rankingState.isLoading && _rankingItems.isEmpty) {
          return const SkeletonVideoGrid();
        }
        if (_rankingState.isFailed && _rankingItems.isEmpty) {
          return Padding(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 56,
              bottom: 110,
            ),
            child: ErrorStateView(
              message: _rankingState.errorMessage ?? '排行榜加载失败',
              onRetry: _loadRanking,
            ),
          );
        }
        if (items.isEmpty) {
          return Padding(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 56,
              bottom: 110,
            ),
            child: EmptyStateView(
              icon: CupertinoIcons.chart_bar,
              title: '暂无排行数据',
              actionLabel: '刷新',
              onAction: _loadRanking,
            ),
          );
        }
        return _buildRankingList(items);

      case _HomeFeed.live:
        return LiveListView(scrollController: widget.scrollController);

      case _HomeFeed.bangumi:
        return BangumiIndexView(scrollController: widget.scrollController);
    }
  }

  Widget _buildUndoBanner(BuildContext context) {
    final card = _lastDismissed;
    if (card == null || _feed != _HomeFeed.recommend) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;

    return Positioned(
      left: 16,
      right: 16,
      bottom: MediaQuery.paddingOf(context).bottom + 92,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: GlassContainer.card(
            surfaceStyle: GlassSurfaceStyle.solid,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Icon(
                  CupertinoIcons.eye_slash,
                  size: 16,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '已隐藏：${card.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white : const Color(0xFF111114),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _undoDismiss,
                  style: TextButton.styleFrom(
                    foregroundColor: accent,
                    minimumSize: const Size(48, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    '撤销',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GlassScaffold(
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 18.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        centerTitle: true,
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: widget.scrollController,
        title: GlassPullDownButton(
          icon: Icon(_feed.icon, size: 17),
          label: _feed.label,
          items: [
            for (final feed in _HomeFeed.values)
              GlassMenuItem(
                title: _feed == feed ? '✓ ${feed.label}' : feed.label,
                icon: Icon(feed.icon, size: 17),
                onTap: () => _switchFeed(feed),
              ),
          ],
        ),
        actions: [
          _buildProfileAction(context),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: TerebiMotion.normal,
            switchInCurve: TerebiMotion.smoothOut,
            switchOutCurve: TerebiMotion.smoothIn,
            child: KeyedSubtree(
              key: ValueKey<_HomeFeed>(_feed),
              child: _buildFeedContent(),
            ),
          ),
          _buildUndoBanner(context),
        ],
      ),
    );
  }
}
