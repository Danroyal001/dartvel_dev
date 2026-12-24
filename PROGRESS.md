# PROGRESS — dartvel_shelf streaming, phase 1

Worktree `~/dv-shelf-stream`, branch `feat/shelf-streaming` (from `origin/main` v0.9.2).
Not pushed. Claude reviews and lands it.

## Where things are

- A: stream request bodies Rust → Dart with backpressure.
- B: stream every response body by default.
- C: tests first for both.
- D: rebuild committed linux-x64 library + regenerate bindings/header.
- E: CHANGELOG entry.

## Log

### Baseline (2026-09-29)

- Read the task, `CLAUDE.md`, `~/AGENTS.md`, `rust/src/lib.rs`, `lib/src/server.dart`,
  `lib/src/generated/bindings.dart`, `test/request_body_limit_test.dart`,
  `test/request_failure_answered_test.dart`, `test/stream_test.dart`,
  `test/native_symbols_test.dart`, `hook/build.dart`, `doc/building-from-source.md`.
- `dart pub get` in `packages/dartvel_shelf` — clean.
- `cargo build --release --target x86_64-unknown-linux-gnu` — green (1m17s, warm-ish).
- `cbindgen --crate dartvel_shelf_core --config cbindgen.toml --output include/dartvel_shelf.h`
  — regenerates identically, no header diff.
- `dart test -j 2` in `packages/dartvel_shelf` — **all 169 pass, 3 skipped, 0 fail**
  (37s). This is the baseline every later step is compared against.

### C, first half: request-body streaming tests written and watched fail

New `test/request_body_stream_test.dart`, four tests over raw TCP to the real
server (the framing is the point: a client that never finishes sending and a
client whose write is throttled are not things an HttpClient does for you).

Watched failing, each for the reason it exists:

1. `a 50 MiB upload reaches the handler before the client has sent it` —
   `sentWhenFirstChunkSeen` is 52428800, the whole body: the handler is called
   only after the last byte is in. The "before 8 MiB" bound is a tenth of the
   body, so a few MiB of read-ahead cannot pass it by accident.
2. `a handler that stops reading stops the client` — `firstChunkAtMs` is null
   even 10s after the client finished, because the handler has not been called
   yet. The stall window is 1500ms and the assertion needs >1000ms of it.
3. `a body that passes the limit is refused mid-stream, and the handler is
   given nothing past it` — the 413 arrives and the connection closes, but
   `seenChunks` is null: the handler was never called for a body that was
   refused partway through, so nothing recorded what it was or was not given.
4. `a handler that never reads the body is answered, and the connection is
   left usable` — **passes today**, deliberately: it is the regression guard
   for the case streaming is most likely to break.

Two things learned writing it, both about the test rather than the server:

- The reply reader's first version completed a fresh completer on every
  signal, so `await _arrived.future` was always already complete and the wait
  loop spun in the microtask queue. The event loop never got to the socket,
  so the test hung past its own 4-minute timeout and `dart test` reported
  nothing. A completed completer must be left completed; the *next* wait
  creates a new one.
- The mid-stream refusal closes the connection, and a reset while the client
  is still writing can discard part of the 413. So that test reads whatever
  arrives until close rather than parsing a complete reply, and paces its
  writes — which is what `request_body_limit_test.dart` already does for the
  same reason.

### C, second half: response-streaming-by-default test written and watched fail

New `test/response_stream_default_test.dart`:

1. `a body nobody marked as a stream reaches the client while it is still
   being produced` — **fails**: the first body byte arrives at 852547us and
   the last 64 KiB piece was not produced until 562019us, so the client got
   nothing for the last 290ms of production. That is exactly the failure a
   body held whole produces, and the assertion is a comparison rather than a
   threshold, so it cannot pass by being fast.
2. `a small fixed body is sent in one piece, whole, with its length` —
   **passes today**, and is the guard: a body that is already whole keeps its
   `content-length` and is not reframed as a stream. Without it, "stream
   everything" would be satisfied by turning every 2-byte page into a
   chunked stream, which is a regression dressed as the feature.

Measured while writing it, with a probe, and it decides the implementation:
with `compression: false` a buffered body goes out as `content-length: N`;
with the default `compression: true` the compression layer wraps the body
and **loses the size hint**, so even a 2-byte `Response.text` already goes
out as `transfer-encoding: chunked` today. So on a default server a small
body is not what keeps its length — and the only cheap "is this small" signal
is whether the handler set `content-length` itself.

## Status

Tests for A and B are written and failing (or passing as guards) for the
right reasons; nothing implemented.

## Plan (as worked out from the code)

### A. Request body streaming (Rust → Dart)

Facts in the current code:

- `dart_proxy_with_fallback` reads the whole body into a `BytesMut` before calling Dart
  (`rust/src/lib.rs` ~1362-1393), then hands it to the callback as `FfiBuf`.
- Dart copies it again in `_readRequest` (`lib/src/server.dart` ~545) and wraps it in
  `Stream.value(bytes)`.
