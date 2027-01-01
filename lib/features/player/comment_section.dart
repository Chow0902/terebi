import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../app/app_motion.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../core/models/social_models.dart';
import '../../core/network/bili_api_social.dart';
import '../../core/utils/formatters.dart';
import '../../state/auth_store.dart';
import '../profile/user_space_screen.dart';

class CommentSection extends StatefulWidget {
  const CommentSection({
    super.key,
    required this.oid,
    this.type = 1,
    this.shrinkWrap = false,
    this.onSeekTimestamp,
  });

  final int oid;
  final int type;
  final bool shrinkWrap;
  final void Function(int seconds)? onSeekTimestamp;

  @override
  State<CommentSection> createState() => _CommentSectionState();
}

class _CommentSectionState extends State<CommentSection> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  int _sort = 2; // 2 = 最热, 0 = 最新
  bool _loading = false;
  bool _loadingMore = false;
  bool _sending = false;
  bool _isEnd = false;
  String _nextOffset = '';
  int _totalCount = 0;
  String? _error;

  CommentItem? _topComment;
  List<CommentItem> _items = [];
  CommentItem? _replyTarget;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void didUpdateWidget(covariant CommentSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.oid != widget.oid || oldWidget.type != widget.type) {
      _replyTarget = null;
      _inputController.clear();
      _loadInitial();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (widget.shrinkWrap || _loadingMore || _loading || _isEnd) return;
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 280) {
      _loadMore();
    }
  }

  Future<void> _loadInitial() async {
    if (widget.oid <= 0) {
      setState(() {
        _loading = false;
        _items = [];
        _topComment = null;
        _totalCount = 0;
        _isEnd = true;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _nextOffset = '';
      _isEnd = false;
    });
    try {
      final res = await BiliApiSocial.comments(
        oid: widget.oid,
        type: widget.type,
        sort: _sort,
        offset: '',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _topComment = res.topComment;
        _items = List<CommentItem>.from(res.items);
        _totalCount = res.totalCount;
        _nextOffset = res.nextOffset;
        _isEnd = res.isEnd || res.nextOffset.isEmpty;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _isEnd || _nextOffset.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final res = await BiliApiSocial.comments(
        oid: widget.oid,
        type: widget.type,
        sort: _sort,
        offset: _nextOffset,
      );
      if (!mounted) return;
      final existing = _items.map((e) => e.rpid).toSet();
      final fresh = res.items.where((e) => !existing.contains(e.rpid));
      setState(() {
        _loadingMore = false;
        _items.addAll(fresh);
        _totalCount = res.totalCount > 0 ? res.totalCount : _totalCount;
        _nextOffset = res.nextOffset;
        _isEnd = res.isEnd || res.nextOffset.isEmpty || res.items.isEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _switchSort(int nextSort) {
    if (_sort == nextSort) return;
    setState(() => _sort = nextSort);
    _loadInitial();
  }

  Future<bool> _ensureLogin() async {
    if (AuthStore.shared.isLoggedIn) return true;
    final ok = await showQrLoginSheet(context);
    return ok == true && AuthStore.shared.isLoggedIn;
  }

  Future<void> _toggleLike(CommentItem item) async {
    if (!await _ensureLogin() || !mounted) return;
    final nextLike = !item.liked;
    final prevDislike = item.disliked;
    setState(() {
      item.liked = nextLike;
      if (nextLike) {
        item.like++;
        item.disliked = false;
      } else {
        item.like = (item.like - 1).clamp(0, 1 << 30);
      }
    });
    try {
      await BiliApiSocial.likeComment(
        oid: widget.oid,
        type: widget.type,
        rpid: item.rpid,
        like: nextLike,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        item.liked = !nextLike;
        item.disliked = prevDislike;
        item.like += nextLike ? -1 : 1;
      });
      TerebiToast.show(context, '操作失败：$e');
    }
  }

  Future<void> _toggleDislike(CommentItem item) async {
    if (!await _ensureLogin() || !mounted) return;
    final nextDislike = !item.disliked;
    final prevLiked = item.liked;
    setState(() {
      item.disliked = nextDislike;
      if (nextDislike && item.liked) {
        item.liked = false;
        item.like = (item.like - 1).clamp(0, 1 << 30);
      }
    });
    try {
      await BiliApiSocial.dislikeComment(
        oid: widget.oid,
        type: widget.type,
        rpid: item.rpid,
        dislike: nextDislike,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        item.disliked = !nextDislike;
        if (nextDislike && prevLiked) {
          item.liked = true;
          item.like++;
        }
      });
      TerebiToast.show(context, '操作失败：$e');
    }
  }

  Future<void> _confirmDelete(CommentItem item) async {
    await showGlassConfirmationDialog<void>(
      context: context,
      title: '删除评论',
      message: '确定要删除这条评论吗？此操作无法撤销。',
      actions: [
        GlassConfirmationDialogAction(
          label: '取消',
          onPressed: () {},
        ),
        GlassConfirmationDialogAction(
          label: '删除',
          isDestructive: true,
          onPressed: () async {
            try {
              await BiliApiSocial.deleteComment(
                oid: widget.oid,
                type: widget.type,
                rpid: item.rpid,
              );
              if (!mounted) return;
              setState(() {
                if (_topComment?.rpid == item.rpid) _topComment = null;
                _items.removeWhere((e) => e.rpid == item.rpid);
                if (_totalCount > 0) _totalCount--;
              });
              TerebiToast.show(context, '已删除评论');
            } catch (e) {
              if (!mounted) return;
              TerebiToast.show(context, '删除失败：$e');
            }
          },
        ),
      ],
    );
  }

  Future<void> _submitComment() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _sending) return;
    if (!await _ensureLogin() || !mounted) return;

    final target = _replyTarget;
    final rootId = target == null
        ? null
        : (target.root > 0 ? target.root : target.rpid);
    final parentId = target?.rpid;

    setState(() => _sending = true);
    try {
      await BiliApiSocial.addComment(
        oid: widget.oid,
        type: widget.type,
        message: text,
        root: rootId,
        parent: parentId,
      );
      if (!mounted) return;
      _inputController.clear();
      setState(() {
        _sending = false;
        _replyTarget = null;
      });
      TerebiToast.show(context, target == null ? '评论已发布' : '回复已发布');
      await _loadInitial();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      TerebiToast.show(context, '发送失败：$e');
    }
  }

  void _openUserSpace(int mid) {
    if (mid <= 0) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => UserSpaceScreen(mid: mid)),
    );
  }

  void _openSubRepliesSheet(CommentItem rootComment) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor:
          isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _SubRepliesSheet(
        oid: widget.oid,
        type: widget.type,
        rootComment: rootComment,
        onSeekTimestamp: widget.onSeekTimestamp,
        onUserTap: _openUserSpace,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Text(
            _totalCount > 0 ? '评论 ${Formatters.count(_totalCount)}' : '评论',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const Spacer(),
          _SortChip(
            label: '最热',
            selected: _sort == 2,
            accent: accent,
            onTap: () => _switchSort(2),
          ),
          const SizedBox(width: 6),
          _SortChip(
            label: '最新',
            selected: _sort == 0,
            accent: accent,
            onTap: () => _switchSort(0),
          ),
        ],
      ),
    );

    final allItems = <CommentItem>[
      if (_topComment != null) _topComment!,
      ..._items.where((e) => e.rpid != _topComment?.rpid),
    ];

    Widget content;
    if (_loading) {
      content = const Padding(
        padding: EdgeInsets.symmetric(vertical: 36),
        child: Center(child: CupertinoActivityIndicator(radius: 12)),
      );
    } else if (_error != null) {
      content = ErrorStateView(message: _error!, onRetry: _loadInitial);
    } else if (allItems.isEmpty) {
      content = const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: EmptyStateView(
          icon: CupertinoIcons.chat_bubble_2,
          title: '暂无评论',
          description: '快来发表第一条评论吧',
        ),
      );
    } else {
      content = ListView.separated(
        controller: widget.shrinkWrap ? null : _scrollController,
        shrinkWrap: widget.shrinkWrap,
        physics: widget.shrinkWrap
            ? const NeverScrollableScrollPhysics()
            : const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
        itemCount: allItems.length + (_isEnd ? 0 : 1),
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (ctx, index) {
          if (index >= allItems.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: _loadingMore
                    ? const CupertinoActivityIndicator(radius: 10)
                    : TerebiPressable(
                        scale: 0.96,
                        onTap: _loadMore,
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.07)
                                : Colors.black.withValues(alpha: 0.045),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : Colors.black.withValues(alpha: 0.10),
                              width: 0.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '加载更多评论',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : const Color(0xFF111114),
                            ),
                          ),
                        ),
                      ),
              ),
            );
          }
          final item = allItems[index];
          return _CommentCard(
            item: item,
            accent: accent,
            onUserTap: () => _openUserSpace(item.mid),
            onLike: () => _toggleLike(item),
            onDislike: () => _toggleDislike(item),
            onReply: () => setState(() => _replyTarget = item),
            onDelete: () => _confirmDelete(item),
            onOpenReplies: () => _openSubRepliesSheet(item),
            onSeekTimestamp: widget.onSeekTimestamp,
          );
        },
      );
    }

    final inputBar = _CommentInputBar(
      controller: _inputController,
      sending: _sending,
      replyTarget: _replyTarget,
      onCancelReply: () => setState(() => _replyTarget = null),
      onSend: _submitComment,
    );

    if (widget.shrinkWrap) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          content,
          inputBar,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(child: content),
        inputBar,
      ],
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? accent
                : (isDark ? Colors.white60 : Colors.black54),
          ),
        ),
      ),
    );
  }
}

