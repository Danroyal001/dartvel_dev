// The Modules screen is a document like every Studio screen: each module's
// state is in the server-rendered page, so find, print and a screen reader
// reach it before the app paints, and each module's settings page is at its
// own URL with the same values the app's form shows.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  final DVStudioScreenSpec screen = dvStudioScreenFor('modules')!;
  late DVModuleRegistry modules;

  setUp(() async {
    modules = DVModuleRegistry();
    modules.register(
      id: 'core',
      mountPath: '/',
      config: <String, Object?>{'deployment': 'embedded', 'required': true},
    );
    modules
        .register(
          id: 'invoicing',
          mountPath: '/invoices',
          config: <String, Object?>{
            'deployment': 'embedded',
            'name': 'Invoicing',
            'description': 'Bills customers.',
            'version': '2.1.0',
            'dependsOn': <String>['core'],
            'settings': <String, Object?>{
              'currency': <String, Object?>{
                'type': 'choice',
                'options': <String>['NGN', 'USD'],
                'default': 'NGN',
                'label': 'Currency',
              },
            },
          },
        )
        .ownsData('Invoices', () {});
    await modules.boot(DVMemoryModuleStateStore());
    await modules.disable('invoicing');
  });

  test('the screen lists every module with its state, each at its own URL', () {
    final DVStudioDocument document = dvStudioDocumentFor(
      DVStudioTarget(screen: screen),
      mount: '/__studio',
      data: DVStudioProjectData(
        modules: const <String>['core'],
        moduleStates: dvStudioModulesState(modules),
      ),
    );
    expect(document.html, contains('href="/__studio/modules/invoicing"'));
    expect(document.html, contains('href="/__studio/modules/core"'));
    expect(document.text, contains('Invoicing'));
    expect(document.text, contains('Off'));
    expect(document.text, contains('On'));
    expect(document.text, contains('No, required'));
  });

  test('a module\'s page carries its state, what it owns and its settings', () {
    final DVStudioDocument document = dvStudioDocumentFor(
      DVStudioTarget(screen: screen, object: const <String>['invoicing']),
      mount: '/__studio',
      data: DVStudioProjectData(moduleStates: dvStudioModulesState(modules)),
    );
    expect(document.heading, 'Invoicing');
    expect(document.text, contains('Bills customers.'));
    expect(document.text.join('\n'), contains('Off'));
    expect(document.text.join('\n'), contains('Invoices'));
    expect(document.html, contains('Currency'));
    expect(document.html, contains('NGN'));
  });
}
