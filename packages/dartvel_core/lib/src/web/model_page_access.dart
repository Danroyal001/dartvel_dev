/// Who may see a generated model page, and whether it may show them the
/// record's protected fields.
///
/// Every data model has a public page unless it opts out, so these two
/// questions are what stand between a record and the web. They are asked
/// through [dvModelActionAllowed], the same question the model's GraphQL
/// fields and its data API ask, and they refuse whenever they cannot reach
/// an answer.
library;

import '../annotations/model_access.dart';
import '../auth/model_authorization.dart';

/// The policy questions a generated model page asks. The framework's, not
/// an application's: the generated page and the page resolver ask them, and
/// an application answers them by writing the model's policy or declaring
/// its `@DVModel(access: ...)`.
class DVModelPageAccess {
  const DVModelPageAccess();

  /// Whether [viewer] may have [record]'s page at all. A refusal is answered
  /// as a record that does not exist -- 404, never 403 -- so a page cannot be
  /// used to learn that a record is there.
  ///
  /// A registered `<model>.view` policy decides. Without one, the model's
  /// declared [access] does: its `view` rule, as GraphQL and the data API
  /// read it, so a team-only model is not published on its page. Without
  /// either, a model's records are public, because a model that did not opt
  /// out of pages has said so -- except where:
  ///
  /// - the record is [personal], a row that is its own privacy subject: a
  ///   person's record is nobody's to publish by default; or
  /// - a view policy is [declaredViewPolicy] somewhere this process cannot
  ///   load it, as a policy written against the generated client is to the
  ///   server. Reading that as "no policy" would publish every record the
  ///   policy exists to refuse.
  ///
  /// A policy that throws, or that cannot be asked with this viewer and
  /// record, refuses.
  Future<bool> mayView(
    String model,
    Object? viewer,
    Object? record, {
    bool personal = false,
    bool declaredViewPolicy = false,
    DVModelAccess? access,
  }) =>
      dvModelActionAllowed(
        model,
        'view',
        caller: viewer,
        resource: record,
        access: declaredViewPolicy ? null : access,
        undeclared: !personal && !declaredViewPolicy,
      );

  /// Whether [viewer] may see [record]'s protected fields: its
  /// `@DVModel.sensitiveField()`s and the fields naming its privacy subject.
  ///
  /// Only a registered `<model>.viewSensitive` policy that admits [viewer]
  /// says yes. A model's view policy does not, and neither does its declared
  /// access: letting anybody read an article is not letting anybody read its
  /// editor's notes.
  Future<bool> mayViewProtected(
    String model,
    Object? viewer,
    Object? record,
  ) =>
      dvModelActionAllowed(model, 'viewSensitive', caller: viewer, resource: record);
}
