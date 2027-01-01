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
import '../../core/network/bili_api_interactions.dart';
import '../../core/storage/history_store.dart';
import '../../core/storage/settings_store.dart';
import '../../core/utils/formatters.dart';
import '../../state/auth_store.dart';
import '../player/player_screen.dart';
import 'blocklist_screen.dart';
import 'favorites_screen.dart';
import 'following_screen.dart';
import 'history_screen.dart';
import 'messages_screen.dart';
import 'settings_screen.dart';
import 'user_space_screen.dart';
import 'watch_later_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.scrollController});

  final ScrollController scrollController;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<HistoryEntry> _cloudRecent = const [];
  bool _lastLoggedIn = false;

  @override
  void initState() {
    super.initState();
    _lastLoggedIn = AuthStore.shared.isLoggedIn;
    AuthStore.shared.addListener(_onAuthChanged);
    if (_lastLoggedIn) {
      _loadCloudRecent();
    }
  }

  @override
  void dispose() {
    AuthStore.shared.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    final loggedIn = AuthStore.shared.isLoggedIn;
    if (loggedIn && !_lastLoggedIn) {
      _lastLoggedIn = true;
      _loadCloudRecent();
    } else if (!loggedIn && _lastLoggedIn) {
      _lastLoggedIn = false;
      if (mounted) {
        setState(() => _cloudRecent = const []);
      }
    }
  }

  Future<void> _loadCloudRecent() async {
    if (!AuthStore.shared.isLoggedIn) return;
    try {
      final res = await BiliApiInteractions.cloudHistory(pageSize: 10);
      final entries = res['entries'] as List<HistoryEntry>? ?? const [];
      if (!mounted) return;
      setState(() => _cloudRecent = entries);
    } catch (_) {}
  }

  Future<void> _refresh() async {
    if (AuthStore.shared.isLoggedIn) {
      await Future.wait([
        AuthStore.shared.refreshProfile(),
        AuthStore.shared.refreshUnread(),
        _loadCloudRecent(),
      ]);
    }
  }

  List<HistoryEntry> _mergedRecent(List<HistoryEntry> local) {
    final map = <String, HistoryEntry>{};
    for (final e in [...local, ..._cloudRecent]) {
      final prev = map[e.bvid];
      if (prev == null || e.updatedAt > prev.updatedAt) {
        map[e.bvid] = e;
      }
    }
    final list = map.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list.length > 10 ? list.sublist(0, 10) : list;
  }

  void _confirmLogout() {
    GlassDialog.show(
      context: context,
      title: '退出登录',
      message: '确定退出当前哔哩哔哩账号吗？本地屏蔽 UP 与设置将保留。',
      actions: [
        GlassDialogAction(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: '退出登录',
          isDestructive: true,
          onPressed: () async {
            Navigator.of(context).pop();
            await AuthStore.shared.logout();
            if (!mounted) return;
            setState(() => _cloudRecent = const []);
            TerebiToast.show(context, '已退出登录');
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final auth = context.watch<AuthStore>();
    final settings = context.watch<SettingsStore>();
    final localHistory = context.watch<HistoryStore>().entries;
    final recent = _mergedRecent(localHistory);
    final profile = auth.profile;
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top + 72;
    final hasUnread = auth.isLoggedIn && auth.unread.total > 0;
    final isWideTiles = MediaQuery.sizeOf(context).width >= 540;

    return GlassScaffold(
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      edgeFade: false,
      topEdgeFade: true,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        title: const Text('我的'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: widget.scrollController,
        actions: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              GlassIconButton(
                icon: const Icon(CupertinoIcons.bell),
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MessagesScreen(),
                    ),
                  );
                  if (AuthStore.shared.isLoggedIn) {
                    AuthStore.shared.refreshUnread();
                  }
                },
              ),
              if (hasUnread)
                Positioned(
                  right: 6,
                  top: 6,
                  child: IgnorePointer(
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFF3B30),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 4),
          GlassIconButton(
            icon: const Icon(CupertinoIcons.gear),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SettingsScreen(),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          controller: widget.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(pad, topPad, pad, 110),
          children: [
            // ---- Hero Section ----
            if (profile != null)
              _LoggedInHero(
                profile: profile,
                isDark: isDark,
                accent: accent,
                onTapProfile: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => UserSpaceScreen(mid: profile.mid),
                  ),
                ),
                onTapFollowing: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const FollowingScreen(initialTab: 0),
                  ),
                ),
                onTapFollowers: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const FollowingScreen(initialTab: 1),
                  ),
                ),
              )
            else
              _LoggedOutHero(
                isDark: isDark,
                onLogin: () async {
                  final ok = await showQrLoginSheet(context);
                  if (ok == true) _refresh();
                },
              ),

            const SizedBox(height: 22),

            // ---- Recent Watch Strip ----
            Row(
              children: [
                Text(
                  '最近观看',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF111114),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const HistoryScreen(),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '全部',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        CupertinoIcons.chevron_forward,
                        size: 14,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (recent.isEmpty)
              GlassContainer.card(
                surfaceStyle: GlassSurfaceStyle.solid,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 22,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      CupertinoIcons.clock,
                      size: 18,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '暂无最近观看记录',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              )
            else
              SizedBox(
                height: 152,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: recent.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (ctx, idx) {
                    final e = recent[idx];
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PlayerScreen(card: e.toVideoCard()),
                        ),
                      ),
                      child: SizedBox(
                        width: 164,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            VideoCover(
                              coverUrl: e.coverUrl,
                              duration: e.duration,
                              progressFraction: e.isFinished ? 1.0 : e.fraction,
                              borderRadius: 10,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              e.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.25,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF111114),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

            const SizedBox(height: 20),

            // ---- Library Grid ----
            GridView.count(
              crossAxisCount: isWideTiles ? 4 : 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: isWideTiles ? 1.45 : 2.15,
              children: [
                _LibraryTile(
                  icon: CupertinoIcons.clock_fill,
                  color: const Color(0xFF0A84FF),
                  label: '稍后再看',
                  subtitle: '待看队列',
                  isDark: isDark,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const WatchLaterScreen(),
                    ),
                  ),
                ),
                _LibraryTile(
                  icon: CupertinoIcons.star_fill,
                  color: const Color(0xFFFF9F0A),
                  label: '我的收藏',
                  subtitle: '收藏夹与合集',
                  isDark: isDark,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FavoritesScreen(),
                    ),
                  ),
                ),
                _LibraryTile(
                  icon: CupertinoIcons.tv_fill,
                  color: const Color(0xFFFF4D8D),
                  label: '我的追番',
                  subtitle: '追番与追剧',
                  isDark: isDark,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MyBangumiScreen(),
                    ),
                  ),
                ),
                _LibraryTile(
                  icon: CupertinoIcons.person_2_fill,
                  color: const Color(0xFF30D158),
                  label: '我的关注',
                  subtitle: '关注与粉丝',
                  isDark: isDark,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FollowingScreen(),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 22),

            // ---- Manage List ----
            GlassGroupedSection(
              surfaceStyle: GlassSurfaceStyle.solid,
              children: [
                GlassListTile(
                  leading: const Icon(CupertinoIcons.eye_slash, size: 20),
                  title: const Text('无痕模式'),
                  subtitle: Text(
                    settings.incognitoMode ? '已开启：暂停历史与空降记录' : '正常记录观看历史',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                  trailing: GlassSwitch(
                    value: settings.incognitoMode,
                    activeColor: accent,
                    onChanged: (v) =>
                        settings.update(() => settings.incognitoMode = v),
                  ),
                ),
                GlassListTile(
                  leading: const Icon(CupertinoIcons.slash_circle, size: 20),
                  title: const Text('黑名单与屏蔽'),
                  trailing: Icon(
                    CupertinoIcons.chevron_forward,
                    size: 16,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BlocklistScreen(),
                    ),
                  ),
                ),
                GlassListTile(
                  leading: const Icon(CupertinoIcons.slider_horizontal_3, size: 20),
                  title: const Text('播放与弹幕设置'),
                  trailing: Icon(
                    CupertinoIcons.chevron_forward,
                    size: 16,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  ),
                ),
                if (auth.isLoggedIn)
                  GlassListTile(
                    leading: const Icon(
                      CupertinoIcons.square_arrow_right,
                      size: 20,
                      color: Color(0xFFFF453A),
                    ),
                    title: const Text(
                      '退出登录',
                      style: TextStyle(
                        color: Color(0xFFFF453A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    onTap: _confirmLogout,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LoggedInHero extends StatelessWidget {
  const _LoggedInHero({
    required this.profile,
    required this.isDark,
    required this.accent,
    required this.onTapProfile,
    required this.onTapFollowing,
    required this.onTapFollowers,
  });

  final UserProfile profile;
  final bool isDark;
  final Color accent;
  final VoidCallback onTapProfile;
  final VoidCallback onTapFollowing;
  final VoidCallback onTapFollowers;

  @override
  Widget build(BuildContext context) {
    final secondary = isDark ? Colors.white60 : Colors.black54;
    final metaParts = <String>[
      if (profile.level > 0) 'LV${profile.level}',
      if (profile.vipLabel != null && profile.vipLabel!.isNotEmpty)
        profile.vipLabel!,
      'UID ${profile.mid}',
    ];
    final coinText = profile.money == profile.money.roundToDouble()
        ? '${profile.money.round()}'
        : profile.money.toStringAsFixed(1);

    return GlassContainer.card(
      surfaceStyle: GlassSurfaceStyle.solid,
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      child: Column(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTapProfile,
            child: Column(
              children: [
                BiliAvatar(
                  url: profile.face,
                  size: 96,
                  borderColor: accent.withValues(alpha: 0.45),
                  borderWidth: 2.5,
                ),
                const SizedBox(height: 12),
                Text(
                  profile.uname,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF111114),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  metaParts.join(' · '),
                  style: TextStyle(fontSize: 12.5, color: secondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Divider(
            height: 1,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.07),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  label: '关注',
                  value: Formatters.count(profile.following),
                  isDark: isDark,
                  onTap: onTapFollowing,
                ),
              ),
              Expanded(
                child: _StatCell(
                  label: '粉丝',
                  value: Formatters.count(profile.follower),
                  isDark: isDark,
                  onTap: onTapFollowers,
                ),
              ),
              Expanded(
                child: _StatCell(
                  label: '硬币',
                  value: coinText,
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.label,
    required this.value,
    required this.isDark,
    this.onTap,
  });

  final String label;
  final String value;
  final bool isDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF111114),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoggedOutHero extends StatelessWidget {
  const _LoggedOutHero({
    required this.isDark,
    required this.onLogin,
  });

  final bool isDark;
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    return GlassContainer.card(
      surfaceStyle: GlassSurfaceStyle.solid,
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
      child: Column(
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06),
            ),
            child: Icon(
              CupertinoIcons.person_fill,
              size: 46,
              color: isDark ? Colors.white38 : Colors.black26,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '未登录哔哩哔哩账号',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF111114),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '登录后同步观看历史、收藏夹、追番与消息',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          const SizedBox(height: 18),
          GlassButton.custom(
            shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
            style: GlassButtonStyle.prominent,
            height: 44,
            width: 170,
            onTap: onLogin,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(CupertinoIcons.qrcode, size: 17),
                SizedBox(width: 7),
                Text('扫码登录', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.subtitle,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String subtitle;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: GlassContainer.card(
        surfaceStyle: GlassSurfaceStyle.solid,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF111114),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
