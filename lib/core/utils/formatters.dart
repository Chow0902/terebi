class Formatters {
  Formatters._();

  static String count(int value) {
    if (value < 0) return '0';
    if (value < 10000) return '$value';
    if (value < 100000000) {
      final wan = value / 10000.0;
      return wan >= 10 ? '${wan.round()}万' : '${wan.toStringAsFixed(1)}万';
    }
    final yi = value / 100000000.0;
    return yi >= 10 ? '${yi.round()}亿' : '${yi.toStringAsFixed(1)}亿';
  }

  static int parseCompactCount(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw;
    if (raw is num) return raw.truncate();
    final s = raw.toString().replaceAll(',', '').trim();
    if (s.isEmpty) return 0;
    if (s.endsWith('亿')) {
      final v = double.tryParse(s.substring(0, s.length - 1));
      if (v != null) return (v * 100000000).round();
    }
    if (s.endsWith('万')) {
      final v = double.tryParse(s.substring(0, s.length - 1));
      if (v != null) return (v * 10000).round();
    }
    return int.tryParse(s) ?? (double.tryParse(s)?.truncate() ?? 0);
  }

  static String duration(int seconds) {
    if (seconds <= 0) return '00:00';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    if (h > 0) return '$h:$mm:$ss';
    return '$mm:$ss';
  }

  static int parseMediaDuration(String? raw, {bool allowsPlainSeconds = true}) {
    if (raw == null) return 0;
    final s = raw.trim();
    if (s.isEmpty) return 0;
    if (!s.contains(':')) {
      if (!allowsPlainSeconds) return 0;
      return int.tryParse(s) ?? 0;
    }
    final parts = s.split(':');
    if (parts.length == 2) {
      final m = int.tryParse(parts[0]) ?? -1;
      final sec = int.tryParse(parts[1]) ?? -1;
      if (m < 0 || sec < 0 || sec >= 60) return 0;
      return m * 60 + sec;
    }
    if (parts.length == 3) {
      final h = int.tryParse(parts[0]) ?? -1;
      final m = int.tryParse(parts[1]) ?? -1;
      final sec = int.tryParse(parts[2]) ?? -1;
      if (h < 0 || m < 0 || m >= 60 || sec < 0 || sec >= 60) return 0;
      return h * 3600 + m * 60 + sec;
    }
    return 0;
  }

  static String relativeDate(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inSeconds < 60) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    if (diff.inDays < 7) return '${diff.inDays} 天前';
    if (diff.inDays < 30) return '${diff.inDays ~/ 7} 周前';
    if (diff.inDays < 365) return '${diff.inDays ~/ 30} 个月前';
    return dateString(date);
  }

  static String relativeEpoch(int epochSeconds) {
    if (epochSeconds <= 0) return '';
    return relativeDate(
        DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000));
  }

  static String dateString(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String? ipLocation(String? raw) {
    if (raw == null) return null;
    var s = raw.trim();
    for (final prefix in ['IP属地：', 'IP属地:', '发布于 ', '发布于']) {
      if (s.startsWith(prefix)) {
        s = s.substring(prefix.length).trim();
      }
    }
    return s.isEmpty ? null : s;
  }

  static final RegExp _htmlTagRe = RegExp(r'<[^>]+>');

  static String stripHtml(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    return raw
        .replaceAll(_htmlTagRe, '')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ');
  }

  static int flexibleInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.isFinite ? value.truncate() : 0;
    if (value is num) return value.truncate();
    if (value is bool) return value ? 1 : 0;
    if (value is String) {
      final t = value.trim();
      return int.tryParse(t) ?? (double.tryParse(t)?.truncate() ?? 0);
    }
    return 0;
  }

  static int? flexibleIntOrNull(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.isFinite ? value.truncate() : null;
    if (value is num) return value.truncate();
    if (value is String) {
      final t = value.trim();
      if (t.isEmpty) return null;
      return int.tryParse(t) ?? double.tryParse(t)?.truncate();
    }
    return null;
  }
}
