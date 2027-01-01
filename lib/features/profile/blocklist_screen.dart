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
import '../../core/network/bili_api_social.dart';
import '../../core/storage/blocklist_store.dart';
import '../../core/storage/settings_store.dart';
import '../../state/auth_store.dart';
import 'user_space_screen.dart';

class BlocklistScreen extends StatefulWidget {
  const BlocklistScreen({super.key});

  @override
  State<BlocklistScreen> createState() => _BlocklistScreenState();
}

class _BlocklistScreenState extends State<BlocklistScreen> {
  int _tab = 0; // 0: 账号黑名单, 1: 本地屏蔽UP, 2: 弹幕屏蔽词
  final TextEditingController _wordController = TextEditingController();

  List<FollowingUser> _blacklist = const [];
  bool _loadingBlack = false;
  String? _blackError;

  @override
  void initState() {
    super.initState();
    if (AuthStore.shared.isLoggedIn) {
      _loadBlacklist();
    }
  }

  @override
  void dispose() {
    _wordController.dispose();
    super.dispose();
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

  Future<void> _loadBlacklist() async {
    if (!AuthStore.shared.isLoggedIn) return;
    setState(() {
      _loadingBlack = true;
      _blackError = null;
    });
    try {
      final list = await BiliApiInteractions.blacklist();
      BlocklistStore.shared.replaceBlockedMids(list.map((e) => e.mid));
      if (!mounted) return;
      setState(() {
        _blacklist = list;
        _loadingBlack = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _blackError = e.toString();
        _loadingBlack = false;
      });
    }
  }

  Future<void> _unblock(FollowingUser user) async {
    try {
      await BiliApiInteractions.setBlocked(user.mid, blocked: false);
      BlocklistStore.shared.removeBlockedMid(user.mid);
      if (!mounted) return;
      setState(() {
        _blacklist = _blacklist.where((e) => e.mid != user.mid).toList();
      });
      TerebiToast.show(context, '已解除拉黑 ${user.uname}');
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '操作失败：$e');
    }
  }

