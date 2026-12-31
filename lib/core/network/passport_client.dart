import 'package:dio/dio.dart';
import 'bili_http.dart';

class QrLoginData {
  const QrLoginData({required this.url, required this.qrcodeKey});

  final String url;
  final String qrcodeKey;
}

enum QrPollStatus { pending, scanned, confirmed, expired }

class QrPollResult {
  const QrPollResult({required this.status, this.cookie});

  final QrPollStatus status;
  final String? cookie;
}

class PassportClient {
  static final PassportClient shared = PassportClient._();

  PassportClient._() {
    _dio = Dio(BaseOptions(
      baseUrl: 'https://passport.bilibili.com',
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      validateStatus: (status) => status != null && status < 600,
    ));
  }

  static const Set<String> _wantedCookies = {
    'SESSDATA',
    'bili_jct',
    'DedeUserID',
    'DedeUserID__ckMd5',
    'sid',
    'buvid3',
    'buvid4',
    'b_nut',
  };

  late final Dio _dio;

  Future<QrLoginData> generateQrCode() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/x/passport-login/web/qrcode/generate',
      queryParameters: {'source': 'main-fe-header'},
      options: Options(headers: {
        'User-Agent': BiliHeaders.userAgent,
        'Referer': BiliHeaders.referer,
        'Origin': BiliHeaders.origin,
      }),
    );
    final status = res.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw APIError(status, '登录服务异常（$status）');
    }
    final env = res.data;
    if (env == null || env['code'] != 0 || env['data'] is! Map<String, dynamic>) {
      throw APIError(
        (env?['code'] as num?)?.toInt() ?? -1,
        (env?['message'] ?? '获取二维码失败').toString(),
      );
    }
    final data = env['data'] as Map<String, dynamic>;
    final url = (data['url'] ?? '').toString();
    final key = (data['qrcode_key'] ?? '').toString();
    if (url.isEmpty || key.isEmpty) {
      throw const APIError(-1, '二维码数据不完整');
    }
    return QrLoginData(url: url, qrcodeKey: key);
  }

  Future<QrPollResult> pollQrCode(String qrcodeKey) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/x/passport-login/web/qrcode/poll',
      queryParameters: {
        'qrcode_key': qrcodeKey,
        'source': 'main-fe-header',
      },
      options: Options(headers: {
        'User-Agent': BiliHeaders.userAgent,
        'Referer': BiliHeaders.referer,
        'Origin': BiliHeaders.origin,
      }),
    );
    final status = res.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw APIError(status, '登录服务异常（$status）');
    }
    final env = res.data;
    if (env == null || env['code'] != 0 || env['data'] is! Map<String, dynamic>) {
      throw APIError(
        (env?['code'] as num?)?.toInt() ?? -1,
        (env?['message'] ?? '轮询登录状态失败').toString(),
      );
    }
    final data = env['data'] as Map<String, dynamic>;
    final code = (data['code'] as num?)?.toInt() ?? -1;
    switch (code) {
      case 86101:
        return const QrPollResult(status: QrPollStatus.pending);
      case 86090:
        return const QrPollResult(status: QrPollStatus.scanned);
      case 86038:
        return const QrPollResult(status: QrPollStatus.expired);
      case 0:
        final cookies = <String, String>{};
        final setCookieHeaders = res.headers['set-cookie'] ?? const [];
        for (final header in setCookieHeaders) {
          final first = header.split(';').first.trim();
          final eq = first.indexOf('=');
          if (eq <= 0) continue;
          final k = first.substring(0, eq).trim();
          final v = first.substring(eq + 1).trim();
          if (_wantedCookies.contains(k) && v.isNotEmpty) {
            cookies[k] = v;
          }
        }
        final redirectUrl = (data['url'] ?? '').toString();
        final uri = Uri.tryParse(redirectUrl);
        if (uri != null) {
          uri.queryParameters.forEach((k, v) {
            if (_wantedCookies.contains(k) &&
                v.isNotEmpty &&
                !(cookies[k]?.isNotEmpty ?? false)) {
              cookies[k] = v;
            }
          });
        }
        if ((cookies['SESSDATA'] ?? '').isEmpty) {
          throw const APIError(0, '未获取到登录凭证');
        }
        final keys = cookies.keys.toList()..sort();
        final cookieString = keys.map((k) => '$k=${cookies[k]}').join('; ');
        return QrPollResult(status: QrPollStatus.confirmed, cookie: cookieString);
      default:
        throw APIError(code, (data['message'] ?? '登录失败').toString());
    }
  }

  Future<void> revokeCookie(String cookie) async {
    final map = <String, String>{};
    for (final part in cookie.split(';')) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      map[part.substring(0, eq).trim()] = part.substring(eq + 1).trim();
    }
    final jct = map['bili_jct'];
    if (jct == null || jct.isEmpty) return;
    try {
      await _dio.post<void>(
        '/login/exit/v2',
        data: 'biliCSRF=${Uri.encodeQueryComponent(jct)}',
        options: Options(headers: {
          'User-Agent': BiliHeaders.userAgent,
          'Referer': BiliHeaders.referer,
          'Origin': BiliHeaders.origin,
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
          'Cookie': cookie,
        }),
      );
    } catch (_) {}
  }
}
