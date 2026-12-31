import 'package:flutter/material.dart';
import '../core/network/bili_http.dart';

class BiliImage extends StatelessWidget {
  const BiliImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.cacheWidth,
    this.isCircle = false,
  });

  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final int? cacheWidth;
  final bool isCircle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final placeholder = Container(
      width: width,
      height: height,
      color: isDark
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.black.withValues(alpha: 0.05),
      alignment: Alignment.center,
      child: Icon(
        Icons.image_outlined,
        size: 20,
        color: isDark ? Colors.white24 : Colors.black26,
      ),
    );

    final resolved = url?.trim();
    Widget child;
    if (resolved == null || resolved.isEmpty || !resolved.startsWith('http')) {
      child = placeholder;
    } else {
      child = Image.network(
        resolved,
        width: width,
        height: height,
        fit: fit,
        headers: BiliHeaders.imageHeaders,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        frameBuilder: (ctx, img, frame, wasSync) {
          if (wasSync) return img;
          return AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: img,
          );
        },
        errorBuilder: (ctx, err, stack) => placeholder,
      );
    }

    if (isCircle) {
      return ClipOval(
        child: SizedBox(width: width, height: height, child: child),
      );
    }
    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: child);
    }
    return child;
  }
}

class BiliAvatar extends StatelessWidget {
  const BiliAvatar({
    super.key,
    required this.url,
    this.size = 36,
    this.borderColor,
    this.borderWidth = 0,
  });

  final String? url;
  final double size;
  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final avatar = BiliImage(
      url: url,
      width: size,
      height: size,
      isCircle: true,
      cacheWidth: (size * 2.5).round().clamp(64, 320),
    );
    if (borderWidth <= 0 || borderColor == null) return avatar;
    return Container(
      padding: EdgeInsets.all(borderWidth),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: borderColor!, width: borderWidth),
      ),
      child: avatar,
    );
  }
}
