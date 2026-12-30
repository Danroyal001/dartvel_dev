// A typedef, members and a class the type-flow stage removes. gen_kernel
// never names them; written out for the Rust stage they are named, and the
// names must not reach the kernel the driver writes (whole_kernel.rs).

typedef Handler = void Function(String);
typedef Unused = int Function();

abstract class Shape {
  double area();
  double unusedPerimeter();
}

class Square implements Shape {
  Square(this.side);
  final double side;
  int _neverRead = 0;
  double area() => side * side;
  double unusedPerimeter() => 4 * side;
  void _private() => _neverRead++;
}

class NeverMade {
  void method() {}
}

void run(Handler h) => h('x');

void main(List<String> args) {
  final Shape s = Square(args.length + 2.0);
  run((v) => print('$v ${s.area()}'));
}
