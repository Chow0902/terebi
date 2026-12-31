import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../core/models/media_models.dart';
import '../../core/network/bili_api_media.dart';
import '../../core/utils/load_state.dart';
import 'bangumi_detail_screen.dart';

class _FilterOption {
  const _FilterOption(this.value, this.label);
  final int value;
  final String label;
}

class BangumiIndexView extends StatefulWidget {
  const BangumiIndexView({super.key, this.scrollController});

  final ScrollController? scrollController;

  @override
  State<BangumiIndexView> createState() => _BangumiIndexViewState();
}

class _BangumiIndexViewState extends State<BangumiIndexView> {
  static const List<_FilterOption> _typeOptions = [
    _FilterOption(1, '番剧'),
    _FilterOption(4, '国创'),
    _FilterOption(2, '电影'),
    _FilterOption(3, '纪录片'),
    _FilterOption(5, '电视剧'),
    _FilterOption(7, '综艺'),
  ];

  static const List<_FilterOption> _orderOptions = [
    _FilterOption(3, '追番'),
    _FilterOption(4, '评分'),
    _FilterOption(2, '播放'),
    _FilterOption(0, '更新'),
  ];

  ScrollController? _ownController;
  ScrollController get _controller =>
      widget.scrollController ?? (_ownController ??= ScrollController());

  int _tabIndex = 0; // 0: 索引, 1: 时间表
  int _seasonType = 1;
  int _order = 3;

  final List<BangumiCard> _items = [];
  final Set<int> _seenSeasonIds = {};
  int _page = 1;
  bool _hasMore = true;
  bool _loadingMore = false;
  LoadState _indexState = const LoadState.idle();

