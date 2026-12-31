class BiliUrl {
  BiliUrl._();

  static String? image(String? raw, {int thumbnailWidth = 960}) {
    if (raw == null) return null;
    var s = raw.trim();
    if (s.isEmpty) return null;
    if (s.startsWith('//')) {
      s = 'https:$s';
    } else if (s.startsWith('http://')) {
      s = 'https://${s.substring(7)}';
    }
    if (!s.startsWith('https://')) return null;
    final uri = Uri.tryParse(s);
    if (uri == null) return s;
    if (!uri.hasQuery && !uri.path.contains('@') && thumbnailWidth > 0) {
      return '$s@${thumbnailWidth}w.webp';
    }
    return s;
  }

  static String? secure(String? raw) {
    if (raw == null) return null;
    var s = raw.trim();
    if (s.isEmpty) return null;
    if (s.startsWith('//')) return 'https:$s';
    if (s.startsWith('http://')) return 'https://${s.substring(7)}';
    return s;
  }
}
