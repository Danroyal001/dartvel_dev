/// A class of the application's own, sent to a backend function as a
/// parameter (docs sample backend-class-parameter).
class const OrderDraft({required final String table, final int total = 0}) {
  factory OrderDraft.fromJson(Map<String, Object?> json) =>
      OrderDraft(table: json['table']! as String, total: (json['total'] as num?)?.toInt() ?? 0);

  Map<String, Object?> toJson() => <String, Object?>{'table': table, 'total': total};
}
