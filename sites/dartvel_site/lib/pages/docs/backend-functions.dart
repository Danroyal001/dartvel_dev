import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel backend functions: typed endpoints in Dart',
  description: 'Write a Dart function under lib/backend/functions and it '
      'becomes an HTTP endpoint you call from your app as a typed '
      'function, with no client code to write.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsBackendFunctionsPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsbackendfunctions,
      lead: <String>[
        'Write a Dart function under lib/backend/functions and it is an HTTP '
            'endpoint.',
        'Call it from your app as a typed function, with no client code to '
            'write.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'write',
          title: 'Write a backend function',
          children: <Widget>[
            DocsCode('backend-hello'),
            Bullets(<String>[
              'The file name sets the method: .get, .post, .put, .patch, '
                  '.delete, .head or .options. No suffix means POST.',
              'The path comes from the folders, with [id] as a parameter and '
                  'index as the folder itself.',
              'Every route is served under apiBasePath, /api by default.',
            ]),
            DocsNote('Backend files import dartvel_core',
                'The backend runs without Flutter. Import '
                'package:dartvel_core/dartvel.dart there. For DV.Cache, '
                'DV.Billing and DV.log, import package:dartvel_core/dv.dart as '
                'well. The rest of DV, and the generated client barrel, belong '
                'to the app. The generated data models import Flutter, so a '
                'backend function cannot call Order.find() or order.save() '
                'yet.'),
          ],
        ),
        DocsSection(
          id: 'call',
          title: 'Call it from the app',
          children: <Widget>[
            DocsCode('backend-client'),
            Bullets(<String>[
              'Parameters become required named arguments.',
              'String, int, double, bool, List and Map results decode for you. '
                  'Other types take a fromJson argument.',
              'The raw call is there too, named after the route: getHello(...) '
                  'returns the whole response.',
            ]),
            DocsNote('Keep the two names apart',
                'The raw call for hello.get.dart is getHello. A function named '
                '_getHello in that file would generate the same name, and the '
                'build stops and suggests another.'),
          ],
        ),
        DocsSection(
          id: 'server-state',
          title: 'Give a page its data with initServerState',
          children: <Widget>[
            DocsText(
              'A page can name the backend function that produces its data. '
              'On a function page, write @DVFunctionalWidget(initServerState: '
              'getDashboard) under @DVPage, naming the generated client '
              'function. On a class page, extend DVClassWidget<DashboardState> '
              'and return getDashboard() from initServerState().',
            ),
            Bullets(<String>[
              'The page reads the result as context.serverState, for example '
                  'final DashboardState state = context.serverState.',
              'Until it arrives the page shows its .loading companion, and its '
                  '.error companion if the call fails.',
              'context.refreshServerState() runs it again. It also runs again '
                  'when the route\'s parameters or query change, never just '
                  'because the page redraws.',
            ]),
            DocsStatus('Server State (`initServerState`)', missing: <String>[
              'On the web-server build the page still loads its state after '
                  'Flutter starts; rendering it into the first HTML is next.',
              'Route parameters are not yet passed to the function for you.',
            ]),
          ],
        ),
        DocsSection(
          id: 'parameters',
          title: 'Receive parameters',
          children: <Widget>[
            Bullets(<String>[
              'Each parameter is read from the path, then the query string, '
                  'then the body.',
              'String, int, double, num, bool and DateTime values, and '
                  'lists of numbers, bools and dates, are converted for you.',
              'A value that is not of its type is refused with a 422 that '
                  'names the parameter (`?page=abc`, `flag=maybe`, `ids=1,x`).',
              'A parameter that is not nullable and has no default has to be '
                  'sent; a missing one is a 422 too, never a 0 or an empty '
                  'string. Write `int? page` or `int page = 1` to make it '
                  'optional.',
              'A parameter of a class of your own is decoded with its fromJson '
                  'factory, as are List<YourClass> and YourClass?. The client '
                  'sends it with toJson. A missing or malformed one answers 400. '
                  'Map<String, Object?> is passed as the decoded JSON.',
            ]),
            DocsCode('backend-class-parameter'),
          ],
        ),
        DocsSection(
          id: 'context',
          title: 'Use DVContext for the session and commit hooks',
          children: <Widget>[
            DocsCode('backend-context'),
            Bullets(<String>[
              'A first parameter of type DVContext is injected and left out of '
                  'the client call. So is a Request parameter: the server '
                  'passes its own request, and the client never sends one.',
              'context.session has the signed-in user, their tenant and claims.',
              'context.afterCommit runs once the function succeeds. '
                  'context.compensate runs if it fails.',
            ]),
          ],
        ),
        DocsSection(
          id: 'raw-paths',
          title: 'Serve a webhook at a fixed path',
          children: <Widget>[
            DocsCode('backend-raw-path'),
            Bullets(<String>[
              'rawPath serves the function at exactly that path, outside '
                  'apiBasePath. rawPathSuffix adds to the generated path '
                  'instead, and you can use only one of the two.',
              'A raw path reads no session cookie and asks for no CSRF token, '
                  'so a payment provider can POST to it. An API key or OAuth '
                  'token sent to it is still checked.',
              'Both take plain segments. A path parameter in one stops the '
                  'build, and so do two functions on the same address.',
            ]),
          ],
        ),
        DocsSection(
          id: 'raw-request',
          title: 'Verify a signed webhook with the request as it arrived',
          children: <Widget>[
            DocsCode('backend-raw-request'),
            Bullets(<String>[
              'context.request is the request the function is answering: '
                  'method, url, headers, rawBody, text, clientAddress and '
                  'userAgent.',
              'rawBody is the body byte for byte, so a signature the sender '
                  'made over it still matches. The body is read once, under '
                  'the route\'s body limit, and the parameters are decoded '
                  'from the same bytes.',
              'headers.get finds a header whatever case the sender wrote it '
                  'in.',
              'context.request.clientAddress is the visitor\'s address, for a '
                  'limit per visitor. Behind a proxy it is the address the '
                  'proxy forwarded, only when dartvel.server.trustedProxies '
                  'names that proxy. userAgent is the User-Agent header.',
              'For payments, DV.Billing.handleWebhook checks the provider\'s '
                  'own signature (x-paystack-signature for Paystack, '
                  'verif-hash for Flutterwave) with its own secret, then '
                  'applies the event. Mark the purchase paid through the data '
                  'model, after asking the provider whether it is.',
            ]),
            DocsCode('backend-verify-hmac'),
            Bullets(<String>[
              'For any other sender, context.request.verifyHmac checks an '
                  'HMAC of rawBody: algorithm .sha256 (the default), .sha512 '
                  'or .sha1, a hex or base64 signature, and a prefix such as '
                  'sha256=. It compares in constant time.',
              'It answers false when the header is missing, and throws when '
                  'the secret is empty, because anybody can sign with an empty '
                  'key.',
              'Every function that takes a DVContext has context.request, a '
                  'rawPath one or not. A background function has none: it runs '
                  'after the request was answered.',
            ]),
          ],
        ),
        DocsSection(
          id: 'refuse',
          title: 'Refuse a request with a reason',
          children: <Widget>[
            DocsCode('backend-refusal'),
            Bullets(<String>[
              'throw DVRefusal(message) answers 422 with {"error": message}. '
                  'Pass status: for another refusal, such as 409 for a name '
                  'already taken or 404 for something that is not there.',
              'Write the message for the reader. It is shown as it stands.',
              'Anything else the function throws is still a 500 that names '
                  'nothing, so an exception never leaks a table, a path or a key.',
            ]),
            DocsCode('backend-refusal-client'),
            Bullets(<String>[
              'A generated client function throws DVBackendFunctionException '
                  'for every answer that is not a success, with the status and '
                  'the server\'s message. A failure is never returned as the '
                  'result.',
              'isRefusal tells a refusal (4xx), whose message is for the '
                  'reader, from a server error.',
            ]),
          ],
        ),
        DocsSection(
          id: 'lifecycle',
          title: 'Watch a request move through its stages',
          children: <Widget>[
            DocsCode('backend-lifecycle'),
            Bullets(<String>[
              'context.lifecycle.request is read-only. You observe it, and the '
                  'framework moves it.',
              'Before your code runs, the body is read and the MFA and policy '
                  'checks pass, with the CSRF check first on a generated path.',
              'An error thrown by the function answers 500 with nothing in '
                  'it, runs its compensations and is recorded as a server crash. '
                  'A DVRefusal answers its own status instead (below).',
            ]),
            DocsStatus('Backend Function Request Lifecycle', missing: <String>[
              'Four stages are set today: received, executing, '
                  'preparingResponse and failed.',
              'transaction, authentication and rateLimit are not parameters of '
                  '@DVBackendFunction yet.',
              'The generated client does not send the binary flat-buffer '
                  'format, though the server decodes it.',
            ]),
          ],
        ),
        DocsSection(
          id: 'streams',
          title: 'Stream results with server-sent events',
          children: <Widget>[
            DocsCode('backend-stream'),
            DocsText('Return a Stream and the endpoint responds with '
                'text/event-stream. The client function returns a Stream you '
                'listen to.'),
            DocsStatus('Streaming Functions'),
          ],
        ),
        DocsSection(
          id: 'files',
          title: 'Return a file to download',
          children: <Widget>[
            DocsCode('backend-file'),
            DocsText('Return a DVExportResult and the endpoint answers with '
                'the file itself: its bytes as the body, its contentType, and '
                'a Content-Disposition that names fileName, so a link, a '
                'browser or curl downloads it. Nothing is wrapped in JSON.'),
            DocsCode('backend-file-client'),
            Bullets(<String>[
              'The client function returns the DVExportResult read back from '
                  'the response: the bytes, the type and the name.',
              'An error answer throws DVExportDownloadException. You never '
                  'get an error page saved as the file.',
              'A name that is not plain ASCII still arrives intact. Any '
                  'folders in a name are dropped when it is read back.',
              'metadata stays on the server. It is not sent with the file.',
              'A String is sent as text and a Stream<List<int>> as raw bytes, '
                  'with no file name.',
            ]),
            DocsStatus('Backend', missing: <String>[
              'A Stream<DVExportResult>, as exportStreamCsv gives, is not '
                  'served as a download yet. Return one DVExportResult.',
            ]),
          ],
        ),
        DocsSection(
          id: 'transactions',
          title: 'Undo partial work with a transaction',
          children: <Widget>[
            DocsCode('backend-transaction'),
            Bullets(<String>[
              'If the body throws, compensations run in reverse order and the '
                  'error is rethrown.',
              'In the app, the same call is DV.transaction((DVContext context) '
                  'async { ... }).',
              'A nested transaction joins the outer one unless you pass '
                  'isolated: true.',
              'DV.FileStorage.put and delete inside it are undone too: a file '
                  'it created is deleted, one it replaced or deleted comes '
                  'back. DV.Cache.set drops its entry, so the next read '
                  'recomputes it.',
            ]),
            DocsStatus('Reversible Transactions', missing: <String>[
              'A cache tag or DVCache.all deleted inside a transaction is not '
                  'restored, and a restored file loses its content type.',
            ]),
          ],
        ),
        DocsSection(
          id: 'background',
          title: 'Move slow work to a job',
          children: <Widget>[
            DocsText('Mark the function `background: true` and the route answers 202 '
                'with the job id once the call is on the queue. A worker runs '
                'the function, retried `retries:` times and dead-lettered after '
                'that.'),
            DocsCode('backend-background-function'),
            Bullets(<String>[
              'The call is validated, authorised and CSRF-checked in the '
                  'request, before it is queued.',
              '`timeout:` ends a longer run as a failed attempt; `queue:` and '
                  '`backoff:` go on the job.',
              '`durable: true` answers 503 and queues nothing while the queue '
                  'lives only in the process. Set `DATABASE_URL` and it is '
                  'taken.',
              'The function returns `Future<void>`, and its arguments have to be '
                  'JSON: pass a file\'s key instead of the file.',
              'A server with no `DARTVEL_ROLE` runs the calls itself; with a '
                  'role declared, a worker process does.',
            ]),
            DocsText('To dispatch a typed job of your own instead, see Queues '
                'and jobs.'),
            DocsCode('backend-background'),
            DocsStatus('Background and Durable Work', missing: <String>[
              '`durable: true` on its own, for a function that hands its result '
                  'back and resumes across restarts, is refused at build time.',
            ]),
          ],
        ),
        DocsSection(
          id: 'offline',
          title: 'Keep a call working with no network',
          children: <Widget>[
            DocsText('Some writes are function calls instead of rows: an order is '
                'priced, checked and numbered on the server in one go. Mark '
                'the function `offline: true` and the call keeps working when '
                'the server cannot be reached.'),
            DocsCode('offline-function'),
            DocsText('The call is made as usual. When the server cannot be '
                'reached it is kept on the device, and the caller is told so '
                'with `DVCallQueued` instead of being handed a result.'),
            DocsCode('offline-function-call'),
            Bullets(<String>[
              'A call is kept when there is no network, when the server does '
                  'not answer within 15 seconds, and when a gateway answers '
                  '502, 503 or 504. It is kept in the device\'s own database, '
                  'so it survives a reload and signing out.',
              'Kept calls are sent oldest first as soon as the device can '
                  'reach the server, and again later if that fails. A call '
                  'made while others wait goes behind them.',
              'Every send carries the same idempotency key, and the server '
                  'answers a key it has answered with the first answer. A call '
                  'whose answer was lost on the way back is not run twice.',
              'A call the server refuses (a 4xx such as a `DVRefusal`) is set '
                  'aside with the server\'s reason, and the rest are still '
                  'sent.',
              'Not on a GET, and not with a file or a stream: a kept call is '
                  'JSON.',
            ]),
            DocsText('`DV.Platform.network.queue` is how many calls wait, '
                'since when, and which the server refused, as a signal. '
                '`retry` and `drop` decide about a refused one.'),
            DocsCode('offline-queue-banner'),
          ],
        ),
        DocsSection(
          id: 'policies',
          title: 'Protect a function with a policy and MFA',
          children: <Widget>[
            Bullets(<String>[
              'policy: \'Order.update\' asks the OrderPolicy class. A refusal is '
                  '403, or 401 when nobody is signed in.',
              'mfa: DVMfa.required, or DVMfa.recent(duration), needs a recent '
                  'second factor.',
              'A policy nothing answers stops the build.',
            ]),
            DocsText('See Authorization for writing the policy.'),
          ],
        ),
        DocsSection(
          id: 'middleware',
          title: 'Add middleware',
          children: <Widget>[
            DocsCode('backend-middleware'),
            Bullets(<String>[
              'Middleware runs in the order you list it. The keys that run are '
                  'auth, tenant, rateLimit, requestLogging, securityHeaders, '
                  'locale, idempotency, featureFlags, maintenance and csp.',
              'Every response already carries X-Content-Type-Options, '
                  'X-Frame-Options (SAMEORIGIN) and a Referrer-Policy, and HSTS '
                  'when the server terminates TLS. A header your handler sets '
                  'wins; pass serve() an empty securityHeaders map to send none.',
              'bodyLimit and uploadLimit cap the request body at 1 MiB and 16 '
                  'MiB, and answer 413 past it. tracing starts a trace for the '
                  'request.',
              'A key that does nothing yet, such as cors or cacheTags, stops the '
                  'build and says why.',
            ]),
            DocsSubheading('Set limits for the whole server'),
            DocsShell(<String>[
              '# pubspec.yaml',
              'dartvel:',
              '  server:',
              '    maxBodyBytes: 2097152',
              '    compression: true',
              '    trustedProxies: [10.0.0.0/8]',
              '    requestTimeoutSeconds: 120',
            ]),
            DocsText('CORS sits in the same server block. Every key there is '
                'checked when `dartvel routes` runs.'),
            Bullets(<String>[
              'requestTimeoutSeconds is how long one request may take, '
                  'headers, body and answer together. Unset keeps 60. Raise '
                  'it for large uploads from slow connections: a 40 MB file '
                  'from a slow link was answered 408.',
              'forwardedHeader names the header the trusted proxies write, '
                  'x-forwarded-for or forwarded. ipv6SourcePrefix is how many '
                  'leading bits of an IPv6 address count as one client, from '
                  '32 to 128 and 64 by default.',
            ]),
            DocsStatus('Middleware', missing: <String>[
              'Page middleware cannot preload data or set SEO context.',
              'No layout, model or storage scopes, and no global middleware '
                  'setting.',
            ]),
          ],
        ),
        DocsSection(
          id: 'csrf',
          title: 'CSRF protection is on for every function',
          children: <Widget>[
            Bullets(<String>[
              'A POST, PUT, PATCH or DELETE to a generated function needs the '
                  'x-dartvel-csrf-token header, or it gets 403.',
              'The generated client sends the token for you, so there is '
                  'nothing to add to your app.',
              'Writing your own client? DV.CSRF.token() makes a token and '
                  'DVCSRF.headerName names the header.',
            ]),
            DocsStatus('CSRF Protection'),
          ],
        ),
        DocsSection(
          id: 'openapi',
          title: 'Get an OpenAPI document for free',
          children: <Widget>[
            DocsText('The backend serves an OpenAPI 3.1 description of your '
                'functions at /api/openapi.json.'),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('Backend', missing: <String>[
              'Functions are served over HTTP, and a Stream result over '
                  'server-sent events. dartvel_shelf, the server the backend '
                  'runs on, has served WebSockets since 0.9.2, but no backend '
                  'function is given a WebSocket or polling transport yet.',
            ]),
          ],
        ),
      ],
    );
