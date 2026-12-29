// A transformer oracle program (not a mirrored file; see ../../../README.md,
// "The transformer oracle"): the tree shaker removes `unused.dart`, the
// library's first import, so the deferred import after it moves up one
// place in the library's dependency list. `lazy.loadLibrary()` and the
// check on `lazy.greeting()` refer to that import by its place in the list,
// and must follow it (29 Dec 2026: the port kept the old place, and the
// dartvel.dev server's kernel came out with a `LoadLibrary` naming the
// wrong import).
import 'unused.dart' as unused;
import 'lazy.dart' deferred as lazy;

// Never called, so nothing in unused.dart is reachable.
void neverCalled() => unused.unusedHelper();

Future<void> main() async {
  await lazy.loadLibrary();
  print(lazy.greeting());
}
