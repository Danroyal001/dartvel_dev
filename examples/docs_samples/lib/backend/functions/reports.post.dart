import '../../services/reports.dart';

// docs:start backend-background-function
// lib/backend/functions/reports.post.dart
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction(
  background: true,
  durable: true,
  retries: 5,
  timeout: Duration(minutes: 10),
)
Future<void> _generateReport(String reportId) async =>
    Reports.generate(reportId);
// docs:end
