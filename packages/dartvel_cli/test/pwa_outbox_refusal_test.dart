// The browser's outbox, run: a refused request does not block the queue, and
// a call the framework queues itself is left to it.
//
// The worker used to replay its outbox in order and stop at the first answer
// that was not ok, keeping that request first. A request the server refuses
// for good (a 422: the dish sold out meanwhile) therefore stayed first for
// ever, and every request queued after it waited behind it for ever. And a
// call to an `offline: true` backend function, which the device queue owns,
// was taken by the outbox too, answered 202 {"queued": true}, and replayed
// twice -- once by each queue.
//
// Run under node with the worker's globals and a small IndexedDB, because the
// failure is in what the worker does, not in what its text contains.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/pwa_service_worker.dart';
import 'package:test/test.dart';

void main() {
  if (_node() == null) {
    test('the generated worker runs', () {},
        skip: 'node is not on PATH, so the generated worker cannot be run');
    return;
  }

  test('a refused request is set aside, and the requests after it are sent',
      () async {
    final Map<String, Object?> result = await _scenario(<String, Object?>{
      'queue': <String>['/api/a', '/api/refused', '/api/b'],
      'answers': <String, Object?>{'/api/refused': 422},
    });
    expect(result['sent'], <String>['/api/a', '/api/refused', '/api/b']);
    expect(result['left'], isEmpty, reason: 'nothing stays in the outbox');
    expect(result['refused'], <Object?>[
      <String, Object?>{'url': 'https://app.test/api/refused', 'status': 422},
    ]);
    expect((result['told']! as List<Object?>).single,
        containsPair('type', 'dartvel-outbox-refused'));
  });

  test('a server that is down stops the replay, in order', () async {
    final Map<String, Object?> result = await _scenario(<String, Object?>{
      'queue': <String>['/api/a', '/api/down', '/api/b'],
      'answers': <String, Object?>{'/api/down': 503},
    });
    expect(result['sent'], <String>['/api/a', '/api/down']);
    expect(result['left'], <String>[
      'https://app.test/api/down',
      'https://app.test/api/b',
    ]);
    expect(result['refused'], isEmpty);
  });

  test('a call carrying an idempotency key is left to the device queue',
      () async {
    final Map<String, Object?> result = await _scenario(<String, Object?>{
      'queue': <String>[],
      'keyed': '/api/take_order',
    });
    expect(result['keyedAnswered'], isFalse,
        reason: 'the worker did not answer it, so the page sees the failure');
    expect(result['left'], isEmpty, reason: 'and did not keep it');
  });
}

Future<Map<String, Object?>> _scenario(Map<String, Object?> scenario) async {
  final Directory dir = Directory.systemTemp.createTempSync('dartvel-outbox');
  addTearDown(() => dir.deleteSync(recursive: true));
  final String worker = dvServiceWorker(
    buildId: 'b',
    precache: const <String>['/'],
    offlineRoute: null,
  );
  final File script = File('${dir.path}/worker.mjs')
    ..writeAsStringSync('$_shim\n$worker\n$_driver\n'
        '__run(${jsonEncode(scenario)}).then((answer) => {'
        ' console.log(JSON.stringify(answer)); });');
  final ProcessResult result = Process.runSync(_node()!, <String>[script.path]);
  if (result.exitCode != 0) {
    fail('the generated worker did not run:\n${result.stderr}');
  }
  return (jsonDecode(result.stdout as String) as Map<Object?, Object?>)
      .cast<String, Object?>();
}

String? _node() {
  for (final String candidate in const <String>['node', 'nodejs']) {
    try {
      if (Process.runSync(candidate, const <String>['--version']).exitCode == 0) {
        return candidate;
      }
    } on ProcessException {
      continue;
    }
  }
  return null;
}