- `RequestParts` is retained until `aw_request_received`/`aw_complete` so the pointers stay
  valid while the Dart listener runs late.

Design (additive FFI, no callback-shape change, so **no ABI bump needed**):

- New export `aw_body_stream_begin(req_id, limit_bytes) -> i32` — Dart-side pull hook.
  Actually the direction is Rust→Dart, so instead:
  - New Dart-registered callback `DartBodyChunkHandler(req_id, FfiBuf chunk, u8 kind)`
    where `kind`: 0 = data, 1 = end, 2 = error/abort.
  - New export `aw_register_body_chunk_handler(cb)`.
  - New export `aw_body_next_chunk(req_id) -> i32` — Dart asks for the next chunk;
    Rust pulls one from the hyper body and pushes it to the Dart chunk callback.
    Return 0 = a chunk was dispatched, 1 = no more (end), 2 = unknown req_id, 3 = error.

  Bounded: the chunk callback only fires from `aw_body_next_chunk`, so Rust never runs
  ahead of what Dart has pulled — one chunk in flight, one chunk buffered. That is the
  backpressure, and it is pull-based so no queue can grow.

- Rust keeps, per in-flight request, a `BodyState { stream: BodyStream, pending: VecDeque<Bytes> }`
  behind the request id. Dart's request callback is invoked with an **empty** `FfiBuf`
  body and the streaming path; `aw_body_next_chunk` drives the rest.
- Limit enforcement stays in the reader: track `received` against `limit_bytes`; a chunk
  that would pass it is **not** dispatched to Dart, the body is dropped, and a
  "limit exceeded" marker is recorded so the response becomes 413.
- Timeouts: the existing one deadline still covers reading the body and waiting for Dart;
  `aw_body_next_chunk` is bounded by the same deadline → 408.
- Handler that never reads the body: it never calls `aw_body_next_chunk`, so the body
  stream is dropped when the request ends and nothing is buffered past the socket window.
- 413/408 answers need the connection closed exactly as now.

**Open question to settle while implementing**: how 413 and 408 are delivered once the
handler has already been invoked (today they are answered *before* Dart is called). The
body-limit test expects `seen` to stay empty, i.e. *no handler may run for a refused
request*. So the read still has to refuse before Dart sees the request when the body is
over the limit... which conflicts with streaming.

Resolution to implement: the first `aw_body_next_chunk` returns the refusal. That is,
for an over-limit body, the handler is invoked, it asks for the body, gets a "refused"
marker instead of bytes, and `Request.body.stream` errors with a body-too-large error;
the handler's own answer is then **replaced** by the native side with 413 because the
reader recorded the refusal. The `seen` list stays empty only if the handler does not
record a length — but a handler that folds the stream and gets an error throws before
`seen.add`, so `seen` stays empty. That matches the existing test's intent, and the
existing tests are the specification. Will be confirmed by running them.

### B. Response streaming by default

- `lib/src/server.dart` ~349: `isStream = resp.isStream || isSse`. Change to: stream when
  the body is a stream and it is not a small known-length body. Small = content-length
  known and ≤ 64 KiB, or the body is empty.
- `Response`/`Body` in dartvel_core has no known length, so "known length" means the
  `content-length` header the handler set. That is the only cheap signal.
- Everything else unchanged: `aw_complete`/`aw_stream_send_chunk`/`aw_stream_complete`
  and the cancel path already work for any stream.

### C. Tests

New `test/request_body_stream_test.dart`:
1. 50 MiB upload on a route whose limit allows it, read in chunks; first chunk observed
   before the client finished sending.
2. Slow-reading handler applies backpressure (client cannot push faster than the handler reads).
3. Limit overrun mid-stream → 413, and the handler never sees over-limit bytes.
4. Handler ignores the body → request answered, connection freed (server still serves).

New/extended `test/response_stream_test.dart` (or extend `stream_test.dart`):
5. A generator-stream response reaches the client before the stream ends (already partly
   covered by `stream_test.dart` for SSE; add a non-SSE `isStream: false` case).

### D. Rebuild

`cargo build --release --target x86_64-unknown-linux-gnu` → cbindgen → `dart run ffigen` →
copy `.so` over `lib/native/linux-x64/`. `native_symbols_test` must pass.

### E. CHANGELOG

New `## Unreleased` heading in `packages/dartvel_shelf/CHANGELOG.md`, plain factual style.

## Rust side of A, and its unit tests

`rust/src/lib.rs` gained the streaming primitives: `DartBodyChunkHandler`,
`aw_register_body_chunk_handler`, `aw_body_next_chunk`, `BodyTerminal`,
`BodyProgress`, `BodyState`, `BodyRegistration`, `read_request_body`,
`deliver_chunk`, `finish_body`, `mark_body_answered`, `body_wanted`, and the
`AW_BODY_*` constants. `dart_proxy_with_fallback` streams the body when this
server has a chunk callback and reads it whole when it has not, and gates the
response on the body terminal under the one deadline.

