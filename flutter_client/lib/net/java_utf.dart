// 자바 DataOutputStream.writeUTF / DataInputStream.readUTF와 같은 모양으로 바이트를 만들고 읽는다.
import 'dart:typed_data';

/// 한 메시지를 writeUTF 모양의 바이트로 만든다.
Uint8List writeUtf(String s) {
  final body = BytesBuilder(copy: false);
  for (final c in s.codeUnits) {
    if (c >= 0x01 && c <= 0x7F) {
      body.addByte(c);
    } else if (c <= 0x7FF) {
      body.addByte(0xC0 | (c >> 6));
      body.addByte(0x80 | (c & 0x3F));
    } else {
      body.addByte(0xE0 | (c >> 12));
      body.addByte(0x80 | ((c >> 6) & 0x3F));
      body.addByte(0x80 | (c & 0x3F));
    }
  }
  final bytes = body.toBytes();
  if (bytes.length > 0xFFFF) throw ArgumentError('메시지가 너무 길어요 (${bytes.length}바이트)');
  final out = Uint8List(bytes.length + 2);
  out[0] = bytes.length >> 8;
  out[1] = bytes.length & 0xFF;
  out.setRange(2, out.length, bytes);
  return out;
}

/// 자바식 UTF-8 바이트를 문자열로 바꾼다.
String decodeUtf(List<int> b) {
  final units = <int>[];
  var i = 0;
  while (i < b.length) {
    final x = b[i];
    if (x < 0x80) {
      units.add(x);
      i += 1;
    } else if ((x & 0xE0) == 0xC0) {
      units.add(((x & 0x1F) << 6) | (b[i + 1] & 0x3F));
      i += 2;
    } else {
      units.add(((x & 0x0F) << 12) | ((b[i + 1] & 0x3F) << 6) | (b[i + 2] & 0x3F));
      i += 3;
    }
  }
  return String.fromCharCodes(units);
}

/// 소켓에서 조각조각 들어오는 바이트를 모아 두었다가, 메시지 하나가 다 모이면 꺼내 준다.
class UtfReader {
  final _buf = <int>[];

  /// 새로 받은 바이트를 넣고, 완성된 메시지들을 돌려준다.
  List<String> add(List<int> chunk) {
    _buf.addAll(chunk);
    final out = <String>[];
    while (_buf.length >= 2) {
      final len = (_buf[0] << 8) | _buf[1];
      if (_buf.length < 2 + len) break; // 아직 덜 왔다
      out.add(decodeUtf(_buf.sublist(2, 2 + len)));
      _buf.removeRange(0, 2 + len);
    }
    return out;
  }
}
