import 'package:dartvel_core/dartvel.dart';

// What a payment webhook marks paid (backend-raw-request).
@DVModel(generatePages: false)
class const _Purchase({required final String id, required final bool paid});
