import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/video_cards.dart';
import '../../core/models/media_models.dart';
import '../../core/network/bili_api_media.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/load_state.dart';
import '../../state/auth_store.dart';
import '../player/live_player_screen.dart';

class LiveListView extends StatefulWidget {
  const LiveListView({super.key, this.scrollController});

  final ScrollController? scrollController;

  @override
  State<LiveListView> createState() => _LiveListViewState();
}

class _LiveListViewState extends State<LiveListView> {
  static const LiveAreaGroup _recommendArea = LiveAreaGroup(id: 0, name: '推荐');

  ScrollController? _ownController;
  ScrollController get _controller =>
      widget.scrollController ?? (_ownController ??= ScrollController());

  List<LiveAreaGroup> _areas = const [_recommendArea];
  int _selectedAreaId = 0;

  List<LiveRoomCard> _followingLives = const [];
  final List<LiveRoomCard> _rooms = [];
  final Set<int> _seenRoomIds = {};
  int _page = 1;
  bool _hasMore = true;
  bool _loadingMore = false;
  LoadState _state = const LoadState.idle();
  bool _lastLoggedIn = false;

  @override
  void initState() {
    super.initState();
    _lastLoggedIn = AuthStore.shared.isLoggedIn;
    _controller.addListener(_onScroll);
    AuthStore.shared.addListener(_onAuthChange);
    _loadInitial();
  }

  @override
  void didUpdateWidget(covariant LiveListView oldWidget) {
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
    AuthStore.shared.removeListener(_onAuthChange);
    super.dispose();
  }

  void _onAuthChange() {
    final loggedIn = AuthStore.shared.isLoggedIn;
    if (loggedIn != _lastLoggedIn) {
      _lastLoggedIn = loggedIn;
      _loadFollowingLive();
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    if (!pos.hasContentDimensions) return;
    if (pos.pixels >= pos.maxScrollExtent - 400) {
      _loadRooms(reset: false);
    }
  }

  int _liveColumns(double width) {
    if (width >= 900) return 4;
    if (width >= 600) return 3;
    return 2;
  }

  Future<void> _loadInitial() async {
    await Future.wait([
      _loadAreas(),
      _loadFollowingLive(),
      _loadRooms(reset: true),
    ]);
  }

  Future<void> _loadAreas() async {
    final groups = await BiliApiMedia.liveAreas();
    if (!mounted) return;
    setState(() {
      _areas = [_recommendArea, ...groups];
    });
  }

  Future<void> _loadFollowingLive() async {
    if (!AuthStore.shared.isLoggedIn) {
      if (mounted && _followingLives.isNotEmpty) {
        setState(() => _followingLives = const []);
      }
      return;
    }
    final list = await BiliApiMedia.followingLive();
    if (!mounted) return;
    setState(() => _followingLives = list);
  }

  Future<void> _loadRooms({required bool reset}) async {
    if (reset) {
      setState(() {
        _state = const LoadState.loading();
        _hasMore = true;
      });
      final targetArea = _selectedAreaId;
      try {
        final page = await BiliApiMedia.liveRooms(
          parentAreaId: targetArea,
          page: 1,
        );
        if (!mounted || targetArea != _selectedAreaId) return;
        final fresh = <LiveRoomCard>[];
        final seen = <int>{};
        for (final r in page.items) {
          if (seen.add(r.roomId)) fresh.add(r);
        }
        setState(() {
          _rooms
            ..clear()
            ..addAll(fresh);
          _seenRoomIds
            ..clear()
            ..addAll(seen);
          _page = 2;
          _hasMore = page.hasMore;
          _state = const LoadState.loaded();
        });
      } catch (e) {
        if (!mounted || targetArea != _selectedAreaId) return;
        setState(() => _state = LoadState.failed('$e'));
      }
      return;
    }

    if (_loadingMore || !_hasMore || !_state.isLoaded) return;
    setState(() => _loadingMore = true);
    final targetArea = _selectedAreaId;
    try {
      final page = await BiliApiMedia.liveRooms(
        parentAreaId: targetArea,
        page: _page,
      );
      if (!mounted || targetArea != _selectedAreaId) return;
      final appended = <LiveRoomCard>[];
      for (final r in page.items) {
        if (_seenRoomIds.add(r.roomId)) appended.add(r);
      }
      setState(() {
        _rooms.addAll(appended);
        _page++;
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      TerebiToast.show(context, '加载更多直播失败：$e');
    }
  }

  void _selectArea(int areaId) {
    if (_selectedAreaId == areaId) return;
    setState(() {
      _selectedAreaId = areaId;
      _rooms.clear();
      _seenRoomIds.clear();
    });
    _loadRooms(reset: true);
  }

  void _openRoom(LiveRoomCard room) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LivePlayerScreen(
          roomId: room.roomId,
          title: room.title,
        ),
      ),
    );
  }

