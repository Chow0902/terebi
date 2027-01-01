import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../core/network/passport_client.dart';
import '../state/auth_store.dart';
import 'feedback.dart';

Future<bool?> showQrLoginSheet(BuildContext context) {
  return GlassModalSheet.show<bool>(
    context: context,
    detents: const {GlassSheetDetent.fitted},
    surfaceStyle: GlassSurfaceStyle.solid,
    builder: (ctx) => const _QrLoginBody(),
  );
}

class _QrLoginBody extends StatefulWidget {
  const _QrLoginBody();

  @override
  State<_QrLoginBody> createState() => _QrLoginBodyState();
}

class _QrLoginBodyState extends State<_QrLoginBody> {
  QrLoginData? _qr;
  String _statusText = '正在获取二维码…';
  bool _loading = true;
  bool _expired = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadQr();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadQr() async {
    _pollTimer?.cancel();
    setState(() {
      _loading = true;
      _expired = false;
      _statusText = '正在获取二维码…';
    });
    try {
      final qr = await PassportClient.shared.generateQrCode();
      if (!mounted) return;
      setState(() {
        _qr = qr;
        _loading = false;
        _statusText = '请使用哔哩哔哩 App 扫码登录';
      });
      _startPolling(qr.qrcodeKey);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _expired = true;
        _statusText = '获取失败：$e';
      });
    }
  }

  void _startPolling(String key) {
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final res = await PassportClient.shared.pollQrCode(key);
        if (!mounted) return;
        switch (res.status) {
          case QrPollStatus.pending:
            break;
          case QrPollStatus.scanned:
            setState(() => _statusText = '已扫码，请在手机上确认登录');
            break;
          case QrPollStatus.expired:
            _pollTimer?.cancel();
            setState(() {
              _expired = true;
              _statusText = '二维码已过期，请刷新重试';
            });
            break;
          case QrPollStatus.confirmed:
            _pollTimer?.cancel();
            setState(() => _statusText = '登录成功，正在同步账号信息…');
            await AuthStore.shared.completeLogin(res.cookie!);
            if (!mounted) return;
            TerebiToast.show(context, '登录成功', icon: CupertinoIcons.checkmark_circle);
            Navigator.of(context).pop(true);
            break;
        }
      } catch (e) {
        if (!mounted) return;
        setState(() => _statusText = '$e');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '扫码登录哔哩哔哩',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '凭证仅加密保存在本机安全存储中',
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            width: 210,
            height: 210,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: _loading
                ? const Center(child: CupertinoActivityIndicator(radius: 14))
                : (_qr != null && !_expired)
                    ? QrImageView(
                        data: _qr!.url,
                        version: QrVersions.auto,
                        backgroundColor: Colors.white,
                      )
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(CupertinoIcons.refresh,
                                size: 36, color: Colors.black54),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _loadQr,
                              child: const Text('刷新二维码'),
                            ),
                          ],
                        ),
                      ),
          ),
          const SizedBox(height: 16),
          Text(
            _statusText,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: _expired
                  ? const Color(0xFFFF453A)
                  : (isDark ? Colors.white70 : Colors.black87),
            ),
          ),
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
                  onTap: _loadQr,
                  child: const Text('刷新'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
