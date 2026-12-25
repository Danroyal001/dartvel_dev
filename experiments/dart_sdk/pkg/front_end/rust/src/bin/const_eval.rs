// Not a mirrored file: runs the constant evaluator port on a component
// captured just before upstream's constant evaluation (oracle/capture.dart)
// and writes the component after it, as oracle/evaluate.dart does with
// upstream's.
//
// Usage: const_eval <in> <out>
//   reads <in>.pre.dill and <in>.libs, writes <out>.dill;
//   exits 3, writing nothing, when the port declines (Dart decides).
use std::process::ExitCode;

use front_end::kernel::constant_evaluator::{CapturedLibraries, transformComponentBytes};

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().collect();
    let (input, output) = (args[1].clone(), args[2].clone());
    let bytes = std::fs::read(format!("{input}.pre.dill")).expect("read .pre.dill");
    let libraries = CapturedLibraries::parse(&std::fs::read_to_string(format!("{input}.libs")).expect("read .libs"));
    // The reader and the transformer recurse on the tree's depth.
    let worker = std::thread::Builder::new().stack_size(512 << 20).spawn(move || transformComponentBytes(&bytes, &libraries)).unwrap();
    match worker.join().unwrap() {
        Ok(bytes) => {
            std::fs::write(format!("{output}.dill"), bytes).expect("write .dill");
            ExitCode::SUCCESS
        }
        Err(declined) => {
            println!("declined: {}", declined.0);
            ExitCode::from(3)
        }
    }
}
