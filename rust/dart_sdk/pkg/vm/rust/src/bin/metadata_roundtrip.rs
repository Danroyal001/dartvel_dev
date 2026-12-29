// The Rust side of the metadata round-trip oracle (not a mirrored file):
// reads each kernel component with the VM's metadata repositories and
// writes it again with their payloads, as oracle/metadata_roundtrip.dart
// does with upstream's BinaryBuilderWithMetadata and BinaryPrinter.
//
// Usage: metadata_roundtrip <input.dill> <output.dill> [<input> <output>]...
#![forbid(unsafe_code)]

use std::process::ExitCode;

use kernel::binary::ast_to_binary::roundTripWithMetadata;
use vm::metadata::vmRepositories;

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.is_empty() || args.len() % 2 != 0 {
        eprintln!("usage: metadata_roundtrip <input.dill> <output.dill> [<input> <output>]...");
        return ExitCode::from(64);
    }
    for pair in args.chunks(2) {
        let bytes = match std::fs::read(&pair[0]) {
            Ok(bytes) => bytes,
            Err(e) => {
                eprintln!("{}: {e}", pair[0]);
                return ExitCode::from(66);
            }
        };
        let out = match roundTripWithMetadata(&bytes, &vmRepositories) {
            Ok(out) => out,
            Err(e) => {
                eprintln!("{}: {e}", pair[0]);
                return ExitCode::from(65);
            }
        };
        if let Err(e) = std::fs::write(&pair[1], out) {
            eprintln!("{}: {e}", pair[1]);
            return ExitCode::from(73);
        }
    }
    ExitCode::SUCCESS
}
