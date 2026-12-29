import 'dart:async';

import 'package:dartvel_core/dartvel.dart'
    show DVModule, DVModuleRegistry, DVModuleSlot, dvModuleRegistry;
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
    return contributions(slot);
  }
}

final Expando<StreamSubscription<DVModule>> _watchers =
    Expando<StreamSubscription<DVModule>>('DV.Modules.watch');
