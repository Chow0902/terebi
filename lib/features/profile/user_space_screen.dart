import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../components/video_cards.dart';
import '../../core/models/social_models.dart';
import '../../core/models/video_models.dart';
import '../../core/network/bili_api_interactions.dart';
import '../../core/network/bili_api_social.dart';
import '../../core/network/bili_http.dart';
import '../../core/storage/blocklist_store.dart';
import '../../core/utils/formatters.dart';
import '../../state/auth_store.dart';
import '../player/live_player_screen.dart';
import '../player/player_screen.dart';

class UserSpaceScreen extends StatefulWidget {
  const UserSpaceScreen({super.key, required this.mid});

  final int mid;

  @override
  State<UserSpaceScreen> createState() => _UserSpaceScreenState();
}

class _UserSpaceScreenState extends State<UserSpaceScreen> {
  final ScrollController _scrollController = ScrollController();

  SpaceInfo? _info;
  bool _loadingInfo = true;
  String? _infoError;

  bool _isFollowing = false;
  bool _followBusy = false;
  bool _blockBusy = false;

  int _tab = 0; // 0: 投稿, 1: 动态
  String _videoOrder = 'pubdate';

  final List<VideoCard> _videos = [];
  int _videoPage = 1;
  bool _videoHasMore = true;
  bool _videoLoading = false;
  String? _videoError;

  final List<DynamicPost> _dynamics = [];
  String _dynOffset = '';
  bool _dynHasMore = true;
  bool _dynLoading = false;
  String? _dynError;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInfo();
    _loadVideos(reset: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool get _isSelf {
    final myMid = AuthStore.shared.profile?.mid ?? BiliHttp.shared.currentUid;
    return myMid > 0 && myMid == widget.mid;
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 280) {
      if (_tab == 0) {
        _loadVideos(reset: false);
      } else {
        _loadDynamics(reset: false);
      }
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

  Future<void> _loadInfo() async {
    setState(() {
      _loadingInfo = true;
      _infoError = null;
    });
    try {
      final info = await BiliApiSocial.spaceInfo(widget.mid);
      bool following = false;
      if (AuthStore.shared.isLoggedIn && !_isSelf) {
        following = await BiliApiInteractions.isFollowing(widget.mid);
      }
      if (!mounted) return;
      setState(() {
        _info = info;
        _isFollowing = following;
        _loadingInfo = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _infoError = e.toString();
        _loadingInfo = false;
      });
    }
  }

  Future<void> _loadVideos({required bool reset}) async {
    if (_videoLoading || (!reset && !_videoHasMore)) return;
    setState(() {
      _videoLoading = true;
      if (reset) _videoError = null;
    });
    final page = reset ? 1 : _videoPage;
    try {
      final res = await BiliApiSocial.spaceVideos(
        mid: widget.mid,
        page: page,
        pageSize: 20,
        order: _videoOrder,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _videos.clear();
        _videos.addAll(res.items);
        _videoPage = page + 1;
        _videoHasMore = res.hasMore;
        _videoLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _videoError = e.toString();
        _videoLoading = false;
      });
    }
  }

  Future<void> _loadDynamics({required bool reset}) async {
    if (_dynLoading || (!reset && !_dynHasMore)) return;
    setState(() {
      _dynLoading = true;
      if (reset) _dynError = null;
    });
    try {
      final res = await BiliApiSocial.spaceDynamics(
        hostMid: widget.mid,
        offset: reset ? '' : _dynOffset,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _dynamics.clear();
        _dynamics.addAll(res.items);
        _dynOffset = res.offset;
        _dynHasMore = res.hasMore && res.offset.isNotEmpty;
        _dynLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dynError = e.toString();
        _dynLoading = false;
      });
    }
  }

  Future<void> _toggleFollow() async {
    if (!AuthStore.shared.isLoggedIn) {
      showQrLoginSheet(context);
      return;
    }
    if (_followBusy) return;
    setState(() => _followBusy = true);
    final next = !_isFollowing;
    try {
      await BiliApiInteractions.setFollowing(widget.mid, follow: next);
      if (!mounted) return;
      setState(() {
        _isFollowing = next;
        _followBusy = false;
      });
      TerebiToast.show(context, next ? '已关注' : '已取消关注');
    } catch (e) {
      if (!mounted) return;
      setState(() => _followBusy = false);
      TerebiToast.show(context, '操作失败：$e');
    }
  }

