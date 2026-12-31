import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum EndOfPlaybackMode {
  pause('pause', '播完暂停'),
  loop('loop', '单集循环'),
  autoNext('autoNext', '列表连播'),
  autoRelated('autoRelated', '相关推荐连播');

  const EndOfPlaybackMode(this.rawValue, this.label);
  final String rawValue;
  final String label;

  static EndOfPlaybackMode fromRaw(String? raw) {
    for (final m in EndOfPlaybackMode.values) {
      if (m.rawValue == raw) return m;
    }
    return EndOfPlaybackMode.autoNext;
  }
}

enum VideoCDNService {
  baseUrl('baseUrl', '默认主线', ''),
  backupUrl('backupUrl', '备用线路', ''),
  ali('ali', '阿里云 (ali)', 'upos-sz-mirrorali.bilivideo.com'),
  aliov('aliov', '阿里海外 (aliov)', 'upos-sz-mirroraliov.bilivideo.com'),
  cos('cos', '腾讯云 (cos)', 'upos-sz-mirrorcos.bilivideo.com'),
  cosov('cosov', '腾讯海外 (cosov)', 'upos-sz-mirrorcosov.bilivideo.com'),
  hw('hw', '华为云 (hw)', 'upos-sz-mirrorhw.bilivideo.com'),
  hwov('hwov', '华为海外 (hwov)', 'upos-sz-mirrorhwov.bilivideo.com'),
  bd('bd', '百度云 (bd)', 'upos-sz-mirrorbd.bilivideo.com'),
  akamai('akamai', 'Akamai 海外', 'upos-hz-mirrorakam.akamaized.net'),
  custom('custom', '自定义 Host', '');

  const VideoCDNService(this.rawValue, this.label, this.host);
  final String rawValue;
  final String label;
  final String host;

  static VideoCDNService fromRaw(String? raw) {
    for (final c in VideoCDNService.values) {
      if (c.rawValue == raw) return c;
    }
    return VideoCDNService.baseUrl;
  }
}

class SettingsStore extends ChangeNotifier {
  static final SettingsStore shared = SettingsStore._();
  SettingsStore._();

  // Playback
  int preferredQn = 0; // 0 = auto
  VideoCDNService cdnService = VideoCDNService.baseUrl;
  String customCDNHost = '';
  EndOfPlaybackMode endOfPlaybackMode = EndOfPlaybackMode.autoNext;
  double defaultPlaybackRate = 1.0;
  bool rememberPlaybackRate = false;
  bool sponsorBlockWithBV = false;
  bool backgroundPlayback = true;
  bool cloudHistorySync = true;
  bool incognitoMode = false;
  bool filterCommerce = false;
  int cacheLimitMB = 512;

  // Danmaku
  bool danmakuEnabled = true;
  double danmakuOpacity = 0.88;
  double danmakuFontScale = 1.0;
  double danmakuSpeed = 1.0;
  double danmakuArea = 0.75;
  String danmakuStrokeStyle = 'outline'; // outline | heavy | shadow | none
  String danmakuFontWeight = 'semibold'; // regular | medium | semibold | bold
  String danmakuLineSpacing = 'standard'; // compact | standard | relaxed
  bool danmakuShowScroll = true;
  bool danmakuShowTop = true;
  bool danmakuShowBottom = true;
  bool danmakuShowColor = true;
  bool danmakuPreventSubtitleOverlap = true;
  bool danmakuPreventOverlap = true;
  bool danmakuFollowPlaybackRate = true;
  bool danmakuMergeDuplicates = true;
  int danmakuMinWeight = 0;
  List<String> danmakuBlockWords = [];

  bool get allowsSponsorBlockLookup => sponsorBlockWithBV && !incognitoMode;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    preferredQn = p.getInt('player.preferredQn') ?? 0;
    cdnService = VideoCDNService.fromRaw(p.getString('player.cdnService'));
    customCDNHost = p.getString('player.customCDNHost') ?? '';
    endOfPlaybackMode =
        EndOfPlaybackMode.fromRaw(p.getString('player.endOfPlaybackMode'));
    defaultPlaybackRate =
        (p.getDouble('player.defaultPlaybackRate') ?? 1.0).clamp(0.25, 4.0);
    rememberPlaybackRate = p.getBool('player.rememberPlaybackRate') ?? false;
    sponsorBlockWithBV = p.getBool('player.sponsorBlockWithBV') ?? false;
    backgroundPlayback = p.getBool('player.backgroundPlayback') ?? true;
    cloudHistorySync = p.getBool('history.cloudSync') ?? true;
    incognitoMode = p.getBool('privacy.incognitoMode') ?? false;
    filterCommerce = p.getBool('dynamics.filterCommerce') ?? false;
    cacheLimitMB = p.getInt('storage.cacheLimitMB') ?? 512;