  List<BangumiTimelineDay> _timeline = const [];
  LoadState _timelineState = const LoadState.idle();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    _loadIndex(reset: true);
  }

  @override
  void didUpdateWidget(covariant BangumiIndexView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_onScroll);
      if (oldWidget.scrollController == null) {
        _ownController?.removeListener(_onScroll);
      }
      _controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.scrollController?.removeListener(_onScroll);
    _ownController?.removeListener(_onScroll);
    _ownController?.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_tabIndex != 0 || !_controller.hasClients) return;
    final pos = _controller.position;
    if (!pos.hasContentDimensions) return;
    if (pos.pixels >= pos.maxScrollExtent - 400) {
      _loadIndex(reset: false);
    }
  }

  int _posterColumns(double width) {
    if (width >= 900) return 5;
    if (width >= 600) return 4;
    return 3;
  }

  String _labelFor(List<_FilterOption> options, int value) {
    for (final opt in options) {
      if (opt.value == value) return opt.label;
    }
    return options.first.label;
  }

  Future<void> _loadIndex({required bool reset}) async {
    final targetType = _seasonType;
    final targetOrder = _order;

    if (reset) {
      setState(() {
        _indexState = const LoadState.loading();
        _hasMore = true;
      });
      try {
        final res = await BiliApiMedia.bangumiIndex(
          seasonType: targetType,
          order: targetOrder,
          page: 1,
        );
        if (!mounted ||
            targetType != _seasonType ||
            targetOrder != _order) {
          return;
        }
        final list =
            (res['items'] as List?)?.whereType<BangumiCard>().toList() ??
                const <BangumiCard>[];
        final fresh = <BangumiCard>[];
        final seen = <int>{};
        for (final item in list) {
          if (seen.add(item.seasonId)) fresh.add(item);
        }
        setState(() {
          _items
            ..clear()
            ..addAll(fresh);
          _seenSeasonIds
            ..clear()
            ..addAll(seen);
          _page = 2;
          _hasMore = res['hasMore'] == true;
          _indexState = const LoadState.loaded();
        });
      } catch (e) {
        if (!mounted ||
            targetType != _seasonType ||
            targetOrder != _order) {
          return;
        }
        setState(() => _indexState = LoadState.failed('$e'));
      }
      return;
    }

    if (_loadingMore || !_hasMore || !_indexState.isLoaded) return;
    setState(() => _loadingMore = true);
    try {
      final res = await BiliApiMedia.bangumiIndex(
        seasonType: targetType,
        order: targetOrder,
        page: _page,
      );
      if (!mounted || targetType != _seasonType || targetOrder != _order) {
        return;
      }
      final list =
          (res['items'] as List?)?.whereType<BangumiCard>().toList() ??
              const <BangumiCard>[];
      final appended = <BangumiCard>[];
      for (final item in list) {
        if (_seenSeasonIds.add(item.seasonId)) appended.add(item);
      }
      setState(() {
        _items.addAll(appended);
        _page++;
        _hasMore = res['hasMore'] == true;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      TerebiToast.show(context, '加载更多失败：$e');
    }
  }

  Future<void> _loadTimeline() async {
    setState(() => _timelineState = const LoadState.loading());
    try {
      final days = await BiliApiMedia.bangumiTimeline();
      if (!mounted) return;
      setState(() {
        _timeline = days;
        _timelineState = const LoadState.loaded();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _timelineState = LoadState.failed('$e'));
    }
  }

  void _openDetail({int? seasonId, int? epId}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BangumiDetailScreen(seasonId: seasonId, epId: epId),
      ),
    );
  }

  Widget _buildHeaderControls(double pad) {
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 8, pad, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassSegmentedControl(
            segments: [
              GlassSegment(label: '索引'),
              GlassSegment(label: '时间表'),
            ],
            selectedIndex: _tabIndex,
            onSegmentSelected: (index) {
              if (_tabIndex == index) return;
              setState(() => _tabIndex = index);
              if (index == 1 && _timelineState.isIdle) {
                _loadTimeline();
              }
            },
          ),
          if (_tabIndex == 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                GlassPullDownButton(
                  label: _labelFor(_typeOptions, _seasonType),
                  items: [
                    for (final opt in _typeOptions)
                      GlassMenuItem(
                        title:
                            _seasonType == opt.value ? '✓ ${opt.label}' : opt.label,
                        onTap: () {
                          if (_seasonType == opt.value) return;
                          setState(() {
                            _seasonType = opt.value;
                            _items.clear();
                            _seenSeasonIds.clear();
                          });
                          _loadIndex(reset: true);
                        },
                      ),
                  ],
                ),
                const SizedBox(width: 10),
                GlassPullDownButton(
                  label: _labelFor(_orderOptions, _order),
                  items: [
                    for (final opt in _orderOptions)
                      GlassMenuItem(
                        title: _order == opt.value ? '✓ ${opt.label}' : opt.label,
                        onTap: () {
                          if (_order == opt.value) return;
                          setState(() {
                            _order = opt.value;
                            _items.clear();
                            _seenSeasonIds.clear();
                          });
                          _loadIndex(reset: true);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPosterCard(BuildContext context, BangumiCard item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metaColor = isDark ? Colors.white60 : Colors.black54;
    final showScore = item.score != null &&
        item.score!.trim().isNotEmpty &&
        item.score!.trim() != '0';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openDetail(seasonId: item.seasonId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 3 / 4,
            child: Stack(
              fit: StackFit.expand,
              children: [
                BiliImage(
                  url: item.coverUrl,
                  fit: BoxFit.cover,
                  borderRadius: BorderRadius.circular(AppMetrics.compactRadius),
                  cacheWidth: 480,
                ),
                if (item.badge.isNotEmpty)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        item.badge,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onPrimary,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                if (showScore)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        item.score!,
                        style: const TextStyle(
                          color: Color(0xFFFFB800),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 35,
            child: Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.26,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : const Color(0xFF111114),
              ),
            ),
          ),
          if (item.indexShow.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              item.indexShow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: metaColor),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimelineDay(BuildContext context, BangumiTimelineDay day) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    final header = Row(
      children: [
        if (day.isToday) ...[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
        ],
        Text(
          day.weekdayLabel,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: day.isToday ? FontWeight.w700 : FontWeight.w600,
            color: day.isToday
                ? accent
                : (isDark ? Colors.white70 : Colors.black54),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${day.episodes.length}部',
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
        ),
      ],
    );

    if (day.episodes.isEmpty) {
      return GlassGroupedSection(
        surfaceStyle: GlassSurfaceStyle.solid,
        header: header,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Text(
              '暂无更新',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
          ),
        ],
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < day.episodes.length; i++) {
      final ep = day.episodes[i];
      if (i > 0) {
        rows.add(Divider(height: 0.5, thickness: 0.5, color: dividerColor));
      }
      rows.add(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openDetail(
            seasonId: ep.seasonId,
            epId: ep.episodeId > 0 ? ep.episodeId : null,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 46,
                  child: Text(
                    ep.pubTime.isNotEmpty ? ep.pubTime : '--:--',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: day.isToday
                          ? accent
                          : (isDark ? Colors.white60 : Colors.black54),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                BiliImage(
                  url: ep.coverUrl,
                  width: 46,
                  height: 46,
                  borderRadius: BorderRadius.circular(8),
                  cacheWidth: 160,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ep.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white : const Color(0xFF111114),
                        ),
                      ),
                      if (ep.pubIndex.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          ep.pubIndex,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 14,
                  color: isDark ? Colors.white30 : Colors.black26,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return GlassGroupedSection(
      surfaceStyle: GlassSurfaceStyle.solid,
      header: header,
      children: rows,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top + 56;
    final pad = AppMetrics.horizontalPadding(context);
    final spacing = AppMetrics.itemSpacing;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = _posterColumns(constraints.maxWidth);
        final cardWidth =
            (constraints.maxWidth - pad * 2 - spacing * (cols - 1)) / cols;
        final textScale =
            MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
        final mainAxisExtent =
            cardWidth * 4 / 3 + 6 + 35 * textScale + 2 + 18 * textScale;

        return RefreshIndicator(
          edgeOffset: topPad,
          onRefresh: () =>
              _tabIndex == 0 ? _loadIndex(reset: true) : _loadTimeline(),
          child: CustomScrollView(
            controller: _controller,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: topPad),
                  child: _buildHeaderControls(pad),
                ),
              ),
              if (_tabIndex == 0) ...[
                if (_indexState.isLoading && _items.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 110),
                      child:
                          Center(child: CupertinoActivityIndicator(radius: 13)),
                    ),
                  )
                else if (_indexState.isFailed && _items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 110),
                      child: ErrorStateView(
                        message: _indexState.errorMessage ?? '番剧索引加载失败',
                        onRetry: () => _loadIndex(reset: true),
                      ),
                    ),
                  )
                else if (_items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 110),
                      child: EmptyStateView(
                        icon: CupertinoIcons.film,
                        title: '暂无相关内容',
                        actionLabel: '刷新',
                        onAction: () => _loadIndex(reset: true),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) =>
                            _buildPosterCard(context, _items[index]),
                        childCount: _items.length,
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
                    child: _loadingMore
                        ? const Center(child: CupertinoActivityIndicator())
                        : const SizedBox.shrink(),
                  ),
                ),
              ] else ...[
                if (_timelineState.isLoading && _timeline.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 110),
                      child:
                          Center(child: CupertinoActivityIndicator(radius: 13)),
                    ),
                  )
                else if (_timelineState.isFailed && _timeline.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 110),
                      child: ErrorStateView(
                        message: _timelineState.errorMessage ?? '新番时间表加载失败',
                        onRetry: _loadTimeline,
                      ),
                    ),
                  )
                else if (_timeline.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 110),
                      child: EmptyStateView(
                        icon: CupertinoIcons.calendar,
                        title: '暂无时间表数据',
                        actionLabel: '刷新',
                        onAction: _loadTimeline,
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 110),
                    sliver: SliverList.separated(
                      itemCount: _timeline.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (context, index) =>
                          _buildTimelineDay(context, _timeline[index]),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}
