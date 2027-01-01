import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../core/models/social_models.dart';
import '../../core/network/bili_api_interactions.dart';
import '../../core/network/bili_http.dart';
import '../../state/auth_store.dart';
import 'user_space_screen.dart';

class FollowingScreen extends StatefulWidget {
  const FollowingScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<FollowingScreen> createState() => _FollowingScreenState();
}

class _FollowingScreenState extends State<FollowingScreen> {
  late int _tab;
  final ScrollController _scrollController = ScrollController();

  final List<FollowingUser> _followings = [];
  int _followingPage = 1;
  bool _followingHasMore = true;
  bool _followingLoading = false;
  String? _followingError;

  final List<FollowingUser> _followers = [];
  int _followerPage = 1;
  bool _followerHasMore = true;
  bool _followerLoading = false;
  String? _followerError;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 1);
    _scrollController.addListener(_onScroll);
    if (_activeMid > 0) {
      _loadTab(_tab, reset: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  int get _activeMid {
    final profileMid = AuthStore.shared.profile?.mid ?? 0;
    return profileMid > 0 ? profileMid : BiliHttp.shared.currentUid;
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 260) {
      _loadTab(_tab, reset: false);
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

  Future<void> _loadTab(int tab, {required bool reset}) async {
    final mid = _activeMid;
    if (mid <= 0) return;

    if (tab == 0) {
      if (_followingLoading || (!reset && !_followingHasMore)) return;
      setState(() {
        _followingLoading = true;
        if (reset) _followingError = null;
      });
      final page = reset ? 1 : _followingPage;
      try {
        final list = await BiliApiInteractions.followings(
          mid: mid,
          page: page,
          pageSize: 20,
        );
        if (!mounted) return;
        setState(() {
          if (reset) _followings.clear();
          _followings.addAll(list);
          _followingPage = page + 1;
          _followingHasMore = list.length >= 20;
          _followingLoading = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _followingError = e.toString();
          _followingLoading = false;
        });
      }
    } else {
      if (_followerLoading || (!reset && !_followerHasMore)) return;
      setState(() {
        _followerLoading = true;
        if (reset) _followerError = null;
      });
      final page = reset ? 1 : _followerPage;
      try {
        final list = await BiliApiInteractions.followers(
          mid: mid,
          page: page,
          pageSize: 20,
        );
        if (!mounted) return;
        setState(() {
          if (reset) _followers.clear();
          _followers.addAll(list);
          _followerPage = page + 1;
          _followerHasMore = list.length >= 20;
          _followerLoading = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _followerError = e.toString();
          _followerLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = context.watch<AuthStore>();
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 28;

    final items = _tab == 0 ? _followings : _followers;
    final loading = _tab == 0 ? _followingLoading : _followerLoading;
    final error = _tab == 0 ? _followingError : _followerError;
    final hasMore = _tab == 0 ? _followingHasMore : _followerHasMore;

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
        title: Text(_tab == 0 ? '我的关注' : '我的粉丝'),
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
                GlassSegment(label: '关注'),
                GlassSegment(label: '粉丝'),
              ],
              selectedIndex: _tab,
              onSegmentSelected: (idx) {
                setState(() => _tab = idx);
                final empty = idx == 0 ? _followings.isEmpty : _followers.isEmpty;
                if (empty && auth.isLoggedIn) {
                  _loadTab(idx, reset: true);
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: !auth.isLoggedIn
                ? LoginPromptView(
                    title: '登录后查看关系列表',
                    description: '浏览你关注的 UP 主和粉丝列表',
                    onLogin: () async {
                      final ok = await showQrLoginSheet(context);
                      if (ok == true) _loadTab(_tab, reset: true);
                    },
                  )
                : loading && items.isEmpty
                    ? const Center(child: CupertinoActivityIndicator(radius: 14))
                    : error != null && items.isEmpty
                        ? ErrorStateView(
                            message: error,
                            onRetry: () => _loadTab(_tab, reset: true),
                          )
                        : items.isEmpty
                            ? EmptyStateView(
                                icon: CupertinoIcons.person_2,
                                title: _tab == 0 ? '还没有关注任何人' : '暂无粉丝',
                              )
                            : RefreshIndicator(
                                onRefresh: () => _loadTab(_tab, reset: true),
                                child: ListView(
                                  controller: _scrollController,
                                  padding: EdgeInsets.fromLTRB(
                                      pad, 4, pad, bottomPad),
                                  children: [
                                    GlassGroupedSection(
                                      surfaceStyle: GlassSurfaceStyle.solid,
                                      children: items.map((u) {
                                        return GlassListTile(
                                          leading: BiliAvatar(
                                            url: u.face,
                                            size: 44,
                                          ),
                                          title: Text(
                                            u.uname.isNotEmpty
                                                ? u.uname
                                                : 'UID ${u.mid}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          subtitle: Text(
                                            u.sign.isNotEmpty
                                                ? u.sign
                                                : 'UID ${u.mid}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: isDark
                                                  ? Colors.white54
                                                  : Colors.black54,
                                            ),
                                          ),
                                          trailing: Icon(
                                            CupertinoIcons.chevron_forward,
                                            size: 16,
                                            color: isDark
                                                ? Colors.white38
                                                : Colors.black38,
                                          ),
                                          onTap: () => Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  UserSpaceScreen(mid: u.mid),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                    if (loading && hasMore)
                                      const Padding(
                                        padding: EdgeInsets.all(16),
                                        child: Center(
                                          child: CupertinoActivityIndicator(),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
          ),
        ],
      ),
    );
  }
}