    danmakuEnabled = p.getBool('player.danmakuEnabled') ?? true;
    danmakuOpacity = (p.getDouble('danmaku.opacity') ?? 0.88).clamp(0.1, 1.0);
    danmakuFontScale = (p.getDouble('danmaku.fontScale') ?? 1.0).clamp(0.6, 1.6);
    danmakuSpeed = (p.getDouble('danmaku.speed') ?? 1.0).clamp(0.5, 2.0);
    danmakuArea = (p.getDouble('danmaku.area') ?? 0.75).clamp(0.25, 1.0);
    danmakuStrokeStyle = p.getString('danmaku.strokeStyle') ?? 'outline';
    danmakuFontWeight = p.getString('danmaku.fontWeight') ?? 'semibold';
    danmakuLineSpacing = p.getString('danmaku.lineSpacing') ?? 'standard';
    danmakuShowScroll = p.getBool('danmaku.showScroll') ?? true;
    danmakuShowTop = p.getBool('danmaku.showTop') ?? true;
    danmakuShowBottom = p.getBool('danmaku.showBottom') ?? true;
    danmakuShowColor = p.getBool('danmaku.showColor') ?? true;
    danmakuPreventSubtitleOverlap =
        p.getBool('danmaku.preventSubtitleOverlap') ?? true;
    danmakuPreventOverlap = p.getBool('danmaku.preventOverlap') ?? true;
    danmakuFollowPlaybackRate =
        p.getBool('danmaku.followPlaybackRate') ?? true;
    danmakuMergeDuplicates = p.getBool('danmaku.mergeDuplicates') ?? true;
    danmakuMinWeight = (p.getInt('danmaku.minWeight') ?? 0).clamp(0, 10);
    danmakuBlockWords =
        List<String>.from(p.getStringList('danmaku.blockWordsList') ?? const []);
    notifyListeners();
  }

  Future<void> update(void Function() mutator) async {
    mutator();
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setInt('player.preferredQn', preferredQn);
    await p.setString('player.cdnService', cdnService.rawValue);
    await p.setString('player.customCDNHost', customCDNHost);
    await p.setString('player.endOfPlaybackMode', endOfPlaybackMode.rawValue);
    await p.setDouble('player.defaultPlaybackRate', defaultPlaybackRate);
    await p.setBool('player.rememberPlaybackRate', rememberPlaybackRate);
    await p.setBool('player.sponsorBlockWithBV', sponsorBlockWithBV);
    await p.setBool('player.backgroundPlayback', backgroundPlayback);
    await p.setBool('history.cloudSync', cloudHistorySync);
    await p.setBool('privacy.incognitoMode', incognitoMode);
    await p.setBool('dynamics.filterCommerce', filterCommerce);
    await p.setInt('storage.cacheLimitMB', cacheLimitMB);

    await p.setBool('player.danmakuEnabled', danmakuEnabled);
    await p.setDouble('danmaku.opacity', danmakuOpacity);
    await p.setDouble('danmaku.fontScale', danmakuFontScale);
    await p.setDouble('danmaku.speed', danmakuSpeed);
    await p.setDouble('danmaku.area', danmakuArea);
    await p.setString('danmaku.strokeStyle', danmakuStrokeStyle);
    await p.setString('danmaku.fontWeight', danmakuFontWeight);
    await p.setString('danmaku.lineSpacing', danmakuLineSpacing);
    await p.setBool('danmaku.showScroll', danmakuShowScroll);
    await p.setBool('danmaku.showTop', danmakuShowTop);
    await p.setBool('danmaku.showBottom', danmakuShowBottom);
    await p.setBool('danmaku.showColor', danmakuShowColor);
    await p.setBool(
        'danmaku.preventSubtitleOverlap', danmakuPreventSubtitleOverlap);
    await p.setBool('danmaku.preventOverlap', danmakuPreventOverlap);
    await p.setBool('danmaku.followPlaybackRate', danmakuFollowPlaybackRate);
    await p.setBool('danmaku.mergeDuplicates', danmakuMergeDuplicates);
    await p.setInt('danmaku.minWeight', danmakuMinWeight);
    await p.setStringList('danmaku.blockWordsList', danmakuBlockWords);
  }

  String rewriteVideoUrl(String baseUrl, List<String> backupUrls) {
    if (cdnService == VideoCDNService.backupUrl && backupUrls.isNotEmpty) {
      return backupUrls.first;
    }
    String targetHost = '';
    if (cdnService == VideoCDNService.custom) {
      targetHost = customCDNHost.trim().replaceAll(RegExp(r'^https?://'), '');
      if (targetHost.contains('/')) {
        targetHost = targetHost.split('/').first;
      }
    } else if (cdnService.host.isNotEmpty) {
      targetHost = cdnService.host;
    }
    if (targetHost.isEmpty) return baseUrl;
    final uri = Uri.tryParse(baseUrl);
    if (uri == null) return baseUrl;
    if (!uri.path.contains('/upgcxcode/')) return baseUrl;
    final h = uri.host.toLowerCase();
    if (h.contains('mcdn') || h.contains('szbdyd.com')) return baseUrl;
    final os = uri.queryParameters['os'];
    if (os != null && os != 'upos') return baseUrl;
    return uri.replace(host: targetHost).toString();
  }

  void addBlockWord(String word) {
    final trimmed = word.trim();
    if (trimmed.isEmpty) return;
    final exists =
        danmakuBlockWords.any((w) => w.toLowerCase() == trimmed.toLowerCase());
    if (exists) return;
    update(() {
      danmakuBlockWords = [...danmakuBlockWords, trimmed];
    });
  }

  void removeBlockWord(String word) {
    update(() {
      danmakuBlockWords =
          danmakuBlockWords.where((w) => w != word).toList();
    });
  }

  double get danmakuLineExtraSpacing {
    switch (danmakuLineSpacing) {
      case 'compact':
        return 4;
      case 'relaxed':
        return 14;
      default:
        return 8;
    }
  }
}
