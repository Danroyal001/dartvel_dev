# Phase 2 — WebSocket/hijack + parity audit (out of scope, notes only)

Phase 1 (stream request bodies with backpressure; stream every response body by
default, with the ≤ 64 KiB small-body fast path) is complete on branch
`feat/shelf-streaming`. This file records what phase 2 would be, for when the
reviewer lands phase 1 and the owner points at the next shelf-parity work.

## What phase 1 deliberately left alone

- **WebSocket / connection hijack.** Nothing in this phase changes how a
  request can take over its connection (or whether one can). shelf-style
  `Response`/`Request` have a field a server-side upgrade path would need;
  Dartvel has neither a hijack surface nor an in-tree WebSocket test. This is
  the biggest remaining shelf-parity gap, not started.
  - Note from this work: the request-body streaming already reserves the body
    channel for the duration of a request (the pull keeps `BodyState` alive),
    so an upgrade path must be careful about what "the body is done" means for
    a hijacked connection, and the 413 drain (see PROGRESS.md) is one model
    for how a refused request keeps the socket readable while answering.
- **Parity audit.** The streaming paths now cover request bodies and response
  bodies, but nothing re-audited every other shelf behaviour against Dartvel's
  (HTTP/2 handling, TLS, `aw_request_received` accounting for refused bodies,
  CORS/compression interaction with streamed responses, route body-limit
  dispatch vs streaming pulls, transfer-encoding vs content-length on streamed
  responses, HEAD handling, the `text/event-stream` marker vs `isStream`).
  Some of it is implicitly covered by the existing green suites; a deliberate
  shelf-vs-Dartvel behaviour matrix was not written and should be.

## Known follow-ups spotted during phase 1 (not started)

- **Stray-event cross-talk in serialized tests.** The drain-fix session saw a
  `(9203, AW_BODY_REFUSED, [])` left unconsumed in the shared EVENTS log by a
  runtime-less unit test, polluting the next serialized test. A rule or an
  assertion for "what a test observes, a test consumes" would make this a
  compile-time/assert-time failure instead of a heisenbug.
- **`content-length` on a streamed response.** With default compression the
  compression layer already loses the size hint (chunked), so the small-body
  fast path keys on a handler-set `content-length`. Worth re-checking when the
  parity audit happens.
- **`aw_request_received`/peer accounting for a refused body** was kept as-is;
  verify the 413-drain path reports the same as the old read-everything path.

## Suggested shape

A follow-up branch off the landed phase 1, tests first:

1. Decide the upgrade surface (Dart-side, mirroring shelf's `Response.hijack`
   or similar) and write the failing WebSocket-style test first.
2. Write the parity matrix as a test table (shelf behavior × Dartvel behavior),
   with a failing entry for every difference, then close them one commit each.