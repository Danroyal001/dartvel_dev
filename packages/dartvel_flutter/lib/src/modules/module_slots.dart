import 'dart:async';

import 'package:dartvel_core/dartvel.dart'
    show DVModule, DVModuleContribution, DVModuleRegistry, DVModuleSlot, dvModuleRegistry;
import 'package:flutter/widgets.dart';

import '../../dartvel_flutter.dart' show DVRouteTarget;

/// A link a module adds to a menu: the application's navigation, its
/// reports list or its settings.
class DVModuleLink {
  const DVModuleLink({
    required this.label,
    required this.target,
    this.icon,
    this.description,
  });

  /// The words the menu shows, which are also the link's tooltip and
  /// accessible name.
  final String label;

  /// Where it goes: a typed route, `DV.Modules.<id>Routes.<page>`.
  final DVRouteTarget target;

  final IconData? icon;

  /// A line under the label, where the menu has room for one.
  final String? description;
}

/// A card a module adds to the application's dashboard.
class DVModuleCard {
  const DVModuleCard({required this.title, required this.builder});

  /// The card's heading.
  final String title;

  /// The card's body.
  final WidgetBuilder builder;
}

/// A section a module adds under any record's page: the comments under a
/// blog post. [builder] is given the record's key (`blog/posts/rain`).
class DVModuleRecordSection {
  const DVModuleRecordSection({required this.title, required this.builder});

  /// What the section is, for a heading the page may give it.
  final String title;

  final Widget Function(BuildContext context, String record) builder;
}

/// Every enabled module's section for [record], one under the other. A page
/// about one record puts this under it; nothing is drawn while no module
/// has a section, and a module switched off takes its section away.
class DVRecordSections extends StatelessWidget {
  const DVRecordSections({super.key, required this.record, this.spacing = 32});

  final String record;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final List<DVModuleRecordSection> sections = dvModuleRegistry.watch(context, DVModuleSlots.recordSections);
    if (sections.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: spacing,
      children: <Widget>[for (final DVModuleRecordSection section in sections) section.builder(context, record)],
    );
  }
}

/// The places every application can open to its modules.
///
/// A module adds to them in its start function
/// (`module.contribute(DVModuleSlots.navigation, DVModuleLink(...))`), and
/// the application lists them with [DVModuleSlotsWatch.watch]. A slot of the
/// application's own is a `const DVModuleSlot<T>('app.name')`.
abstract final class DVModuleSlots {
  /// The application's main menu.
  static const DVModuleSlot<DVModuleLink> navigation =
      DVModuleSlot<DVModuleLink>('dartvel.navigation');

  /// Cards on the application's dashboard.
  static const DVModuleSlot<DVModuleCard> dashboard =
      DVModuleSlot<DVModuleCard>('dartvel.dashboard');

  /// The application's list of reports.
  static const DVModuleSlot<DVModuleLink> reports =
      DVModuleSlot<DVModuleLink>('dartvel.reports');

  /// Links in the application's settings area.
  /// Sections under any record's page (DVRecordSections).
  static const DVModuleSlot<DVModuleRecordSection> recordSections =
      DVModuleSlot<DVModuleRecordSection>('app.recordSections');

  static const DVModuleSlot<DVModuleLink> settings =
      DVModuleSlot<DVModuleLink>('dartvel.settings');
}

/// Reading a slot from a widget.
extension DVModuleSlotsWatch on DVModuleRegistry {
  /// What enabled modules and the application have added to [slot], lowest
  /// order first, rebuilding the widget [context] belongs to whenever a
  /// module is switched on or off or adds something.
  ///
  /// One subscription per element, however often it rebuilds.
  List<T> watch<T>(BuildContext context, DVModuleSlot<T> slot) {
    final Element element = context as Element;
    if (_watchers[element] == null) {
      late final StreamSubscription<DVModule> subscription;
      subscription = changes.listen((DVModule _) {
        if (element.mounted) {
          element.markNeedsBuild();
          return;
        }
        _watchers[element] = null;
        unawaited(subscription.cancel());
      });
      _watchers[element] = subscription;
    }
    return <T>[
      for (final DVModuleContribution<T> entry in contributionsWithOwners(slot))
        _row(entry.moduleId == null ? entry.value : _marked(entry.value, entry.moduleId!), slot.name),
    ];
  }
}