/// A worker's globals, and an IndexedDB that keeps object stores in maps
/// with auto-incremented keys, opened and upgraded the way a browser does.
const String _shim = r'''
const listeners = {};
const told = [];
const sent = [];
let networkUp = true;
let answers = {};

function makeRequest(store, run) {
  const request = { result: undefined, error: null, onsuccess: null, onerror: null };
  queueMicrotask(() => { request.result = run(); if (request.onsuccess) request.onsuccess(); });
  return request;
}

const databases = new Map();
globalThis.indexedDB = {
  open(name, version) {
    const open = { result: null, onupgradeneeded: null, onsuccess: null, onerror: null };
    queueMicrotask(() => {
      let db = databases.get(name);
      if (!db) {
        db = { version: 0, stores: new Map() };
        databases.set(name, db);
      }
      const handle = {
        objectStoreNames: { contains: (store) => db.stores.has(store) },
        createObjectStore(store, options) {
          db.stores.set(store, { rows: new Map(), next: 1 });
          return {};
        },
        transaction(names, mode) {
          const tx = { oncomplete: null, onerror: null, error: null };
          let pending = 0;
          const settle = () => queueMicrotask(() => { if (pending === 0 && tx.oncomplete) tx.oncomplete(); });
          tx.objectStore = (storeName) => {
            const store = db.stores.get(storeName);
            const track = (run) => { pending++; return makeRequest(store, () => { const r = run(); pending--; settle(); return r; }); };
            return {
              add: (value) => track(() => { const key = store.next++; store.rows.set(key, value); return key; }),
              put: (value, key) => track(() => { store.rows.set(key, value); return key; }),
              delete: (key) => track(() => { store.rows.delete(key); }),
              getAll: () => track(() => [...store.rows.values()]),
              openCursor: () => {
                const keys = [...store.rows.keys()].sort((a, b) => a - b);
                let index = 0;
                const cursor = { result: null, onsuccess: null, onerror: null };
                const step = () => queueMicrotask(() => {
                  if (index < keys.length) {
                    const key = keys[index++];
                    cursor.result = { key, value: store.rows.get(key), continue: step };
                  } else {
                    cursor.result = null;
                  }
                  if (cursor.onsuccess) cursor.onsuccess();
                });
                step();
                return cursor;
              },
            };
          };
          settle();
          return tx;
        },
      };
      open.result = handle;
      if (db.version < version) {
        db.version = version;
        if (open.onupgradeneeded) open.onupgradeneeded({ oldVersion: db.version });
      }
      if (open.onsuccess) open.onsuccess();
    });
    return open;
  },
};

globalThis.self = {
  location: { origin: 'https://app.test' },
  addEventListener: (type, handler) => { listeners[type] = handler; },
  skipWaiting: () => Promise.resolve(),
  registration: {},
  clients: {
    claim: () => Promise.resolve(),
    matchAll: async () => [{ postMessage: (message) => told.push(message) }],
  },
};

globalThis.caches = {
  open: async () => ({ add: async () => {}, addAll: async () => {}, put: async () => {}, match: async () => undefined, delete: async () => false }),
  keys: async () => [],
  delete: async () => true,
  match: async () => undefined,
};

globalThis.fetch = (url, init) => {
  const href = typeof url === 'string' ? url : url.url;
  if (!networkUp) return Promise.reject(new TypeError('Failed to fetch'));
  const path = new URL(href).pathname;
  sent.push(path);
  const status = answers[path] || 200;
  return Promise.resolve(new Response(status === 200 ? '{}' : '{"error":"no"}', { status }));
};
''';

const String _driver = r'''
function post(path, headers) {
  const url = new URL(path, self.location.origin).href;
  const h = new Headers(headers || {});
  const request = {
    url, method: 'POST', mode: 'cors', headers: h,
    clone() { return request; },
    arrayBuffer: async () => new TextEncoder().encode('{}').buffer,
  };
  return request;
}

async function fire(type, event) {
  const handler = listeners[type];
  if (!handler) return undefined;
  let answered;
  const waited = [];
  handler(Object.assign({}, event, {
    waitUntil: (promise) => waited.push(promise),
    respondWith: (promise) => { answered = promise; },
  }));
  await Promise.all(waited);
  return { answered: answered !== undefined, response: answered === undefined ? undefined : await answered };
}

async function rows(store) {
  const db = await new Promise((resolve) => { const o = indexedDB.open('dartvel-outbox', 2); o.onsuccess = () => resolve(o.result); o.onupgradeneeded = () => {}; });
  if (!db.objectStoreNames.contains(store)) return [];
  return new Promise((resolve) => {
    const tx = db.transaction(store, 'readonly');
    const all = tx.objectStore(store).getAll();
    all.onsuccess = () => resolve(all.result);
  });
}

globalThis.__run = async (scenario) => {
  networkUp = false;
  for (const path of scenario.queue) await fire('fetch', { request: post(path) });
  let keyedAnswered = null;
  if (scenario.keyed) {
    const fired = await fire('fetch', { request: post(scenario.keyed, { 'x-dartvel-idempotency-key': 'k1' }) });
    keyedAnswered = fired.answered;
  }
  networkUp = true;
  answers = scenario.answers || {};
  await fire('sync', { tag: 'dartvel-outbox' });
  const left = (await rows('requests')).map((row) => row.url);
  const refused = (await rows('refused')).map((row) => ({ url: row.url, status: row.status }));
  return { sent, left, refused, told, keyedAnswered };
};
''';
