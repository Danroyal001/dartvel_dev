// Hand-written Dart that imports a .dv library through its .dart file.
import 'package:dv_programs/people.dart';

void main() {
  final person = Person('Grace');
  print(welcome(person));
  print(person == Person('Grace'));
}