  Future<void> _toggleBlock() async {
    if (!AuthStore.shared.isLoggedIn) {
      showQrLoginSheet(context);
      return;
    }
    if (_blockBusy) return;
    final currentlyBlocked =
        BlocklistStore.shared.blockedMids.contains(widget.mid);
    if (!currentlyBlocked) {
      GlassDialog.show(
        context: context,
        title: '拉黑用户',
        message: '拉黑后将在 B 站账号同步屏蔽「${_info?.name ?? widget.mid}」。确定继续？',
        actions: [
          GlassDialogAction(
            label: '取消',
            onPressed: () => Navigator.of(context).pop(),
          ),
          GlassDialogAction(
            label: '拉黑',
            isDestructive: true,
            onPressed: () {
              Navigator.of(context).pop();
              _executeBlock(true);
            },
          ),
        ],
      );
    } else {
      _executeBlock(false);
    }
  }

  Future<void> _executeBlock(bool block) async {
    setState(() => _blockBusy = true);
    try {
      await BiliApiInteractions.setBlocked(widget.mid, blocked: block);
      if (block) {
        BlocklistStore.shared.addBlockedMid(widget.mid);
      } else {
        BlocklistStore.shared.removeBlockedMid(widget.mid);
      }
      if (!mounted) return;
      setState(() {
        _blockBusy = false;
        if (block) _isFollowing = false;
      });
      TerebiToast.show(context, block ? '已拉黑该用户' : '已解除拉黑');
    } catch (e) {
      if (!mounted) return;
      setState(() => _blockBusy = false);
      TerebiToast.show(context, '操作失败：$e');
    }
  }

