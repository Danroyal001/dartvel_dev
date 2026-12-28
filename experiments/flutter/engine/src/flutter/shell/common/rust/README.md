# `shell/common` in Rust (partial)

**Not shipped.** A file-by-file Rust port of the Flutter engine's
`engine/src/flutter/shell/common`, started with the parts that need nothing
but `fml` (whose Linux build is fully ported). Each file under `src/` ports
the C++ file of the same name under `..` and names it in its first line;
`*_unittests.rs` modules port the gtest file of the same name. The crate is a
member of the Cargo workspace at `experiments/flutter`; nothing outside
`experiments/` depends on it.

## What is ported

| Upstream | Port | Upstream tests | Rust tests |
|---|---|---|---|
| `base64.h`, `.cc` | `src/base64.rs` | 5 | 5 |
| `pipeline.h`, `.cc` (the generic `Pipeline<R>`) | `src/pipeline.rs` | 6 | 6 + 5 |
| `resource_cache_limit_calculator.h`, `.cc` | `src/resource_cache_limit_calculator.rs` | 1 | 1 |
| `display.h`, `.cc`, `display_manager.h`, `.cc` | `src/display.rs`, `src/display_manager.rs` | — | — |
| `variable_refresh_rate_reporter.h`, `variable_refresh_rate_display.h`, `.cc` | `src/variable_refresh_rate_*.rs` | 4 | 4 |
| `thread_host.h`, `.cc` | `src/thread_host.rs` | — | 4 (upstream has none) |
| `vsync_waiters_test.h`, `.cc` (`TestRefreshRateReporter` only) | `src/vsync_waiters_test.rs` | test helper | |

That is 16 upstream tests, all ported and passing, and 9 that are not
upstream's, each marked: a dropped continuation queues a null resource and
frees its slot, a full pipeline hands out an empty continuation, consuming
without a consumer or a resource takes nothing, trace ids increase, a
zero-depth pipeline is valid and always full, and four for `ThreadHost`
(names, the setters and the mask, only the masked threads created, each
thread given its config or a named default through the setter). Every one
of the 25 was first run against stubs and seen to fail.

## The oracle

`tests/oracle.rs` builds upstream's own `base64.cc`, `pipeline.h`/`.cc`,
`thread_host.cc` and `resource_cache_limit_calculator.cc` (with the `fml`
sources they need) into `oracle/shell_common_dump.cc`, and compares its
output and its standard error byte for byte with `shell_common_dump`, the
same program over the port. `oracle/shim/` stands in for the two `flow`
headers `pipeline.h` includes only for `FramePipeline`; the `fml` oracle's
shim supplies the Dart timeline header `trace_event.cc` needs.

The corpus: upstream's own base64 cases (the commented-out bad-padding ones
included), then 16 seeds x 16 rounds of: 32 encodes of 0 to 100 random bytes
with the round trip decoded (sometimes with spaces inserted) and a decode of
random text drawn from the alphabet, padding in and out of place, white
space, control bytes, NULs, the bytes just outside `+`..`z` and high bytes,
each decoded with and without a destination; 40 random pipeline operations
on a pipeline of depth 0 to 3 (produce, produce-if-empty, complete with a
value or null, drop a continuation, consume with and without a consumer);
thread names and setter masks; and calculator runs with thresholds and
limits up to `SIZE_MAX`, where the sum wraps as `size_t` does.

```sh
cargo test --release -p shell_common --lib
cargo test --release -p shell_common --test oracle                         # needs upstream C++, clang++ and libc++
SC_ORACLE_STDLIB=libstdc++ cargo test --release -p shell_common --test oracle   # without libc++
```

On 25 Dec the oracle was identical (libstdc++ build; libc++ is not installed
on this machine).

## Differences from upstream, each deliberate

- `Base64::Decode` reads its input as a C string: it stops at a NUL and
  peeks one byte past the last (`if (*src)`), which a caller's
  NUL-terminated `std::string` makes a NUL. The port reads every position at
  or past the end of the slice as that NUL. Its destination is an `Option`
  (upstream's nullptr measures only).
- A `ProducerContinuation` binds the pipeline's raw `this` upstream, so one
  that outlives its pipeline is undefined behaviour there; here `produce`
  takes the pipeline's `Arc` and the continuation keeps it alive. A
  `ResourcePtr` is an `Option<Box<R>>`, a `Consumer` an
  `Option<&mut dyn FnMut>`.
- `Display` is a class with virtual getters; here it is a trait whose
  default methods are the base class's, over `DisplayBase` (its fields).
  `FixedDisplay` is the base class constructed directly.
- `ThreadHost`'s overloaded constructors are `default`, `with_prefix` and
  `new`; `ThreadHostConfig`'s are `new`, `with_setter`, `with_mask` and
  `with_prefix`.

## Not ported yet

The rest of `shell/common`: the shell, engine, animator, rasterizer,
platform view, vsync waiters, persistent cache, snapshot controller and the
switches, which need `flow`, `lib/ui`, `runtime` and the display list.
