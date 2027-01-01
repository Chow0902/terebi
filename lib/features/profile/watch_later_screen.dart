import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';
import '../../app/app_metrics.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../components/video_cards.dart';
import '../../core/models/social_models.dart';
import '../../core/network/bili_api_interactions.dart';
import '../../core/utils/formatters.dart';
import '../../state/auth_store.dart';
import '../../state/playback_queue.dart';
import '../player/player_screen.dart';

class WatchLaterScreen extends StatefulWidget {
  const WatchLaterScreen({super.key});

  @override
  State<WatchLaterScreen> createState() => _WatchLaterScreenState();
}

class _WatchLaterScreenState extends State<WatchLaterScreen> {
  int _tab = 0; // 0: 全部, 1: 未看, 2: 已看完
  final ScrollController _scrollController = ScrollController();

  final List<WatchLaterItem> _items = [];
  int _page = 1;
  bool _hasMore = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (AuthStore.shared.isLoggedIn) {
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 260) {
      _load(reset: false);
    }
  }

  Widget _buildBackground(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF0A0A0E), Color(0xFF000000), Color(0xFF0D0812)]
              : const [Color(0xFFF6F7FC), Color(0xFFEDEFF7), Color(0xFFF7F0F5)],
        ),
      ),
    );
  }

  Future<void> _load({required bool reset}) async {
    if (!AuthStore.shared.isLoggedIn) return;
    if (_loading || (!reset && !_hasMore)) return;
    setState(() {
      _loading = true;
      if (reset) _error = null;
    });
    final page = reset ? 1 : _page;
    try {
      final res = await BiliApiInteractions.watchLater(
        page: page,
        pageSize: 20,
        viewed: _tab == 1 ? 2 : 0,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(res.items);
        _page = page + 1;
        _hasMore = res.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<WatchLaterItem> get _filteredItems {
    switch (_tab) {
      case 1:
        return _items.where((e) => !e.isWatched).toList();
      case 2:
        return _items.where((e) => e.isWatched).toList();
      default:
        return _items;
    }
  }

  void _playAll({int startIndex = 0}) {
    final list = _filteredItems;
    if (list.isEmpty) return;
    final cards = list.map((e) => e.card).toList();
    final safeIndex = startIndex.clamp(0, cards.length - 1);
    PlaybackQueue.shared.start(
      videos: cards,
      title: '稍后再看',
      startIndex: safeIndex,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(card: cards[safeIndex]),
      ),
    );
  }

  Future<void> _removeItem(WatchLaterItem item) async {
    final aid = item.card.aid;
    if (aid == null || aid <= 0) {
      TerebiToast.show(context, '缺少稿件信息，无法移除');
      return;
    }
    try {
      await BiliApiInteractions.removeWatchLater(aid);
      if (!mounted) return;
      setState(() {
        _items.removeWhere((e) => e.card.bvid == item.card.bvid);
      });
      TerebiToast.show(context, '已从稍后再看移除');
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '移除失败：$e');
    }
  }

  void _showManageSheet() {
    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.paddingOf(ctx).bottom + 20,
          ),
          child: GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: [
              GlassListTile(
                leading: const Icon(CupertinoIcons.checkmark_circle),
                title: const Text('移除已看完视频'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  try {
                    await BiliApiInteractions.removeViewedWatchLater();
                    if (!mounted) return;
                    TerebiToast.show(context, '已移除已看完视频');
                    _load(reset: true);
                  } catch (e) {
                    if (!mounted) return;
                    TerebiToast.show(context, '操作失败：$e');
                  }
                },
              ),
              GlassListTile(
                leading: const Icon(
                  CupertinoIcons.trash,
                  color: Color(0xFFFF453A),
                ),
                title: const Text(
                  '清空稍后再看',
                  style: TextStyle(color: Color(0xFFFF453A)),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _confirmClearAll();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _confirmClearAll() {
    GlassDialog.show(
      context: context,
      title: '清空稍后再看',
      message: '确定要清空所有稍后再看视频吗？此操作无法撤销。',
      actions: [
        GlassDialogAction(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: '清空',
          isDestructive: true,
          onPressed: () async {
            Navigator.of(context).pop();
            try {
              await BiliApiInteractions.clearWatchLater();
              if (!mounted) return;
              setState(() {
                _items.clear();
                _hasMore = false;
              });
              TerebiToast.show(context, '已清空稍后再看');
            } catch (e) {
              if (!mounted) return;
              TerebiToast.show(context, '清空失败：$e');
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = context.watch<AuthStore>();
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 28;
    final visible = _filteredItems;

    return GlassScaffold(
      background: _buildBackground(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        title: const Text('稍后再看'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: _scrollController,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (auth.isLoggedIn && visible.isNotEmpty)
            GlassIconButton(
              icon: const Icon(CupertinoIcons.play_fill),
              style: GlassButtonStyle.clear,
              settings: AppMetrics.clearGlassSettings(isDark),
              onPressed: () => _playAll(),
            ),
          if (auth.isLoggedIn)
            GlassIconButton(
              icon: const Icon(CupertinoIcons.ellipsis_circle),
              style: GlassButtonStyle.clear,
              settings: AppMetrics.clearGlassSettings(isDark),
              onPressed: _showManageSheet,
            ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(height: topPad),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: GlassSegmentedControl(
              segments: const [
                GlassSegment(label: '全部'),
                GlassSegment(label: '未看'),
                GlassSegment(label: '已看完'),
              ],
              selectedIndex: _tab,
              onSegmentSelected: (idx) {
                setState(() => _tab = idx);
                _load(reset: true);
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: !auth.isLoggedIn
                ? LoginPromptView(
                    title: '登录后查看稍后再看',
                    description: '保存想看的视频，跨设备同步观看进度',
                    onLogin: () async {
                      final ok = await showQrLoginSheet(context);
                      if (ok == true) _load(reset: true);
                    },
                  )
                : _loading && _items.isEmpty
                    ? const Center(child: CupertinoActivityIndicator(radius: 14))
                    : _error != null && _items.isEmpty
                        ? ErrorStateView(
                            message: _error!,
                            onRetry: () => _load(reset: true),
                          )
                        : visible.isEmpty
                            ? EmptyStateView(
                                icon: CupertinoIcons.clock,
                                title: switch (_tab) {
                                  1 => '没有未看的视频',
                                  2 => '没有已看完的视频',
                                  _ => '稍后再看列表为空',
                                },
                              )
                            : RefreshIndicator(
                                onRefresh: () => _load(reset: true),
                                child: ListView.builder(
                                  controller: _scrollController,
                                  padding: EdgeInsets.fromLTRB(
                                      pad, 0, pad, bottomPad),
                                  itemCount: visible.length +
                                      ((_loading && _hasMore) ? 1 : 0),
                                  itemBuilder: (ctx, idx) {
                                    if (idx >= visible.length) {
                                      return const Padding(
                                        padding: EdgeInsets.all(16),
                                        child: Center(
                                          child: CupertinoActivityIndicator(),
                                        ),
                                      );
                                    }
                                    final item = visible[idx];
                                    final progressText = item.isWatched
                                        ? '已看完'
                                        : (item.progress > 0
                                            ? '看到 ${Formatters.duration(item.progress)}'
                                            : '未观看');
                                    final frac = item.card.duration > 0
                                        ? (item.isWatched
                                            ? 1.0
                                            : (item.progress /
                                                    item.card.duration)
                                                .clamp(0.0, 1.0))
                                        : 0.0;
                                    return _WatchLaterRow(
                                      item: item,
                                      progressText: progressText,
                                      progressFraction: frac,
                                      isDark: isDark,
                                      onTap: () => _playAll(startIndex: idx),
                                      onRemove: () => _removeItem(item),
                                    );
                                  },
                                ),
                              ),
          ),
        ],
      ),
    );
  }
}

class _WatchLaterRow extends StatelessWidget {
  const _WatchLaterRow({
    required this.item,
    required this.progressText,
    required this.progressFraction,
    required this.isDark,
    required this.onTap,
    required this.onRemove,
  });

  final WatchLaterItem item;
  final String progressText;
  final double progressFraction;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final metaColor = isDark ? Colors.white60 : Colors.black54;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 148,
              child: VideoCover(
                coverUrl: item.card.coverUrl,
                duration: item.card.duration,
                progressFraction: progressFraction,
                borderRadius: 10,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 83,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.card.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.28,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white : const Color(0xFF111114),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      item.card.ownerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: metaColor),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          progressText,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: item.isWatched
                                ? Theme.of(context).colorScheme.primary
                                : metaColor,
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onRemove,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              CupertinoIcons.xmark_circle,
                              size: 18,
                              color: metaColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
