import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Tuya local protocol 3.3 (AES-128-ECB + CRC32) over TCP 6668, plus UDP discovery beacons.
/// ponytail: 3.3 only. 3.4 needs session-key negotiation (HMAC-SHA256) that cannot be verified
/// without a 3.4 plug; add it in [tuyaRequest] if a plug reports it. 3.5 (AES-GCM) likewise.
const tuyaDpQuery = 10, tuyaControl = 7, tuyaStatusPush = 8;
const _prefix = 0x000055AA, _suffix = 0x0000AA55;
final _verHeader = Uint8List.fromList([...utf8.encode('3.3'), ...List.filled(12, 0)]);

Uint8List tuyaAes(Uint8List key, Uint8List data, {required bool encrypt}) {
  final c = PaddedBlockCipherImpl(PKCS7Padding(), ECBBlockCipher(AESEngine()))
    ..init(encrypt, PaddedBlockCipherParameters(KeyParameter(key), null));
  return c.process(data);
}

Uint8List _key(String localKey) {
  final k = utf8.encode(localKey);
  if (k.length != 16) throw const FormatException('Local key must be 16 characters');
  return Uint8List.fromList(k);
}

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int crc32(List<int> b) {
  var c = 0xFFFFFFFF;
  for (final x in b) {
    c = _crcTable[(c ^ x) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

/// Request frame: prefix, seq, cmd, len, [3.3 header for CONTROL] + AES(payload), CRC32, suffix.
Uint8List tuyaEncode(int seq, int cmd, Uint8List payload, String localKey) {
  final enc = tuyaAes(_key(localKey), payload, encrypt: true);
  final body = [if (cmd == tuyaControl) ..._verHeader, ...enc];
  final b = BytesBuilder()
    ..add((ByteData(16)
          ..setUint32(0, _prefix)
          ..setUint32(4, seq)
          ..setUint32(8, cmd)
          ..setUint32(12, body.length + 8))
        .buffer
        .asUint8List())
    ..add(body);
  final head = b.toBytes();
  return Uint8List.fromList([
    ...head,
    ...(ByteData(8)
          ..setUint32(0, crc32(head))
          ..setUint32(4, _suffix))
        .buffer
        .asUint8List(),
  ]);
}

typedef TuyaFrame = ({int seq, int cmd, int retcode, Uint8List data});

/// Length of the first complete frame in [b], or null if more bytes are needed.
int? _frameLen(Uint8List b) {
  if (b.length < 16) return null;
  final bd = ByteData.sublistView(b);
  if (bd.getUint32(0) != _prefix) throw const FormatException('Bad Tuya frame prefix');
  final n = 16 + bd.getUint32(12);
  return b.length >= n ? n : null;
}

/// Decodes one whole frame: checks prefix, CRC and suffix, strips retcode / version header, decrypts.
TuyaFrame tuyaDecode(Uint8List frame, String localKey) {
  final n = _frameLen(frame);
  if (n == null || n != frame.length || n < 24) throw const FormatException('Bad Tuya frame length');
  final bd = ByteData.sublistView(frame);
  if (bd.getUint32(n - 4) != _suffix) throw const FormatException('Bad Tuya frame suffix');
  if (bd.getUint32(n - 8) != crc32(frame.sublist(0, n - 8))) throw const FormatException('Bad Tuya CRC');
  var p = frame.sublist(16, n - 8);
  var ret = 0;
  if (p.length >= 4) {
    final r = ByteData.sublistView(p).getUint32(0);
    if (r < 256) {
      ret = r;
      p = p.sublist(4);
    }
  }
  if (p.length >= 3 && utf8.decode(p.sublist(0, 3), allowMalformed: true) == '3.3') p = p.sublist(15);
  return (
    seq: bd.getUint32(4),
    cmd: bd.getUint32(8),
    retcode: ret,
    data: p.isEmpty ? p : tuyaAes(_key(localKey), Uint8List.fromList(p), encrypt: false),
  );
}

/// One short TCP session: send a command, return the decoded JSON of the reply (null = empty ack).
Future<Map<String, dynamic>?> tuyaRequest(
  String ip,
  String devId,
  String localKey,
  int cmd,
  Map<String, Object?> json, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final s = await Socket.connect(ip, 6668, timeout: timeout);
  try {
    s.add(tuyaEncode(1, cmd, Uint8List.fromList(utf8.encode(jsonEncode(json))), localKey));
    var buf = Uint8List(0);
    await for (final chunk in s.timeout(timeout)) {
      buf = Uint8List.fromList([...buf, ...chunk]);
      for (var n = _frameLen(buf); n != null; n = _frameLen(buf)) {
        final f = tuyaDecode(buf.sublist(0, n), localKey);
        buf = buf.sublist(n);
        if (f.cmd != cmd && !(cmd == tuyaControl && f.cmd == tuyaStatusPush)) continue;
        if (f.retcode != 0) throw StateError('Tuya retcode ${f.retcode}');
        return f.data.isEmpty ? null : jsonDecode(utf8.decode(f.data)) as Map<String, dynamic>;
      }
    }
    throw const SocketException('Connection closed without reply');
  } finally {
    s.destroy();
  }
}

Future<Map<String, dynamic>?> tuyaStatus(String ip, String id, String key) =>
    tuyaRequest(ip, id, key, tuyaDpQuery, {'gwId': id, 'devId': id});

Future<void> tuyaSetSwitch(String ip, String id, String key, bool on) => tuyaRequest(
      ip, id, key, tuyaControl,
      {'devId': id, 'uid': id, 't': '${DateTime.now().millisecondsSinceEpoch ~/ 1000}', 'dps': {'1': on}});

final _udpKey = MD5Digest().process(Uint8List.fromList(utf8.encode('yGAdlopoPVldABfn')));

/// Discovery beacon: 6666 is plain JSON, 6667 is AES-ECB with md5("yGAdlopoPVldABfn"). No CRC check.
({String ip, String id, String version})? parseBeacon(Uint8List b) {
  try {
    if (b.length < 28) return null;
    final p = b.sublist(20, b.length - 8);
    String text;
    try {
      text = utf8.decode(p);
      if (!text.trimLeft().startsWith('{')) throw const FormatException();
    } on FormatException {
      text = utf8.decode(tuyaAes(_udpKey, Uint8List.fromList(p), encrypt: false));
    }
    final j = jsonDecode(text) as Map;
    return (ip: j['ip'] as String, id: j['gwId'] as String, version: '${j['version']}');
  } catch (_) {
    return null;
  }
}

/// Listens on UDP 6666 and 6667 for [window]; returns {gwId: (ip, version)}.
Future<Map<String, ({String ip, String version})>> tuyaScan({Duration window = const Duration(seconds: 6)}) async {
  final found = <String, ({String ip, String version})>{};
  final socks = <RawDatagramSocket>[];
  for (final port in const [6666, 6667]) {
    try {
      final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port, reuseAddress: true);
      s.listen((e) {
        if (e != RawSocketEvent.read) return;
        final d = s.receive();
        final r = d == null ? null : parseBeacon(d.data);
        if (r != null) found[r.id] = (ip: r.ip, version: r.version);
      });
      socks.add(s);
    } on SocketException {
      // port busy (e.g. firewall or another listener): scan with what we have
    }
  }
  await Future<void>.delayed(window);
  for (final s in socks) {
    s.close();
  }
  return found;
}
