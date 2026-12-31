import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../components/video_cards.dart';
import '../../core/models/social_models.dart';
import '../../core/network/bili_api_social.dart';
import '../../core/storage/blocklist_store.dart';
import '../../core/storage/settings_store.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/load_state.dart';
import '../../state/auth_store.dart';
import '../player/live_player_screen.dart';
import '../player/player_screen.dart';
import '../profile/user_space_screen.dart';
import 'article_reader_screen.dart';
import 'dynamic_detail_screen.dart';
import 'dynamic_publish_sheet.dart';

class DynamicsScreen extends StatefulWidget {
  const DynamicsScreen({super.key, required this.scrollController});

  final ScrollController scrollController;

  @override
  State<DynamicsScreen> createState() => _DynamicsScreenState();
}

class _DynamicsScreenState extends State<DynamicsScreen> {
  String _feedType = 'all'; // 'all' | 'video'
  int? _selectedHostMid;

  List<DynamicPortalUP> _portalUps = [];
  List<DynamicPost> _posts = [];
  String _offset = '';
  bool _hasMore = false;
  bool _loadingMore = false;
  LoadState _loadState = const LoadState.idle();
  int _requestToken = 0;
  bool _wasLoggedIn = false;

  @override
  void initState() {
    super.initState();
    _wasLoggedIn = AuthStore.shared.isLoggedIn;
    AuthStore.shared.addListener(_onAuthChanged);
    SettingsStore.shared.addListener(_onFilterChanged);
    BlocklistStore.shared.addListener(_onFilterChanged);
    widget.scrollController.addListener(_onScroll);
    if (_wasLoggedIn) {
      _loadInitial();
    }
  }

  @override
  void dispose() {
    AuthStore.shared.removeListener(_onAuthChanged);
    SettingsStore.shared.removeListener(_onFilterChanged);
    BlocklistStore.shared.removeListener(_onFilterChanged);
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  void _onAuthChanged() {
    final loggedIn = AuthStore.shared.isLoggedIn;
    if (loggedIn && !_wasLoggedIn) {
      _wasLoggedIn = true;
      _loadInitial();
    } else if (!loggedIn && _wasLoggedIn) {
      _wasLoggedIn = false;
      _requestToken++;
      setState(() {
        _portalUps = [];
        _posts = [];
        _offset = '';
        _hasMore = false;
        _selectedHostMid = null;
        _loadState = const LoadState.idle();
      });
    } else if (mounted) {
      setState(() {});
    }
  }

  void _onFilterChanged() {
    if (mounted) setState(() {});
  }

  void _onScroll() {
    if (!AuthStore.shared.isLoggedIn ||
        _loadingMore ||
        !_hasMore ||
        !_loadState.isLoaded) {
      return;
    }
    if (!widget.scrollController.hasClients) return;
    final pos = widget.scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 320) {
      _loadFeed(reset: false);
    }
  }

  Future<void> _loadInitial() async {
    await Future.wait([
      _loadPortal(),
      _loadFeed(reset: true),
    ]);
  }

  Future<void> _loadPortal() async {
    try {
      final ups = await BiliApiSocial.dynamicPortal();
      if (!mounted) return;
      setState(() => _portalUps = ups);
    } catch (_) {}
  }

  Future<void> _loadFeed({required bool reset}) async {
    final token = ++_requestToken;
    final targetOffset = reset ? '' : _offset;
    final type = _feedType;
    final hostMid = _selectedHostMid;

    if (reset) {
      setState(() {
        _loadState =
            _posts.isEmpty ? const LoadState.loading() : _loadState;
        _loadingMore = false;
      });
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final page = await BiliApiSocial.dynamicsFeed(
        type: type,
        hostMid: hostMid,
        offset: targetOffset,
      );
      if (!mounted || token != _requestToken) return;
      setState(() {
        if (reset) {
          _posts = page.items;
        } else {
          final seen = _posts.map((e) => e.idStr).toSet();
          for (final item in page.items) {
            if (seen.add(item.idStr)) _posts.add(item);
          }
        }
        _offset = page.offset;
        _hasMore = page.hasMore && page.offset.isNotEmpty;
        _loadingMore = false;
        _loadState = const LoadState.loaded();
      });
    } catch (e) {
      if (!mounted || token != _requestToken) return;
      if (reset && _posts.isEmpty) {
        setState(() {
          _loadingMore = false;
          _loadState = LoadState.failed(e.toString());
        });
      } else {
        setState(() => _loadingMore = false);
        TerebiToast.show(context, '加载失败：$e');
      }
    }
  }