  Future<void> _toggleLocalMute() async {
    final store = BlocklistStore.shared;
    final isMuted = store.mutedMids.contains(widget.mid);
    if (isMuted) {
      await store.unmuteAuthor(widget.mid);
      if (!mounted) return;
      TerebiToast.show(context, '已取消本地屏蔽');
    } else {
      await store.muteAuthor(MutedAuthor(
        mid: widget.mid,
        name: _info?.name ?? 'UID ${widget.mid}',
        faceUrl: _info?.face,
      ));
      if (!mounted) return;
      TerebiToast.show(context, '已本地屏蔽该 UP 主');
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      _loadInfo(),
      if (_tab == 0) _loadVideos(reset: true) else _loadDynamics(reset: true),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final blocklist = context.watch<BlocklistStore>();
    final isBlocked = blocklist.blockedMids.contains(widget.mid);
    final isMuted = blocklist.mutedMids.contains(widget.mid);
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 32;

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
        title: Text(_info?.name.isNotEmpty == true ? _info!.name : '用户空间'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: _scrollController,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: _loadingInfo && _info == null
          ? const Center(child: CupertinoActivityIndicator(radius: 14))
          : _infoError != null && _info == null
              ? ErrorStateView(message: _infoError!, onRetry: _loadInfo)
              : RefreshIndicator(
                  onRefresh: _refreshAll,
                  child: CustomScrollView(
                    controller: _scrollController,
                    slivers: [
                      SliverToBoxAdapter(
                        child: _buildHeader(
                          info: _info!,
                          topPad: topPad,
                          pad: pad,
                          isDark: isDark,
                          accent: accent,
                          isBlocked: isBlocked,
                          isMuted: isMuted,
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(pad, 14, pad, 10),
                          child: Column(
                            children: [
                              GlassSegmentedControl(
                                segments: const [
                                  GlassSegment(label: '投稿'),
                                  GlassSegment(label: '动态'),
                                ],
                                selectedIndex: _tab,
                                onSegmentSelected: (idx) {
                                  setState(() => _tab = idx);
                                  if (idx == 1 && _dynamics.isEmpty) {
                                    _loadDynamics(reset: true);
                                  }
                                },
                              ),
                              if (_tab == 0) ...[
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    _OrderChip(
                                      label: '最新发布',
                                      selected: _videoOrder == 'pubdate',
                                      onTap: () {
                                        if (_videoOrder == 'pubdate') return;
                                        setState(() => _videoOrder = 'pubdate');
                                        _loadVideos(reset: true);
                                      },
                                    ),
                                    const SizedBox(width: 8),
                                    _OrderChip(
                                      label: '最多播放',
                                      selected: _videoOrder == 'click',
                                      onTap: () {
                                        if (_videoOrder == 'click') return;
                                        setState(() => _videoOrder = 'click');
                                        _loadVideos(reset: true);
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (_tab == 0)
                        ..._buildVideosSlivers(pad, bottomPad)
                      else
                        ..._buildDynamicsSlivers(pad, bottomPad, isDark),
                    ],
                  ),
                ),
    );
  }

  Widget _buildHeader({
    required SpaceInfo info,
    required double topPad,
    required double pad,
    required bool isDark,
    required Color accent,
    required bool isBlocked,
    required bool isMuted,
  }) {
    final secondary = isDark ? Colors.white60 : Colors.black54;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: topPad + 148,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (info.bannerUrl != null && info.bannerUrl!.isNotEmpty)
                BiliImage(
                  url: info.bannerUrl,
                  fit: BoxFit.cover,
                  cacheWidth: 1080,
                )
              else
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        accent.withValues(alpha: isDark ? 0.35 : 0.25),
                        isDark ? const Color(0xFF141418) : const Color(0xFFE8EAF6),
                      ],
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
                        Colors.black.withValues(alpha: 0.25),
                        Colors.transparent,
                        (isDark ? const Color(0xFF0A0A0E) : const Color(0xFFF6F7FC))
                            .withValues(alpha: 0.92),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: pad,
                bottom: 0,
                child: BiliAvatar(
                  url: info.face,
                  size: 78,
                  borderColor: isDark ? Colors.black : Colors.white,
                  borderWidth: 3,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 10, pad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      info.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF111114),
                      ),
                    ),
                  ),
                  if (info.level > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        'LV${info.level}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                  if (info.vipLabel != null && info.vipLabel!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFB7299).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        info.vipLabel!,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFB7299),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'UID ${info.mid}'
                '${info.officialTitle != null ? ' · ${info.officialTitle}' : ''}',
                style: TextStyle(fontSize: 12, color: secondary),
              ),
              if (info.sign.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  info.sign.trim(),
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    Formatters.count(info.following),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text('关注', style: TextStyle(fontSize: 12.5, color: secondary)),
                  const SizedBox(width: 20),
                  Text(
                    Formatters.count(info.follower),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text('粉丝', style: TextStyle(fontSize: 12.5, color: secondary)),
                ],
              ),
              if (!_isSelf) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: GlassButton.custom(
                        shape: AppMetrics.capsuleShape,
                        surfaceStyle: GlassSurfaceStyle.glass,
                        style: _isFollowing
                            ? GlassButtonStyle.clear
                            : GlassButtonStyle.prominent,
                        tintColor: _isFollowing
                            ? null
                            : accent.withValues(alpha: isDark ? 0.56 : 0.78),
                        settings: _isFollowing
                            ? AppMetrics.clearGlassSettings(isDark)
                            : AppMetrics.tintedGlassSettings(accent, isDark),
                        height: 40,
                        onTap: _toggleFollow,
                        child: Text(
                          _isFollowing ? '已关注' : '关注',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: _isFollowing
                                ? (isDark ? Colors.white : const Color(0xFF111114))
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GlassButton.custom(
                      shape: AppMetrics.capsuleShape,
                      surfaceStyle: GlassSurfaceStyle.glass,
                      style: GlassButtonStyle.clear,
                      settings: AppMetrics.clearGlassSettings(isDark),
                      height: 40,
                      onTap: _toggleBlock,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          isBlocked ? '已拉黑' : '拉黑',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: isBlocked
                                ? const Color(0xFFFF453A)
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.92)
                                    : const Color(0xFF111114)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GlassButton.custom(
                      shape: AppMetrics.capsuleShape,
                      surfaceStyle: GlassSurfaceStyle.glass,
                      style: GlassButtonStyle.clear,
                      settings: AppMetrics.clearGlassSettings(isDark),
                      height: 40,
                      onTap: _toggleLocalMute,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          isMuted ? '已屏蔽' : '屏蔽',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.92)
                                : const Color(0xFF111114),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (info.isLive &&
                  info.liveRoomId != null &&
                  info.liveRoomId! > 0) ...[
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LivePlayerScreen(
                        roomId: info.liveRoomId!,
                        title: info.liveTitle ?? info.name,
                      ),
                    ),
                  ),
                  child: GlassContainer.card(
                    surfaceStyle: GlassSurfaceStyle.solid,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF3B30),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'LIVE',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            (info.liveTitle ?? '').isNotEmpty
                                ? info.liveTitle!
                                : '正在直播，点击进入直播间',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        Icon(
                          CupertinoIcons.chevron_forward,
                          size: 16,
                          color: secondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildVideosSlivers(double pad, double bottomPad) {
    if (_videoLoading && _videos.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CupertinoActivityIndicator(radius: 14)),
          ),
        ),
      ];
    }
    if (_videoError != null && _videos.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: ErrorStateView(
            message: _videoError!,
            onRetry: () => _loadVideos(reset: true),
          ),
        ),
      ];
    }
    if (_videos.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: 24),
            child: EmptyStateView(
              icon: CupertinoIcons.play_rectangle,
              title: '暂无投稿视频',
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, bottomPad),
        sliver: SliverList.builder(
          itemCount: _videos.length + ((_videoLoading && _videoHasMore) ? 1 : 0),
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
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PlayerScreen(card: card),
                ),
              ),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _buildDynamicsSlivers(
    double pad,
    double bottomPad,
    bool isDark,
  ) {
    if (_dynLoading && _dynamics.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CupertinoActivityIndicator(radius: 14)),
          ),
        ),
      ];
    }
    if (_dynError != null && _dynamics.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: ErrorStateView(
            message: _dynError!,
            onRetry: () => _loadDynamics(reset: true),
          ),
        ),
      ];
    }
    if (_dynamics.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: 24),
            child: EmptyStateView(
              icon: CupertinoIcons.square_stack_3d_up,
              title: '暂无动态',
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, bottomPad),
        sliver: SliverList.builder(
          itemCount: _dynamics.length + ((_dynLoading && _dynHasMore) ? 1 : 0),
          itemBuilder: (ctx, idx) {
            if (idx >= _dynamics.length) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CupertinoActivityIndicator()),
              );
            }
            return _SpaceDynamicCard(post: _dynamics[idx], isDark: isDark);
          },
        ),
      ),
    ];
  }
}

