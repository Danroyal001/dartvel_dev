// A camera box an application keeps -- in a signal, a field -- needs a type,
// and DVBox's own type argument is the item type of a list box, which a camera
// has none of. DVCameraBox is that type, so no application has to invent one
// (Never and Object? both read as "nothing" to the next person).
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a kept camera box has a type of its own and its camera', () {
    final DVCameraBox box = DVCameraBox.camera(controls: DVCameraControls.none);
    final DVBox<DVCameraController> same = box;
    expect(same.camera, isA<DVCameraController>());
  });
}
