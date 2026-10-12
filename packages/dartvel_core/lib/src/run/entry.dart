library dartvel_core.run;

import 'dart:async';

/// A sealed entry type describing what kind of process was started.
sealed class DVEntry {
  const DVEntry();

  const factory DVEntry.app() = DVAppEntry;
  const factory DVEntry.terminal() = DVTerminalEntry;
  const factory DVEntry.server({required DVServerRole role}) = DVServerEntry;
  const factory DVEntry.command(String name) = DVCommandEntry;
  const factory DVEntry.homeWidget({required DVHomeWidgetRequest request}) = DVHomeWidgetEntry;
  const factory DVEntry.background({required DVBackgroundTask task}) = DVBackgroundEntry;
  const factory DVEntry.push({required DVPushDelivery delivery}) = DVPushEntry;
  const factory DVEntry.worker(String task) = DVWorkerEntry;
  const factory DVEntry.embedded(String project) = DVEmbeddedEntry;
  const factory DVEntry.test() = DVTestEntry;
}

class DVAppEntry extends DVEntry {
  const DVAppEntry() : super();
}

class DVTerminalEntry extends DVEntry {
  const DVTerminalEntry() : super();
}

enum DVServerRole { all, web, worker, cron }

class DVServerEntry extends DVEntry {
  final DVServerRole role;
  const DVServerEntry({required this.role}) : super();
}

class DVCommandEntry extends DVEntry {
  final String name;
  const DVCommandEntry(this.name) : super();
}

class DVHomeWidgetRequest {
  final String id;
  const DVHomeWidgetRequest({required this.id});
  factory DVHomeWidgetRequest.fromArgs(List<String> args) =>
      DVHomeWidgetRequest(id: args.isNotEmpty ? args.first : 'default');
}

class DVHomeWidgetEntry extends DVEntry {
  final DVHomeWidgetRequest request;
  const DVHomeWidgetEntry({required this.request}) : super();
}

class DVBackgroundTask {
  final String name;
  const DVBackgroundTask({required this.name});
}

class DVBackgroundEntry extends DVEntry {
  final DVBackgroundTask task;
  const DVBackgroundEntry({required this.task}) : super();
}

class DVPushDelivery {
  final String token;
  const DVPushDelivery({required this.token});
}

class DVPushEntry extends DVEntry {
  final DVPushDelivery delivery;
  const DVPushEntry({required this.delivery}) : super();
}

class DVWorkerEntry extends DVEntry {
  final String task;
  const DVWorkerEntry(this.task) : super();
}

class DVEmbeddedEntry extends DVEntry {
  final String project;
  const DVEmbeddedEntry(this.project) : super();
}

class DVTestEntry extends DVEntry {
  const DVTestEntry() : super();
}
