import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../components/video_cards.dart';
import '../../core/models/media_models.dart';
import '../../core/models/social_models.dart';
import '../../core/models/video_models.dart';
import '../../core/network/bili_api_feed.dart';
import '../../core/storage/blocklist_store.dart';
import '../../core/utils/bili_link_parser.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/load_state.dart';
import '../discover/bangumi_detail_screen.dart';
import '../player/live_player_screen.dart';
import '../player/player_screen.dart';
import '../profile/user_space_screen.dart';

enum _SearchScope {
  video('视频'),
  user('UP主'),
  bangumi('番剧'),
  film('影视'),
  live('直播');

  const _SearchScope(this.label);
  final String label;
}

class _VideoSortOption {
  const _VideoSortOption(this.label, this.value);
  final String label;
  final String value;
}

class _DurationFilterOption {
  const _DurationFilterOption(this.label, this.value);
  final String label;
  final int value;
}

const List<_VideoSortOption> _videoSortOptions = [
  _VideoSortOption('综合', 'totalrank'),
  _VideoSortOption('播放', 'click'),
  _VideoSortOption('最新', 'pubdate'),
];

const List<_DurationFilterOption> _durationOptions = [
  _DurationFilterOption('全部', 0),
  _DurationFilterOption('10分钟以下', 1),
  _DurationFilterOption('10-30分钟', 2),
  _DurationFilterOption('30-60分钟', 3),
  _DurationFilterOption('60分钟以上', 4),
];

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const String _recentKey = 'search.recent';
  static const int _maxRecent = 12;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _resultsScroll = ScrollController();

  List<String> _recent = [];
  List<HotSearchItem> _hotItems = [];
  bool _loadingHot = false;
  String _defaultPlaceholder = '搜索视频、UP主、番剧、直播或粘贴链接';
  String? _defaultQuery;

  Timer? _suggestTimer;
  int _suggestToken = 0;
  List<String> _suggestions = [];
  bool _showSuggestions = false;

  String _submittedKeyword = '';
  bool _hasSubmitted = false;
  bool _resolvingLink = false;

  _SearchScope _scope = _SearchScope.video;
  String _videoOrder = 'totalrank';
  int _videoDuration = 0;

  LoadState _loadState = const LoadState.idle();
  int _requestToken = 0;
  int _page = 1;
  bool _hasMore = false;
  bool _loadingMore = false;

  final List<VideoCard> _videos = [];
  final List<FollowingUser> _users = [];
  final List<BangumiCard> _bangumi = [];
  final List<LiveRoomCard> _lives = [];

  @override
  void initState() {
    super.initState();
    BlocklistStore.shared.addListener(_onBlocklistChanged);
    _resultsScroll.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    BlocklistStore.shared.removeListener(_onBlocklistChanged);
    _suggestTimer?.cancel();
    _resultsScroll.removeListener(_onScroll);
    _resultsScroll.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onBlocklistChanged() {
    if (mounted) setState(() {});
  }

  void _onScroll() {
    if (!_hasSubmitted || _loadingMore || !_hasMore || !_loadState.isLoaded) {
      return;
    }
    if (!_resultsScroll.hasClients) return;
    final pos = _resultsScroll.position;
    if (pos.pixels >= pos.maxScrollExtent - 280) {
      _loadNextPage();
    }
  }

  Future<void> _loadInitial() async {
    await _loadRecent();
    _loadDiscoveryRemote();
  }

  Future<void> _loadRecent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_recentKey) ?? const [];
      if (!mounted) return;
      setState(() => _recent = List<String>.from(saved));
    } catch (_) {}
  }

  Future<void> _saveRecent(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    final next = [
      trimmed,
      ..._recent.where((e) => e != trimmed),
    ].take(_maxRecent).toList();
    setState(() => _recent = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, next);
    } catch (_) {}
  }

  Future<void> _removeRecent(String keyword) async {
    final next = _recent.where((e) => e != keyword).toList();
    setState(() => _recent = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, next);
    } catch (_) {}
  }

  Future<void> _confirmClearRecent() async {
    await showGlassConfirmationDialog<void>(
      context: context,
      title: '清空搜索历史',
      message: '确定要删除全部最近搜索记录吗？',
      actions: [
        GlassConfirmationDialogAction(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassConfirmationDialogAction(
          label: '清空',
          isDestructive: true,
          onPressed: () async {
            Navigator.of(context).pop();
            setState(() => _recent = []);
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.remove(_recentKey);
            } catch (_) {}
          },
        ),
      ],
    );
  }

  Future<void> _loadDiscoveryRemote() async {
    setState(() => _loadingHot = true);
    try {
      final results = await Future.wait<dynamic>([
        BiliApiFeed.hotSearch(),
        BiliApiFeed.searchDefaultPrompt(),
      ]);
      if (!mounted) return;
      final hot = results[0] as List<HotSearchItem>;
      final prompt = results[1] as String;
      setState(() {
        _hotItems = hot;
        _defaultPlaceholder = prompt;
        if (prompt.isNotEmpty && prompt != '搜索视频、UP主、番剧、直播或粘贴链接') {
          _defaultQuery = prompt;
        }
        _loadingHot = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingHot = false);
    }
  }

  void _onQueryChanged(String value) {
    _suggestTimer?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
        if (_hasSubmitted) {
          _hasSubmitted = false;
          _submittedKeyword = '';
        }
      });
      return;
    }

    if (_hasSubmitted && trimmed == _submittedKeyword) {
      setState(() => _showSuggestions = false);
      return;
    }

    final token = ++_suggestToken;
    setState(() => _showSuggestions = true);
    _suggestTimer = Timer(const Duration(milliseconds: 260), () async {
      final items = await BiliApiFeed.searchSuggestions(trimmed);
      if (!mounted || token != _suggestToken) return;
      setState(() {
        _suggestions = items;
        _showSuggestions = _controller.text.trim().isNotEmpty &&
            (!_hasSubmitted || _controller.text.trim() != _submittedKeyword);
      });
    });
  }

  void _resetToDiscovery() {
    _suggestTimer?.cancel();
    _suggestToken++;
    _requestToken++;
    _controller.clear();
    setState(() {
      _hasSubmitted = false;
      _submittedKeyword = '';
      _suggestions = [];
      _showSuggestions = false;
      _resolvingLink = false;
      _loadState = const LoadState.idle();
      _clearResults();
    });
    _focusNode.requestFocus();
  }

  void _clearResults() {
    _videos.clear();
    _users.clear();
    _bangumi.clear();
    _lives.clear();
    _page = 1;
    _hasMore = false;
    _loadingMore = false;
  }

  Future<void> _submitKeyword(String rawInput) async {
    _suggestTimer?.cancel();
    _suggestToken++;
    var keyword = rawInput.trim();
    if (keyword.isEmpty && _defaultQuery != null) {
      keyword = _defaultQuery!;
      _controller.text = keyword;
      _controller.selection =
          TextSelection.collapsed(offset: _controller.text.length);
    }
    if (keyword.isEmpty) return;

    _focusNode.unfocus();
    setState(() {
      _showSuggestions = false;
      _suggestions = [];
    });

    final directTarget = BiliLinkParser.parse(keyword);
    if (directTarget != null && _openLinkTarget(directTarget)) {
      return;
    }

    if (keyword.toLowerCase().contains('b23.tv')) {
      setState(() => _resolvingLink = true);
      final resolvedTarget = await BiliLinkParser.resolve(keyword);
      if (!mounted) return;
      setState(() => _resolvingLink = false);
      if (resolvedTarget != null && _openLinkTarget(resolvedTarget)) {
        return;
      }
    }

    if (_controller.text.trim() != keyword) {
      _controller.text = keyword;
      _controller.selection =
          TextSelection.collapsed(offset: _controller.text.length);
    }
    await _saveRecent(keyword);
    if (!mounted) return;
    setState(() {
      _submittedKeyword = keyword;
      _hasSubmitted = true;
    });
    await _fetchResults(reset: true);
  }

  bool _openLinkTarget(BiliLinkTarget target) {
    final nav = Navigator.of(context);
    switch (target.kind) {
      case BiliLinkKind.video:
      case BiliLinkKind.videoPage:
        final bvid = target.bvid;
        if (bvid == null || bvid.isEmpty) return false;
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => PlayerScreen(
              card: VideoCard(bvid: bvid, title: bvid),
              startPage: target.page,
            ),
          ),
        );
        return true;
      case BiliLinkKind.bangumiEpisode:
        if (target.id == null || target.id! <= 0) return false;
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => BangumiDetailScreen(epId: target.id),
          ),
        );
        return true;
      case BiliLinkKind.bangumiSeason:
        if (target.id == null || target.id! <= 0) return false;
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => BangumiDetailScreen(seasonId: target.id),
          ),
        );
        return true;
      case BiliLinkKind.liveRoom:
        if (target.id == null || target.id! <= 0) return false;
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => LivePlayerScreen(roomId: target.id!),
          ),
        );
        return true;
      case BiliLinkKind.user:
        if (target.id == null || target.id! <= 0) return false;
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => UserSpaceScreen(mid: target.id!),
          ),
        );
        return true;
    }
  }

  Future<void> _fetchResults({required bool reset}) async {
    final keyword = _submittedKeyword;
    if (keyword.isEmpty) return;

    final token = ++_requestToken;
    final targetPage = reset ? 1 : _page + 1;
    final scope = _scope;
    final order = _videoOrder;
    final duration = _videoDuration;

    if (reset) {
      setState(() {
        _clearResults();
        _loadState = const LoadState.loading();
      });
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      switch (scope) {
        case _SearchScope.video:
          final res = await BiliApiFeed.searchVideos(
            keyword: keyword,
            page: targetPage,
            order: order,
            duration: duration,
          );
          if (!mounted || token != _requestToken) return;
          setState(() {
            _videos.addAll(res.items);
            _page = res.page;
            _hasMore = res.hasMore;
            _loadingMore = false;
            _loadState = const LoadState.loaded();
          });
          break;
        case _SearchScope.user:
          final res = await BiliApiFeed.searchUsers(
            keyword: keyword,
            page: targetPage,
          );
          if (!mounted || token != _requestToken) return;
          setState(() {
            _users.addAll(res.items);
            _page = res.page;
            _hasMore = res.hasMore;
            _loadingMore = false;
            _loadState = const LoadState.loaded();
          });
          break;
        case _SearchScope.bangumi:
        case _SearchScope.film:
          final res = await BiliApiFeed.searchBangumi(
            keyword: keyword,
            isFilm: scope == _SearchScope.film,
            page: targetPage,
          );
          if (!mounted || token != _requestToken) return;
          setState(() {
            _bangumi.addAll(res.items);
            _page = res.page;
            _hasMore = res.hasMore;
            _loadingMore = false;
            _loadState = const LoadState.loaded();
          });
          break;
        case _SearchScope.live:
          final res = await BiliApiFeed.searchLive(
            keyword: keyword,
            page: targetPage,
          );
          if (!mounted || token != _requestToken) return;
          setState(() {
            _lives.addAll(res.items);
            _page = res.page;
            _hasMore = res.hasMore;
            _loadingMore = false;
            _loadState = const LoadState.loaded();
          });
          break;
      }
    } catch (e) {
      if (!mounted || token != _requestToken) return;
      if (reset) {
        setState(() {
          _loadingMore = false;
          _loadState = LoadState.failed(e.toString());
        });
      } else {
        setState(() => _loadingMore = false);
        TerebiToast.show(context, '加载更多失败：$e');
      }
    }
  }

  void _loadNextPage() => _fetchResults(reset: false);

  void _selectScope(_SearchScope scope) {
    if (_scope == scope) return;
    setState(() => _scope = scope);
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
    _fetchResults(reset: true);
  }

  void _selectVideoOrder(String order) {
    if (_videoOrder == order) return;
    setState(() => _videoOrder = order);
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
    _fetchResults(reset: true);
  }

  void _selectVideoDuration(int duration) {
    if (_videoDuration == duration) return;
    setState(() => _videoDuration = duration);
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
    _fetchResults(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.paddingOf(context).top;
    final hPad = AppMetrics.horizontalPadding(context);

    return GlassScaffold(
      background: AppMetrics.buildBackground(context),
      edgeFade: true,
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, topPad + 8, hPad, 8),
            child: Row(
              children: [
                GlassIconButton(
                  icon: const Icon(CupertinoIcons.chevron_back),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GlassSearchBar(
                    controller: _controller,
                    focusNode: _focusNode,
                    placeholder: _defaultPlaceholder,
                    autofocus: true,
                    showsCancelButton: _controller.text.isNotEmpty || _hasSubmitted,
                    onChanged: _onQueryChanged,
                    onSubmitted: _submitKeyword,
                    onCancel: _resetToDiscovery,
                  ),
                ),
              ],
            ),
          ),
          if (_resolvingLink)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 6),
              child: Row(
                children: [
                  const CupertinoActivityIndicator(radius: 8),
                  const SizedBox(width: 8),
                  Text(
                    '正在解析链接…',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _showSuggestions
                ? _buildSuggestionsList(context, hPad)
                : (_hasSubmitted
                    ? _buildResultsView(context, hPad)
                    : _buildDiscoveryView(context, hPad)),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionsList(BuildContext context, double hPad) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final query = _controller.text.trim();
    final directTarget = BiliLinkParser.parse(query);
    final bottomPad = MediaQuery.paddingOf(context).bottom + 24;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, bottomPad),
      children: [
        if (directTarget != null)
          _SuggestionRow(
            icon: CupertinoIcons.arrow_up_right_square,
            label: '直接打开：${_describeLinkTarget(directTarget)}',
            accent: true,
            onTap: () => _submitKeyword(query),
          ),
        _SuggestionRow(
          icon: CupertinoIcons.search,
          label: '搜索 “$query”',
          onTap: () => _submitKeyword(query),
        ),
        if (_suggestions.isNotEmpty)
          Divider(
            height: 16,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
          ),
        for (final item in _suggestions)
          _SuggestionRow(
            icon: CupertinoIcons.search,
            label: item,
            onTap: () => _submitKeyword(item),
          ),
      ],
    );
  }

  String _describeLinkTarget(BiliLinkTarget target) {
    switch (target.kind) {
      case BiliLinkKind.video:
        return target.bvid ?? '视频';
      case BiliLinkKind.videoPage:
        return '${target.bvid ?? '视频'} P${target.page ?? 1}';
      case BiliLinkKind.bangumiEpisode:
        return '番剧剧集 ep${target.id}';
      case BiliLinkKind.bangumiSeason:
        return '番剧 ss${target.id}';
      case BiliLinkKind.liveRoom:
        return '直播间 ${target.id}';
      case BiliLinkKind.user:
        return '用户空间 UID ${target.id}';
    }
  }

  Widget _buildDiscoveryView(BuildContext context, double hPad) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 28;
    final accent = Theme.of(context).colorScheme.primary;
    final chipBg = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(hPad, 8, hPad, bottomPad),
      children: [
        if (_recent.isNotEmpty) ...[
          Row(
            children: [
              Text(
                '最近搜索',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF111114),
                ),
              ),
              const Spacer(),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _confirmClearRecent,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.trash,
                        size: 13.5,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '清空',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final term in _recent)
                GestureDetector(
                  onTap: () => _submitKeyword(term),
                  onLongPress: () => _removeRecent(term),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: chipBg,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(
                            term,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.white.withValues(alpha: 0.88) : Colors.black87,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _removeRecent(term),
                          child: Icon(
                            CupertinoIcons.xmark,
                            size: 11,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
        ],
        Row(
          children: [
            Icon(CupertinoIcons.flame_fill, size: 17, color: accent),
            const SizedBox(width: 6),
            Text(
              '热搜榜',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF111114),
              ),
            ),
            const Spacer(),
            if (_loadingHot) const CupertinoActivityIndicator(radius: 8),
          ],
        ),
        const SizedBox(height: 10),
        if (!_loadingHot && _hotItems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              '暂无热搜数据',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
            ),
          )
        else
          GlassContainer.card(
            surfaceStyle: GlassSurfaceStyle.solid,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                for (var i = 0; i < _hotItems.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 44,
                      endIndent: 14,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.05),
                    ),
                  InkWell(
                    onTap: () => _submitKeyword(_hotItems[i].keyword),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 24,
                            child: Text(
                              '${i + 1}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [FontFeature.tabularFigures()],
                                color: i < 3
                                    ? const Color(0xFFFF4D8D)
                                    : (isDark ? Colors.white54 : Colors.black45),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _hotItems[i].showName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF111114),
                              ),
                            ),
                          ),
                          if (_hotItems[i].iconUrl != null) ...[
                            const SizedBox(width: 8),
                            Image.network(
                              _hotItems[i].iconUrl!,
                              height: 14,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            ),
          ),
      ],
    );
  }

  Widget _buildResultsView(BuildContext context, double hPad) {
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, 2, hPad, 8),
          child: GlassSegmentedControl(
            segments: [
              for (final scope in _SearchScope.values)
                GlassSegment(label: scope.label),
            ],
            selectedIndex: _scope.index,
            onSegmentSelected: (index) =>
                _selectScope(_SearchScope.values[index]),
          ),
        ),
        if (_scope == _SearchScope.video) _buildVideoFilters(context, hPad),
        Expanded(child: _buildResultsBody(context, hPad)),
      ],
    );
  }

  Widget _buildVideoFilters(BuildContext context, double hPad) {
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: hPad),
        children: [
          for (final opt in _videoSortOptions) ...[
            _FilterChipPill(
              label: opt.label,
              selected: _videoOrder == opt.value,
              onTap: () => _selectVideoOrder(opt.value),
            ),
            const SizedBox(width: 6),
          ],
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
            color: Theme.of(context).dividerColor,
          ),
          for (final opt in _durationOptions) ...[
            _FilterChipPill(
              label: opt.label,
              selected: _videoDuration == opt.value,
              onTap: () => _selectVideoDuration(opt.value),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  Widget _buildResultsBody(BuildContext context, double hPad) {
    if (_loadState.isLoading) {
      return const Center(child: CupertinoActivityIndicator(radius: 13));
    }
    if (_loadState.isFailed) {
      return ErrorStateView(
        message: _loadState.errorMessage ?? '搜索失败，请稍后重试',
        onRetry: () => _fetchResults(reset: true),
      );
    }

    final bottomPad = MediaQuery.paddingOf(context).bottom + 28;
    switch (_scope) {
      case _SearchScope.video:
        final visible = _videos
            .where((v) => !BlocklistStore.shared.isHidden(v.ownerMid))
            .toList();
        if (visible.isEmpty) {
          return const EmptyStateView(
            icon: CupertinoIcons.search,
            title: '没有找到相关视频',
            description: '试试更换关键词或调整筛选条件',
          );
        }
        return ListView.builder(
          controller: _resultsScroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(hPad, 8, hPad, bottomPad),
          itemCount: visible.length + (_loadingMore || _hasMore ? 1 : 0),
          itemBuilder: (ctx, i) {
            if (i >= visible.length) return _buildFooter();
            final card = visible[i];
            return RowVideoCard(
              card: card,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PlayerScreen(card: card),
                ),
              ),
            );
          },
        );
      case _SearchScope.user:
        final visible = _users
            .where((u) => !BlocklistStore.shared.isHidden(u.mid))
            .toList();
        if (visible.isEmpty) {
          return const EmptyStateView(
            icon: CupertinoIcons.person_2,
            title: '没有找到相关UP主',
          );
        }
        return ListView.separated(
          controller: _resultsScroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(hPad, 8, hPad, bottomPad),
          itemCount: visible.length + (_loadingMore || _hasMore ? 1 : 0),
          separatorBuilder: (_, _) => Divider(
            height: 1,
            indent: 64,
            color: Theme.of(context).dividerColor,
          ),
          itemBuilder: (ctx, i) {
            if (i >= visible.length) return _buildFooter();
            final user = visible[i];
            return _UserSearchRow(
              user: user,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => UserSpaceScreen(mid: user.mid),
                ),
              ),
            );
          },
        );
      case _SearchScope.bangumi:
      case _SearchScope.film:
        if (_bangumi.isEmpty) {
          return EmptyStateView(
            icon: CupertinoIcons.film,
            title: _scope == _SearchScope.film ? '没有找到相关影视' : '没有找到相关番剧',
          );
        }
        final cols = AppMetrics.posterColumns(MediaQuery.sizeOf(context).width);
        return CustomScrollView(
          controller: _resultsScroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 8),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 14,
                  childAspectRatio: 0.62,
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) {
                    final item = _bangumi[i];
                    return _BangumiPosterCard(
                      item: item,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              BangumiDetailScreen(seasonId: item.seasonId),
                        ),
                      ),
                    );
                  },
                  childCount: _bangumi.length,
                ),
              ),
            ),
            if (_loadingMore || _hasMore)
              SliverToBoxAdapter(child: _buildFooter()),
            SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
          ],
        );
      case _SearchScope.live:
        final visible = _lives
            .where((r) => !BlocklistStore.shared.isHidden(r.uid))
            .toList();
        if (visible.isEmpty) {
          return const EmptyStateView(
            icon: CupertinoIcons.dot_radiowaves_left_right,
            title: '没有找到相关直播间',
          );
        }
        final cols = AppMetrics.videoColumns(MediaQuery.sizeOf(context).width);
        return CustomScrollView(
          controller: _resultsScroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 8),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 14,
                  childAspectRatio: 1.05,
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) {
                    final room = visible[i];
                    return _LiveSearchCard(
                      room: room,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LivePlayerScreen(
                            roomId: room.roomId,
                            title: room.title,
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: visible.length,
                ),
              ),
            ),
            if (_loadingMore || _hasMore)
              SliverToBoxAdapter(child: _buildFooter()),
            SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
          ],
        );
    }
  }

  Widget _buildFooter() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(child: CupertinoActivityIndicator(radius: 10)),
      );
    }
    return const SizedBox(height: 16);
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: accent
                  ? primary
                  : (isDark ? Colors.white54 : Colors.black45),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: accent ? FontWeight.w600 : FontWeight.w400,
                  color: accent
                      ? primary
                      : (isDark ? Colors.white : const Color(0xFF111114)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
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
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.05)),
            borderRadius: BorderRadius.circular(14),
            border: selected
                ? Border.all(color: accent.withValues(alpha: 0.55), width: 0.8)
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected
                  ? accent
                  : (isDark ? Colors.white70 : Colors.black87),
            ),
          ),
        ),
      ),
    );
  }
}