`mod body_stream_tests` (9 tests, all passing) drives `read_request_body`
inline over a `Body::from_stream(...)` with a `noop_waker` poll, so "a chunk is
read only when it is asked for" is asserted rather than hoped for.

Two real defects the unit tests found, both of which would have shown up as a
hung upload in the integration tests rather than as a clear failure:

1. **`aw_body_next_chunk` only woke the reader when it parked.** A pull that
   consumed the read-ahead chunk set `pending_chunk = false` and returned
   without notifying, so the reader stayed asleep and the next chunk was never
   read — the connection hung after the second chunk. Now it notifies
   unconditionally; a notification with nobody waiting is kept by `Notify`
   anyway, so the parked case is unaffected.
2. **`REQUEST_BODIES` was only created by `aw_register_body_chunk_handler`.**
   `register_request_body` used `if let Some(..)`, so on any other path the
   body was silently not registered and every pull came back
   `AW_BODY_PULL_UNKNOWN`. It now uses `get_or_init`, and the registration
   export no longer pre-creates it.

Neither was reachable by the Dart tests as written (they pass 50 MiB through the
Dart path, which registers correctly) — they were only visible at this level.

## The refusal hang, and the drain fix

The most important thing this phase produced is a **root cause, found during
verification rather than while writing the feature**: dropping the request-body
stream on TooLarge makes hyper `close_read()` the connection; a client that is
still writing backs up in `socket.flush()` and cannot observe the 413 — up to
4 minutes of hang (the stream test's bound) in the limit suite.

- An **unbounded** drain (keep consuming the hyper body after a refusal) was
  tried and rejected: hyper keeps the body channel alive while a receiver polls
  it, so the connection stayed open forever and the limit suite's closed
  assertions broke.
- The fix that landed: a **bounded** drain — keep the body consumed for
  `REFUSAL_DRAIN_GRACE = 250ms` after the refusal, then drop the stream and let
  the connection close. Long enough for the 413 to reach the wire while the
  client can still receive it; short enough that the connection cannot hang.
  `read_request_body`'s TooLarge branch spawns it gated on
  `tokio::runtime::Handle::try_current()`, because the unit tests poll the
  reader by hand with no runtime and `tokio::spawn` panicked there (leaving a
  stray `(9203, AW_BODY_REFUSED, [])` unconsumed in the shared EVENTS log,
  polluting the next serialized test).
- Two test texts were updated to say what is actually true: the stream test now
  says "the handler is given nothing past the limit", and the limit test's
  reason is "the connection closes after a refusal" (not "the rest of a refused
  body is not read"). The `too_large_response` doc comment matches.

Extra evidence: the stray-event cross-talk and its fix are a warning for phase 2 —
serialized tests sharing static state must consume what they observe.

## Full verification (before the commit split)

- `cargo test` — 32 pass / 0 fail (incl. `mod body_stream_tests`, 9 unit tests).
- `dart test -j 2` in `packages/dartvel_shelf` — **175 pass / 3 skip, 0 fail**
  (baseline before this phase was 169 pass / 3 skip).
- `test/native_symbols_test.dart` + `test/render_parity_test.dart` — 3 pass.
- All instrumentation removed (eprintln tracing, debug_trace_init, RUSTFLAGS)
  and the tree rebuilt clean; `libdartvel_client.so` churn by dartvel_core's
  build hook was restored from HEAD before every commit.
- `cargo build --release --target x86_64-unknown-linux-gnu` (clean, no
  RUSTFLAGS) → cbindgen (header unchanged) → `dart run ffigen` → `.so` copied.

## Commit split

Phase 1 landed as five atomic commits (branch `feat/shelf-streaming`, nothing
pushed; reviewer lands it):

| Commit | Contents |
|---|---|
| `d17d5fd8` | A tests (`request_body_stream_test.dart`) |
| `1db8abe2` | B tests (`response_stream_default_test.dart`) |
| `f4fb3cf3` | Rust A: streaming primitives + unit tests (lib.rs, dartvel_shelf.h) |
| `9e938d7e` | /slow terminal-frame fix |
| `0ff9a365` | Dart A: pull request bodies (`server.dart` A-only, `request_body.dart`, `bindings.dart`, `.so`) |
| `62d10491` | Drain fix (lib.rs) + the two test text changes |
| `2f3d5581` | B: stream every response body by default (`server.dart` full) |

The `.so` shipped once, in `0ff9a365`, and already contains B + drain (one
binary artifact); the A-only `server.dart` for that commit was reconstructed as
`server_full.dart` minus the B response-streaming block, verified `dart analyze`
clean, A stream suite solo-green 3 consecutive runs, limit suite 12/12, and its
response handler byte-identical to HEAD's.

Phase 2 (out of scope: WebSocket/hijack + the parity audit) is noted in
`PHASE2-NOTES.md` (untracked).