/// The semantics identifier that marks what the module [id] contributed:
/// the build's capture reads it (semantics_capture.dart in dartvel_cli), the
/// captured page marks the element `data-dv-module`, and the server leaves it
/// out while the module is switched off -- as the app does once it runs.
String dvModuleSemanticsIdentifier(String id) => 'dartvel:module|$id';

/// A route a module's link points at, carrying the module it came from.
final class _DVModuleTarget extends DVRouteTarget {
  const _DVModuleTarget(super.path, this.module);
  final String module;
}

/// The module whose contribution [target] came from (a [DVModuleLink] read
/// with [DVModuleSlotsWatch.watch]), or null for a route the application
/// named itself. A link to it is marked with the module.
String? dvModuleOfTarget(DVRouteTarget target) => target is _DVModuleTarget ? target.module : null;

/// [child] marked as the module [id]'s contribution.
Widget dvModuleMarked(String id, Widget child) =>
    Semantics(container: true, identifier: dvModuleSemanticsIdentifier(id), child: child);

/// [value] as a row of [slot]: each card or record section in a slot is one
/// (`dartvel:row|<slot>`, DVModifier.pageRow), so a page whose data gives the
/// slot's rows (`DVPageData(rows: ...)`) is served with as many as it has.
T _row<T>(T value, String slot) {
  if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(slot)) return value;
  final Object? row = switch (value) {
    final DVModuleCard card => DVModuleCard(
        title: card.title,
        builder: (BuildContext context) => Semantics(container: true, identifier: 'dartvel:row|$slot', child: card.builder(context)),
      ),
    final DVModuleRecordSection section => DVModuleRecordSection(
        title: section.title,
        builder: (BuildContext context, String record) =>
            Semantics(container: true, identifier: 'dartvel:row|$slot', child: section.builder(context, record)),
      ),
    _ => value,
  };
  return row is T ? row : value;
}

/// [value] as the module [id] contributed it, marked: a link's target
/// carries the module, a card's or section's builder wraps what it draws.
T _marked<T>(T value, String id) {
  final Object? marked = switch (value) {
    final DVModuleLink link => DVModuleLink(
        label: link.label,
        target: link.target is _DVModuleTarget ? link.target : _DVModuleTarget(link.target.path, id),
        icon: link.icon,
        description: link.description,
      ),
    final DVModuleCard card => DVModuleCard(
        title: card.title,
        builder: (BuildContext context) => dvModuleMarked(id, card.builder(context)),
      ),
    final DVModuleRecordSection section => DVModuleRecordSection(
        title: section.title,
        builder: (BuildContext context, String record) => dvModuleMarked(id, section.builder(context, record)),
      ),
    _ => value,
  };
  return marked is T ? marked : value;
}

final Expando<StreamSubscription<DVModule>> _watchers =
    Expando<StreamSubscription<DVModule>>('DV.Modules.watch');

/// What the modules were before the build's capture first switched one off.
Map<String, Object?>? _beforeCapture;

/// The build's layout capture switching modules off (`__dartvelCapture.modulesOff`
/// in a browser under automation): every module in [ids] off and every other
/// as it was before the capture began; an empty [ids] puts them all back.
/// The app takes it as it takes a switch from its server, so what the
/// modules added goes, and the capture reads where the app lays out what is
/// left. False, changing nothing, when the app has no module of an id.
bool dvCaptureModulesOff(List<String> ids) {
  final Set<String> known = dvModuleRegistry.ids.toSet();
  if (!ids.every(known.contains)) return false;
  final Map<String, Object?> before = _beforeCapture ??= dvModuleRegistry.publicStates();
  dvModuleRegistry.adoptPublic(<String, Object?>{
    for (final MapEntry<String, Object?> entry in before.entries)
      entry.key: ids.contains(entry.key)
          ? <String, Object?>{...(entry.value! as Map<String, Object?>), 'enabled': false}
          : entry.value,
  });
  if (ids.isEmpty) _beforeCapture = null;
  return true;
}
