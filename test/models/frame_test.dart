import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';

void main() {
  test('fromJson/toJson round-trip', () {
    final frame = Frame.fromJson({'id': 3, 'name': 'Living room'});

    expect(frame.id, 3);
    expect(frame.name, 'Living room');
    expect(frame.toJson(), {'id': 3, 'name': 'Living room'});
  });
}
