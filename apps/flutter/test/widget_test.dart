import 'package:flutter_test/flutter_test.dart';
import 'package:lens_flutter/lab.dart';

void main() {
  test('xorshift32 sort checksum matches the spec', () {
    final values = generateXorshift32()..sort();
    expect(checksum(values), '1310 / 2146139053 / 4294962121');
  });
}