  Future<void> _showAddBlockByUidSheet({required bool remoteBlock}) async {
    final uidCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    await GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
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
                remoteBlock ? '拉黑账号 (UID)' : '本地屏蔽 UP 主',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 14),
              GlassTextField(
                controller: uidCtrl,
                placeholder: '输入用户 UID（纯数字）',
                maxLines: 1,
              ),
              if (!remoteBlock) ...[
                const SizedBox(height: 10),
                GlassTextField(
                  controller: nameCtrl,
                  placeholder: '备注昵称（可选，留空自动获取）',
                  maxLines: 1,
                ),
              ],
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
                        final mid = int.tryParse(uidCtrl.text.trim()) ?? 0;
                        if (mid <= 0) {
                          TerebiToast.show(ctx, '请输入有效的 UID');
                          return;
                        }
                        Navigator.of(ctx).pop();
                        if (remoteBlock) {
                          await _blockRemoteByUid(mid);
                        } else {
                          await _muteLocalByUid(mid, nameCtrl.text.trim());
                        }
                      },
                      child: const Text('添加'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    uidCtrl.dispose();
    nameCtrl.dispose();
  }

  Future<void> _blockRemoteByUid(int mid) async {
    try {
      await BiliApiInteractions.setBlocked(mid, blocked: true);
      BlocklistStore.shared.addBlockedMid(mid);
      if (!mounted) return;
      TerebiToast.show(context, '已拉黑 UID $mid');
      _loadBlacklist();
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '拉黑失败：$e');
    }
  }

  Future<void> _muteLocalByUid(int mid, String customName) async {
    String name = customName;
    String? face;
    if (name.isEmpty) {
      try {
        final info = await BiliApiSocial.spaceInfo(mid);
        name = info.name.isNotEmpty ? info.name : 'UID $mid';
        face = info.face;
      } catch (_) {
        name = 'UID $mid';
      }
    }
    await BlocklistStore.shared.muteAuthor(
      MutedAuthor(mid: mid, name: name, faceUrl: face),
    );
    if (!mounted) return;
    TerebiToast.show(context, '已本地屏蔽 $name');
  }

  void _addWord([String? raw]) {
    final text = (raw ?? _wordController.text).trim();
    if (text.isEmpty) return;
    SettingsStore.shared.addBlockWord(text);
    _wordController.clear();
    TerebiToast.show(context, '已添加屏蔽词：$text');
  }

  void _confirmUnmute(MutedAuthor author) {
    GlassDialog.show(
      context: context,
      title: '取消屏蔽',
      message: '不再在首页和动态中隐藏「${author.name}」的内容？',
      actions: [
        GlassDialogAction(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: '取消屏蔽',
          isPrimary: true,
          onPressed: () {
            Navigator.of(context).pop();
            BlocklistStore.shared.unmuteAuthor(author.mid);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = context.watch<AuthStore>();
    final blocklist = context.watch<BlocklistStore>();
    final settings = context.watch<SettingsStore>();
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 28;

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
        title: const Text('黑名单与屏蔽'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (_tab == 0 && auth.isLoggedIn)
            GlassIconButton(
              icon: const Icon(CupertinoIcons.person_badge_minus),
              style: GlassButtonStyle.clear,
              settings: AppMetrics.clearGlassSettings(isDark),
              onPressed: () => _showAddBlockByUidSheet(remoteBlock: true),
            ),
          if (_tab == 1)
            GlassIconButton(
              icon: const Icon(CupertinoIcons.add),
              style: GlassButtonStyle.clear,
              settings: AppMetrics.clearGlassSettings(isDark),
              onPressed: () => _showAddBlockByUidSheet(remoteBlock: false),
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
                GlassSegment(label: '账号黑名单'),
                GlassSegment(label: '本地屏蔽UP'),
                GlassSegment(label: '弹幕屏蔽词'),
              ],
              selectedIndex: _tab,
              onSegmentSelected: (idx) {
                setState(() => _tab = idx);
                if (idx == 0 &&
                    auth.isLoggedIn &&
                    _blacklist.isEmpty &&
                    !_loadingBlack) {
                  _loadBlacklist();
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: switch (_tab) {
              0 => _buildAccountBlacklistTab(
                  auth: auth,
                  pad: pad,
                  bottomPad: bottomPad,
                  isDark: isDark,
                ),
              1 => _buildLocalMutedTab(
                  authors: blocklist.mutedAuthors,
                  pad: pad,
                  bottomPad: bottomPad,
                  isDark: isDark,
                ),
              _ => _buildDanmakuWordsTab(
                  words: settings.danmakuBlockWords,
                  pad: pad,
                  bottomPad: bottomPad,
                  isDark: isDark,
                ),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAccountBlacklistTab({
    required AuthStore auth,
    required double pad,
    required double bottomPad,
    required bool isDark,
  }) {
    if (!auth.isLoggedIn) {
      return LoginPromptView(
        title: '登录后管理黑名单',
        description: '账号黑名单与哔哩哔哩云端同步',
        onLogin: () async {
          final ok = await showQrLoginSheet(context);
          if (ok == true) _loadBlacklist();
        },
      );
    }
    if (_loadingBlack && _blacklist.isEmpty) {
      return const Center(child: CupertinoActivityIndicator(radius: 14));
    }
    if (_blackError != null && _blacklist.isEmpty) {
      return ErrorStateView(message: _blackError!, onRetry: _loadBlacklist);
    }
    if (_blacklist.isEmpty) {
      return EmptyStateView(
        icon: CupertinoIcons.checkmark_shield,
        title: '黑名单为空',
        description: '可在用户空间或右上角按 UID 拉黑账号',
        actionLabel: '刷新',
        onAction: _loadBlacklist,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadBlacklist,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, bottomPad),
        children: [
          GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: _blacklist.map((u) {
              return GlassListTile(
                leading: BiliAvatar(url: u.face, size: 40),
                title: Text(
                  u.uname.isNotEmpty ? u.uname : 'UID ${u.mid}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  'UID ${u.mid}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                trailing: GlassButton.custom(
                  shape: AppMetrics.capsuleShape,
                  style: GlassButtonStyle.clear,
                  settings: AppMetrics.clearGlassSettings(isDark),
                  height: 32,
                  onTap: () => _unblock(u),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text('解除', style: TextStyle(fontSize: 12.5)),
                  ),
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => UserSpaceScreen(mid: u.mid),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildLocalMutedTab({
    required List<MutedAuthor> authors,
    required double pad,
    required double bottomPad,
    required bool isDark,
  }) {
    if (authors.isEmpty) {
      return EmptyStateView(
        icon: CupertinoIcons.eye_slash,
        title: '暂无本地屏蔽 UP 主',
        description: '本地屏蔽仅保存在本机，不会影响 B 站账号关系',
        actionLabel: '添加 UP 主',
        onAction: () => _showAddBlockByUidSheet(remoteBlock: false),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 4, pad, bottomPad),
      children: [
        GlassGroupedSection(
          surfaceStyle: GlassSurfaceStyle.solid,
          children: authors.map((a) {
            return GlassListTile(
              leading: BiliAvatar(url: a.faceUrl, size: 40),
              title: Text(
                a.name.isNotEmpty ? a.name : 'UID ${a.mid}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                'UID ${a.mid}',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
              trailing: GlassButton.custom(
                shape: AppMetrics.capsuleShape,
                style: GlassButtonStyle.clear,
                settings: AppMetrics.clearGlassSettings(isDark),
                height: 32,
                onTap: () => _confirmUnmute(a),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Text('取消屏蔽', style: TextStyle(fontSize: 12.5)),
                ),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => UserSpaceScreen(mid: a.mid),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildDanmakuWordsTab({
    required List<String> words,
    required double pad,
    required double bottomPad,
    required bool isDark,
  }) {
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 4, pad, bottomPad),
      children: [
        Row(
          children: [
            Expanded(
              child: GlassTextField(
                controller: _wordController,
                placeholder: '输入要屏蔽的弹幕关键词',
                maxLines: 1,
                onSubmitted: _addWord,
              ),
            ),
            const SizedBox(width: 10),
            GlassButton.custom(
              shape: AppMetrics.capsuleShape,
              style: GlassButtonStyle.prominent,
              height: 44,
              onTap: _addWord,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('添加'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (words.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: EmptyStateView(
              icon: CupertinoIcons.text_bubble,
              title: '暂无弹幕屏蔽词',
              description: '包含这些关键词的弹幕将在播放器中自动隐藏',
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '已屏蔽 ${words.length} 个关键词（不区分大小写）',
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ),
          GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: words.map((w) {
              return GlassListTile(
                leading: const Icon(CupertinoIcons.slash_circle, size: 20),
                title: Text(w),
                trailing: IconButton(
                  icon: Icon(
                    CupertinoIcons.trash,
                    size: 18,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                  onPressed: () => SettingsStore.shared.removeBlockWord(w),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
