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
import '../../core/utils/formatters.dart';
import '../../state/auth_store.dart';
import 'user_space_screen.dart';

Widget _msgGradientBg(BuildContext context) {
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

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  static const List<String> _kinds = ['reply', 'at', 'like', 'sys'];
  int _tab = 0; // 0: 回复, 1: @, 2: 赞, 3: 系统, 4: 私信

  final Map<String, List<NotificationItem>> _notifs = {};
  final Map<String, bool> _loadingKind = {};
  final Map<String, String?> _errorKind = {};

  List<PrivateSession> _sessions = const [];
  bool _loadingSessions = false;
  String? _sessionError;

  @override
  void initState() {
    super.initState();
    if (AuthStore.shared.isLoggedIn) {
      AuthStore.shared.refreshUnread();
      _loadCurrentTab();
    }
  }

  Future<void> _loadCurrentTab() async {
    if (!AuthStore.shared.isLoggedIn) return;
    if (_tab == 4) {
      await _loadSessions();
    } else {
      await _loadKind(_kinds[_tab]);
    }
  }

  Future<void> _loadKind(String kind) async {
    setState(() {
      _loadingKind[kind] = true;
      _errorKind[kind] = null;
    });
    try {
      final list = await BiliApiInteractions.notifications(kind);
      if (!mounted) return;
      setState(() {
        _notifs[kind] = list;
        _loadingKind[kind] = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorKind[kind] = e.toString();
        _loadingKind[kind] = false;
      });
    }
  }

  Future<void> _loadSessions() async {
    setState(() {
      _loadingSessions = true;
      _sessionError = null;
    });
    try {
      final list = await BiliApiInteractions.privateSessions();
      if (!mounted) return;
      setState(() {
        _sessions = list;
        _loadingSessions = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sessionError = e.toString();
        _loadingSessions = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = context.watch<AuthStore>();
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 28;

    return GlassScaffold(
      background: _msgGradientBg(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        title: const Text('消息'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (auth.isLoggedIn)
            GlassIconButton(
              icon: const Icon(CupertinoIcons.refresh),
              style: GlassButtonStyle.clear,
              settings: AppMetrics.clearGlassSettings(isDark),
              onPressed: () {
                AuthStore.shared.refreshUnread();
                _loadCurrentTab();
              },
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
                GlassSegment(label: '回复'),
                GlassSegment(label: '@'),
                GlassSegment(label: '赞'),
                GlassSegment(label: '系统'),
                GlassSegment(label: '私信'),
              ],
              selectedIndex: _tab,
              onSegmentSelected: (idx) {
                setState(() => _tab = idx);
                if (!auth.isLoggedIn) return;
                if (idx == 4) {
                  if (_sessions.isEmpty && !_loadingSessions) {
                    _loadSessions();
                  }
                } else {
                  final kind = _kinds[idx];
                  if (!_notifs.containsKey(kind) &&
                      _loadingKind[kind] != true) {
                    _loadKind(kind);
                  }
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: !auth.isLoggedIn
                ? LoginPromptView(
                    title: '登录后查看消息',
                    description: '接收回复、@提及、点赞通知和私信',
                    onLogin: () async {
                      final ok = await showQrLoginSheet(context);
                      if (ok == true) {
                        AuthStore.shared.refreshUnread();
                        _loadCurrentTab();
                      }
                    },
                  )
                : _tab == 4
                    ? _buildSessionsTab(pad, bottomPad, isDark)
                    : _buildNotifTab(_kinds[_tab], pad, bottomPad, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildNotifTab(
    String kind,
    double pad,
    double bottomPad,
    bool isDark,
  ) {
    final items = _notifs[kind];
    final loading = _loadingKind[kind] == true;
    final error = _errorKind[kind];

    if (loading && (items == null || items.isEmpty)) {
      return const Center(child: CupertinoActivityIndicator(radius: 14));
    }
    if (error != null && (items == null || items.isEmpty)) {
      return ErrorStateView(message: error, onRetry: () => _loadKind(kind));
    }
    if (items == null || items.isEmpty) {
      return const EmptyStateView(
        icon: CupertinoIcons.bell,
        title: '暂无消息',
      );
    }

    final metaColor = isDark ? Colors.white54 : Colors.black54;
    return RefreshIndicator(
      onRefresh: () => _loadKind(kind),
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, bottomPad),
        itemCount: items.length,
        itemBuilder: (ctx, idx) {
          final item = items[idx];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlassContainer.card(
              surfaceStyle: GlassSurfaceStyle.solid,
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (kind != 'sys') ...[
                    BiliAvatar(url: item.avatarUrl, size: 40),
                    const SizedBox(width: 12),
                  ] else ...[
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        CupertinoIcons.bell_fill,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                            if (item.timeText.isNotEmpty)
                              Text(
                                item.timeText,
                                style:
                                    TextStyle(fontSize: 11.5, color: metaColor),
                              ),
                          ],
                        ),
                        if (item.content.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            item.content,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.35,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ],
                        if (item.targetTitle != null &&
                            item.targetTitle!.isNotEmpty &&
                            item.targetTitle != item.content) ...[
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : Colors.black.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              item.targetTitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: metaColor),
                            ),
                          ),
                        ],
                      ],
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

  Widget _buildSessionsTab(double pad, double bottomPad, bool isDark) {
    if (_loadingSessions && _sessions.isEmpty) {
      return const Center(child: CupertinoActivityIndicator(radius: 14));
    }
    if (_sessionError != null && _sessions.isEmpty) {
      return ErrorStateView(
        message: _sessionError!,
        onRetry: _loadSessions,
      );
    }
    if (_sessions.isEmpty) {
      return const EmptyStateView(
        icon: CupertinoIcons.chat_bubble_2,
        title: '暂无私信会话',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadSessions,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, bottomPad),
        children: [
          GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: _sessions.map((s) {
              final timeText = s.sessionTs > 0
                  ? Formatters.relativeEpoch(s.sessionTs)
                  : '';
              return GlassListTile(
                leading: BiliAvatar(url: s.avatarUrl, size: 42),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                    if (timeText.isNotEmpty)
                      Text(
                        timeText,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                  ],
                ),
                subtitle: Text(
                  s.lastText.isNotEmpty ? s.lastText : '点击查看会话',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                trailing: s.unreadCount > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF3B30),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          s.unreadCount > 99 ? '99+' : '${s.unreadCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : Icon(
                        CupertinoIcons.chevron_forward,
                        size: 16,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _PrivateChatScreen(session: s),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _PrivateChatScreen extends StatefulWidget {
  const _PrivateChatScreen({required this.session});

  final PrivateSession session;

  @override
  State<_PrivateChatScreen> createState() => _PrivateChatScreenState();
}

class _PrivateChatScreenState extends State<_PrivateChatScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<PrivateMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  int get _myUid {
    final p = AuthStore.shared.profile?.mid ?? 0;
    return p > 0 ? p : BiliHttp.shared.currentUid;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await BiliApiInteractions.fetchPrivateMessages(
        widget.session.talkerId,
      );
      if (!mounted) return;
      setState(() {
        _messages = list;
        _loading = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send([String? raw]) async {
    final text = (raw ?? _inputCtrl.text).trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await BiliApiInteractions.sendPrivateMessage(
        receiverId: widget.session.talkerId,
        text: text,
      );
      _inputCtrl.clear();
      if (!mounted) return;
      await _load();
    } catch (e) {
      if (!mounted) return;
      TerebiToast.show(context, '发送失败：$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final myUid = _myUid;

    return GlassScaffold(
      background: _msgGradientBg(context),
      edgeFade: false,
      appBar: GlassAppBar(
        title: Text(widget.session.name),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          GlassIconButton(
            icon: const Icon(CupertinoIcons.person),
            style: GlassButtonStyle.clear,
            settings: AppMetrics.clearGlassSettings(isDark),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => UserSpaceScreen(mid: widget.session.talkerId),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading && _messages.isEmpty
                ? const Center(child: CupertinoActivityIndicator(radius: 14))
                : _error != null && _messages.isEmpty
                    ? ErrorStateView(message: _error!, onRetry: _load)
                    : _messages.isEmpty
                        ? const EmptyStateView(
                            icon: CupertinoIcons.chat_bubble,
                            title: '暂无聊天记录',
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: EdgeInsets.fromLTRB(
                                16,
                                topPad,
                                16,
                                16,
                              ),
                              itemCount: _messages.length,
                              itemBuilder: (ctx, idx) {
                                final msg = _messages[idx];
                                final isMine =
                                    myUid > 0 && msg.senderUid == myUid;
                                return Align(
                                  alignment: isMine
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Container(
                                    constraints: BoxConstraints(
                                      maxWidth:
                                          MediaQuery.sizeOf(context).width *
                                              0.74,
                                    ),
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isMine
                                          ? accent.withValues(alpha: 0.9)
                                          : (isDark
                                              ? const Color(0xFF232328)
                                              : Colors.white),
                                      borderRadius: BorderRadius.only(
                                        topLeft: const Radius.circular(16),
                                        topRight: const Radius.circular(16),
                                        bottomLeft:
                                            Radius.circular(isMine ? 16 : 4),
                                        bottomRight:
                                            Radius.circular(isMine ? 4 : 16),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: isMine
                                          ? CrossAxisAlignment.end
                                          : CrossAxisAlignment.start,
                                      children: [
                                        if (msg.imageUrl != null &&
                                            msg.imageUrl!.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 4),
                                            child: BiliImage(
                                              url: msg.imageUrl,
                                              width: 180,
                                              fit: BoxFit.cover,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                          )
                                        else
                                          Text(
                                            msg.text,
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              height: 1.35,
                                              fontStyle: msg.withdrawn
                                                  ? FontStyle.italic
                                                  : FontStyle.normal,
                                              color: isMine
                                                  ? Colors.white
                                                  : (isDark
                                                      ? Colors.white
                                                      : Colors.black87),
                                            ),
                                          ),
                                        if (msg.timestamp > 0) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            Formatters.relativeEpoch(
                                                msg.timestamp),
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: isMine
                                                  ? Colors.white70
                                                  : (isDark
                                                      ? Colors.white38
                                                      : Colors.black38),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              (bottomInset > 0 ? 10 : bottomSafe + 10),
            ),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF141418).withValues(alpha: 0.96)
                  : Colors.white.withValues(alpha: 0.96),
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.08),
                  width: 0.5,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GlassTextField(
                    controller: _inputCtrl,
                    placeholder: '发送私信…',
                    maxLines: 3,
                    onSubmitted: _send,
                  ),
                ),
                const SizedBox(width: 10),
                GlassButton.custom(
                  shape: AppMetrics.capsuleShape,
                  style: GlassButtonStyle.prominent,
                  height: 42,
                  onTap: _send,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: _sending
                        ? const CupertinoActivityIndicator(radius: 8)
                        : const Text('发送'),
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
