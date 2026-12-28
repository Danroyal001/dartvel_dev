import 'package:dartvel_cli/src/dv/lowering.dart';
import 'package:test/test.dart';

/// Lowers [dv] and returns the Dart, failing on any .dv error.
String lower(String dv) {
  final result = lowerDv(dv, path: 'lib/sample.dv');
  expect(result.errors, isEmpty, reason: result.errors.join('\n'));
  return result.dart;
}

/// The output without the generated header line.
String body(String dart) => dart.substring(dart.indexOf('\n') + 1);

void main() {
  group('plain Dart', () {
    test('a Dart file renamed to .dv lowers to itself, byte for byte', () {
      const dart = '''
import 'dart:math';

/// Doc.
class Point {
  const Point(this.x, this.y);
  final int x;
  final int y;
  int get sum => x + y; // the sum
}

void main() {
  final values = [1, 2, 3]..add(4);
  print(values.map((v) => v * 2).toList());
  print(max(1, 2) | 4);
}
''';
      expect(body(lower(dart)), dart);
    });

    test('the header names the .dv file and says not to edit', () {
      expect(
        lower('int x = 1;\n').split('\n').first,
        '// Generated from sample.dv by dartvel. Do not edit.',
      );
    });
  });

  group('optional semicolons', () {
    test('come back at line ends', () {
      expect(
        body(lower('int x = 1\nvoid f() {\n  print(x)\n}\n')),
        'int x = 1;\nvoid f() {\n  print(x);\n}\n',
      );
    });
  });

  group('data class', () {
    test('lowers to a final class with a primary constructor and value '
        'members', () {
      final dart = lower('data class User(String name, int age)\n');
      expect(
        dart,
        contains(
          'final class const User(final String name, '
          'final int age) {',
        ),
      );
      expect(dart, contains('bool operator ==(Object other) =>'));
      expect(dart, contains('int get hashCode => Object.hash(name, age);'));
      expect(
        dart,
        contains(
          "String toString() => 'User(name: \$name, "
          "age: \$age)';",
        ),
      );
      expect(dart, contains('User copyWith({String? name, int? age})'));
      expect(dart, isNot(contains('data class')));
    });

    test('keeps the body the class declares', () {
      final dart = lower(
        'data class User(String name) {\n'
        '  String get greeting => "hi \$name"\n'
        '}\n',
      );
      expect(dart, contains('String get greeting => "hi \$name";'));
    });

    test('a nullable field can be set to null through copyWith', () {
      final dart = lower('data class User(String name, {String? email})\n');
      expect(dart, contains('Object? email = _dvAbsent'));
      expect(dart, contains('const Object _dvAbsent = Object();'));
    });

    test('a field declared var is an error at its line', () {
      final result = lowerDv('int a = 0\ndata class User(var String name)\n');
      expect(result.errors.single.code, 'dv_data_class_var');
      expect(result.errors.single.line, 2);
    });
  });

  group('tagged unions', () {
    test('typedef with cases lowers to a sealed class and final cases', () {
      final dart = lower(
        'typedef Shape = Circle(double radius) | Square(double side)\n',
      );
      expect(dart, contains('sealed class Shape {\n  const Shape();\n}'));
      expect(
        dart,
        contains(
          'final class const Circle(final double radius) '
          'extends Shape {',
        ),
      );
      expect(
        dart,
        contains(
          'final class const Square(final double side) '
          'extends Shape {',
        ),
      );
    });

    test('cases inside a sealed class keep its other members', () {
      final dart = lower('''
sealed class Result<T> {
  case Ok<T>(T value)
  case Err(String message)

  bool get isOk => this is Ok<T>
}
''');
      expect(dart, contains('sealed class Result<T> {\n  const Result();'));
      expect(dart, contains('bool get isOk => this is Ok<T>;'));
      expect(
        dart,
        contains(
          'final class const Ok<T>(final T value) '
          'extends Result<T> {',
        ),
      );
      expect(
        dart,
        contains(
          'final class const Err(final String message) '
          'extends Result<Never> {',
        ),
      );
      expect(dart, isNot(contains('case Ok')));
    });

    test('a case with no fields is a constant with no parameters', () {
      final dart = lower('typedef Light = Red | Green(int seconds)\n');
      expect(dart, contains('final class const Red() extends Light {'));
    });

    test('case outside a sealed class is an error', () {
      final result = lowerDv('class A {\n  case B(int x)\n}\n');
      expect(result.errors.single.code, 'dv_case_needs_sealed');
      expect(result.errors.single.line, 2);
    });
  });

  group('union types', () {
    test('a union of types is an alias of their common supertype, with the '
        'members in its documentation', () {
      final dart = lower('typedef Id = int | String\n');
      expect(
        dart,
        contains(
          '/// One of: `int`, `String`.\ntypedef Id = '
          'Object;',
        ),
      );
      expect(lowerDv('typedef Id = int | String').unions['Id'], [
        'int',
        'String',
      ]);
    });

    test('a nullable member makes the alias nullable', () {
      expect(
        lower('typedef Name = String | Null\n'),
        contains('typedef Name = Object?;'),
      );
    });

    test('numbers only lower to num', () {
      expect(lower('typedef N = int | double\n'), contains('typedef N = num;'));
    });

    test('is checks each member', () {
      final dart = lower(
        'typedef Id = int | String\n'
        'bool f(Object x) => x is Id\n'
        'bool g(Object x) => x is! Id\n'
        'bool h(List<Object> x) => x.first is Id\n',
      );
      expect(dart, contains('=> (x is int || x is String);'));
      expect(dart, contains('=> (x is! int && x is! String);'));
      expect(
        dart,
        contains(
          '=> (switch (x.first) { int _ || String _ => true, _ => false });',
        ),
      );
    });
  });

  group('as?', () {
    test('gives null instead of throwing', () {
      expect(
        body(lower('int? f(Object o) => o as? int\n')),
        'int? f(Object o) => (switch (o) { int dvValue => dvValue, '
        '_ => null });\n',
      );
    });

    test('takes the whole left operand', () {
      expect(
        lower('int? f(Map m) => m["a"] as? int\n'),
        contains('(switch (m["a"]) { int dvValue => dvValue, _ => null })'),
      );
    });
  });

  group('imports', () {
    test('a .dv import names the generated .dart file', () {
      expect(lower("import 'models.dv'\n"), contains("import 'models.dart';"));
    });
  });

  group('source map', () {
    test('maps a position in the Dart back to the .dv line and column', () {
      const dv = 'data class User(String name)\n\nint x = y\n';
      final result = lowerDv(dv, path: 'lib/sample.dv');
      final dartOffset = result.dart.indexOf('int x = y');
      final dvOffset = result.map.toSource(dartOffset + 8);
      expect(dv.substring(dvOffset, dvOffset + 1), 'y');
    });

    test('generated members map to the declaration that made them', () {
      const dv = 'int a = 0\ndata class User(String name)\n';
      final result = lowerDv(dv, path: 'lib/sample.dv');
      final hashCodeAt = result.dart.indexOf('hashCode');
      expect(result.lineOf(result.map.toSource(hashCodeAt)), 2);
    });

    test('maps a .dv position forward into the Dart', () {
      const dv = 'int a = 0\nint b = a\n';
      final result = lowerDv(dv, path: 'lib/sample.dv');
      final forward = result.map.toOutput(dv.lastIndexOf('a'))!;
      expect(result.dart.substring(forward, forward + 2), 'a;');
    });

    test('writes a Source Map v3 file', () {
      final json = lowerDv(
        'int a = 0\n',
        path: 'lib/sample.dv',
      ).map.toV3(file: 'sample.dart', sourceUrl: 'sample.dv');
      expect(json['version'], 3);
      expect(json['sources'], ['sample.dv']);
      expect(json['mappings'], isNotEmpty);
    });
  });
}
