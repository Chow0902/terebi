import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../app/app_metrics.dart';
import '../../components/bili_image.dart';
import '../../components/feedback.dart';
import '../../core/models/social_models.dart';
import '../../core/network/bili_api_social.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/load_state.dart';
import 'dynamics_screen.dart';

class ArticleReaderScreen extends StatefulWidget {
  const ArticleReaderScreen({
    super.key,
    this.opusId,
    this.articleId,
    this.title = '专栏',
  });

  final String? opusId;
  final String? articleId;
  final String title;

  @override
  State<ArticleReaderScreen> createState() => _ArticleReaderScreenState();
}

class _ArticleReaderScreenState extends State<ArticleReaderScreen> {
  final ScrollController _scrollController = ScrollController();
  ArticleDocument? _doc;
  LoadState _loadState = const LoadState.loading();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadState = const LoadState.loading());
    final opus = widget.opusId?.trim() ?? '';
    final cvid = widget.articleId?.trim() ?? '';

    try {
      ArticleDocument doc;
      if (opus.isNotEmpty) {
        try {
          doc = await BiliApiSocial.opusDetail(opus);
        } catch (e) {
          if (cvid.isNotEmpty) {
            doc = await BiliApiSocial.articleDetail(cvid);
          } else {
            rethrow;
          }
        }
      } else if (cvid.isNotEmpty) {
        doc = await BiliApiSocial.articleDetail(cvid);
      } else {
        throw Exception('缺少专栏标识');
      }

      if (!mounted) return;
      setState(() {
        _doc = doc;
        _loadState = const LoadState.loaded();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadState = LoadState.failed(e.toString()));
    }
  }

  void _openImage(String url) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.94),
        pageBuilder: (_, _, _) => DynamicImageViewer(urls: [url]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final doc = _doc;
    final appTitle = (doc != null && doc.title.trim().isNotEmpty)
        ? doc.title
        : widget.title;

    return GlassScaffold(
      background: AppMetrics.buildBackground(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        title: Text(
          appTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: _scrollController,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loadState.isLoading) {
      return const Center(child: CupertinoActivityIndicator(radius: 13));
    }
    if (_loadState.isFailed || _doc == null) {
      return ErrorStateView(
        message: _loadState.errorMessage ?? '专栏加载失败',
        onRetry: _load,
      );
    }

    final doc = _doc!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 44;
    final hPad = AppMetrics.horizontalPadding(context);
    final metaColor = isDark ? Colors.white60 : Colors.black54;

    final cover = doc.coverUrl;
    final showTopCover = cover != null &&
        cover.isNotEmpty &&
        !(doc.blocks.isNotEmpty &&
            doc.blocks.first.kind == ArticleBlockKind.image &&
            doc.blocks.first.imageUrl == cover);

    return SingleChildScrollView(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, bottomPad),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppMetrics.readableContentWidth,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showTopCover) ...[
                GestureDetector(
                  onTap: () => _openImage(cover),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: BiliImage(
                      url: cover,
                      fit: BoxFit.cover,
                      borderRadius: BorderRadius.circular(14),
                      cacheWidth: 960,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
              ],
              if (doc.title.trim().isNotEmpty) ...[
                SelectableText(
                  doc.title.trim(),
                  style: TextStyle(
                    fontSize: 22,
                    height: 1.32,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF111114),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (doc.authorName.isNotEmpty ||
                  doc.likeCount > 0 ||
                  doc.replyCount > 0) ...[
                Row(
                  children: [
                    if (doc.authorName.isNotEmpty) ...[
                      Icon(CupertinoIcons.person_fill,
                          size: 13.5, color: metaColor),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          doc.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: metaColor,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (doc.likeCount > 0) ...[
                      Icon(CupertinoIcons.heart, size: 13.5, color: metaColor),
                      const SizedBox(width: 4),
                      Text(
                        Formatters.count(doc.likeCount),
                        style: TextStyle(fontSize: 12.5, color: metaColor),
                      ),
                    ],
                    if (doc.replyCount > 0) ...[
                      const SizedBox(width: 12),
                      Icon(CupertinoIcons.chat_bubble,
                          size: 13.5, color: metaColor),
                      const SizedBox(width: 4),
                      Text(
                        Formatters.count(doc.replyCount),
                        style: TextStyle(fontSize: 12.5, color: metaColor),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: Theme.of(context).dividerColor),
                const SizedBox(height: 16),
              ],
              if (doc.blocks.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: EmptyStateView(
                    icon: CupertinoIcons.doc_text,
                    title: '暂无正文内容',
                  ),
                )
              else
                for (final block in doc.blocks) _buildBlock(context, block),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBlock(BuildContext context, ArticleBlock block) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;

    switch (block.kind) {
      case ArticleBlockKind.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: SelectableText(
            block.text,
            style: TextStyle(
              fontSize: 19,
              height: 1.38,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF111114),
            ),
          ),
        );
      case ArticleBlockKind.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SelectableText(
            block.text,
            style: TextStyle(
              fontSize: 15.5,
              height: 1.72,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.92)
                  : const Color(0xFF1D1D22),
            ),
          ),
        );
      case ArticleBlockKind.quote:
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.04),
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(10),
            ),
            border: Border(
              left: BorderSide(color: accent, width: 3.5),
            ),
          ),
          child: SelectableText(
            block.text,
            style: TextStyle(
              fontSize: 14.5,
              height: 1.62,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        );
      case ArticleBlockKind.code:
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF141418)
                : const Color(0xFFF2F3F7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.07),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SelectableText(
              block.text,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.55,
                color: isDark
                    ? const Color(0xFFE6E6EC)
                    : const Color(0xFF23232A),
              ),
            ),
          ),
        );
      case ArticleBlockKind.image:
        final url = block.imageUrl;
        if (url == null || url.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: GestureDetector(
            onTap: () => _openImage(url),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: BiliImage(
                url: url,
                width: double.infinity,
                fit: BoxFit.fitWidth,
                cacheWidth: 960,
              ),
            ),
          ),
        );
      case ArticleBlockKind.divider:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Divider(
            height: 1,
            color: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.1),
          ),
        );
    }
  }
}