class _CommentInputBar extends StatelessWidget {
  const _CommentInputBar({
    required this.controller,
    required this.sending,
    required this.replyTarget,
    required this.onCancelReply,
    required this.onSend,
    this.placeholderOverride,
    this.includeKeyboardInset = false,
  });

  final TextEditingController controller;
  final bool sending;
  final CommentItem? replyTarget;
  final VoidCallback onCancelReply;
  final VoidCallback onSend;
  final String? placeholderOverride;
  final bool includeKeyboardInset;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final keyboardInset =
        includeKeyboardInset ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 6, 12, bottomPad + keyboardInset + 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (replyTarget != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6, left: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black)
                      .withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        '回复 @${replyTarget!.uname}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: onCancelReply,
                      child: Icon(
                        CupertinoIcons.xmark_circle_fill,
                        size: 15,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.07)
                        : Colors.black.withValues(alpha: 0.045),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.14)
                          : Colors.black.withValues(alpha: 0.10),
                      width: 0.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: TextField(
                    controller: controller,
                    maxLines: 1,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSend(),
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.white : const Color(0xFF111114),
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 9,
                      ),
                      hintText: placeholderOverride ??
                          (replyTarget != null
                              ? '回复 @${replyTarget!.uname}…'
                              : '发一条友善的评论…'),
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.42)
                            : Colors.black.withValues(alpha: 0.38),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TerebiPressable(
                scale: 0.92,
                onTap: onSend,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: isDark ? 0.78 : 0.90),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: isDark ? 0.22 : 0.30),
                      width: 0.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    sending
                        ? CupertinoIcons.hourglass
                        : CupertinoIcons.paperplane_fill,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CommentCard extends StatelessWidget {
  const _CommentCard({
    required this.item,
    required this.accent,
    required this.onUserTap,
    required this.onLike,
    required this.onDislike,
    required this.onReply,
    required this.onDelete,
    required this.onOpenReplies,
    this.onSeekTimestamp,
    this.showPreviewReplies = true,
  });

  final CommentItem item;
  final Color accent;
  final VoidCallback onUserTap;
  final VoidCallback onLike;
  final VoidCallback onDislike;
  final VoidCallback onReply;
  final VoidCallback onDelete;
  final VoidCallback onOpenReplies;
  final void Function(int seconds)? onSeekTimestamp;
  final bool showPreviewReplies;

  bool get _isMine =>
      AuthStore.shared.isLoggedIn && AuthStore.shared.profile?.mid == item.mid;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtle = isDark ? Colors.white54 : Colors.black54;

    final metaParts = <String>[
      if (item.ctime > 0) Formatters.relativeEpoch(item.ctime),
      if (item.location != null && item.location!.isNotEmpty) item.location!,
    ];

    return GlassContainer.card(
      surfaceStyle: GlassSurfaceStyle.solid,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: onUserTap,
            child: BiliAvatar(url: item.avatarUrl, size: 34),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: GestureDetector(
                        onTap: onUserTap,
                        child: Text(
                          item.uname,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                    ),
                    if (item.isTop) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '置顶',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (metaParts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    metaParts.join(' · '),
                    style: TextStyle(fontSize: 11.5, color: subtle),
                  ),
                ],
                const SizedBox(height: 6),
                _RichCommentText(
                  text: item.message,
                  emotes: item.emotes,
                  accent: accent,
                  onSeekTimestamp: onSeekTimestamp,
                ),
                if (item.pictures.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 84,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: item.pictures.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (ctx, i) {
                        final pic = item.pictures[i];
                        return GestureDetector(
                          onTap: () => _showImagePreview(ctx, pic),
                          child: BiliImage(
                            url: pic,
                            width: 84,
                            height: 84,
                            borderRadius: BorderRadius.circular(8),
                            cacheWidth: 280,
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    _ActionButton(
                      icon: item.liked
                          ? CupertinoIcons.hand_thumbsup_fill
                          : CupertinoIcons.hand_thumbsup,
                      label: item.like > 0 ? Formatters.count(item.like) : null,
                      active: item.liked,
                      accent: accent,
                      onTap: onLike,
                    ),
                    const SizedBox(width: 14),
                    _ActionButton(
                      icon: item.disliked
                          ? CupertinoIcons.hand_thumbsdown_fill
                          : CupertinoIcons.hand_thumbsdown,
                      active: item.disliked,
                      accent: accent,
                      onTap: onDislike,
                    ),
                    const SizedBox(width: 14),
                    _ActionButton(
                      icon: CupertinoIcons.reply,
                      label: '回复',
                      accent: accent,
                      onTap: onReply,
                    ),
                    if (_isMine) ...[
                      const Spacer(),
                      _ActionButton(
                        icon: CupertinoIcons.trash,
                        accent: const Color(0xFFFF453A),
                        onTap: onDelete,
                      ),
                    ],
                  ],
                ),
                if (showPreviewReplies &&
                    (item.previewReplies.isNotEmpty ||
                        item.replyCount > 0)) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: onOpenReplies,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final sub in item.previewReplies.take(3))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${sub.uname}：',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black87,
                                      ),
                                    ),
                                    TextSpan(
                                      text: sub.message,
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white60
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, height: 1.35),
                              ),
                            ),
                          Text(
                            '共 ${item.replyCount > 0 ? item.replyCount : item.previewReplies.length} 条回复 ›',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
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
      ),
    );
  }

  void _showImagePreview(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => GestureDetector(
        onTap: () => Navigator.of(ctx).pop(),
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: InteractiveViewer(
            child: BiliImage(url: url, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    this.label,
    this.active = false,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String? label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = active ? accent : (isDark ? Colors.white54 : Colors.black54);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            if (label != null) ...[
              const SizedBox(width: 4),
              Text(
                label!,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RichCommentText extends StatefulWidget {
  const _RichCommentText({
    required this.text,
    required this.emotes,
    required this.accent,
    this.onSeekTimestamp,
  });

  final String text;
  final Map<String, String> emotes;
  final Color accent;
  final void Function(int seconds)? onSeekTimestamp;

  static final RegExp _tokenRe = RegExp(
    r'(\[[^\[\]]+\])|(\b(?:\d{1,2}:)?[0-5]?\d:[0-5]\d\b)',
  );

  @override
  State<_RichCommentText> createState() => _RichCommentTextState();
}

class _RichCommentTextState extends State<_RichCommentText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseStyle = TextStyle(
      fontSize: 14,
      height: 1.45,
      color: isDark ? Colors.white.withValues(alpha: 0.92) : Colors.black87,
    );

    final spans = <InlineSpan>[];
    var last = 0;

    for (final match in _RichCommentText._tokenRe.allMatches(widget.text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: widget.text.substring(last, match.start)));
      }
      final token = match.group(0)!;
      final emoteUrl = widget.emotes[token];
      if (emoteUrl != null) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: BiliImage(url: emoteUrl, width: 20, height: 20, cacheWidth: 64),
          ),
        ));
      } else if (match.group(2) != null && widget.onSeekTimestamp != null) {
        final sec = Formatters.parseMediaDuration(
          token,
          allowsPlainSeconds: false,
        );
        final recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onSeekTimestamp!(sec);
        _recognizers.add(recognizer);
        spans.add(TextSpan(
          text: token,
          style: TextStyle(color: widget.accent, fontWeight: FontWeight.w600),
          recognizer: recognizer,
        ));
      } else {
        spans.add(TextSpan(text: token));
      }
      last = match.end;
    }

    if (last < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(last)));
    }

    return SelectableText.rich(TextSpan(style: baseStyle, children: spans));
  }
}

