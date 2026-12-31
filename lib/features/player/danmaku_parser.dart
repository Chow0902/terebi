import 'dart:convert';
import 'dart:typed_data';
import '../../core/models/media_models.dart';

/// Pure-Dart protobuf wire-format decoder for Bilibili `DmSegMobileReply`.
/// Outer field 1 (wire 2, repeated length-delimited) -> `DanmakuElem`:
///   1: id (varint int64)
///   2: progress ms (varint int32)
///   3: mode (varint int32)
///   4: fontSize (varint int32)
///   5: color (varint uint32)
///   6: midHash (utf-8 string)
///   7: content (utf-8 string)
///   9: weight (varint int32)
///  11: pool (varint int32)
class DanmakuParser {
  DanmakuParser._();

  static List<DanmakuItem> parseSegment(List<int> rawBytes) {
    if (rawBytes.isEmpty) return const [];
    final bytes = rawBytes is Uint8List ? rawBytes : Uint8List.fromList(rawBytes);
    final items = <DanmakuItem>[];
    var offset = 0;

    while (offset < bytes.length) {
      final tagRead = _readVarint(bytes, offset);
      if (tagRead == null) break;
      final tag = tagRead.$1;
      offset = tagRead.$2;
      final fieldNo = tag >> 3;
      final wireType = tag & 0x07;

      if (fieldNo == 1 && wireType == 2) {
        final lenRead = _readVarint(bytes, offset);
        if (lenRead == null) break;
        final len = lenRead.$1;
        offset = lenRead.$2;
        if (len < 0 || offset + len > bytes.length) break;
        final elem = _parseElem(bytes, offset, offset + len);
        if (elem != null) items.add(elem);
        offset += len;
      } else {
        final next = _skipField(bytes, offset, wireType);
        if (next == null) break;
        offset = next;
      }
    }

    items.sort((a, b) => a.progressMs.compareTo(b.progressMs));
    return items;
  }

  static DanmakuItem? _parseElem(Uint8List bytes, int start, int end) {
    var offset = start;
    var id = 0;
    var progressMs = -1;
    var mode = 0;
    var fontSize = 25;
    var color = 0xFFFFFF;
    var midHash = '';
    var content = '';
    var weight = 0;
    var pool = 0;

    while (offset < end) {
      final tagRead = _readVarint(bytes, offset, limit: end);
      if (tagRead == null) break;
      final tag = tagRead.$1;
      offset = tagRead.$2;
      final fieldNo = tag >> 3;
      final wireType = tag & 0x07;

      if (wireType == 0) {
        final valRead = _readVarint(bytes, offset, limit: end);
        if (valRead == null) break;
        final v = valRead.$1;
        offset = valRead.$2;
        switch (fieldNo) {
          case 1:
            id = v;
            break;
          case 2:
            progressMs = v;
            break;
          case 3:
            mode = v;
            break;
          case 4:
            fontSize = v;
            break;
          case 5:
            color = v & 0xFFFFFF;
            break;
          case 9:
            weight = v;
            break;
          case 11:
            pool = v;
            break;
        }
      } else if (wireType == 2) {
        final lenRead = _readVarint(bytes, offset, limit: end);
        if (lenRead == null) break;
        final len = lenRead.$1;
        offset = lenRead.$2;
        if (len < 0 || offset + len > end) break;
        if (fieldNo == 6 || fieldNo == 7) {
          final text = utf8.decode(
            bytes.sublist(offset, offset + len),
            allowMalformed: true,
          );
          if (fieldNo == 6) {
            midHash = text;
          } else {
            content = text;
          }
        }
        offset += len;
      } else {
        final next = _skipField(bytes, offset, wireType, limit: end);
        if (next == null) break;
        offset = next;
      }
    }

    if (content.isEmpty || progressMs < 0 || mode < 1 || mode > 6) {
      return null;
    }

    return DanmakuItem(
      id: id,
      progressMs: progressMs,
      mode: mode,
      fontSize: fontSize,
      color: color,
      midHash: midHash,
      content: content,
      weight: weight,
      pool: pool,
    );
  }

  static (int, int)? _readVarint(Uint8List bytes, int offset, {int? limit}) {
    final end = limit ?? bytes.length;
    var result = 0;
    var shift = 0;
    var pos = offset;
    while (pos < end) {
      final b = bytes[pos++];
      if (shift < 63) {
        result |= (b & 0x7F) << shift;
      }
      if ((b & 0x80) == 0) {
        return (result, pos);
      }
      shift += 7;
      if (shift > 70) return null;
    }
    return null;
  }

  static int? _skipField(Uint8List bytes, int offset, int wireType, {int? limit}) {
    final end = limit ?? bytes.length;
    switch (wireType) {
      case 0:
        return _readVarint(bytes, offset, limit: end)?.$2;
      case 1:
        return offset + 8 <= end ? offset + 8 : null;
      case 2:
        final lenRead = _readVarint(bytes, offset, limit: end);
        if (lenRead == null) return null;
        final next = lenRead.$2 + lenRead.$1;
        return next <= end ? next : null;
      case 5:
        return offset + 4 <= end ? offset + 4 : null;
      default:
        return null;
    }
  }
}
