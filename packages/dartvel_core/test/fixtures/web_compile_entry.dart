// What the web-compile test hands dart2js: every library of dartvel_core that a
// browser build loads, reached through the barrel an application imports.
import 'package:dartvel_core/dartvel.dart';

void main() {
  // Referenced so the entry is not an empty program.
  // ignore: avoid_print
  print(DVSigningKeys.environmentVariable);
}