  Future<void> _refresh() async {
    await Future.wait([
      _loadPortal(),
      _loadFeed(reset: true),
    ]);
  }

  void _selectFeedType(String type) {
    if (_feedType == type) return;
    setState(() {
      _feedType = type;
      _posts = [];
      _offset = '';
    });
    if (widget.scrollController.hasClients) {
      widget.scrollController.jumpTo(0);
    }
    _loadFeed(reset: true);
  }

  void _toggleFilterCommerce() {
    final next = !SettingsStore.shared.filterCommerce;
    SettingsStore.shared.update(() {
      SettingsStore.shared.filterCommerce = next;
    });
    TerebiToast.show(
      context,
      next ? '已开启屏蔽带货动态' : '已关闭屏蔽带货动态',
    );
  }

  void _onPortalTap(DynamicPortalUP up) {
    if (up.isLive) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LivePlayerScreen(
            roomId: up.liveRoomId!,
            title: up.uname,
          ),
        ),
      );
      return;
    }
    setState(() {
      _selectedHostMid = _selectedHostMid == up.mid ? null : up.mid;
      _posts = [];
      _offset = '';
    });
    if (widget.scrollController.hasClients) {
      widget.scrollController.jumpTo(0);
    }
    _loadFeed(reset: true);
  }

  Future<void> _openCompose() async {
    if (!AuthStore.shared.isLoggedIn) {
      await showQrLoginSheet(context);
      return;
    }
    final ok = await showDynamicPublishSheet(context);
    if (ok == true && mounted) {
      _refresh();
    }
  }

  List<DynamicPost> get _visiblePosts {
    final filterCommerce = SettingsStore.shared.filterCommerce;
    return _posts.where((post) {
      if (BlocklistStore.shared.isHidden(post.authorMid)) return false;
      if (post.orig != null &&
          BlocklistStore.shared.isHidden(post.orig!.authorMid)) {
        return false;
      }
      if (filterCommerce && post.isCommerce) return false;
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = AuthStore.shared.isLoggedIn;
    final filterCommerce = SettingsStore.shared.filterCommerce;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GlassScaffold(
      background: AppMetrics.buildBackground(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      edgeFade: true,
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        title: const Text('动态'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: widget.scrollController,
        actions: [
          if (loggedIn) ...[
            GlassIconButton(
              icon: const Icon(CupertinoIcons.square_pencil),
              onPressed: _openCompose,
            ),
            GlassPullDownButton(
              icon: const Icon(CupertinoIcons.line_horizontal_3_decrease),
              items: [
                GlassMenuItem(
                  title: '全部动态',
                  icon: Icon(
                    _feedType == 'all'
                        ? CupertinoIcons.checkmark
                        : CupertinoIcons.square_stack_3d_up,
                    size: 18,
                  ),
                  onTap: () => _selectFeedType('all'),
                ),
                GlassMenuItem(
                  title: '仅视频动态',
                  icon: Icon(
                    _feedType == 'video'
                        ? CupertinoIcons.checkmark
                        : CupertinoIcons.play_rectangle,
                    size: 18,
                  ),
                  onTap: () => _selectFeedType('video'),
                ),
                GlassMenuItem(
                  title: filterCommerce ? '屏蔽带货：开' : '屏蔽带货：关',
                  icon: Icon(
                    filterCommerce
                        ? CupertinoIcons.checkmark_shield_fill
                        : CupertinoIcons.shield,
                    size: 18,
                  ),
                  onTap: _toggleFilterCommerce,
                ),
              ],
            ),
          ],
        ],
      ),
      body: loggedIn
          ? _buildFeedBody(context)
          : LoginPromptView(
              icon: CupertinoIcons.square_stack_3d_up,
              title: '登录后查看关注动态',
              description: '同步关注的UP主投稿、图文与直播开播提醒',
              onLogin: () => showQrLoginSheet(context),
            ),
    );
  }

  Widget _buildFeedBody(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top + 60;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 110;
    final hPad = AppMetrics.horizontalPadding(context);
    final visible = _visiblePosts;

    if (_loadState.isLoading && _posts.isEmpty) {
      return const Center(child: CupertinoActivityIndicator(radius: 13));
    }
    if (_loadState.isFailed && _posts.isEmpty) {
      return ErrorStateView(
        message: _loadState.errorMessage ?? '动态加载失败',
        onRetry: _refresh,
      );
    }

    return RefreshIndicator(
      edgeOffset: topPad,
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: topPad)),
          if (_portalUps.isNotEmpty)
            SliverToBoxAdapter(
              child: _PortalStrip(
                ups: _portalUps,
                selectedHostMid: _selectedHostMid,
                horizontalPadding: hPad,
                onTapUp: _onPortalTap,
                onClearSelection: () {
                  setState(() {
                    _selectedHostMid = null;
                    _posts = [];
                    _offset = '';
                  });
                  _loadFeed(reset: true);
                },
              ),
            ),
          if (visible.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.only(bottom: bottomPad),
                child: EmptyStateView(
                  icon: CupertinoIcons.tray,
                  title: _selectedHostMid != null ? '该UP主暂无动态' : '暂无动态',
                  description: SettingsStore.shared.filterCommerce &&
                          _posts.isNotEmpty
                      ? '当前页动态已被“屏蔽带货”规则隐藏'
                      : '下拉刷新试试',
                  actionLabel:
                      _selectedHostMid != null ? '查看全部' : (_hasMore ? '加载更多' : null),
                  onAction: _selectedHostMid != null
                      ? () {
                          setState(() {
                            _selectedHostMid = null;
                            _posts = [];
                            _offset = '';
                          });
                          _loadFeed(reset: true);
                        }
                      : (_hasMore ? () => _loadFeed(reset: false) : null),
                ),
              ),
            )
          else ...[
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 0),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) {
                    final post = visible[i];
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AppMetrics.readableContentWidth,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: DynamicPostCard(
                            post: post,
                            onTap: () async {
                              final deleted =
                                  await Navigator.of(context).push<bool>(
                                MaterialPageRoute<bool>(
                                  builder: (_) =>
                                      DynamicDetailScreen(post: post),
                                ),
                              );
                              if (deleted == true && mounted) {
                                setState(() {
                                  _posts.removeWhere(
                                      (p) => p.idStr == post.idStr);
                                });
                              } else if (mounted) {
                                setState(() {});
                              }
                            },
                            onDeleted: () {
                              setState(() {
                                _posts.removeWhere(
                                    (p) => p.idStr == post.idStr);
                              });
                            },
                            onReposted: _refresh,
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: visible.length,
                ),
              ),
            ),
            if (_loadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CupertinoActivityIndicator(radius: 10)),
                ),
              ),
            SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
          ],
        ],
      ),
    );
  }
}

