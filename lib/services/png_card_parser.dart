import 'dart:convert';
import 'dart:typed_data';

/// 纯 Dart 解析 SillyTavern PNG 角色卡的 `tEXt` chunk（支持 V3 `ccv3` 与 V1/V2 `chara`）。
class PngCardParser {
  static const _pngSignature = <int>[137, 80, 78, 71, 13, 10, 26, 10];

  static bool isPng(Uint8List bytes) {
    if (bytes.length < 8) return false;
    for (var i = 0; i < 8; i++) {
      if (bytes[i] != _pngSignature[i]) return false;
    }
    return true;
  }

  static Map<String, dynamic> parsePngCard(Uint8List bytes) {
    if (!isPng(bytes)) {
      throw const FormatException('文件不是有效的 PNG 图片');
    }

    final data = ByteData.sublistView(bytes);
    var offset = 8;
    String? ccv3Base64;
    String? charaBase64;

    while (offset + 8 <= bytes.length) {
      final length = data.getUint32(offset, Endian.big);
      final type = ascii.decode(bytes.sublist(offset + 4, offset + 8));
      final chunkStart = offset + 8;
      final chunkEnd = chunkStart + length;

      if (chunkEnd > bytes.length) break;

      if (type == 'tEXt') {
        final chunkBytes = bytes.sublist(chunkStart, chunkEnd);
        final nullIdx = chunkBytes.indexOf(0);
        if (nullIdx > 0 && nullIdx < chunkBytes.length - 1) {
          final keyword =
              latin1.decode(chunkBytes.sublist(0, nullIdx)).toLowerCase();
          final value = latin1.decode(chunkBytes.sublist(nullIdx + 1)).trim();
          if (keyword == 'ccv3') {
            ccv3Base64 = value;
          } else if (keyword == 'chara') {
            charaBase64 = value;
          }
        }
      } else if (type == 'IEND') {
        break;
      }

      // 跳过 chunk 数据与 4 字节 CRC
      offset = chunkEnd + 4;
    }

    final targetBase64 = ccv3Base64 ?? charaBase64;
    if (targetBase64 == null || targetBase64.isEmpty) {
      throw const FormatException(
        '图片中未找到 SillyTavern 角色卡数据（可能已被微信/QQ压缩，请发送原图或文件）',
      );
    }

    final normalized = base64.normalize(targetBase64.replaceAll(RegExp(r'\s+'), ''));
    final decodedBytes = base64Decode(normalized);
    final jsonStr = utf8.decode(decodedBytes);
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('角色卡 JSON 格式异常');
    }
    return decoded;
  }
}
