import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_clock/features/speaker/cast_frame.dart';

void main() {
  test('frame round-trips and carries a big-endian length prefix', () {
    const ns = 'urn:x-cast:com.google.cast.receiver';
    final frame = encodeCastFrame('sender-0', 'receiver-0', ns, {'type': 'GET_STATUS', 'requestId': 1, 'n': 'é' * 200});
    expect(ByteData.sublistView(frame).getUint32(0), frame.length - 4);
    final (gotNs, json) = decodeCastMessage(frame.sublist(4))!;
    expect(gotNs, ns);
    expect(json['type'], 'GET_STATUS');
    expect(json['n'], 'é' * 200);
  });
}
