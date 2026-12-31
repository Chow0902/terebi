import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../core/models/media_models.dart';
import '../../core/network/bili_api_media.dart';
import '../../core/network/bili_http.dart';

class LiveDanmakuClient {
  LiveDanmakuClient({
    required this.roomId,
    required this.onMessage,
    this.onPopularity,
    this.onPreparing,
  });

  final int roomId;
  final void Function(LiveChatMessage message) onMessage;
  final void Function(int count)? onPopularity;
  final void Function()? onPreparing;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeat;
  bool _disposed = false;
  int _attempt = 0;

  static const List<int> _backoffSeconds = [1, 2, 4, 8, 15, 30];

  Future<void> start() async {
    _disposed = false;
    await _connect();
  }

  Future<void> _connect() async {
    if (_disposed) return;
    try {
      final auth = await BiliApiMedia.liveDanmuInfo(roomId);
      if (_disposed) return;
      final host = auth.hosts[_attempt % auth.hosts.length];
      final uri = Uri.parse('wss://${host.host}:${host.wssPort}/sub');
      _channel = WebSocketChannel.connect(uri);
      await _channel!.ready;

      final authPayload = jsonEncode({
        'uid': BiliHttp.shared.currentUid,
        'roomid': roomId,
        'protover': 2, // zlib RFC 1950
        'platform': 'web',
        'type': 2,
        'key': auth.token,
      });
      _sendPacket(7, 1, utf8.encode(authPayload));

      _sub = _channel!.stream.listen(
        (event) {
          if (event is List<int>) {
            _handleBytes(Uint8List.fromList(event), depth: 0);
          }
        },
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
      );

      _attempt = 0;
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
        _sendPacket(2, 1, utf8.encode('[object Object]'));
      });
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _sendPacket(int op, int ver, List<int> body) {
    if (_channel == null || _disposed) return;
    final total = 16 + body.length;
    final data = ByteData(total);
    data.setUint32(0, total, Endian.big);
    data.setUint16(4, 16, Endian.big);
    data.setUint16(6, ver, Endian.big);
    data.setUint32(8, op, Endian.big);
    data.setUint32(12, 1, Endian.big);
    final out = data.buffer.asUint8List();
    out.setRange(16, total, body);
    try {
      _channel!.sink.add(out);
    } catch (_) {}
  }

  void _handleBytes(Uint8List bytes, {required int depth}) {
    if (depth > 4 || bytes.length < 16) return;
    var offset = 0;
    while (offset + 16 <= bytes.length) {
      final bd = ByteData.sublistView(bytes, offset, offset + 16);
      final totalLen = bd.getUint32(0, Endian.big);
      final headerLen = bd.getUint16(4, Endian.big);
      final ver = bd.getUint16(6, Endian.big);
      final op = bd.getUint32(8, Endian.big);
      if (totalLen < headerLen || offset + totalLen > bytes.length) break;
      final body = bytes.sublist(offset + headerLen, offset + totalLen);
      offset += totalLen;

      if (op == 8) {
        _sendPacket(2, 1, utf8.encode('[object Object]'));
      } else if (op == 3 && body.length >= 4) {
        final pop = ByteData.sublistView(body).getUint32(0, Endian.big);
        onPopularity?.call(pop);
      } else if (op == 5) {
        if (ver == 2) {
          try {
            final inflated = zlib.decode(body);
            if (inflated.length <= 4 * 1024 * 1024) {
              _handleBytes(Uint8List.fromList(inflated), depth: depth + 1);
            }
          } catch (_) {}
        } else if (ver == 0) {
          _handleJsonCommand(utf8.decode(body, allowMalformed: true));
        }
      }
    }
  }

  void _handleJsonCommand(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) return;
      final cmd = (decoded['cmd'] ?? '').toString();
      if (cmd == 'DANMU_MSG' || cmd.startsWith('DANMU_MSG:')) {
        final info = decoded['info'];
        if (info is List && info.length >= 3) {
          final meta = info[0];
          final color = (meta is List && meta.length >= 4 && meta[3] is num)
              ? ((meta[3] as num).toInt() | 0xFF000000)
              : 0xFFFFFFFF;
          final msgText = (info[1] ?? '').toString();
          final userList = info[2];
          final user = (userList is List && userList.length >= 2)
              ? (userList[1] ?? '').toString()
              : '';
          if (msgText.isNotEmpty) {
            onMessage(LiveChatMessage(
              id: '${DateTime.now().microsecondsSinceEpoch}_$msgText',
              user: user,
              text: msgText,
              color: color,
            ));
          }
        }
      } else if (cmd == 'SUPER_CHAT_MESSAGE' || cmd == 'SUPER_CHAT_MESSAGE_JPN') {
        final data = decoded['data'];
        if (data is Map<String, dynamic>) {
          final user = ((data['user_info'] as Map<String, dynamic>?)?['uname'] ?? '')
              .toString();
          final msg = (data['message'] ?? '').toString();
          final price = (data['price'] is num) ? (data['price'] as num).toInt() : 0;
          if (msg.isNotEmpty) {
            onMessage(LiveChatMessage(
              id: 'sc_${data['id'] ?? DateTime.now().microsecondsSinceEpoch}',
              user: user,
              text: msg,
              price: price,
              isSuperChat: true,
              color: 0xFFFFD60A,
            ));
          }
        }
      } else if (cmd == 'WATCHED_CHANGE') {
        final data = decoded['data'];
        if (data is Map<String, dynamic> && data['num'] is num) {
          onPopularity?.call((data['num'] as num).toInt());
        }
      } else if (cmd == 'PREPARING') {
        onPreparing?.call();
      }
    } catch (_) {}
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _cleanupSocket();
    final wait = _backoffSeconds[_attempt.clamp(0, _backoffSeconds.length - 1)];
    _attempt++;
    Timer(Duration(seconds: wait), () {
      if (!_disposed) _connect();
    });
  }

  void _cleanupSocket() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  void dispose() {
    _disposed = true;
    _cleanupSocket();
  }
}
