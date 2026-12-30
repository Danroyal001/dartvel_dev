// The Rust type-flow stage this CLI carries, written by
// `dart tool/embed_rust_type_flow.dart` when a release binary is built.
//
// In the repository, and so in the package on pub.dev, it carries none: a
// CLI run from source compiles with the SDK's own gen_kernel. Never commit
// the output of the tool.

/// The driver (gen_kernel with its type-flow stage in Rust) as an AOT
/// snapshot, gzipped and base64-encoded, or null when this CLI carries none.
const String? dvCarriedTfaDriver = null;

/// The SHA-256 of the driver snapshot, in hexadecimal.
const String dvCarriedTfaDriverSha256 = '';

/// The Rust library the driver loads (libdartvel_tfa.so), gzipped and
/// base64-encoded, or null.
const String? dvCarriedTfaLibrary = null;

/// The SHA-256 of the library, in hexadecimal.
const String dvCarriedTfaLibrarySha256 = '';

/// The Dart SDK version the driver snapshot was compiled with; an AOT
/// snapshot runs only on that version's runtime.
const String dvCarriedTfaDartVersion = '';
