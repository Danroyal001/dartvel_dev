// A transformer oracle program (not a mirrored file; see ../../../README.md,
// "The transformer oracle"): `Plain.decode` and `WithReviver.decode` are
// called through `Codec2.decode`, so the signature shaker has one set of
// parameter facts for the selector. `reviver` is never passed, so it can
// be eliminated, which makes the shaker transform every member of the
// selector, `Plain.decode` included, though it has no `reviver` and
// nothing about it changes; transforming it empties its summary, so `input`
// loses the unchecked mark the analysis gave it (29 Dec 2026: the port
// only looked at the member's own parameters, kept the mark, and the
// dartvel.dev server's kernel differed from upstream's in
// `Base64Codec.decode`, which shares `decode` with `JsonCodec.decode`).
abstract class Codec2<T> {
  T decode(T input);
}

class Plain extends Codec2<String> {
  @override
  String decode(String input) => input;
}

class WithReviver extends Codec2<String> {
  @override
  String decode(String input, {String Function(String)? reviver}) =>
      reviver == null ? input : reviver(input);
}

void main() {
  final List<Codec2<String>> codecs = <Codec2<String>>[Plain(), WithReviver()];
  for (final Codec2<String> codec in codecs) {
    print(codec.decode('text'));
  }
}
