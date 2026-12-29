/// The refusal a `@DVModel(workflow: true)` model's direct write gets.
library;

import '../http/refusal.dart';

/// A create, change or delete of a `@DVModel(workflow: true)` record that
/// skips the workflow: the generated model's own `save()` and `destroy()`,
/// Studio's plain record save, the model data API.
///
/// Such a model's table holds what the workflow published and nothing else,
/// so a write around it would put content live that nobody reviewed, and the
/// next publish would overwrite it. The workflow's own publish writes the
/// record by another path and is never refused.
///
/// A refusal (403), so a backend function that tries one answers its caller
/// with these words rather than a server error.
class DVWorkflowWriteRefused extends DVRefusal {
  const DVWorkflowWriteRefused(this.model) : super('', status: 403);

  /// The model, as its workflow knows it: `Article`, `blog.BlogPost`.
  final String model;

  @override
  String get message => messageFor(model);

  /// The words every direct write of [model] is refused with.
  static String messageFor(String model) =>
      '$model records are published through the workflow, so they are not '
      'created, changed or deleted directly. Save a draft, submit it for '
      'review, and publish it once it is approved.';
}