  Widget _buildAreaStrip(BuildContext context, double pad) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: pad),
        itemCount: _areas.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final area = _areas[index];
          final selected = area.id == _selectedAreaId;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _selectArea(area.id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? accent
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.06)),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                area.name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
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

  Widget _buildFollowingStrip(BuildContext context, double pad) {
    if (!AuthStore.shared.isLoggedIn || _followingLives.isEmpty) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metaColor = isDark ? Colors.white70 : Colors.black87;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 14, pad, 10),
          child: Row(
            children: [
              const Icon(
                CupertinoIcons.dot_radiowaves_left_right,
                size: 15,
                color: Color(0xFFFF3B30),
              ),
              const SizedBox(width: 6),
              Text(
                '正在直播的关注 (${_followingLives.length})',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: metaColor,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 82,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: pad),
            itemCount: _followingLives.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final room = _followingLives[index];
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _openRoom(room),
                child: SizedBox(
                  width: 60,
                  child: Column(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.bottomCenter,
                        children: [
                          BiliAvatar(
                            url: room.faceUrl,
                            size: 48,
                            borderColor: const Color(0xFFFF3B30),
                            borderWidth: 2,
                          ),
                          Positioned(
                            bottom: -4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF3B30),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'LIVE',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        room.uname.isNotEmpty ? room.uname : room.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRoomCard(BuildContext context, LiveRoomCard room) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metaColor = isDark ? Colors.white60 : Colors.black54;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openRoom(room),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VideoCover(
            coverUrl: room.coverUrl,
            isLive: true,
            trailingText: Formatters.count(room.online),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: Text(
              room.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.28,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : const Color(0xFF111114),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (room.faceUrl != null && room.faceUrl!.isNotEmpty) ...[
                BiliAvatar(url: room.faceUrl, size: 16),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  room.areaName.isNotEmpty
                      ? '${room.uname} · ${room.areaName}'
                      : room.uname,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: metaColor),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top + 56;
    final pad = AppMetrics.horizontalPadding(context);
    final spacing = AppMetrics.gridSpacing(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = _liveColumns(constraints.maxWidth);
        final cardWidth =
            (constraints.maxWidth - pad * 2 - spacing * (cols - 1)) / cols;
        final textScale =
            MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
        final mainAxisExtent =
            cardWidth * 9 / 16 + 8 + 36 * textScale + 4 + 22 * textScale;

        return RefreshIndicator(
          edgeOffset: topPad,
          onRefresh: _loadInitial,
          child: CustomScrollView(
            controller: _controller,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: topPad + 8, bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildAreaStrip(context, pad),
                      _buildFollowingStrip(context, pad),
                    ],
                  ),
                ),
              ),
              if (_state.isLoading && _rooms.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 110),
                    child: Center(child: CupertinoActivityIndicator(radius: 13)),
                  ),
                )
              else if (_state.isFailed && _rooms.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 110),
                    child: ErrorStateView(
                      message: _state.errorMessage ?? '直播列表加载失败',
                      onRetry: () => _loadRooms(reset: true),
                    ),
                  ),
                )
              else if (_rooms.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 110),
                    child: EmptyStateView(
                      icon: CupertinoIcons.dot_radiowaves_left_right,
                      title: '当前分区暂无直播',
                      actionLabel: '刷新',
                      onAction: () => _loadRooms(reset: true),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, 0, pad, 0),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildRoomCard(context, _rooms[index]),
                      childCount: _rooms.length,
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
            ],
          ),
        );
      },
    );
  }
}
