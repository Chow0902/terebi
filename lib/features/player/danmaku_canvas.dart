import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../core/models/media_models.dart';
import '../../core/storage/settings_store.dart';

class DanmakuCanvas extends StatefulWidget {
  const DanmakuCanvas({
    super.key,
    required this.items,
    required this.positionSec,
    required this.isPlaying,
    required this.playbackRate,
    this.compact = false,
    this.hasSubtitle = false,
  });

  final List<DanmakuItem> items;
  final double positionSec;
  final bool isPlaying;
  final double playbackRate;
  final bool compact;
  final bool hasSubtitle;

  @override
  State<DanmakuCanvas> createState() => _DanmakuCanvasState();
}

class _DanmakuCanvasState extends State<DanmakuCanvas>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final ValueNotifier<double> _clockNotifier;
  final _DanmakuPlanner _planner = _DanmakuPlanner();

  double _clockSec = 0;
  Duration? _lastTickElapsed;

  int _cachedItemsLength = -1;
  int _cachedFirstId = 0;
  int _cachedLastId = 0;
  int _cachedLastProgressMs = -1;
  String _cachedFilterKey = '';
  List<_MergedDanmaku> _mergedItems = const [];
  int _mergedVersion = 0;

  @override
  void initState() {
    super.initState();
    _clockSec = widget.positionSec;
    _clockNotifier = ValueNotifier<double>(_clockSec);
    _ticker = createTicker(_onTick);
    SettingsStore.shared.addListener(_onSettingsChanged);
    _rebuildFilteredIfNeeded(SettingsStore.shared);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant DanmakuCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.positionSec != oldWidget.positionSec) {
      final diff = widget.positionSec - _clockSec;
      if (!widget.isPlaying || diff.abs() > 0.55 || diff < -0.15) {
        _clockSec = widget.positionSec;
        _clockNotifier.value = _clockSec;
      } else if (diff.abs() > 0.08) {
        _clockSec += diff * 0.4;
        _clockNotifier.value = _clockSec;
      }
    }
    _rebuildFilteredIfNeeded(SettingsStore.shared);
    if (widget.isPlaying != oldWidget.isPlaying ||
        widget.playbackRate != oldWidget.playbackRate) {
      _syncTicker();
    }
  }

  @override
  void dispose() {
    SettingsStore.shared.removeListener(_onSettingsChanged);
    _ticker.dispose();
    _clockNotifier.dispose();
    _planner.dispose();
    super.dispose();
  }

  void _onSettingsChanged() {
    _rebuildFilteredIfNeeded(SettingsStore.shared);
    _syncTicker();
  }

  void _syncTicker() {
    final shouldRun = widget.isPlaying && SettingsStore.shared.danmakuEnabled;
    if (shouldRun && !_ticker.isActive) {
      _lastTickElapsed = null;
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
      _lastTickElapsed = null;
    }
  }

  void _onTick(Duration elapsed) {
    final prev = _lastTickElapsed;
    _lastTickElapsed = elapsed;
    if (prev == null) return;
    final dt = ((elapsed - prev).inMicroseconds / 1e6).clamp(0.0, 0.1);
    if (!widget.isPlaying) return;
    final rate = widget.playbackRate.clamp(0.25, 4.0);
    _clockSec += dt * rate;
    _clockNotifier.value = _clockSec;
  }

  String _computeFilterKey(SettingsStore s) {
    return '${s.danmakuShowScroll}|${s.danmakuShowTop}|${s.danmakuShowBottom}|'
        '${s.danmakuMergeDuplicates}|${s.danmakuMinWeight}|'
        '${s.danmakuBlockWords.join('\x00')}';
  }

  void _rebuildFilteredIfNeeded(SettingsStore s) {
    final items = widget.items;
    final len = items.length;
    final firstId = len > 0 ? items.first.id : 0;
    final lastId = len > 0 ? items.last.id : 0;
    final lastProgress = len > 0 ? items.last.progressMs : -1;
    final filterKey = _computeFilterKey(s);

    if (len == _cachedItemsLength &&
        firstId == _cachedFirstId &&
        lastId == _cachedLastId &&
        lastProgress == _cachedLastProgressMs &&
        filterKey == _cachedFilterKey) {
      return;
    }

    _cachedItemsLength = len;
    _cachedFirstId = firstId;
    _cachedLastId = lastId;
    _cachedLastProgressMs = lastProgress;
    _cachedFilterKey = filterKey;

    if (len == 0) {
      _mergedItems = const [];
      _mergedVersion++;
      return;
    }

    final lowerBlockWords = s.danmakuBlockWords
        .map((w) => w.trim().toLowerCase())
        .where((w) => w.isNotEmpty)
        .toList(growable: false);

    final filtered = <DanmakuItem>[];
    for (final item in items) {
      if (item.isSelf) {
        filtered.add(item);
        continue;
      }
      final mode = item.mode;
      if (mode == 4) {
        if (!s.danmakuShowBottom) continue;
      } else if (mode == 5) {
        if (!s.danmakuShowTop) continue;
      } else if (mode == 1 || mode == 2 || mode == 3 || mode == 6) {
        if (!s.danmakuShowScroll) continue;
      } else {
        continue;
      }
      if (s.danmakuMinWeight > 0 && item.weight < s.danmakuMinWeight) {
        continue;
      }
      if (lowerBlockWords.isNotEmpty) {
        final lower = item.content.toLowerCase();
        var blocked = false;
        for (final w in lowerBlockWords) {
          if (lower.contains(w)) {
            blocked = true;
            break;
          }
        }
        if (blocked) continue;
      }
      filtered.add(item);
    }

    filtered.sort((a, b) => a.progressMs.compareTo(b.progressMs));

    if (!s.danmakuMergeDuplicates) {
      _mergedItems = filtered
          .map((e) => _MergedDanmaku(item: e, count: 1))
          .toList(growable: false);
    } else {
      final merged = <_MergedDanmaku>[];
      final lastByKey = <String, int>{};
      for (final item in filtered) {
        if (item.isSelf) {
          merged.add(_MergedDanmaku(item: item, count: 1));
          continue;
        }
        final bucket = _modeBucket(item.mode);
        final key = '$bucket|${item.content.trim()}';
        final prevIdx = lastByKey[key];
        if (prevIdx != null) {
          final prev = merged[prevIdx];
          if ((item.progressMs - prev.item.progressMs) <= 8000) {
            prev.count++;
            continue;
          }
        }
        lastByKey[key] = merged.length;
        merged.add(_MergedDanmaku(item: item, count: 1));
      }
      _mergedItems = merged;
    }
    _mergedVersion++;
  }

  static int _modeBucket(int mode) {
    if (mode == 4) return 4;
    if (mode == 5) return 5;
    if (mode == 6) return 6;
    return 1;
  }

  String _computeVisualKey(SettingsStore s) {
    return '${s.danmakuEnabled}|${s.danmakuOpacity.toStringAsFixed(2)}|'
        '${s.danmakuFontScale.toStringAsFixed(2)}|${s.danmakuSpeed.toStringAsFixed(2)}|'
        '${s.danmakuArea.toStringAsFixed(2)}|${s.danmakuStrokeStyle}|'
        '${s.danmakuFontWeight}|${s.danmakuLineSpacing}|'
        '${s.danmakuShowColor}|${s.danmakuPreventSubtitleOverlap}|'
        '${s.danmakuPreventOverlap}|${s.danmakuFollowPlaybackRate}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SettingsStore.shared,
      builder: (context, _) {
        final settings = SettingsStore.shared;
        if (!settings.danmakuEnabled) {
          return const SizedBox.shrink();
        }
        _rebuildFilteredIfNeeded(settings);
        return IgnorePointer(
          child: RepaintBoundary(
            child: ClipRect(
              child: CustomPaint(
                size: Size.infinite,
                painter: _DanmakuPainter(
                  clock: _clockNotifier,
                  planner: _planner,
                  items: _mergedItems,
                  itemsVersion: _mergedVersion,
                  settings: settings,
                  visualKey: _computeVisualKey(settings),
                  playbackRate: widget.playbackRate.clamp(0.25, 4.0),
                  compact: widget.compact,
                  hasSubtitle: widget.hasSubtitle,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MergedDanmaku {
  _MergedDanmaku({required this.item, required this.count});

  final DanmakuItem item;
  int count;

  double get startSec => item.progressMs / 1000.0;
  String get displayText =>
      count > 1 ? '${item.content} ×$count' : item.content;
}

class _PlacedDanmaku {
  _PlacedDanmaku({
    required this.source,
    required this.modeBucket,
    required this.lane,
    required this.startSec,
    required this.durationSec,
    required this.width,
    required this.height,
    required this.fillPainter,
    required this.strokePainter,
  });

  final _MergedDanmaku source;
  final int modeBucket;
  final int lane;
  final double startSec;
  final double durationSec;
  final double width;
  final double height;
  final TextPainter fillPainter;
  final TextPainter? strokePainter;

  double get endSec => startSec + durationSec;

  void dispose() {
    fillPainter.dispose();
    strokePainter?.dispose();
  }
}

class _DanmakuPlanner {
  String _configKey = '';
  double _planStartSec = 0;
  double _lastPlannedSec = -9999;
  int _planCursor = 0;

  final List<_PlacedDanmaku> _active = [];
  final Map<int, _PlacedDanmaku> _rtlLanes = {};
  final Map<int, _PlacedDanmaku> _ltrLanes = {};
  final Map<int, _PlacedDanmaku> _topLanes = {};
  final Map<int, _PlacedDanmaku> _bottomLanes = {};

  final Map<String, double> _widthCache = {};

  void dispose() {
    _clearActive();
    _widthCache.clear();
  }

  void _clearActive() {
    for (final e in _active) {
      e.dispose();
    }
    _active.clear();
    _rtlLanes.clear();
    _ltrLanes.clear();
    _topLanes.clear();
    _bottomLanes.clear();
  }

  static FontWeight _resolveWeight(String raw) {
    switch (raw) {
      case 'regular':
        return FontWeight.w400;
      case 'medium':
        return FontWeight.w500;
      case 'bold':
        return FontWeight.w700;
      case 'semibold':
      default:
        return FontWeight.w600;
    }
  }

  static int _modeBucket(int mode) {
    if (mode == 4) return 4;
    if (mode == 5) return 5;
    if (mode == 6) return 6;
    return 1;
  }

  List<_PlacedDanmaku> updateAndGetVisible({
    required Size size,
    required double timeSec,
    required List<_MergedDanmaku> items,
    required int itemsVersion,
    required SettingsStore settings,
    required double playbackRate,
    required bool compact,
    required bool hasSubtitle,
  }) {
    if (items.isEmpty || size.width <= 16 || size.height <= 16) {
      if (_active.isNotEmpty) _clearActive();
      return const [];
    }

    final opacity = settings.danmakuOpacity.clamp(0.1, 1.0);
    final baseFontSize = (compact ? 13.5 : 18.0) * settings.danmakuFontScale;
    final lineHeight = baseFontSize + settings.danmakuLineExtraSpacing;
    final topPad = compact ? 4.0 : 10.0;
    final bottomReserve = compact
        ? ((settings.danmakuPreventSubtitleOverlap && hasSubtitle) ? 40.0 : 6.0)
        : ((settings.danmakuPreventSubtitleOverlap && hasSubtitle)
            ? 68.0
            : 48.0);
    final availableH = math.max(lineHeight, size.height - topPad - bottomReserve);
    final areaH = availableH * settings.danmakuArea.clamp(0.25, 1.0);
    final maxLanes = math.max(1, (areaH / lineHeight).floor());
    final maxFixedTopLanes = compact
        ? math.max(1, math.min(2, maxLanes))
        : math.max(1, math.min(4, (maxLanes * 0.45).ceil()));
    final maxFixedBottomLanes = compact
        ? math.max(1, math.min(2, maxLanes))
        : math.max(1, math.min(3, (maxLanes * 0.35).ceil()));
    final speedFactor = settings.danmakuSpeed.clamp(0.5, 2.0);
    final rateMultiplier =
        settings.danmakuFollowPlaybackRate ? 1.0 : playbackRate.clamp(0.25, 4.0);
    final baseScrollSec = ((compact ? 6.5 : 8.5) / speedFactor) * rateMultiplier;
    final baseFixedSec = (compact ? 3.5 : 4.2) * rateMultiplier;
    final maxLifetimeSec = math.max(baseScrollSec * 1.4, baseFixedSec) + 1.0;

    final configKey =
        '$itemsVersion|${size.width.round()}x${size.height.round()}|'
        '$compact|$hasSubtitle|${baseFontSize.toStringAsFixed(1)}|'
        '${settings.danmakuLineSpacing}|${settings.danmakuArea.toStringAsFixed(2)}|'
        '${speedFactor.toStringAsFixed(2)}|${rateMultiplier.toStringAsFixed(2)}|'
        '${settings.danmakuPreventOverlap}|${settings.danmakuPreventSubtitleOverlap}|'
        '${settings.danmakuStrokeStyle}|${settings.danmakuFontWeight}|'
        '${settings.danmakuShowColor}|${opacity.toStringAsFixed(2)}';

    final needReset = configKey != _configKey ||
        timeSec < _planStartSec - 0.5 ||
        timeSec < _lastPlannedSec - 0.25 ||
        timeSec > _lastPlannedSec + 25.0;

    if (needReset) {
      if (configKey != _configKey) {
        _widthCache.clear();
      }
      _clearActive();
      _configKey = configKey;
      _planStartSec = timeSec - maxLifetimeSec;
      _planCursor = _lowerBound(items, _planStartSec * 1000.0);
    }

    _lastPlannedSec = timeSec;
    final weight = _resolveWeight(settings.danmakuFontWeight);
    final gap = compact ? 14.0 : 22.0;

    while (_planCursor < items.length) {
      final merged = items[_planCursor];
      final startSec = merged.startSec;
      if (startSec > timeSec) break;
      _planCursor++;

      final text = merged.displayText;
      final item = merged.item;
      final fontSize = _itemFontSize(baseFontSize, item.fontSize);
      final bucket = _modeBucket(item.mode);
      final width = _estimateWidth(text, fontSize, weight);
      final durationSec = (bucket == 4 || bucket == 5)
          ? baseFixedSec
          : baseScrollSec * (1.0 + (width / math.max(size.width, 200.0)) * 0.12);

      // Skip items that have already exited before current timeSec.
      if (startSec + durationSec < timeSec) continue;

      final laneLimit = bucket == 4
          ? maxFixedBottomLanes
          : (bucket == 5 ? maxFixedTopLanes : maxLanes);
      final lane = _assignLane(
        bucket: bucket,
        startSec: startSec,
        durationSec: durationSec,
        textWidth: width,
        screenWidth: size.width,
        gap: gap,
        maxLanes: laneLimit,
        preventOverlap: settings.danmakuPreventOverlap,
        forceShow: item.isSelf,
      );
      if (lane < 0) continue;

      final painters = _buildPainters(
        text: text,
        fontSize: fontSize,
        weight: weight,
        rawColor: item.color,
        isSelf: item.isSelf,
        settings: settings,
        opacity: opacity,
        compact: compact,
      );
      final placed = _PlacedDanmaku(
        source: merged,
        modeBucket: bucket,
        lane: lane,
        startSec: startSec,
        durationSec: durationSec,
        width: painters.$1.width,
        height: painters.$1.height,
        fillPainter: painters.$1,
        strokePainter: painters.$2,
      );
      _active.add(placed);
      _laneMapFor(bucket)[lane] = placed;
    }

    // Prune expired items and dispose their TextPainters.
    var writeIdx = 0;
    for (var i = 0; i < _active.length; i++) {
      final entry = _active[i];
      if (entry.endSec < timeSec) {
        final laneMap = _laneMapFor(entry.modeBucket);
        if (identical(laneMap[entry.lane], entry)) {
          laneMap.remove(entry.lane);
        }
        entry.dispose();
      } else {
        _active[writeIdx++] = entry;
      }
    }
    if (writeIdx < _active.length) {
      _active.length = writeIdx;
    }
    return _active;
  }

  Map<int, _PlacedDanmaku> _laneMapFor(int bucket) {
    switch (bucket) {
      case 4:
        return _bottomLanes;
      case 5:
        return _topLanes;
      case 6:
        return _ltrLanes;
      default:
        return _rtlLanes;
    }
  }

  int _assignLane({
    required int bucket,
    required double startSec,
    required double durationSec,
    required double textWidth,
    required double screenWidth,
    required double gap,
    required int maxLanes,
    required bool preventOverlap,
    required bool forceShow,
  }) {
    final map = _laneMapFor(bucket);
    var bestFallbackLane = 0;
    var earliestEnd = double.infinity;

    for (var lane = 0; lane < maxLanes; lane++) {
      final prev = map[lane];
      if (prev == null || startSec >= prev.endSec) {
        return lane;
      }
      if (prev.endSec < earliestEnd) {
        earliestEnd = prev.endSec;
        bestFallbackLane = lane;
      }

      if (bucket == 1) {
        // RTL scroll: both left/right edges move linearly with time.
        final pPrev = (startSec - prev.startSec) / prev.durationSec;
        final prevRightAtStart =
            screenWidth - pPrev * (screenWidth + prev.width) + prev.width;
        final tPrevExit = prev.endSec;
        final pCurrAtExit = (tPrevExit - startSec) / durationSec;
        final currLeftAtExit =
            screenWidth - pCurrAtExit * (screenWidth + textWidth);
        if (prevRightAtStart <= screenWidth - gap && currLeftAtExit >= gap) {
          return lane;
        }
      } else if (bucket == 6) {
        // LTR scroll: symmetric linear separation check.
        final pPrev = (startSec - prev.startSec) / prev.durationSec;
        final prevLeftAtStart =
            -prev.width + pPrev * (screenWidth + prev.width);
        final tPrevExit = prev.endSec;
        final pCurrAtExit = (tPrevExit - startSec) / durationSec;
        final currRightAtExit =
            -textWidth + pCurrAtExit * (screenWidth + textWidth) + textWidth;
        if (prevLeftAtStart >= gap && currRightAtExit <= screenWidth - gap) {
          return lane;
        }
      }
    }

    if (!preventOverlap || forceShow) {
      return bestFallbackLane;
    }
    return -1;
  }

  double _itemFontSize(double base, int rawSize) {
    if (rawSize <= 18) return base * 0.85;
    if (rawSize >= 36) return base * 1.2;
    return base;
  }

  double _estimateWidth(String text, double fontSize, FontWeight weight) {
    final key = '${fontSize.toStringAsFixed(1)}|${weight.value}|$text';
    final cached = _widthCache[key];
    if (cached != null) return cached;

    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: fontSize, fontWeight: weight, height: 1.15),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = tp.width;
    tp.dispose();

    if (_widthCache.length > 2048) {
      _widthCache.clear();
    }
    _widthCache[key] = w;
    return w;
  }

  (TextPainter, TextPainter?) _buildPainters({
    required String text,
    required double fontSize,
    required FontWeight weight,
    required int rawColor,
    required bool isSelf,
    required SettingsStore settings,
    required double opacity,
    required bool compact,
  }) {
    final rgb = (settings.danmakuShowColor || isSelf)
        ? (rawColor & 0xFFFFFF)
        : 0xFFFFFF;
    final fillColor = Color(0xFF000000 | rgb).withValues(alpha: opacity);
    final isDarkText = fillColor.computeLuminance() < 0.08;
    final strokeBaseColor = isDarkText ? Colors.white : Colors.black;

    final styleMode = settings.danmakuStrokeStyle;
    TextPainter? strokePainter;
    List<Shadow>? shadows;

    if (styleMode == 'outline' || styleMode == 'heavy') {
      final strokeW = styleMode == 'heavy'
          ? (compact ? 2.8 : 3.8)
          : (compact ? 1.8 : 2.4);
      final strokeAlpha = (styleMode == 'heavy' ? 0.90 : 0.78) * opacity;
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = strokeBaseColor.withValues(alpha: strokeAlpha);
      strokePainter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: weight,
            height: 1.15,
            foreground: strokePaint,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
    } else if (styleMode == 'shadow') {
      shadows = [
        Shadow(
          offset: const Offset(1.2, 1.2),
          blurRadius: 2.5,
          color: strokeBaseColor.withValues(alpha: 0.85 * opacity),
        ),
      ];
    }

    final fillPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: weight,
          height: 1.15,
          color: fillColor,
          shadows: shadows,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    return (fillPainter, strokePainter);
  }

  static int _lowerBound(List<_MergedDanmaku> items, double targetMs) {
    var lo = 0;
    var hi = items.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (items[mid].item.progressMs < targetMs) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }
}

class _DanmakuPainter extends CustomPainter {
  _DanmakuPainter({
    required this.clock,
    required this.planner,
    required this.items,
    required this.itemsVersion,
    required this.settings,
    required this.visualKey,
    required this.playbackRate,
    required this.compact,
    required this.hasSubtitle,
  }) : super(repaint: clock);

  final ValueNotifier<double> clock;
  final _DanmakuPlanner planner;
  final List<_MergedDanmaku> items;
  final int itemsVersion;
  final SettingsStore settings;
  final String visualKey;
  final double playbackRate;
  final bool compact;
  final bool hasSubtitle;

  @override
  void paint(Canvas canvas, Size size) {
    if (!settings.danmakuEnabled || items.isEmpty) return;

    final timeSec = clock.value;
    final visible = planner.updateAndGetVisible(
      size: size,
      timeSec: timeSec,
      items: items,
      itemsVersion: itemsVersion,
      settings: settings,
      playbackRate: playbackRate,
      compact: compact,
      hasSubtitle: hasSubtitle,
    );
    if (visible.isEmpty) return;

    final baseFontSize = (compact ? 13.5 : 18.0) * settings.danmakuFontScale;
    final lineHeight = baseFontSize + settings.danmakuLineExtraSpacing;
    final topPad = compact ? 4.0 : 10.0;
    final bottomReserve = compact
        ? ((settings.danmakuPreventSubtitleOverlap && hasSubtitle) ? 40.0 : 6.0)
        : ((settings.danmakuPreventSubtitleOverlap && hasSubtitle)
            ? 68.0
            : 48.0);

    final selfBgPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.28 * settings.danmakuOpacity);
    final selfBorderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.85 * settings.danmakuOpacity);

    for (final entry in visible) {
      final elapsed = timeSec - entry.startSec;
      if (elapsed < 0 || elapsed > entry.durationSec) continue;

      final progress = (elapsed / entry.durationSec).clamp(0.0, 1.0);
      double x;
      double y;

      switch (entry.modeBucket) {
        case 4: // Bottom fixed
          x = (size.width - entry.width) * 0.5;
          y = size.height - bottomReserve - (entry.lane + 1) * lineHeight;
          break;
        case 5: // Top fixed
          x = (size.width - entry.width) * 0.5;
          y = topPad + entry.lane * lineHeight;
          break;
        case 6: // LTR scroll
          x = -entry.width + progress * (size.width + entry.width);
          y = topPad + entry.lane * lineHeight;
          break;
        default: // RTL scroll (1, 2, 3)
          x = size.width - progress * (size.width + entry.width);
          y = topPad + entry.lane * lineHeight;
          break;
      }

      final dy = y + (lineHeight - entry.height) * 0.5;
      if (dy < 0 || dy + entry.height > size.height - 2) continue;
      final offset = Offset(x, dy);

      if (entry.source.item.isSelf) {
        final rrect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 5, dy - 1.5, entry.width + 10, entry.height + 3),
          const Radius.circular(6),
        );
        canvas.drawRRect(rrect, selfBgPaint);
        canvas.drawRRect(rrect, selfBorderPaint);
      }

      entry.strokePainter?.paint(canvas, offset);
      entry.fillPainter.paint(canvas, offset);
    }
  }

  @override
  bool shouldRepaint(covariant _DanmakuPainter oldDelegate) {
    return oldDelegate.itemsVersion != itemsVersion ||
        oldDelegate.visualKey != visualKey ||
        oldDelegate.playbackRate != playbackRate ||
        oldDelegate.compact != compact ||
        oldDelegate.hasSubtitle != hasSubtitle;
  }
}