class _UserSearchRow extends StatelessWidget {
  const _UserSearchRow({required this.user, required this.onTap});

  final FollowingUser user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            BiliAvatar(url: user.face, size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.uname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF111114),
                    ),
                  ),
                  if (user.sign.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      user.sign,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              CupertinoIcons.chevron_forward,
              size: 16,
              color: isDark ? Colors.white30 : Colors.black26,
            ),
          ],
        ),
      ),
    );
  }
}

class _BangumiPosterCard extends StatelessWidget {
  const _BangumiPosterCard({required this.item, required this.onTap});

  final BangumiCard item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                BiliImage(
                  url: item.coverUrl,
                  fit: BoxFit.cover,
                  borderRadius: BorderRadius.circular(AppMetrics.mediaRadius),
                  cacheWidth: 480,
                ),
                if (item.score != null && item.score!.isNotEmpty)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: DurationBadge(text: '${item.score}分'),
                  ),
                if (item.badge.isNotEmpty)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF4D8D).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        item.badge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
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
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white : const Color(0xFF111114),
            ),
          ),
          if (item.indexShow.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              item.indexShow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LiveSearchCard extends StatelessWidget {
  const _LiveSearchCard({required this.room, required this.onTap});

  final LiveRoomCard room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metaColor = isDark ? Colors.white60 : Colors.black54;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VideoCover(
            coverUrl: room.coverUrl,
            isLive: true,
            trailingText: room.online > 0
                ? '${Formatters.count(room.online)}人气'
                : null,
          ),
          const SizedBox(height: 7),
          SizedBox(
            height: 35,
            child: Text(
              room.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.25,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : const Color(0xFF111114),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            room.areaName.isNotEmpty
                ? '${room.uname} · ${room.areaName}'
                : room.uname,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: metaColor),
          ),
        ],
      ),
    );
  }
}
