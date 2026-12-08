import 'dart:convert';
import 'dart:typed_data';

/// One length-prefixed CastMessage frame (CASTV2, string payload).
Uint8List encodeCastFrame(String source, String dest, String ns, Map<String, Object?> json) {
  final b = BytesBuilder();
  void varint(int v) {
    while (v >= 0x80) {
      b.addByte((v & 0x7f) | 0x80);
      v >>= 7;
    }
    b.addByte(v);
  }

  void str(int field, String s) {
    final u = utf8.encode(s);
    varint(field << 3 | 2);
    varint(u.length);
    b.add(u);
  }

  varint(1 << 3);
  varint(0); // protocol_version = CASTV2_1_0
  str(2, source);
  str(3, dest);
  str(4, ns);
  varint(5 << 3);
  varint(0); // payload_type = STRING
  str(6, jsonEncode(json));
  final body = b.takeBytes();
  return Uint8List(4 + body.length)
    ..buffer.asByteData().setUint32(0, body.length) // big-endian
    ..setRange(4, 4 + body.length, body);
}

/// Returns (namespace, json) or null for binary/unknown frames.
(String, Map<String, dynamic>)? decodeCastMessage(Uint8List m) {
  var i = 0;
  String? ns, payload;
  int varint() {
    var r = 0, s = 0, b = 0;
    do {
      b = m[i++];
      r |= (b & 0x7f) << s;
      s += 7;
    } while (b & 0x80 != 0);
    return r;
  }

  while (i < m.length) {
    final key = varint();
    if (key & 7 == 0) {
      varint(); // enums
      continue;
    }
    final len = varint();
    final v = m.sublist(i, i += len);
    if (key >> 3 == 4) ns = utf8.decode(v);
    if (key >> 3 == 6) payload = utf8.decode(v);
  }
  if (ns == null || payload == null) return null;
  return (ns, jsonDecode(payload) as Map<String, dynamic>);
}
