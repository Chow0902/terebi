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
import '../../core/storage/history_store.dart';
import '../../core/utils/formatters.dart';
import '../../state/auth_store.dart';
import '../player/player_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  int _tab = 0; // 0: 本地, 1: 云端
  final ScrollController _scrollController = ScrollController();

  final List<HistoryEntry> _cloud = [];
  int _max = 0;
  int _viewAt = 0;
  bool _cloudHasMore = true;
  bool _cloudLoading = false;
  String? _cloudError;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_tab != 1 || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 260) {
      _loadCloud(reset: false);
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

  Future<void> _loadCloud({required bool reset}) async {
    if (!AuthStore.shared.isLoggedIn) return;
    if (_cloudLoading || (!reset && !_cloudHasMore)) return;
    setState(() {
      _cloudLoading = true;
      if (reset) _cloudError = null;
    });
    try {
      final res = await BiliApiInteractions.cloudHistory(
        max: reset ? 0 : _max,
        viewAt: reset ? 0 : _viewAt,
        pageSize: 20,
      );
      if (!mounted) return;
      final entries = res['entries'] as List<HistoryEntry>? ?? const [];
      setState(() {
        if (reset) _cloud.clear();
        _cloud.addAll(entries);
        _max = res['max'] as int? ?? 0;
        _viewAt = res['viewAt'] as int? ?? 0;
        _cloudHasMore = res['hasMore'] as bool? ?? false;
        _cloudLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cloudError = e.toString();
        _cloudLoading = false;
      });
    }
  }

  Future<void> _deleteCloudItem(HistoryEntry entry) async {
    final kid = entry.deleteKid;
    if (kid == null || kid.isEmpty) {
      TerebiToast.show(context, '该记录不支持云端删除');
      return;
    }
    try {
      await BiliApiInteractions.deleteHistoryItem(kid);
      if (!mounted) return;
      setState(() {
        _cloud.removeWhere((e) => e.deleteKid == kid);
      });
      TerebiToast.show(context, '已删除云端记录');
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '删除失败：$e');
    }
  }

  void _confirmClear() {
    final isLocal = _tab == 0;
    GlassDialog.show(
      context: context,
      title: isLocal ? '清空本地历史' : '清空云端历史',
      message: isLocal
          ? '确定清空本机保存的所有观看记录吗？'
          : '确定清空哔哩哔哩账号的云端观看历史吗？此操作无法撤销。',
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
            if (isLocal) {
              await HistoryStore.shared.clear();
              if (!mounted) return;
              TerebiToast.show(context, '已清空本地历史');
            } else {
              try {
                await BiliApiInteractions.clearCloudHistory();
                if (!mounted) return;
                setState(() {
                  _cloud.clear();
                  _max = 0;
                  _viewAt = 0;
                  _cloudHasMore = false;
                });
                TerebiToast.show(context, '已清空云端历史');
              } catch (e) {
                if (!mounted) return;
                TerebiToast.show(context, '清空失败：$e');
              }
            }
          },
        ),
      ],
    );
  }

  void _openEntry(HistoryEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(card: entry.toVideoCard()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = context.watch<AuthStore>();
    final localEntries = context.watch<HistoryStore>().entries;
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 28;
    final canClear = _tab == 0
        ? localEntries.isNotEmpty
        : (auth.isLoggedIn && _cloud.isNotEmpty);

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
        title: const Text('观看历史'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: _scrollController,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (canClear)
            GlassIconButton(
              icon: const Icon(CupertinoIcons.trash),
              style: GlassButtonStyle.clear,
              settings: AppMetrics.clearGlassSettings(isDark),
              onPressed: _confirmClear,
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
                GlassSegment(label: '本地历史'),
                GlassSegment(label: '云端历史'),
              ],
              selectedIndex: _tab,
              onSegmentSelected: (idx) {
                setState(() => _tab = idx);
                if (idx == 1 && auth.isLoggedIn && _cloud.isEmpty) {
                  _loadCloud(reset: true);
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _tab == 0
                ? _buildLocalList(localEntries, pad, bottomPad, isDark)
                : _buildCloudList(auth, pad, bottomPad, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildLocalList(
    List<HistoryEntry> entries,
    double pad,
    double bottomPad,
    bool isDark,
  ) {
    if (entries.isEmpty) {
      return const EmptyStateView(
        icon: CupertinoIcons.clock,
        title: '暂无本地观看记录',
        description: '开启无痕模式时不会记录观看历史',
      );
    }
    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(pad, 0, pad, bottomPad),
      itemCount: entries.length,
      itemBuilder: (ctx, idx) {
        final e = entries[idx];
        return _HistoryRow(
          entry: e,
          isDark: isDark,
          onTap: () => _openEntry(e),
          onDelete: () => HistoryStore.shared.remove(e.bvid),
        );
      },
    );
  }

  Widget _buildCloudList(
    AuthStore auth,
    double pad,
    double bottomPad,
    bool isDark,
  ) {
    if (!auth.isLoggedIn) {
      return LoginPromptView(
        title: '登录后查看云端历史',
        description: '跨设备同步哔哩哔哩观看进度与记录',
        onLogin: () async {
          final ok = await showQrLoginSheet(context);
          if (ok == true) _loadCloud(reset: true);
        },
      );
    }
    if (_cloudLoading && _cloud.isEmpty) {
      return const Center(child: CupertinoActivityIndicator(radius: 14));
    }
    if (_cloudError != null && _cloud.isEmpty) {
      return ErrorStateView(
        message: _cloudError!,
        onRetry: () => _loadCloud(reset: true),
      );
    }
    if (_cloud.isEmpty) {
      return const EmptyStateView(
        icon: CupertinoIcons.cloud,
        title: '暂无云端观看记录',
      );
    }
    return RefreshIndicator(
      onRefresh: () => _loadCloud(reset: true),
      child: ListView.builder(
        controller: _scrollController,
        padding: EdgeInsets.fromLTRB(pad, 0, pad, bottomPad),
        itemCount: _cloud.length + ((_cloudLoading && _cloudHasMore) ? 1 : 0),
        itemBuilder: (ctx, idx) {
          if (idx >= _cloud.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CupertinoActivityIndicator()),
            );
          }
          final e = _cloud[idx];
          return _HistoryRow(
            entry: e,
            isDark: isDark,
            onTap: () => _openEntry(e),
            onDelete: () => _deleteCloudItem(e),
          );
        },
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.entry,
    required this.isDark,
    required this.onTap,
    required this.onDelete,
  });

  final HistoryEntry entry;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final metaColor = isDark ? Colors.white60 : Colors.black54;
    final progressLabel = entry.isFinished
        ? '已看完'
        : (entry.progress > 0
            ? '看到 ${Formatters.duration(entry.progress)}'
            : '刚观看');
    final timeLabel =
        entry.updatedAt > 0 ? Formatters.relativeEpoch(entry.updatedAt) : '';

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
                coverUrl: entry.coverUrl,
                duration: entry.duration,
                progressFraction: entry.isFinished ? 1.0 : entry.fraction,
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
                      entry.title,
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
                    if (entry.ownerName.isNotEmpty)
                      Text(
                        entry.ownerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: metaColor),
                      ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            timeLabel.isNotEmpty
                                ? '$progressLabel · $timeLabel'
                                : progressLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: metaColor),
                          ),
                        ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onDelete,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              CupertinoIcons.trash,
                              size: 16,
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
