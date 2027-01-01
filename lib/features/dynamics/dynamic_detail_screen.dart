import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../app/app_metrics.dart';
import '../../core/models/social_models.dart';
import '../../core/network/bili_api_social.dart';
import '../player/comment_section.dart';
import 'dynamics_screen.dart';

class DynamicDetailScreen extends StatefulWidget {
  const DynamicDetailScreen({super.key, required this.post});

  final DynamicPost post;

  @override
  State<DynamicDetailScreen> createState() => _DynamicDetailScreenState();
}

class _DynamicDetailScreenState extends State<DynamicDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  late DynamicPost _post;

  @override
  void initState() {
    super.initState();
    _post = widget.post;
    _refreshDetail();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _refreshDetail() async {
    try {
      final fresh = await BiliApiSocial.dynamicDetail(_post.idStr);
      if (!mounted) return;
      setState(() => _post = fresh);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.paddingOf(context).top + 64;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 36;
    final hPad = AppMetrics.horizontalPadding(context);
    final commentOid = int.tryParse(_post.commentIdStr ?? '') ?? 0;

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
        title: const Text('动态详情'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        scrollController: _scrollController,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SingleChildScrollView(
        controller: _scrollController,
        padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, bottomPad),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppMetrics.readableContentWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DynamicPostCard(
                  post: _post,
                  isDetail: true,
                  onDeleted: () => Navigator.of(context).pop(true),
                  onReposted: _refreshDetail,
                ),
                if (commentOid > 0) ...[
                  const SizedBox(height: 18),
                  CommentSection(
                    oid: commentOid,
                    type: _post.commentType,
                    shrinkWrap: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
