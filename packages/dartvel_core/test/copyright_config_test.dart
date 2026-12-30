// `dartvel.copyright`: who the footer's copyright line names and where it
// links, read from the project's configuration rather than typed into a
// layout.
//
// Owner, 30 Dec 2026: every app's footer says "© <year> SigmaDev Digital Ltd"
// and links to that app's own page on the company's tools site. The site template
// had `© <year> <site name>` typed into its layout, so every new project
// started with a line nobody configured and no link at all.
import 'package:dartvel_core/config.dart';
import 'package:test/test.dart';

void main() {
  test('no block: the app names itself and links to its own home page', () {
    final DVCopyrightConfig config = DVCopyrightConfig.read(null);
    expect(config.isDefault, isTrue);
    expect(config.holderOr('My Shop'), 'My Shop');
    expect(config.href, '/');
    expect(config.label, isNull);
    expect(config.line(2027, appName: 'My Shop'), '© 2027 My Shop');
  });

  test('a block names the holder, the address and the link name', () {
    final DVCopyrightConfig config = DVCopyrightConfig.read(<String, Object?>{
      'holder': 'SigmaDev Digital Ltd',
      'url': 'https://dartvel.tools.sigmadev.digital',
      'label': 'SigmaDev Digital Ltd: more apps',
    });
    expect(config.isDefault, isFalse);
    expect(config.holderOr('Dartvel'), 'SigmaDev Digital Ltd');
    expect(config.href, 'https://dartvel.tools.sigmadev.digital');
    expect(config.label, 'SigmaDev Digital Ltd: more apps');
    expect(config.line(2026, appName: 'Dartvel'), '© 2026 SigmaDev Digital Ltd');
    expect(config.toPubspec(), <String, Object?>{
      'holder': 'SigmaDev Digital Ltd',
      'url': 'https://dartvel.tools.sigmadev.digital',
      'label': 'SigmaDev Digital Ltd: more apps',
    });
  });

  test('a page of the app itself is a valid address', () {
    expect(DVCopyrightConfig.read(<String, Object?>{'url': '/about'}).href, '/about');
  });

  test('refuses what it cannot honour, naming the setting', () {
    expect(() => DVCopyrightConfig.read('SigmaDev'), throwsArgumentError);
    expect(() => DVCopyrightConfig.read(<String, Object?>{'owner': 'x'}), throwsArgumentError);
    expect(() => DVCopyrightConfig.read(<String, Object?>{'holder': 3}), throwsArgumentError);
    expect(() => DVCopyrightConfig.read(<String, Object?>{'holder': '  '}), throwsArgumentError);
    // Not a web address or a page of the app: a footer link that goes nowhere.
    expect(() => DVCopyrightConfig.read(<String, Object?>{'url': 'javascript:alert(1)'}), throwsArgumentError);
    expect(() => DVCopyrightConfig.read(<String, Object?>{'url': 'tools.sigmadev.digital'}), throwsArgumentError);
  });

  test('the YAML and the config class are one configuration', () {
    final DartvelPubspecConfig read = DartvelPubspecConfig.fromPubspec(<Object?, Object?>{
      'copyright': <String, Object?>{
        'holder': 'SigmaDev Digital Ltd',
        'url': 'https://chopdesk.tools.sigmadev.digital',
      },
    });
    expect(read.problems, isEmpty);
    expect(read.copyright.holderOr('x'), 'SigmaDev Digital Ltd');
    expect(read.toPubspec()['copyright'], <String, Object?>{
      'holder': 'SigmaDev Digital Ltd',
      'url': 'https://chopdesk.tools.sigmadev.digital',
    });
    // At its default it is left out, like every other section.
    expect(DartvelPubspecConfig.fromPubspec(<Object?, Object?>{}).toPubspec().containsKey('copyright'), isFalse);
    final DartvelPubspecConfig bad = DartvelPubspecConfig.fromPubspec(<Object?, Object?>{
      'copyright': <String, Object?>{'url': 'ftp://x'},
    });
    expect(bad.problems.single, contains('dartvel.copyright.url'));
  });
}
