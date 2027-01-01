import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../components/video_cards.dart';
import '../../core/models/media_models.dart';
import '../../core/models/social_models.dart';
import '../../core/models/video_models.dart';
import '../../core/network/bili_api_interactions.dart';
import '../../core/network/bili_api_media.dart';
import '../../core/network/bili_http.dart';
import '../../state/auth_store.dart';
import '../../state/playback_queue.dart';
import '../discover/bangumi_detail_screen.dart';
import '../player/player_screen.dart';

Widget _profileGradientBg(BuildContext context) {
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

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  int _tab = 0; // 0: 创建的, 1: 收藏的
  final ScrollController _scrollController = ScrollController();

  List<FavoriteFolder> _created = const [];
  bool _createdLoading = false;
  String? _createdError;

  final List<FavoriteFolder> _collected = [];
  int _collectedPage = 1;
  bool _collectedHasMore = true;
  bool _collectedLoading = false;
  String? _collectedError;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (_activeMid > 0) {
      _loadCreated();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  int get _activeMid {
    final m = AuthStore.shared.profile?.mid ?? 0;
    return m > 0 ? m : BiliHttp.shared.currentUid;
  }

  void _onScroll() {
    if (_tab != 1 || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 260) {
      _loadCollected(reset: false);
    }
  }

  Future<void> _loadCreated() async {
    final mid = _activeMid;
    if (mid <= 0) return;
    setState(() {
      _createdLoading = true;
      _createdError = null;
    });
    try {
      final list = await BiliApiInteractions.favoriteFolders(mid: mid);
      if (!mounted) return;
      setState(() {
        _created = list;
        _createdLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _createdError = e.toString();
        _createdLoading = false;
      });
    }
  }

  Future<void> _loadCollected({required bool reset}) async {
    final mid = _activeMid;
    if (mid <= 0) return;
    if (_collectedLoading || (!reset && !_collectedHasMore)) return;
    setState(() {
      _collectedLoading = true;
      if (reset) _collectedError = null;
    });
    final page = reset ? 1 : _collectedPage;
    try {
      final res = await BiliApiInteractions.collectedFolders(
        mid: mid,
        page: page,
        pageSize: 20,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _collected.clear();
        _collected.addAll(res.items);
        _collectedPage = page + 1;
        _collectedHasMore = res.hasMore;
        _collectedLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _collectedError = e.toString();
        _collectedLoading = false;
      });
    }
  }

  Future<void> _showFolderEditor({FavoriteFolder? existing}) async {
    final ctrl = TextEditingController(text: existing?.title ?? '');
    bool isPrivate = existing?.isPrivate ?? false;
    await GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.viewInsetsOf(ctx).bottom +
                    MediaQuery.paddingOf(ctx).bottom +
                    20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    existing == null ? '新建收藏夹' : '编辑收藏夹',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 14),
                  GlassTextField(
                    controller: ctrl,
                    placeholder: '输入收藏夹名称',
                    maxLines: 1,
                  ),
                  const SizedBox(height: 12),
                  GlassGroupedSection(
                    surfaceStyle: GlassSurfaceStyle.solid,
                    children: [
                      GlassListTile(
                        title: const Text('设为私密'),
                        trailing: GlassSwitch(
                          value: isPrivate,
                          onChanged: (v) => setSheetState(() => isPrivate = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: GlassButton.custom(
                          shape: AppMetrics.capsuleShape,
                          style: GlassButtonStyle.clear,
                          settings: AppMetrics.clearGlassSettings(isDark),
                          height: 44,
                          onTap: () => Navigator.of(ctx).pop(),
                          child: const Text('取消'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GlassButton.custom(
                          shape: AppMetrics.capsuleShape,
                          style: GlassButtonStyle.prominent,
                          height: 44,
                          onTap: () async {
                            final title = ctrl.text.trim();
                            if (title.isEmpty) {
                              TerebiToast.show(ctx, '名称不能为空');
                              return;
                            }
                            Navigator.of(ctx).pop();
                            try {
                              if (existing == null) {
                                await BiliApiInteractions.createFavoriteFolder(
                                  title,
                                  isPrivate: isPrivate,
                                );
                                if (!mounted) return;
                                TerebiToast.show(context, '已创建收藏夹');
                              } else {
                                await BiliApiInteractions.renameFavoriteFolder(
                                  existing.id,
                                  title,
                                  isPrivate: isPrivate,
                                );
                                if (!mounted) return;
                                TerebiToast.show(context, '已更新收藏夹');
                              }
                              _loadCreated();
                            } catch (e) {
                              if (!mounted) return;
                              TerebiToast.show(context, '操作失败：$e');
                            }
                          },
                          child: const Text('保存'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    ctrl.dispose();
  }

  void _showFolderMenu(FavoriteFolder folder) {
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
                leading: const Icon(CupertinoIcons.pencil),
                title: const Text('重命名 / 隐私设置'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _showFolderEditor(existing: folder);
                },
              ),
              GlassListTile(
                leading: const Icon(
                  CupertinoIcons.trash,
                  color: Color(0xFFFF453A),
                ),
                title: const Text(
                  '删除收藏夹',
                  style: TextStyle(color: Color(0xFFFF453A)),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _confirmDeleteFolder(folder);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _confirmDeleteFolder(FavoriteFolder folder) {
    GlassDialog.show(
      context: context,
      title: '删除收藏夹',
      message: '确定删除「${folder.title}」吗？其中的收藏记录将被移除。',
      actions: [
        GlassDialogAction(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: '删除',
          isDestructive: true,
          onPressed: () async {
            Navigator.of(context).pop();
            try {
              await BiliApiInteractions.deleteFavoriteFolder(folder.id);
              if (!mounted) return;
              TerebiToast.show(context, '已删除收藏夹');
              _loadCreated();
            } catch (e) {
              if (!mounted) return;
              TerebiToast.show(context, '删除失败：$e');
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

    return GlassScaffold(
      background: _profileGradientBg(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        title: const Text('我的收藏'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: _scrollController,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (auth.isLoggedIn && _tab == 0)
            GlassIconButton(
              icon: const Icon(CupertinoIcons.add),
              style: GlassButtonStyle.clear,
              settings: AppMetrics.clearGlassSettings(isDark),
              onPressed: () => _showFolderEditor(),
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
                GlassSegment(label: '创建的收藏夹'),
                GlassSegment(label: '收藏的合集'),
              ],
              selectedIndex: _tab,
              onSegmentSelected: (idx) {
                setState(() => _tab = idx);
                if (idx == 1 && auth.isLoggedIn && _collected.isEmpty) {
                  _loadCollected(reset: true);
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: !auth.isLoggedIn
                ? LoginPromptView(
                    title: '登录后查看收藏夹',
                    description: '管理创建与收藏的视频收藏夹和合集',
                    onLogin: () async {
                      final ok = await showQrLoginSheet(context);
                      if (ok == true) {
                        _loadCreated();
                        if (_tab == 1) _loadCollected(reset: true);
                      }
                    },
                  )
                : _tab == 0
                    ? _buildFolderList(
                        folders: _created,
                        loading: _createdLoading,
                        error: _createdError,
                        hasMore: false,
                        isOwned: true,
                        pad: pad,
                        bottomPad: bottomPad,
                        isDark: isDark,
                        onRefresh: _loadCreated,
                      )
                    : _buildFolderList(
                        folders: _collected,
                        loading: _collectedLoading,
                        error: _collectedError,
                        hasMore: _collectedHasMore,
                        isOwned: false,
                        pad: pad,
                        bottomPad: bottomPad,
                        isDark: isDark,
                        onRefresh: () => _loadCollected(reset: true),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFolderList({
    required List<FavoriteFolder> folders,
    required bool loading,
    required String? error,
    required bool hasMore,
    required bool isOwned,
    required double pad,
    required double bottomPad,
    required bool isDark,
    required Future<void> Function() onRefresh,
  }) {
    if (loading && folders.isEmpty) {
      return const Center(child: CupertinoActivityIndicator(radius: 14));
    }
    if (error != null && folders.isEmpty) {
      return ErrorStateView(message: error, onRetry: onRefresh);
    }
    if (folders.isEmpty) {
      return EmptyStateView(
        icon: CupertinoIcons.star,
        title: isOwned ? '暂无收藏夹' : '暂无收藏的合集',
        actionLabel: isOwned ? '新建收藏夹' : null,
        onAction: isOwned ? () => _showFolderEditor() : null,
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        controller: _scrollController,
        padding: EdgeInsets.fromLTRB(pad, 4, pad, bottomPad),
        children: [
          GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: folders.map((f) {
              final parts = <String>[
                '${f.mediaCount} 个视频',
                if (isOwned) (f.isPrivate ? '私密' : '公开'),
                if (!isOwned && f.isSeason) '合集',
                if (!isOwned && f.ownerName.isNotEmpty) f.ownerName,
              ];
              return GlassListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: BiliImage(
                    url: f.coverUrl,
                    width: 68,
                    height: 44,
                    cacheWidth: 200,
                  ),
                ),
                title: Text(
                  f.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                subtitle: Text(
                  parts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                trailing: isOwned
                    ? IconButton(
                        icon: Icon(
                          CupertinoIcons.ellipsis,
                          size: 18,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                        onPressed: () => _showFolderMenu(f),
                      )
                    : Icon(
                        CupertinoIcons.chevron_forward,
                        size: 16,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _FavoriteFolderDetailScreen(
                      folder: f,
                      isOwned: isOwned,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          if (loading && hasMore)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CupertinoActivityIndicator()),
            ),
        ],
      ),
    );
  }
}

class _FavoriteFolderDetailScreen extends StatefulWidget {
  const _FavoriteFolderDetailScreen({
    required this.folder,
    required this.isOwned,
  });

  final FavoriteFolder folder;
  final bool isOwned;

  @override
  State<_FavoriteFolderDetailScreen> createState() =>
      _FavoriteFolderDetailScreenState();
}

class _FavoriteFolderDetailScreenState
    extends State<_FavoriteFolderDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  final List<VideoCard> _videos = [];
  int _page = 1;
  bool _hasMore = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load(reset: true);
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

  Future<void> _load({required bool reset}) async {
    if (_loading || (!reset && !_hasMore)) return;
    setState(() {
      _loading = true;
      if (reset) _error = null;
    });
    final page = reset ? 1 : _page;
    try {
      final res = await BiliApiInteractions.favoriteMedias(
        mediaId: widget.folder.id,
        isSeason: widget.folder.isSeason,
        page: page,
        pageSize: 20,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _videos.clear();
        _videos.addAll(res.items);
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

  void _playAll({int startIndex = 0}) {
    if (_videos.isEmpty) return;
    final safeIdx = startIndex.clamp(0, _videos.length - 1);
    PlaybackQueue.shared.start(
      videos: _videos,
      title: widget.folder.title,
      startIndex: safeIdx,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(card: _videos[safeIdx]),
      ),
    );
  }

  Future<void> _removeVideo(VideoCard card) async {
    final aid = card.aid;
    if (aid == null || aid <= 0) return;
    try {
      await BiliApiInteractions.batchDeleteFavorites(widget.folder.id, [aid]);
      if (!mounted) return;
      setState(() => _videos.removeWhere((v) => v.bvid == card.bvid));
      TerebiToast.show(context, '已移出收藏夹');
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '移除失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 28;

    return GlassScaffold(
      background: _profileGradientBg(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        title: Text(widget.folder.title),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: _scrollController,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (_videos.isNotEmpty)
            GlassIconButton(
              icon: const Icon(CupertinoIcons.play_fill),
              style: GlassButtonStyle.clear,
              settings: AppMetrics.clearGlassSettings(isDark),
              onPressed: () => _playAll(),
            ),
        ],
      ),
      body: _loading && _videos.isEmpty
          ? const Center(child: CupertinoActivityIndicator(radius: 14))
          : _error != null && _videos.isEmpty
              ? ErrorStateView(
                  message: _error!,
                  onRetry: () => _load(reset: true),
                )
              : _videos.isEmpty
                  ? const EmptyStateView(
                      icon: CupertinoIcons.tray,
                      title: '收藏夹内暂无视频',
                    )
                  : RefreshIndicator(
                      onRefresh: () => _load(reset: true),
                      child: ListView.builder(
                        controller: _scrollController,
                        padding: EdgeInsets.fromLTRB(pad, topPad, pad, bottomPad),
                        itemCount:
                            _videos.length + ((_loading && _hasMore) ? 1 : 0),
                        itemBuilder: (ctx, idx) {
                          if (idx >= _videos.length) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CupertinoActivityIndicator()),
                            );
                          }
                          final card = _videos[idx];
                          return RowVideoCard(
                            card: card,
                            onTap: () => _playAll(startIndex: idx),
                            onMenuTap: (widget.isOwned && !widget.folder.isSeason)
                                ? () {
                                    GlassDialog.show(
                                      context: context,
                                      title: '移出收藏夹',
                                      message: '确定将「${card.title}」移出当前收藏夹？',
                                      actions: [
                                        GlassDialogAction(
                                          label: '取消',
                                          onPressed: () =>
                                              Navigator.of(context).pop(),
                                        ),
                                        GlassDialogAction(
                                          label: '移出',
                                          isDestructive: true,
                                          onPressed: () {
                                            Navigator.of(context).pop();
                                            _removeVideo(card);
                                          },
                                        ),
                                      ],
                                    );
                                  }
                                : null,
                          );
                        },
                      ),
                    ),
    );
  }
}

class MyBangumiScreen extends StatefulWidget {
  const MyBangumiScreen({super.key});

  @override
  State<MyBangumiScreen> createState() => _MyBangumiScreenState();
}

class _MyBangumiScreenState extends State<MyBangumiScreen> {
  int _tab = 0; // 0: 追番 (type=1), 1: 追剧 (type=2)
  final ScrollController _scrollController = ScrollController();

  final List<BangumiCard> _items = [];
  int _page = 1;
  bool _hasMore = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (_activeMid > 0) {
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  int get _activeMid {
    final m = AuthStore.shared.profile?.mid ?? 0;
    return m > 0 ? m : BiliHttp.shared.currentUid;
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 260) {
      _load(reset: false);
    }
  }

  Future<void> _load({required bool reset}) async {
    final mid = _activeMid;
    if (mid <= 0) return;
    if (_loading || (!reset && !_hasMore)) return;
    setState(() {
      _loading = true;
      if (reset) _error = null;
    });
    final page = reset ? 1 : _page;
    try {
      final res = await BiliApiMedia.myBangumi(
        mid: mid,
        type: _tab == 0 ? 1 : 2,
        page: page,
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = context.watch<AuthStore>();
    final width = MediaQuery.sizeOf(context).width;
    final cols = AppMetrics.posterColumns(width);
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 28;

    return GlassScaffold(
      background: _profileGradientBg(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        title: const Text('我的追番'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: _scrollController,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: Column(
        children: [
          SizedBox(height: topPad),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: GlassSegmentedControl(
              segments: const [
                GlassSegment(label: '追番'),
                GlassSegment(label: '追剧'),
              ],
              selectedIndex: _tab,
              onSegmentSelected: (idx) {
                setState(() => _tab = idx);
                if (auth.isLoggedIn) _load(reset: true);
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: !auth.isLoggedIn
                ? LoginPromptView(
                    title: '登录后查看追番列表',
                    description: '同步你的番剧、国创与追剧进度',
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
                        : _items.isEmpty
                            ? EmptyStateView(
                                icon: CupertinoIcons.tv,
                                title: _tab == 0 ? '还没有追番' : '还没有追剧',
                              )
                            : RefreshIndicator(
                                onRefresh: () => _load(reset: true),
                                child: GridView.builder(
                                  controller: _scrollController,
                                  padding: EdgeInsets.fromLTRB(
                                      pad, 4, pad, bottomPad),
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: cols,
                                    mainAxisSpacing: 14,
                                    crossAxisSpacing: 12,
                                    childAspectRatio: 0.56,
                                  ),
                                  itemCount: _items.length +
                                      ((_loading && _hasMore) ? 1 : 0),
                                  itemBuilder: (ctx, idx) {
                                    if (idx >= _items.length) {
                                      return const Center(
                                        child: CupertinoActivityIndicator(),
                                      );
                                    }
                                    final item = _items[idx];
                                    return GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => BangumiDetailScreen(
                                            seasonId: item.seasonId,
                                          ),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                BiliImage(
                                                  url: item.coverUrl,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  cacheWidth: 400,
                                                ),
                                                if (item.badge.isNotEmpty)
                                                  Positioned(
                                                    top: 6,
                                                    right: 6,
                                                    child: Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 5,
                                                        vertical: 2,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .primary,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(5),
                                                      ),
                                                      child: Text(
                                                        item.badge,
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 9.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            item.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w500,
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF111114),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item.progress.isNotEmpty
                                                ? item.progress
                                                : item.indexShow,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isDark
                                                  ? Colors.white54
                                                  : Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ),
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
