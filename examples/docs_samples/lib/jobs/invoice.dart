// The job the scheduling sample on the queues page dispatches. It lives next
// to the welcome job, and a handler does the work.
import 'package:dartvel_core/dartvel.dart';

import '../dartvel_client/jobs.g.dart';

@DVJob(queue: 'mail')
class const _SendInvoice({required final String orderId});

@DVJob.handler()
Future<void> _handleSendInvoice(SendInvoice job) async {}
