import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';
import '../../app/app_metrics.dart';
import '../../app/app_theme.dart';
import '../../components/feedback.dart';
import '../../core/models/video_models.dart';
import '../../core/network/bili_http.dart';
import '../../core/storage/settings_store.dart';
import 'blocklist_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const List<int> _qualityOptions = [0, 120, 116, 112, 80, 64, 32, 16];
  static const List<double> _rateOptions = [
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
    3.0,
  ];

  Widget _buildBackground(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF0A0A0E), Color(0xFF000000), Color(0xFF0D0812)]
              : const [Color(0xFFF6F7FC), Color(0xFFEDEFF7), Color(0xFFF7F0F5)],
        ),
      ),
    );
  }

  String _qualityLabel(int qn) =>
      qn == 0 ? '自动（推荐）' : QualityOption.labelFor(qn);

  Widget _sectionHeader(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 20, 6, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white54 : Colors.black54,
        ),
      ),
    );
  }

  Widget _sectionFooter(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          height: 1.35,
          color: isDark ? Colors.white38 : Colors.black45,
        ),
      ),
    );
  }

  void _showQualityPicker(SettingsStore settings) {
    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) {
        final accent = Theme.of(ctx).colorScheme.primary;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.paddingOf(ctx).bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 10),
                child: Text(
                  '默认清晰度',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                children: _qualityOptions.map((qn) {
                  final selected = settings.preferredQn == qn;
                  return GlassListTile(
                    title: Text(_qualityLabel(qn)),
                    trailing: selected
                        ? Icon(CupertinoIcons.checkmark, size: 18, color: accent)
                        : null,
                    onTap: () {
                      settings.update(() => settings.preferredQn = qn);
                      Navigator.of(ctx).pop();
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showEndModePicker(SettingsStore settings) {
    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) {
        final accent = Theme.of(ctx).colorScheme.primary;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.paddingOf(ctx).bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 10),
                child: Text(
                  '播完后行为',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                children: EndOfPlaybackMode.values.map((m) {
                  final selected = settings.endOfPlaybackMode == m;
                  return GlassListTile(
                    title: Text(m.label),
                    trailing: selected
                        ? Icon(CupertinoIcons.checkmark, size: 18, color: accent)
                        : null,
                    onTap: () {
                      settings.update(() => settings.endOfPlaybackMode = m);
                      Navigator.of(ctx).pop();
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showRatePicker(SettingsStore settings) {
    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) {
        final accent = Theme.of(ctx).colorScheme.primary;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.paddingOf(ctx).bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 10),
                child: Text(
                  '默认播放倍速',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                children: _rateOptions.map((r) {
                  final selected = (settings.defaultPlaybackRate - r).abs() < 0.01;
                  return GlassListTile(
                    title: Text('${r.toStringAsFixed(r == r.roundToDouble() ? 1 : 2)}×'),
                    trailing: selected
                        ? Icon(CupertinoIcons.checkmark, size: 18, color: accent)
                        : null,
                    onTap: () {
                      settings.update(() => settings.defaultPlaybackRate = r);
                      Navigator.of(ctx).pop();
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showCdnPicker(SettingsStore settings) async {
    final customCtrl = TextEditingController(text: settings.customCDNHost);
    final latencies = <VideoCDNService, int?>{};
    final failed = <VideoCDNService>{};
    bool probing = false;
    bool sheetAlive = true;

    await GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final accent = Theme.of(ctx).colorScheme.primary;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            Future<void> runProbe() async {
              if (probing) return;
              setSheetState(() {
                probing = true;
                latencies.clear();
                failed.clear();
              });
              final targets = VideoCDNService.values.where((c) {
                if (c == VideoCDNService.custom) {
                  return customCtrl.text.trim().isNotEmpty;
                }
                return c.host.isNotEmpty;
              }).toList();
              await Future.wait(targets.map((svc) async {
                final host = svc == VideoCDNService.custom
                    ? customCtrl.text.trim()
                    : svc.host;
                final ms = await BiliHttp.shared.probeLatencyMs(host);
                if (!sheetAlive) return;
                setSheetState(() {
                  if (ms == null) {
                    failed.add(svc);
                  } else {
                    latencies[svc] = ms;
                  }
                });
              }));
              if (sheetAlive) {
                setSheetState(() => probing = false);
              }
            }

            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  18,
                  16,
                  MediaQuery.viewInsetsOf(ctx).bottom +
                      MediaQuery.paddingOf(ctx).bottom +
                      20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Text(
                              '视频 CDN 线路',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        GlassButton.custom(
                          shape: AppMetrics.capsuleShape,
                          style: GlassButtonStyle.clear,
                          height: 34,
                          onTap: runProbe,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (probing) ...[
                                  const CupertinoActivityIndicator(radius: 7),
                                  const SizedBox(width: 6),
                                ] else ...[
                                  const Icon(CupertinoIcons.speedometer, size: 14),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  probing ? '测速中…' : '延迟测速',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    GlassGroupedSection(
                      surfaceStyle: GlassSurfaceStyle.solid,
                      children: VideoCDNService.values.map((svc) {
                        final selected = settings.cdnService == svc;
                        final ms = latencies[svc];
                        final isFail = failed.contains(svc);
                        String? badge;
                        Color badgeColor = Colors.grey;
                        if (ms != null) {
                          badge = '$ms ms';
                          badgeColor = ms < 150
                              ? const Color(0xFF30D158)
                              : (ms < 350
                                  ? const Color(0xFFFF9F0A)
                                  : const Color(0xFFFF453A));
                        } else if (isFail) {
                          badge = '超时';
                          badgeColor = const Color(0xFFFF453A);
                        }
                        return GlassListTile(
                          title: Text(svc.label),
                          subtitle: svc.host.isNotEmpty
                              ? Text(
                                  svc.host,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? Colors.white38
                                        : Colors.black45,
                                  ),
                                )
                              : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (badge != null) ...[
                                Text(
                                  badge,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: badgeColor,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (selected)
                                Icon(
                                  CupertinoIcons.checkmark,
                                  size: 18,
                                  color: accent,
                                ),
                            ],
                          ),
                          onTap: () {
                            settings.update(() {
                              settings.cdnService = svc;
                              if (svc == VideoCDNService.custom) {
                                settings.customCDNHost = customCtrl.text.trim();
                              }
                            });
                            if (svc != VideoCDNService.custom) {
                              Navigator.of(ctx).pop();
                            } else {
                              setSheetState(() {});
                            }
                          },
                        );
                      }).toList(),
                    ),
                    if (settings.cdnService == VideoCDNService.custom) ...[
                      const SizedBox(height: 12),
                      GlassTextField(
                        controller: customCtrl,
                        placeholder: '例如 upos-sz-mirrorcos.bilivideo.com',
                        maxLines: 1,
                        onSubmitted: (v) {
                          settings.update(
                            () => settings.customCDNHost = v.trim(),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      GlassButton.custom(
                        shape: AppMetrics.capsuleShape,
                        style: GlassButtonStyle.prominent,
                        height: 42,
                        onTap: () {
                          settings.update(() {
                            settings.cdnService = VideoCDNService.custom;
                            settings.customCDNHost = customCtrl.text.trim();
                          });
                          Navigator.of(ctx).pop();
                        },
                        child: const Text('保存自定义 Host'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    sheetAlive = false;
    customCtrl.dispose();
  }

  void _clearImageCache() {
    final cache = PaintingBinding.instance.imageCache;
    cache.clear();
    cache.clearLiveImages();
    setState(() {});
    TerebiToast.show(context, '已清理图片缓存', icon: CupertinoIcons.checkmark_circle);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeStore = context.watch<ThemeStore>();
    final settings = context.watch<SettingsStore>();
    final accent = Theme.of(context).colorScheme.primary;
    final pad = AppMetrics.horizontalPadding(context);
    final topPad = MediaQuery.paddingOf(context).top + 68;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 36;
    final imageCache = PaintingBinding.instance.imageCache;
    final cacheMB =
        (imageCache.currentSizeBytes / (1024 * 1024)).toStringAsFixed(1);

    final modeIndex = AppThemeMode.values.indexOf(themeStore.mode).clamp(0, 2);

    return GlassScaffold(
      background: _buildBackground(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      topEdgeFade: true,
      bottomEdgeFade: false,
      edgeStyle: GlassScrollEdgeStyle.blur,
      topEdgeFadeExtent: 16.0,
      maxSigma: 14.0,
      appBar: GlassAppBar(
        title: const Text('设置'),
        surfaceStyle: GlassAppBarSurfaceStyle.transparent,
        leading: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_back),
          style: GlassButtonStyle.clear,
          settings: AppMetrics.clearGlassSettings(isDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(pad, topPad, pad, bottomPad),
        children: [
          // ---- Theme ----
          _sectionHeader('外观与主题', isDark),
          GlassContainer.card(
            surfaceStyle: GlassSurfaceStyle.solid,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GlassSegmentedControl(
                  segments: AppThemeMode.values
                      .map((m) => GlassSegment(label: m.title))
                      .toList(),
                  selectedIndex: modeIndex,
                  onSegmentSelected: (idx) {
                    themeStore.setMode(AppThemeMode.values[idx]);
                  },
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.05,
                  children: AppThemePreset.values.map((preset) {
                    final selected = themeStore.selected == preset;
                    final color = preset.colorFor(
                      isDark ? Brightness.dark : Brightness.light,
                    );
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => themeStore.setPreset(preset),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              border: selected
                                  ? Border.all(
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                      width: 2.5,
                                    )
                                  : null,
                            ),
                            child: selected
                                ? Icon(
                                    CupertinoIcons.checkmark,
                                    size: 18,
                                    color:
                                        isDark ? Colors.black : Colors.white,
                                  )
                                : null,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            preset.title,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          // ---- Playback ----
          _sectionHeader('播放设置', isDark),
          GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: [
              GlassListTile(
                leading: const Icon(CupertinoIcons.tv, size: 20),
                title: const Text('默认清晰度'),
                trailing: _ValueChevron(
                  value: _qualityLabel(settings.preferredQn),
                  isDark: isDark,
                ),
                onTap: () => _showQualityPicker(settings),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.play_circle, size: 20),
                title: const Text('播完后行为'),
                trailing: _ValueChevron(
                  value: settings.endOfPlaybackMode.label,
                  isDark: isDark,
                ),
                onTap: () => _showEndModePicker(settings),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.gauge, size: 20),
                title: const Text('默认播放倍速'),
                trailing: _ValueChevron(
                  value: '${settings.defaultPlaybackRate}×',
                  isDark: isDark,
                ),
                onTap: () => _showRatePicker(settings),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.timer, size: 20),
                title: const Text('记住上次倍速'),
                trailing: GlassSwitch(
                  value: settings.rememberPlaybackRate,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.rememberPlaybackRate = v),
                ),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.speaker_2, size: 20),
                title: const Text('后台播放'),
                trailing: GlassSwitch(
                  value: settings.backgroundPlayback,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.backgroundPlayback = v),
                ),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.cloud_upload, size: 20),
                title: const Text('云端历史同步'),
                trailing: GlassSwitch(
                  value: settings.cloudHistorySync,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.cloudHistorySync = v),
                ),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.forward_end, size: 20),
                title: const Text('空降助手 (SponsorBlock)'),
                trailing: GlassSwitch(
                  value: settings.sponsorBlockWithBV,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.sponsorBlockWithBV = v),
                ),
              ),
            ],
          ),
          _sectionFooter(
            '开启空降助手后，播放时会向第三方服务 (bsbsb.top) 查询视频 BV 号片段；无痕模式下自动禁用。',
            isDark,
          ),

          // ---- Danmaku ----
          _sectionHeader('弹幕设置', isDark),
          _DanmakuPreviewBox(settings: settings),
          const SizedBox(height: 10),
          GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: [
              GlassListTile(
                leading: const Icon(CupertinoIcons.text_bubble, size: 20),
                title: const Text('默认开启弹幕'),
                trailing: GlassSwitch(
                  value: settings.danmakuEnabled,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.danmakuEnabled = v),
                ),
              ),
              _SliderRow(
                label: '不透明度',
                valueText: '${(settings.danmakuOpacity * 100).round()}%',
                value: settings.danmakuOpacity,
                min: 0.1,
                max: 1.0,
                divisions: 18,
                activeColor: accent,
                onChanged: (v) =>
                    settings.update(() => settings.danmakuOpacity = v),
              ),
              _SliderRow(
                label: '字体缩放',
                valueText: '${(settings.danmakuFontScale * 100).round()}%',
                value: settings.danmakuFontScale,
                min: 0.6,
                max: 1.6,
                divisions: 20,
                activeColor: accent,
                onChanged: (v) =>
                    settings.update(() => settings.danmakuFontScale = v),
              ),
              _SliderRow(
                label: '弹幕速度',
                valueText: '${settings.danmakuSpeed.toStringAsFixed(1)}×',
                value: settings.danmakuSpeed,
                min: 0.5,
                max: 2.0,
                divisions: 15,
                activeColor: accent,
                onChanged: (v) =>
                    settings.update(() => settings.danmakuSpeed = v),
              ),
              _SliderRow(
                label: '显示区域',
                valueText: '${(settings.danmakuArea * 100).round()}%',
                value: settings.danmakuArea,
                min: 0.25,
                max: 1.0,
                divisions: 3,
                activeColor: accent,
                onChanged: (v) =>
                    settings.update(() => settings.danmakuArea = v),
              ),
              GlassListTile(
                title: const Text('滚动弹幕'),
                trailing: GlassSwitch(
                  value: settings.danmakuShowScroll,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.danmakuShowScroll = v),
                ),
              ),
              GlassListTile(
                title: const Text('顶部弹幕'),
                trailing: GlassSwitch(
                  value: settings.danmakuShowTop,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.danmakuShowTop = v),
                ),
              ),
              GlassListTile(
                title: const Text('底部弹幕'),
                trailing: GlassSwitch(
                  value: settings.danmakuShowBottom,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.danmakuShowBottom = v),
                ),
              ),
              GlassListTile(
                title: const Text('彩色弹幕'),
                trailing: GlassSwitch(
                  value: settings.danmakuShowColor,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.danmakuShowColor = v),
                ),
              ),
              GlassListTile(
                title: const Text('防重叠'),
                trailing: GlassSwitch(
                  value: settings.danmakuPreventOverlap,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.danmakuPreventOverlap = v),
                ),
              ),
              GlassListTile(
                title: const Text('防字幕遮挡'),
                trailing: GlassSwitch(
                  value: settings.danmakuPreventSubtitleOverlap,
                  activeColor: accent,
                  onChanged: (v) => settings.update(
                      () => settings.danmakuPreventSubtitleOverlap = v),
                ),
              ),
              GlassListTile(
                title: const Text('合并重复弹幕'),
                trailing: GlassSwitch(
                  value: settings.danmakuMergeDuplicates,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.danmakuMergeDuplicates = v),
                ),
              ),
              GlassListTile(
                title: const Text('速度跟随播放倍速'),
                trailing: GlassSwitch(
                  value: settings.danmakuFollowPlaybackRate,
                  activeColor: accent,
                  onChanged: (v) => settings
                      .update(() => settings.danmakuFollowPlaybackRate = v),
                ),
              ),
              _SliderRow(
                label: '最低弹幕权重过滤',
                valueText: settings.danmakuMinWeight == 0
                    ? '关闭'
                    : '${settings.danmakuMinWeight}',
                value: settings.danmakuMinWeight.toDouble(),
                min: 0,
                max: 10,
                divisions: 10,
                activeColor: accent,
                onChanged: (v) =>
                    settings.update(() => settings.danmakuMinWeight = v.round()),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.slash_circle, size: 20),
                title: const Text('黑名单与弹幕屏蔽词'),
                trailing: _ValueChevron(
                  value: settings.danmakuBlockWords.isEmpty
                      ? ''
                      : '${settings.danmakuBlockWords.length} 词',
                  isDark: isDark,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const BlocklistScreen(),
                  ),
                ),
              ),
            ],
          ),

          // ---- General ----
          _sectionHeader('通用与隐私', isDark),
          GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: [
              GlassListTile(
                leading: const Icon(CupertinoIcons.eye_slash, size: 20),
                title: const Text('无痕模式'),
                subtitle: Text(
                  '不记录本地历史，暂停云端同步与空降查询',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                trailing: GlassSwitch(
                  value: settings.incognitoMode,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.incognitoMode = v),
                ),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.bag, size: 20),
                title: const Text('过滤动态带货内容'),
                trailing: GlassSwitch(
                  value: settings.filterCommerce,
                  activeColor: accent,
                  onChanged: (v) =>
                      settings.update(() => settings.filterCommerce = v),
                ),
              ),
            ],
          ),

          // ---- Network & Cache ----
          _sectionHeader('网络与存储', isDark),
          GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: [
              GlassListTile(
                leading: const Icon(CupertinoIcons.wifi, size: 20),
                title: const Text('视频 CDN 线路'),
                trailing: _ValueChevron(
                  value: settings.cdnService == VideoCDNService.custom &&
                          settings.customCDNHost.isNotEmpty
                      ? settings.customCDNHost
                      : settings.cdnService.label,
                  isDark: isDark,
                ),
                onTap: () => _showCdnPicker(settings),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.trash, size: 20),
                title: const Text('清理图片缓存'),
                trailing: _ValueChevron(
                  value: '${imageCache.currentSize} 张 · $cacheMB MB',
                  isDark: isDark,
                ),
                onTap: _clearImageCache,
              ),
            ],
          ),

          // ---- About ----
          _sectionHeader('关于', isDark),
          GlassGroupedSection(
            surfaceStyle: GlassSurfaceStyle.solid,
            children: [
              const GlassListTile(
                leading: Icon(CupertinoIcons.info_circle, size: 20),
                title: Text('Terebi Android'),
                trailing: Text(
                  'v27.0.0',
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ),
              GlassListTile(
                leading: const Icon(CupertinoIcons.doc_text, size: 20),
                title: const Text('开源许可证'),
                trailing: Text(
                  'GPL-3.0-only',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ),
            ],
          ),
          _sectionFooter(
            '非官方哔哩哔哩 Android 客户端，基于 Flutter 与 Liquid Glass 构建，移植自 Terebi (GPL-3.0-only)。',
            isDark,
          ),
        ],
      ),
    );
  }
}

class _ValueChevron extends StatelessWidget {
  const _ValueChevron({required this.value, required this.isDark});

  final String value;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final c = isDark ? Colors.white54 : Colors.black54;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 160),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value.isNotEmpty) ...[
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: c),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Icon(
            CupertinoIcons.chevron_forward,
            size: 15,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.activeColor,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final Color activeColor;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const Spacer(),
              Text(
                valueText,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: activeColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          GlassSlider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            activeColor: activeColor,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _DanmakuPreviewBox extends StatelessWidget {
  const _DanmakuPreviewBox({required this.settings});

  final SettingsStore settings;

  TextStyle _dmStyle(Color color) {
    return TextStyle(
      color: color.withValues(alpha: settings.danmakuOpacity),
      fontSize: 13.5 * settings.danmakuFontScale,
      fontWeight: FontWeight.w600,
      shadows: const [
        Shadow(blurRadius: 2.5, color: Colors.black87, offset: Offset(0.5, 0.5)),
        Shadow(blurRadius: 2.5, color: Colors.black87, offset: Offset(-0.5, -0.5)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final areaHeight = 132.0 * settings.danmakuArea;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 132,
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A2233), Color(0xFF281C2E), Color(0xFF141824)],
          ),
        ),
        child: !settings.danmakuEnabled
            ? const Center(
                child: Text(
                  '弹幕已关闭',
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),
              )
            : Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: areaHeight,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: Colors.white.withValues(alpha: 0.2),
                            width: settings.danmakuArea < 1.0 ? 0.8 : 0,
                          ),
                        ),
                      ),
                      child: Stack(
                        children: [
                          if (settings.danmakuShowTop)
                            Align(
                              alignment: Alignment.topCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  '顶部固定弹幕预览',
                                  maxLines: 1,
                                  style: _dmStyle(
                                    settings.danmakuShowColor
                                        ? const Color(0xFFFFE066)
                                        : Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          if (settings.danmakuShowScroll) ...[
                            Positioned(
                              top: 28,
                              left: 18,
                              child: Text(
                                '前方高能预警！！',
                                style: _dmStyle(
                                  settings.danmakuShowColor
                                      ? const Color(0xFF74C0FC)
                                      : Colors.white,
                                ),
                              ),
                            ),
                            Positioned(
                              top: 52,
                              right: 22,
                              child: Text(
                                '23333333 真实预览效果',
                                style: _dmStyle(Colors.white),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (settings.danmakuShowBottom)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '底部弹幕预览',
                          maxLines: 1,
                          style: _dmStyle(
                            settings.danmakuShowColor
                                ? const Color(0xFF8CE99A)
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
