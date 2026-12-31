import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'wbi_signer.dart';

class APIError implements Exception {
  const APIError(this.code, this.message);

  final int code;
  final String message;

  static const APIError emptyData = APIError(-1, '返回数据为空');

  @override
  String toString() => message.isNotEmpty ? message : '请求失败 ($code)';
}

class BiliHeaders {
  BiliHeaders._();

  static const String userAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String referer = 'https://www.bilibili.com/';
  static const String origin = 'https://www.bilibili.com';

  static const Map<String, String> imageHeaders = {
    'Referer': referer,
    'User-Agent': userAgent,
  };

  static const Map<String, String> mediaHeaders = {
    'Referer': referer,
    'Origin': origin,
    'User-Agent': userAgent,
  };
}

class BiliHttp {
  static final BiliHttp shared = BiliHttp._();

  BiliHttp._() {
    _dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 25),
      sendTimeout: const Duration(seconds: 15),
      validateStatus: (status) => status != null && status < 600,
    ));
  }

  static const String apiBase = 'https://api.bilibili.com';
  static const String liveBase = 'https://api.live.bilibili.com';
  static const String messageBase = 'https://message.bilibili.com';
  static const String vcBase = 'https://api.vc.bilibili.com';
  static const String _anonCookieKey = 'bili.cookie';

  late final Dio _dio;
  String _anonymousCookie = '';
  String _loginCookie = '';
  bool _bootstrapped = false;
  Future<void>? _bootstrapFuture;

  bool get hasLoginCookie => _loginCookie.isNotEmpty;
  String get loginCookie => _loginCookie;

  Map<String, String> get parsedLoginCookies => _parseCookie(_loginCookie);
  String? get csrf => parsedLoginCookies['bili_jct'];
  bool get hasSessData => (parsedLoginCookies['SESSDATA'] ?? '').isNotEmpty;
  int get currentUid =>
      int.tryParse(parsedLoginCookies['DedeUserID'] ?? '') ?? 0;

  void setLoginCookie(String? cookie) {
    _loginCookie = (cookie ?? '').trim();
  }

  String mergedCookieHeader() {
    final merged = <String, String>{};
    merged.addAll(_parseCookie(_anonymousCookie));
    merged.addAll(_parseCookie(_loginCookie));
    final keys = merged.keys.toList()..sort();
    return keys.map((k) => '$k=${merged[k]}').join('; ');
  }

  static Map<String, String> _parseCookie(String raw) {
    final map = <String, String>{};
    for (final part in raw.split(';')) {
      final idx = part.indexOf('=');
      if (idx <= 0) continue;
      final k = part.substring(0, idx).trim();
      final v = part.substring(idx + 1).trim();
      if (k.isNotEmpty && v.isNotEmpty) map[k] = v;
    }
    return map;
  }

  static String encodeSortedQuery(Map<String, String> params) {
    final keys = params.keys.toList()..sort();
    return keys
        .map((k) =>
            '${Uri.encodeQueryComponent(k)}=${Uri.encodeQueryComponent(params[k] ?? '')}')
        .join('&');
  }

  Future<void> bootstrapIfNeeded() {
    if (_bootstrapped) return Future.value();
    return _bootstrapFuture ??= _doBootstrap();
  }

  Future<void> _doBootstrap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_anonCookieKey);
      if (saved != null && saved.isNotEmpty) {
        _anonymousCookie = saved;
        _bootstrapped = true;
        return;
      }
      final res = await _dio.get<Map<String, dynamic>>(
        '$apiBase/x/frontend/finger/spi',
        options: Options(headers: {
          'User-Agent': BiliHeaders.userAgent,
          'Referer': BiliHeaders.referer,
        }),
      );
      final data = res.data?['data'];
      if (data is Map<String, dynamic>) {
        final b3 = (data['b_3'] ?? '').toString();
        final b4 = (data['b_4'] ?? '').toString();
        if (b3.isNotEmpty) {
          final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          final buf = StringBuffer('buvid3=$b3; b_nut=$ts');
          if (b4.isNotEmpty) buf.write('; buvid4=$b4');
          _anonymousCookie = buf.toString();
          await prefs.setString(_anonCookieKey, _anonymousCookie);
        }
      }
    } catch (_) {
      // Allow retry later if offline
    } finally {
      _bootstrapped = true;
      _bootstrapFuture = null;
    }
  }

  Map<String, String> _buildHeaders(Map<String, String>? extra,
      {bool isPost = false}) {
    final headers = <String, String>{
      'User-Agent': BiliHeaders.userAgent,
      'Referer': BiliHeaders.referer,
      'Origin': BiliHeaders.origin,
    };
    if (isPost) {
      headers['Content-Type'] = 'application/x-www-form-urlencoded; charset=UTF-8';
    }
    final cookie = mergedCookieHeader();
    if (cookie.isNotEmpty) headers['Cookie'] = cookie;
    if (extra != null) headers.addAll(extra);
    return headers;
  }

  Future<Map<String, dynamic>> getEnvelope(
    String path, {
    String base = apiBase,
    Map<String, String> query = const {},
    bool signWbi = false,
    Map<String, String>? headers,
    bool skipBootstrap = false,
  }) async {
    if (!skipBootstrap) await bootstrapIfNeeded();
    String qs;
    if (signWbi) {
      qs = await WBISigner.shared.sign(query);
    } else {
      qs = encodeSortedQuery(query);
    }
    final url = qs.isEmpty ? '$base$path' : '$base$path?$qs';
    try {
      final res = await _dio.get<dynamic>(
        url,
        options: Options(headers: _buildHeaders(headers)),
      );
      return _unwrapStatusAndJson(res);
    } on DioException catch (e) {
      throw APIError(-1, e.message ?? '网络请求失败');
    }
  }

  Future<dynamic> getData(
    String path, {
    String base = apiBase,
    Map<String, String> query = const {},
    bool signWbi = false,
    Map<String, String>? headers,
  }) async {
    final env = await getEnvelope(
      path,
      base: base,
      query: query,
      signWbi: signWbi,
      headers: headers,
    );
    return _unwrapEnvelope(env);
  }

  Future<dynamic> getPlayUrlData(
    String path, {
    String base = apiBase,
    required Map<String, String> query,
  }) async {
    await bootstrapIfNeeded();
    final q = Map<String, String>.from(query);
    if (!hasSessData) {
      q['try_look'] = '1';
    } else {
      q.remove('try_look');
    }
    final qs = await WBISigner.shared.sign(q);
    final url = '$base$path?$qs';
    try {
      final res = await _dio.get<dynamic>(
        url,
        options: Options(headers: _buildHeaders(null)),
      );
      return _unwrapEnvelope(_unwrapStatusAndJson(res));
    } on DioException catch (e) {
      throw APIError(-1, e.message ?? '网络请求失败');
    }
  }

  Future<dynamic> postForm(
    String path, {
    String base = apiBase,
    Map<String, String> fields = const {},
    Map<String, String>? headers,
    bool allowEmptyData = false,
  }) async {
    await bootstrapIfNeeded();
    final form = Map<String, String>.from(fields);
    final jct = csrf;
    if (jct != null && jct.isNotEmpty) {
      form.putIfAbsent('csrf', () => jct);
      if (base.contains('live.bilibili.com') || base.contains('api.vc.bilibili.com')) {
        form.putIfAbsent('csrf_token', () => jct);
      }
    }
    final body = encodeSortedQuery(form);
    try {
      final res = await _dio.post<dynamic>(
        '$base$path',
        data: body,
        options: Options(headers: _buildHeaders(headers, isPost: true)),
      );
      final env = _unwrapStatusAndJson(res);
      return _unwrapEnvelope(env, allowEmptyData: allowEmptyData);
    } on DioException catch (e) {
      throw APIError(-1, e.message ?? '网络请求失败');
    }
  }

  Future<dynamic> postJson(
    String path, {
    String base = apiBase,
    Map<String, String> query = const {},
    required Map<String, dynamic> body,
    Map<String, String>? headers,
    bool allowEmptyData = false,
  }) async {
    await bootstrapIfNeeded();
    final q = Map<String, String>.from(query);
    final jct = csrf;
    if (jct != null && jct.isNotEmpty) {
      q.putIfAbsent('csrf', () => jct);
    }
    final qs = encodeSortedQuery(q);
    final url = qs.isEmpty ? '$base$path' : '$base$path?$qs';
    try {
      final res = await _dio.post<dynamic>(
        url,
        data: body,
        options: Options(
          headers: _buildHeaders({
            'Content-Type': 'application/json; charset=UTF-8',
            ...?headers,
          }, isPost: true),
        ),
      );
      final env = _unwrapStatusAndJson(res);
      return _unwrapEnvelope(env, allowEmptyData: allowEmptyData);
    } on DioException catch (e) {
      throw APIError(-1, e.message ?? '网络请求失败');
    }
  }

  Future<List<int>> getBytes(
    String url, {
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    await bootstrapIfNeeded();
    try {
      final res = await _dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          headers: _buildHeaders(headers),
          receiveTimeout: timeout ?? const Duration(seconds: 12),
        ),
      );
      final status = res.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        throw APIError(status, '服务异常 ($status)');
      }
      return res.data ?? const [];
    } on DioException catch (e) {
      throw APIError(-1, e.message ?? '网络请求失败');
    }
  }

  Future<dynamic> getRawJson(
    String url, {
    Map<String, String>? headers,
    Duration? timeout,
    bool sendCookie = true,
  }) async {
    final hdrs = sendCookie
        ? _buildHeaders(headers)
        : <String, String>{
            'User-Agent': BiliHeaders.userAgent,
            'Referer': BiliHeaders.referer,
            ...?headers,
          };
    try {
      final res = await _dio.get<dynamic>(
        url,
        options: Options(
          headers: hdrs,
          receiveTimeout: timeout ?? const Duration(seconds: 10),
        ),
      );
      final status = res.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        throw APIError(status, '服务异常 ($status)');
      }
      return res.data;
    } on DioException catch (e) {
      throw APIError(-1, e.message ?? '网络请求失败');
    }
  }

  Future<int?> probeLatencyMs(String host) async {
    final clean = host.trim().replaceAll(RegExp(r'^https?://'), '').split('/').first;
    if (clean.isEmpty) return null;
    final sw = Stopwatch()..start();
    try {
      await _dio.head<void>(
        'https://$clean/',
        options: Options(
          headers: {'Referer': BiliHeaders.referer, 'User-Agent': BiliHeaders.userAgent},
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          validateStatus: (_) => true,
        ),
      );
      sw.stop();
      return sw.elapsedMilliseconds;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _unwrapStatusAndJson(Response<dynamic> res) {
    final status = res.statusCode ?? 0;
    if (status == 412) {
      throw const APIError(412, '请求被拦截，请稍后再试');
    }
    if (status < 200 || status >= 300) {
      throw APIError(status, '服务异常（$status）');
    }
    final data = res.data;
    if (data is Map<String, dynamic>) return data;
    throw const APIError(-1, '响应格式异常');
  }

  dynamic _unwrapEnvelope(Map<String, dynamic> env,
      {bool allowEmptyData = false}) {
    final code = (env['code'] is num) ? (env['code'] as num).toInt() : -1;
    if (code != 0) {
      final msg = (env['message'] ?? env['msg'] ?? '请求失败').toString();
      throw APIError(code, msg);
    }
    final payload = env['data'] ?? env['result'];
    if (payload == null) {
      if (allowEmptyData) return null;
      throw APIError.emptyData;
    }
    return payload;
  }
}