class _OrderChip extends StatelessWidget {
  const _OrderChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.2)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected
                ? accent
                : (isDark ? Colors.white70 : Colors.black54),
          ),
        ),
      ),
    );
  }
}

class _SpaceDynamicCard extends StatelessWidget {
  const _SpaceDynamicCard({required this.post, required this.isDark});

  final DynamicPost post;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final metaColor = isDark ? Colors.white54 : Colors.black54;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassContainer.card(
        surfaceStyle: GlassSurfaceStyle.solid,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                BiliAvatar(url: post.authorFace, size: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      Text(
                        [
                          if (post.pubTime.isNotEmpty) post.pubTime,
                          if (post.pubAction.isNotEmpty) post.pubAction,
                        ].join(' · '),
                        style: TextStyle(fontSize: 11.5, color: metaColor),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (post.text.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                post.text,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
            if (post.articleTitle != null && post.articleTitle!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                post.articleTitle!,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VideoCover(
                      coverUrl: post.video!.coverUrl,
                      duration: post.video!.duration,
                      borderRadius: 10,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      post.video!.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (post.pictures.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 110,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: post.pictures.length.clamp(0, 6),
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => BiliImage(
                    url: post.pictures[i],
                    width: 110,
                    height: 110,
                    borderRadius: BorderRadius.circular(10),
                    cacheWidth: 320,
                  ),
                ),
              ),
            ],
            if (post.orig != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '@${post.orig!.authorName}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    if (post.orig!.text.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        post.orig!.text,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                    if (post.orig!.video != null) ...[
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PlayerScreen(card: post.orig!.video!),
                          ),
                        ),
                        child: Text(
                          '视频：${post.orig!.video!.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(CupertinoIcons.arrowshape_turn_up_right,
                    size: 14, color: metaColor),
                const SizedBox(width: 4),
                Text(Formatters.count(post.forwardCount),
                    style: TextStyle(fontSize: 12, color: metaColor)),
                const SizedBox(width: 18),
                Icon(CupertinoIcons.chat_bubble, size: 14, color: metaColor),
                const SizedBox(width: 4),
                Text(Formatters.count(post.commentCount),
                    style: TextStyle(fontSize: 12, color: metaColor)),
                const SizedBox(width: 18),
                Icon(
                  post.liked
                      ? CupertinoIcons.hand_thumbsup_fill
                      : CupertinoIcons.hand_thumbsup,
                  size: 14,
                  color: post.liked
                      ? Theme.of(context).colorScheme.primary
                      : metaColor,
                ),
                const SizedBox(width: 4),
                Text(Formatters.count(post.likeCount),
                    style: TextStyle(fontSize: 12, color: metaColor)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
