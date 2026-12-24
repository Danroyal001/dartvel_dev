import 'package:dartvel_core/dartvel.dart';

// The order a payment webhook marks paid (backend-raw-request).
@DVModel(generatePages: false)
class const _Order({required final String id, final bool paid = false});
