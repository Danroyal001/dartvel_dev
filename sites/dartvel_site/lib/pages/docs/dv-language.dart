import 'package:material_ui/material_ui.dart';

import '../../components/site.dart';
import '../../dartvel_client/dartvel_client.dart';

// The .dv language. The facts here come from docs/dv/README.md and the
// compiler in packages/dartvel_cli/lib/src/dv/; every command named below is
// in dartvelCommandRunner().
@DVPage(
  title: 'The .dv language',
  description: 'Dart with data classes, union types, as? and optional semicolons, turned into plain Dart.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsDvLanguagePage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsdvlanguage,
  lead: <String>[
    '.dv is Dart with a few things Dart does not have yet: data classes, '
        'union types, a safe cast and optional semicolons.',
    'Each .dv file becomes a plain .dart file beside it, so the analyzer, '
        'the compilers and Flutter only ever see Dart. A Dart file renamed '
        'to .dv does not change at all.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'start',
      title: 'Start a .dv project',
      children: <Widget>[
        CodeBlock(<String>[
          'dartvel create my_app --dv --domain example.com',
          'cd my_app',
          'dartvel dev',
        ]),
        DocsText(
          'The pages, backend functions and main file are .dv files. In an '
          'existing project, add a .dv file anywhere under lib: '
          '`dartvel build`, `dartvel dev` and `dartvel routes` turn it into Dart '
          'before anything else, and `dartvel dev` reloads the app when you save it.',
        ),
      ],
    ),
    DocsSection(
      id: 'data-classes',
      title: 'Data classes',
      children: <Widget>[
        CodeBlock(<String>[
          'data class User(String name, int age, {String? email})',
          '',
          "final ada = User('Ada', 36)",
          'final older = ada.copyWith(age: 37)',
          'print(ada == User(\'Ada\', 36)) // true',
        ]),
        Bullets(<String>[
          'The header lists the fields. You get equality, hashCode, '
              'toString and copyWith, and copyWith(email: null) really sets '
              'null.',
          'Fields are final. A body with more members is allowed.',
          'Semicolons at the end of a line are optional everywhere in a '
              '.dv file.',
        ]),
      ],
    ),
    DocsSection(
      id: 'tagged-unions',
      title: 'Tagged unions',
      children: <Widget>[
        CodeBlock(<String>[
          'typedef Shape = Circle(double radius) | Square(double side) | Dot',
          '',
          'double area(Shape shape) => switch (shape) {',
          '  Circle(:final radius) => pi * radius * radius,',
          '  Square(:final side) => side * side,',
          '  Dot() => 0,',
          '}',
        ]),
        DocsText(
          'Each case is a data class. Dart checks that a switch handles '
          'every case. For members every case shares, write the cases '
          'inside a sealed class instead: case Ok<T>(T value) and '
          'case Err(String message), followed by the shared members.',
        ),
      ],
    ),
    DocsSection(
      id: 'union-types',
      title: 'Union types',
      children: <Widget>[
        CodeBlock(<String>[
          'typedef Id = int | String',
          '',
          'String describe(Id id) => switch (id) {',
          "  int n => 'number \$n',",
          "  String s => 'name \$s',",
          '}',
          '',
          'describe(7)    // fine',
          'describe(1.5)  // error: a double is not one of int | String',
        ]),
        Bullets(<String>[
          'Only a member can be passed, assigned or returned where an Id is '
              'expected, and a switch must handle every member. Errors point '
              'at the .dv line.',
          'x is Id checks every member.',
          'Dart code that calls a .dv library sees Object, with no check.',
        ]),
      ],
    ),
    DocsSection(
      id: 'safe-cast',
      title: 'Safe cast',
      children: <Widget>[
        CodeBlock(<String>[
          "final port = settings['port'] as? int  // null when it is not an int",
        ]),
      ],
    ),
    DocsSection(
      id: 'mixing',
      title: 'Mixing .dv and Dart',
      children: <Widget>[
        Bullets(<String>[
          'user.dv becomes user.dart, with a header that says not to edit it. '
              'Commit both, so the project builds with the stock tools.',
          'A .dv file imports Dart files, and other .dv files by their .dv '
              'name. Dart imports a .dv library through its .dart file.',
          'A hand-written .dart file with the same name as a .dv file is an '
              'error, and is never overwritten.',
          'To leave .dv, run `dartvel dv to-dart`: every .dv file is replaced '
              'by its Dart.',
        ]),
      ],
    ),
    DocsSection(
      id: 'editor',
      title: 'Your editor',
      children: <Widget>[
        DocsText(
          'The VS Code extension highlights .dv files and, through '
          '`dartvel dv lsp`, shows errors at .dv lines, hover, go to definition, '
          'references and completion. It is in tool/dv_vscode in the '
          'Dartvel repository: build the .vsix there and install it. Rename, '
          'code actions and formatting are not there yet.',
        ),
        CodeBlock(<String>[
          'cd tool/dv_vscode',
          'npm install --no-audit --no-fund',
          'npx --yes @vscode/vsce package',
          'code --install-extension dartvel-dv-*.vsix',
          'dartvel dv analyze   # dart analyze, errors at .dv lines',
        ]),
      ],
    ),
  ],
);
