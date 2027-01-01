import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../components/feedback.dart';
import '../../components/login_sheet.dart';
import '../../core/models/social_models.dart';
import '../../core/network/bili_api_social.dart';
import '../../state/auth_store.dart';

Future<bool?> showDynamicPublishSheet(
  BuildContext context, {
  DynamicPost? repostTarget,
}) async {
  if (!AuthStore.shared.isLoggedIn) {
    final loggedIn = await showQrLoginSheet(context);
    if (loggedIn != true || !context.mounted) return false;
  }
  return GlassModalSheet.show<bool>(
    context: context,
    detents: const {GlassSheetDetent.fitted},
    surfaceStyle: GlassSurfaceStyle.solid,
    builder: (_) => _DynamicPublishBody(repostTarget: repostTarget),
  );
}

class _DynamicPublishBody extends StatefulWidget {
  const _DynamicPublishBody({this.repostTarget});

  final DynamicPost? repostTarget;

  @override
  State<_DynamicPublishBody> createState() => _DynamicPublishBodyState();
}

class _DynamicPublishBodyState extends State<_DynamicPublishBody> {
  final TextEditingController _controller = TextEditingController();
  bool _submitting = false;

  bool get _isRepost => widget.repostTarget != null;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final text = _controller.text.trim();
    if (!_isRepost && text.isEmpty) {
      TerebiToast.show(context, '请输入动态内容');
      return;
    }

    setState(() => _submitting = true);
    try {
      if (_isRepost) {
        await BiliApiSocial.repostDynamic(
          widget.repostTarget!.idStr,
          text: text,
        );
      } else {
        await BiliApiSocial.publishTextDynamic(text);
      }
      if (!mounted) return;
      TerebiToast.show(
        context,
        _isRepost ? '已转发' : '发布成功',
        icon: CupertinoIcons.checkmark_circle,
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      TerebiToast.show(context, '发送失败：$e');
    }
  }

  String _previewText(DynamicPost post) {
    if (post.text.trim().isNotEmpty) return post.text.trim();
    if (post.video != null && post.video!.title.isNotEmpty) {
      return '[视频] ${post.video!.title}';
    }
    if (post.articleTitle != null && post.articleTitle!.isNotEmpty) {
      return '[专栏] ${post.articleTitle!}';
    }
    if (post.pictures.isNotEmpty) {
      return '[图片动态]';
    }
    return '动态内容';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final viewInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final target = widget.repostTarget;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        (viewInset > 0 ? viewInset : bottomSafe) + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                _isRepost ? '转发动态' : '发布动态',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF111114),
                ),
              ),
              const Spacer(),
              Text(
                _isRepost ? '可留空直接转发' : '纯文字动态',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GlassTextField(
            controller: _controller,
            placeholder: _isRepost ? '说说你的看法…' : '分享此刻的想法…',
            minLines: 3,
            maxLines: 6,
            autofocus: true,
          ),
          if (target != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.045),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '@${target.authorName}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _previewText(target),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.38,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: GlassButton.custom(
                  shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
                  style: GlassButtonStyle.clear,
                  height: 44,
                  onTap: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassButton.custom(
                  shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
                  style: GlassButtonStyle.prominent,
                  height: 44,
                  onTap: _submit,
                  child: _submitting
                      ? const CupertinoActivityIndicator(radius: 9)
                      : Text(_isRepost ? '转发' : '发布'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
