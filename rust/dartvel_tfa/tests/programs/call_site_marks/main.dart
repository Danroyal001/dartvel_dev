// The call-site annotator marks `box.put(...)` before the stage (put has a
// generic-covariant parameter). The signature shaker then drops the unused
// parameter, so the annotator's second run no longer marks the call; the
// SDK's kernel keeps the first mark, and the Rust stage's must too.

class Box<T> {
  T? last;

  void put(T value, int times) {
    for (var i = 0; i < times; i++) {
      print('put');
    }
  }

  void keep(T value) {
    last = value;
  }
}

class Shelf<T extends num> {
  final List<T> items = <T>[];

  void add(T item) {
    items.add(item);
  }
}

void main(List<String> arguments) {
  final Box<num> box = arguments.isEmpty ? Box<int>() : Box<double>();
  box.put(1, arguments.length);
  box.keep(2);
  final Shelf<num> shelf = Shelf<int>();
  shelf.add(3);
  print('${box.last} ${shelf.items}');
}
