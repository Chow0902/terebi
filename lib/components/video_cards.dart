import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../app/app_metrics.dart';
import '../app/app_motion.dart';
import '../core/models/video_models.dart';
import '../core/utils/formatters.dart';
import 'bili_image.dart';

class DurationBadge extends StatelessWidget {
  const DurationBadge({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class VideoCover extends StatelessWidget {
  const VideoCover({
    super.key,
    required this.coverUrl,
    this.duration,
    this.trailingText,
    this.rank,
    this.isLive = false,
    this.progressFraction,
    this.views,
    this.danmakus,
    this.showStatsOverlay = false,
    this.borderRadius = AppMetrics.mediaRadius,
  });

  final String? coverUrl;
  final int? duration;
  final String? trailingText;
  final int? rank;
  final bool isLive;
  final double? progressFraction;
  final int? views;
  final int? danmakus;
  final bool showStatsOverlay;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final badgeText = trailingText ??
        ((duration != null && duration! > 0)
            ? Formatters.duration(duration!)
            : null);
    final hasStats = showStatsOverlay && (views != null || danmakus != null);

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          BiliImage(
            url: coverUrl,
            fit: BoxFit.cover,
            borderRadius: BorderRadius.circular(borderRadius),
            cacheWidth: 640,
          ),
          if (rank != null && rank! > 0)
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: rank! <= 3
                      ? const Color(0xFFFF4D8D)
                      : Colors.black.withValues(alpha: 0.68),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$rank',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          if (isLive)
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF3B30).withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'LIVE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          if (hasStats)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(borderRadius),
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(7, 16, 7, 5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.72),
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              CupertinoIcons.play_fill,
                              size: 10.5,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 2.5),
                            Flexible(
                              child: Text(
                                Formatters.count(views ?? 0),
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                softWrap: false,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                  shadows: [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 3,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            const Icon(
                              CupertinoIcons.captions_bubble,
                              size: 10.5,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 2.5),
                            Flexible(
                              child: Text(
                                Formatters.count(danmakus ?? 0),
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                softWrap: false,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                  shadows: [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 3,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (badgeText != null && badgeText.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          badgeText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                            shadows: [
                              Shadow(
                                color: Colors.black54,
                                blurRadius: 3,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            )
          else if (badgeText != null && badgeText.isNotEmpty)
            Positioned(
              right: 6,
              bottom: 6,
              child: DurationBadge(text: badgeText),
            ),
          if (progressFraction != null && progressFraction! > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(borderRadius),
                ),
                child: LinearProgressIndicator(
                  value: progressFraction!.clamp(0.0, 1.0),
                  minHeight: 3,
                  backgroundColor: Colors.black38,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class GridVideoCard extends StatelessWidget {
  const GridVideoCard({
    super.key,
    required this.card,
    required this.onTap,
    this.onMenuTap,
    this.rank,
  });

  final VideoCard card;
  final VoidCallback onTap;
  final VoidCallback? onMenuTap;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metaColor = isDark ? Colors.white60 : Colors.black54;

    return TerebiPressable(
      scale: 0.97,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VideoCover(
            coverUrl: card.coverUrl,
            duration: card.duration,
            rank: rank,
            views: card.views,
            danmakus: card.danmakus,
            showStatsOverlay: true,
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: Text(
              card.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.28,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : const Color(0xFF111114),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  card.ownerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: metaColor),
                ),
              ),
              if (onMenuTap != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onMenuTap,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
                    child: Icon(
                      CupertinoIcons.ellipsis,
                      size: 16,
                      color: metaColor,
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

class RowVideoCard extends StatelessWidget {
  const RowVideoCard({
    super.key,
    required this.card,
    required this.onTap,
    this.onMenuTap,
    this.rank,
    this.subtitle,
  });

  final VideoCard card;
  final VoidCallback onTap;
  final VoidCallback? onMenuTap;
  final int? rank;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metaColor = isDark ? Colors.white60 : Colors.black54;

    return TerebiPressable(
      scale: 0.98,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 148,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.08),
                    width: AppMetrics.hairline,
                  ),
                ),
                child: VideoCover(
                  coverUrl: card.coverUrl,
                  duration: card.duration,
                  rank: rank,
                  borderRadius: 10,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 83,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.28,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white : const Color(0xFF111114),
                      ),
                    ),
                    const Spacer(),
                    if ((subtitle ?? card.ownerName).isNotEmpty)
                      Text(
                        subtitle ?? card.ownerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: metaColor),
                      ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(CupertinoIcons.play_fill,
                            size: 11, color: metaColor),
                        const SizedBox(width: 3),
                        Text(
                          Formatters.count(card.views),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: metaColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (card.danmakus > 0) ...[
                          const SizedBox(width: 10),
                          Icon(CupertinoIcons.captions_bubble,
                              size: 11.5, color: metaColor),
                          const SizedBox(width: 3),
                          Text(
                            Formatters.count(card.danmakus),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: metaColor,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                        const Spacer(),
                        if (onMenuTap != null)
                          GestureDetector(
                            onTap: onMenuTap,
                            child: Icon(CupertinoIcons.ellipsis,
                                size: 16, color: metaColor),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SkeletonVideoGrid extends StatelessWidget {
  const SkeletonVideoGrid({super.key, this.itemCount = 8});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final boxColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.07);
    final cols = AppMetrics.videoColumns(MediaQuery.sizeOf(context).width);
    final pad = AppMetrics.horizontalPadding(context);

    return GridView.builder(
      padding: EdgeInsets.fromLTRB(
        pad,
        MediaQuery.paddingOf(context).top + 68,
        pad,
        120,
      ),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: 14,
        crossAxisSpacing: 12,
        childAspectRatio: 1.06,
      ),
      itemCount: itemCount,
      itemBuilder: (ctx, i) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: boxColor,
                borderRadius: BorderRadius.circular(AppMetrics.mediaRadius),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 12,
            width: double.infinity,
            decoration: BoxDecoration(
              color: boxColor,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            height: 10,
            width: 100,
            decoration: BoxDecoration(
              color: boxColor,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showVideoActionMenu(
  BuildContext context, {
  required VideoCard card,
  required List<GlassConfirmationDialogAction> extraActions,
}) {
  return showGlassConfirmationDialog<void>(
    context: context,
    title: card.title,
    message: card.ownerName.isNotEmpty ? 'UP主：${card.ownerName}' : null,
    actions: extraActions,
  );
}