class _PortalStrip extends StatelessWidget {
  const _PortalStrip({
    required this.ups,
    required this.selectedHostMid,
    required this.horizontalPadding,
    required this.onTapUp,
    required this.onClearSelection,
  });

  final List<DynamicPortalUP> ups;
  final int? selectedHostMid;
  final double horizontalPadding;
  final ValueChanged<DynamicPortalUP> onTapUp;
  final VoidCallback onClearSelection;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final visibleUps =
        ups.where((u) => !BlocklistStore.shared.isHidden(u.mid)).toList();
    if (visibleUps.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          4,
          horizontalPadding,
          8,
        ),
        itemCount: visibleUps.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (ctx, i) {
          if (i == 0) {
            final selected = selectedHostMid == null;
            return GestureDetector(
              onTap: onClearSelection,
              child: SizedBox(
                width: 56,
                child: Column(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? accent.withValues(alpha: isDark ? 0.25 : 0.16)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.06)),
                        border: selected
                            ? Border.all(color: accent, width: 2)
                            : null,
                      ),
                      child: Icon(
                        CupertinoIcons.square_grid_2x2_fill,
                        size: 20,
                        color: selected
                            ? accent
                            : (isDark ? Colors.white70 : Colors.black54),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '全部',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                        color: selected
                            ? accent
                            : (isDark ? Colors.white70 : Colors.black87),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final up = visibleUps[i - 1];
          final isSelected = selectedHostMid == up.mid;
          final ringColor = up.isLive
              ? const Color(0xFFFF3B30)
              : (isSelected ? accent : null);

          return GestureDetector(
            onTap: () => onTapUp(up),
            child: SizedBox(
              width: 58,
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      BiliAvatar(
                        url: up.face,
                        size: 46,
                        borderColor: ringColor,
                        borderWidth: ringColor != null ? 2 : 0,
                      ),
                      if (up.isLive)
                        Positioned(
                          bottom: -2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF3B30),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              '直播',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        )
                      else if (up.hasUpdate)
                        Positioned(
                          top: 1,
                          right: 1,
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDark ? Colors.black : Colors.white,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    up.uname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w400,
                      color: isSelected
                          ? accent
                          : (isDark ? Colors.white70 : Colors.black87),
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
}

class DynamicPostCard extends StatefulWidget {
  const DynamicPostCard({
    super.key,
    required this.post,
    this.isDetail = false,
    this.onTap,
    this.onDeleted,
    this.onReposted,
  });

  final DynamicPost post;
  final bool isDetail;
  final VoidCallback? onTap;
  final VoidCallback? onDeleted;
  final VoidCallback? onReposted;

  @override
  State<DynamicPostCard> createState() => _DynamicPostCardState();
}

class _DynamicPostCardState extends State<DynamicPostCard> {
  bool _liking = false;

  Future<void> _toggleLike() async {
    if (_liking) return;
    if (!AuthStore.shared.isLoggedIn) {
      await showQrLoginSheet(context);
      return;
    }
    final post = widget.post;
    final nextLiked = !post.liked;
    final prevCount = post.likeCount;
    setState(() {
      _liking = true;
      post.liked = nextLiked;
      post.likeCount = (prevCount + (nextLiked ? 1 : -1)).clamp(0, 999999999);
    });
    try {
      await BiliApiSocial.likeDynamic(post.idStr, like: nextLiked);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        post.liked = !nextLiked;
        post.likeCount = prevCount;
      });
      TerebiToast.show(context, '操作失败：$e');
    } finally {
      if (mounted) setState(() => _liking = false);
    }
  }

  Future<void> _openRepost() async {
    if (!AuthStore.shared.isLoggedIn) {
      await showQrLoginSheet(context);
      return;
    }
    final ok = await showDynamicPublishSheet(
      context,
      repostTarget: widget.post,
    );
    if (ok == true) widget.onReposted?.call();
  }

  Future<void> _confirmDelete() async {
    await showGlassConfirmationDialog<void>(
      context: context,
      title: '删除动态',
      message: '删除后无法恢复，确定要删除这条动态吗？',
      actions: [
        GlassConfirmationDialogAction(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassConfirmationDialogAction(
          label: '删除',
          isDestructive: true,
          onPressed: () async {
            Navigator.of(context).pop();
            try {
              await BiliApiSocial.deleteDynamic(widget.post.idStr);
              if (!mounted) return;
              TerebiToast.show(context, '已删除');
              widget.onDeleted?.call();
            } catch (e) {
              if (!mounted) return;
              TerebiToast.show(context, '删除失败：$e');
            }
          },
        ),
      ],
    );
  }

  void _openUser(int mid) {
    if (mid <= 0) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserSpaceScreen(mid: mid),
      ),
    );
  }

  void _openArticle(DynamicPost post) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArticleReaderScreen(
          opusId: post.opusId,
          articleId: post.articleId,
          title: post.articleTitle ?? '专栏',
        ),
      ),
    );
  }

  void _openImageViewer(List<String> urls, int initialIndex) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.94),
        pageBuilder: (_, _, _) => DynamicImageViewer(
          urls: urls,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final metaColor = isDark ? Colors.white60 : Colors.black54;
    final isMine = AuthStore.shared.profile?.mid == post.authorMid &&
        post.authorMid > 0;

    final metaParts = <String>[
      if (post.pubTime.isNotEmpty) post.pubTime,
      if (post.pubAction.isNotEmpty) post.pubAction,
      if (post.pubLocation != null && post.pubLocation!.isNotEmpty)
        post.pubLocation!,
    ];

    final cardContent = GlassContainer.card(
      surfaceStyle: GlassSurfaceStyle.solid,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => _openUser(post.authorMid),
                child: BiliAvatar(url: post.authorFace, size: 38),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openUser(post.authorMid),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF111114),
                        ),
                      ),
                      if (metaParts.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          metaParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: metaColor),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (post.isCommerce)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Text(
                    '推广',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.amber,
                    ),
                  ),
                ),
            ],
          ),
          ..._buildPostBody(post, isNested: false),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _ActionItem(
                icon: post.liked
                    ? CupertinoIcons.heart_fill
                    : CupertinoIcons.heart,
                label: post.likeCount > 0 ? Formatters.count(post.likeCount) : '点赞',
                color: post.liked ? const Color(0xFFFF4D8D) : metaColor,
                onTap: _toggleLike,
              ),
              _ActionItem(
                icon: CupertinoIcons.chat_bubble,
                label: post.commentCount > 0
                    ? Formatters.count(post.commentCount)
                    : '评论',
                color: metaColor,
                onTap: widget.isDetail ? () {} : (widget.onTap ?? () {}),
              ),
              _ActionItem(
                icon: CupertinoIcons.arrow_2_squarepath,
                label: post.forwardCount > 0
                    ? Formatters.count(post.forwardCount)
                    : '转发',
                color: metaColor,
                onTap: _openRepost,
              ),
              if (isMine)
                _ActionItem(
                  icon: CupertinoIcons.trash,
                  label: '删除',
                  color: const Color(0xFFFF453A).withValues(alpha: 0.85),
                  onTap: _confirmDelete,
                )
              else if (post.hasReadableArticle)
                _ActionItem(
                  icon: CupertinoIcons.doc_text,
                  label: '阅读',
                  color: accent,
                  onTap: () => _openArticle(post),
                ),
            ],
          ),
        ],
      ),
    );

    if (widget.isDetail || widget.onTap == null) return cardContent;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: cardContent,
    );
  }

  List<Widget> _buildPostBody(DynamicPost post, {required bool isNested}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasArticleCard = post.hasReadableArticle &&
        (post.articleTitle?.isNotEmpty ?? false);
    final showText = post.text.trim().isNotEmpty &&
        !(hasArticleCard && post.text.trim() == (post.articleSummary ?? '').trim());
    final showPictures = post.pictures.isNotEmpty &&
        !(hasArticleCard && post.pictures.length == 1);

    return [
      if (showText) ...[
        const SizedBox(height: 10),
        widget.isDetail && !isNested
            ? SelectableText(
                post.text,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: isDark ? Colors.white : const Color(0xFF111114),
                ),
              )
            : Text(
                post.text,
                maxLines: isNested ? 4 : 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isNested ? 13.5 : 14.5,
                  height: 1.46,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.94)
                      : const Color(0xFF111114),
                ),
              ),
      ],
      if (post.video != null) ...[
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PlayerScreen(card: post.video!),
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                VideoCover(
                  coverUrl: post.video!.coverUrl,
                  duration: post.video!.duration,
                  borderRadius: 12,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.video!.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF111114),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${Formatters.count(post.video!.views)}播放 · ${Formatters.count(post.video!.danmakus)}弹幕',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      if (hasArticleCard) ...[
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () => _openArticle(post),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (post.articleCover != null)
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: BiliImage(
                      url: post.articleCover,
                      fit: BoxFit.cover,
                      cacheWidth: 720,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '专栏',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              post.articleTitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF111114),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if ((post.articleSummary ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          post.articleSummary!.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      if (showPictures) ...[
        const SizedBox(height: 10),
        SizedBox(
          height: post.pictures.length == 1 ? 190 : 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: post.pictures.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (ctx, i) {
              final url = post.pictures[i];
              return GestureDetector(
                onTap: () => _openImageViewer(post.pictures, i),
                child: BiliImage(
                  url: url,
                  width: post.pictures.length == 1 ? 260 : 112,
                  height: post.pictures.length == 1 ? 190 : 112,
                  borderRadius: BorderRadius.circular(10),
                  cacheWidth: 640,
                ),
              );
            },
          ),
        ),
      ],
      if (post.orig != null && !isNested) ...[
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DynamicDetailScreen(post: post.orig!),
            ),
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.035),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
                width: 0.6,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: () => _openUser(post.orig!.authorMid),
                  child: Text(
                    '@${post.orig!.authorName}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                ..._buildPostBody(post.orig!, isNested: true),
              ],
            ),
          ),
        ),
      ],
    ];
  }
}

class _ActionItem extends StatelessWidget {
  const _ActionItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DynamicImageViewer extends StatefulWidget {
  const DynamicImageViewer({
    super.key,
    required this.urls,
    this.initialIndex = 0,
  });

  final List<String> urls;
  final int initialIndex;

  @override
  State<DynamicImageViewer> createState() => _DynamicImageViewerState();
}

class _DynamicImageViewerState extends State<DynamicImageViewer> {
  late final PageController _pageController;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.urls.length - 1);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.urls.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (ctx, i) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: BiliImage(
                    url: widget.urls[i],
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: topPad + 12,
            left: 16,
            right: 16,
            child: Row(
              children: [
                GlassIconButton(
                  icon: const Icon(CupertinoIcons.xmark, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const Spacer(),
                if (widget.urls.length > 1)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${_index + 1} / ${widget.urls.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