class _SubRepliesSheet extends StatefulWidget {
  const _SubRepliesSheet({
    required this.oid,
    required this.type,
    required this.rootComment,
    required this.onUserTap,
    this.onSeekTimestamp,
  });

  final int oid;
  final int type;
  final CommentItem rootComment;
  final void Function(int mid) onUserTap;
  final void Function(int seconds)? onSeekTimestamp;

  @override
  State<_SubRepliesSheet> createState() => _SubRepliesSheetState();
}

class _SubRepliesSheetState extends State<_SubRepliesSheet> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<CommentItem> _replies = [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _sending = false;
  CommentItem? _replyTarget;

  @override
  void initState() {
    super.initState();
    _replyTarget = widget.rootComment;
    _scrollController.addListener(_onScroll);
    _load(page: 1);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loading || _loadingMore || !_hasMore || !_scrollController.hasClients) {
      return;
    }
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _load(page: _page + 1);
    }
  }

  Future<void> _load({required int page}) async {
    if (page == 1) {
      setState(() => _loading = true);
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final list = await BiliApiSocial.subReplies(
        oid: widget.oid,
        type: widget.type,
        root: widget.rootComment.rpid,
        page: page,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _page = page;
        if (page == 1) {
          _replies = list;
        } else {
          final seen = _replies.map((e) => e.rpid).toSet();
          _replies.addAll(list.where((e) => !seen.contains(e.rpid)));
        }
        _hasMore = list.length >= 20;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
      });
      TerebiToast.show(context, '加载回复失败：$e');
    }
  }

  Future<void> _toggleLike(CommentItem item) async {
    if (!AuthStore.shared.isLoggedIn) {
      final ok = await showQrLoginSheet(context);
      if (ok != true || !mounted) return;
    }
    final next = !item.liked;
    setState(() {
      item.liked = next;
      item.like = (item.like + (next ? 1 : -1)).clamp(0, 1 << 30);
    });
    try {
      await BiliApiSocial.likeComment(
        oid: widget.oid,
        type: widget.type,
        rpid: item.rpid,
        like: next,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        item.liked = !next;
        item.like = (item.like + (next ? -1 : 1)).clamp(0, 1 << 30);
      });
      TerebiToast.show(context, '操作失败：$e');
    }
  }

  Future<void> _toggleDislike(CommentItem item) async {
    if (!AuthStore.shared.isLoggedIn) {
      final ok = await showQrLoginSheet(context);
      if (ok != true || !mounted) return;
    }
    final next = !item.disliked;
    final prevLiked = item.liked;
    setState(() {
      item.disliked = next;
      if (next && item.liked) {
        item.liked = false;
        item.like = (item.like - 1).clamp(0, 1 << 30);
      }
    });
    try {
      await BiliApiSocial.dislikeComment(
        oid: widget.oid,
        type: widget.type,
        rpid: item.rpid,
        dislike: next,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        item.disliked = !next;
        if (next && prevLiked) {
          item.liked = true;
          item.like++;
        }
      });
      TerebiToast.show(context, '操作失败：$e');
    }
  }

  Future<void> _confirmDelete(CommentItem item) async {
    await showGlassConfirmationDialog<void>(
      context: context,
      title: '删除回复',
      message: '确定要删除这条回复吗？',
      actions: [
        GlassConfirmationDialogAction(label: '取消', onPressed: () {}),
        GlassConfirmationDialogAction(
          label: '删除',
          isDestructive: true,
          onPressed: () async {
            try {
              await BiliApiSocial.deleteComment(
                oid: widget.oid,
                type: widget.type,
                rpid: item.rpid,
              );
              if (!mounted) return;
              setState(() => _replies.removeWhere((e) => e.rpid == item.rpid));
              TerebiToast.show(context, '已删除回复');
            } catch (e) {
              if (!mounted) return;
              TerebiToast.show(context, '删除失败：$e');
            }
          },
        ),
      ],
    );
  }

  Future<void> _sendReply() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _sending) return;
    if (!AuthStore.shared.isLoggedIn) {
      final ok = await showQrLoginSheet(context);
      if (ok != true || !mounted) return;
    }
    setState(() => _sending = true);
    try {
      await BiliApiSocial.addComment(
        oid: widget.oid,
        type: widget.type,
        message: text,
        root: widget.rootComment.rpid,
        parent: _replyTarget?.rpid ?? widget.rootComment.rpid,
      );
      if (!mounted) return;
      _inputController.clear();
      setState(() {
        _sending = false;
        _replyTarget = widget.rootComment;
      });
      TerebiToast.show(context, '回复已发布');
      await _load(page: 1);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      TerebiToast.show(context, '发送失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final maxH = MediaQuery.sizeOf(context).height * 0.72;

    return SizedBox(
      height: maxH,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
            child: Row(
              children: [
                Text(
                  '评论详情',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                TerebiPressable(
                  scale: 0.92,
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.05),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : Colors.black.withValues(alpha: 0.10),
                        width: 0.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      CupertinoIcons.xmark,
                      size: 15,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              children: [
                _CommentCard(
                  item: widget.rootComment,
                  accent: accent,
                  showPreviewReplies: false,
                  onUserTap: () {
                    Navigator.of(context).pop();
                    widget.onUserTap(widget.rootComment.mid);
                  },
                  onLike: () => _toggleLike(widget.rootComment),
                  onDislike: () => _toggleDislike(widget.rootComment),
                  onReply: () =>
                      setState(() => _replyTarget = widget.rootComment),
                  onDelete: () => _confirmDelete(widget.rootComment),
                  onOpenReplies: () {},
                  onSeekTimestamp: widget.onSeekTimestamp,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                  child: Text(
                    '相关回复',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: CupertinoActivityIndicator(radius: 11)),
                  )
                else if (_replies.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        '暂无更多回复',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                      ),
                    ),
                  )
                else
                  for (final r in _replies)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _CommentCard(
                        item: r,
                        accent: accent,
                        showPreviewReplies: false,
                        onUserTap: () {
                          Navigator.of(context).pop();
                          widget.onUserTap(r.mid);
                        },
                        onLike: () => _toggleLike(r),
                        onDislike: () => _toggleDislike(r),
                        onReply: () => setState(() => _replyTarget = r),
                        onDelete: () => _confirmDelete(r),
                        onOpenReplies: () {},
                        onSeekTimestamp: widget.onSeekTimestamp,
                      ),
                    ),
                if (_loadingMore)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Center(child: CupertinoActivityIndicator(radius: 10)),
                  ),
              ],
            ),
          ),
          _CommentInputBar(
            controller: _inputController,
            sending: _sending,
            replyTarget: _replyTarget?.rpid == widget.rootComment.rpid
                ? null
                : _replyTarget,
            placeholderOverride:
                '回复 @${(_replyTarget ?? widget.rootComment).uname}…',
            includeKeyboardInset: true,
            onCancelReply: () =>
                setState(() => _replyTarget = widget.rootComment),
            onSend: _sendReply,
          ),
        ],
      ),
    );
  }
}
