// The Rust side of the TFA transformer oracle (not a mirrored file): runs
// the ported steps of upstream's `transformComponent` on the files
// tool/ci/tfa_transformer_oracle.dart writes, for tests/transformer_oracle.rs
// to compare with upstream's.
//
// Usage:
//   tfa_transformer keys <analysis.dill> <out.dill>
//       reads upstream's analysis results, puts the keyed offsets back and
//       drops the dump: must equal c0.dill (the interface carries the
//       results and loses nothing of the tree).
//   tfa_transformer c0 <input.dill> <out.dill>
//       CleanupAnnotations and MoveFieldInitializers: must equal c0.dill.
//   tfa_transformer stage-c1 <input.dill> <out.dill>
//       the whole stage up to the tree shaker on the port alone (cleanup,
//       RTA, field initializers, the analysis port, the tree shaker): must
//       equal c1.dill. Answers as Dart 3.14.2.
//   tfa_transformer stage <input.dill> <out.dill>
//       all of `transformComponent` on the port alone (step final
//       included): must equal stock.dill, or exit with "declined: ...".
//   tfa_transformer c1 <analysis.dill> <out.dill>
//       the tree shaker, fed upstream's analysis results from the dump,
//       keyed offsets put back: must equal c1.dill.
#![forbid(unsafe_code)]

use std::process::ExitCode;

use kernel::ast::Component;
use kernel::binary::ast_from_binary::loadComponentWithMetadataInOrder;
use kernel::binary::ast_to_binary::writeComponentToBytes;
use vm::metadata::Repository;
use vm::transformations::type_flow::analysis_dump::{AnalysisDump, AnalysisDumpRepository, DumpedAnalysisResults, analysisDumpTag};
use vm::transformations::type_flow::keys::restoreOffsets;
use vm::transformations::type_flow::transformer::beforeAnalysis;
use vm::transformations::type_flow::tree_shaker::treeShakeComponent;
use vm::transformations::type_flow::Upstream;
use vm::transformations::type_flow::stage::{transformComponent, transformToTreeShaken};

fn readWithDump(path: &str) -> Result<(Component, DumpedAnalysisResults), String> {
    let bytes = std::fs::read(path).map_err(|e| format!("{path}: {e}"))?;
    let repositories = || -> Vec<Box<dyn kernel::ast::MetadataRepository>> {
        let mut r = vm::metadata::vmRepositories();
        r.push(Box::new(AnalysisDumpRepository()));
        r
    };
    let mut component = loadComponentWithMetadataInOrder(&bytes, &[], &repositories).map_err(|e| format!("{path}: {e}"))?;
    let dump: AnalysisDump = {
        let repo = component
            .metadata
            .iter()
            .find(|r| r.tag() == analysisDumpTag)
            .and_then(|r| r.asAny().downcast_ref::<Repository<AnalysisDump>>())
            .ok_or("no analysis dump")?;
        repo.mapping.values().next().cloned().ok_or("empty analysis dump")?
    };
    component.metadata.retain(|r| r.tag() != analysisDumpTag);
    // Repositories upstream's component did not carry are not written.
    let mut results = DumpedAnalysisResults::new(&dump, &component);
    results.resolveVariables(&component);
    Ok((component, results))
}

fn run(args: &[String]) -> Result<(), String> {
    match args.first().map(String::as_str) {
        Some("keys") if args.len() == 3 => {
            let (mut component, results) = readWithDump(&args[1])?;
            let original: Vec<_> = results.keyed.iter().map(|(_, o)| *o).collect();
            let restored = restoreOffsets(&mut component, &original);
            eprintln!(
                "keys: {} keyed, {} restored, {} call sites, {} variables",
                original.len(),
                restored,
                results.callSiteCount(),
                results.varByKey.len()
            );
            let out = writeComponentToBytes(&component).map_err(|e| e.to_string())?;
            std::fs::write(&args[2], out).map_err(|e| format!("{}: {e}", args[2]))
        }
        Some("c1") if args.len() == 3 => {
            let (mut component, results) = readWithDump(&args[1])?;
            let original: Vec<_> = results.keyed.iter().map(|(_, o)| *o).collect();
            treeShakeComponent(&mut component, &results);
            restoreOffsets(&mut component, &original);
            let out = writeComponentToBytes(&component).map_err(|e| e.to_string())?;
            std::fs::write(&args[2], out).map_err(|e| format!("{}: {e}", args[2]))
        }
        Some("stage-c1") if args.len() == 3 => {
            let bytes = std::fs::read(&args[1]).map_err(|e| format!("{}: {e}", args[1]))?;
            let mut component =
                loadComponentWithMetadataInOrder(&bytes, &[], &|| -> Vec<Box<dyn kernel::ast::MetadataRepository>> { vec![] }).map_err(|e| format!("{}: {e}", args[1]))?;
            transformToTreeShaken(&mut component, Upstream::Dart3_14_2).map_err(|e| format!("declined: {e}"))?;
            let out = writeComponentToBytes(&component).map_err(|e| e.to_string())?;
            std::fs::write(&args[2], out).map_err(|e| format!("{}: {e}", args[2]))
        }
        Some("stage") if args.len() == 3 => {
            let bytes = std::fs::read(&args[1]).map_err(|e| format!("{}: {e}", args[1]))?;
            let mut component =
                loadComponentWithMetadataInOrder(&bytes, &[], &|| -> Vec<Box<dyn kernel::ast::MetadataRepository>> { vec![] }).map_err(|e| format!("{}: {e}", args[1]))?;
            transformComponent(&mut component, Upstream::Dart3_14_2).map_err(|e| format!("declined: {e}"))?;
            let out = writeComponentToBytes(&component).map_err(|e| e.to_string())?;
            std::fs::write(&args[2], out).map_err(|e| format!("{}: {e}", args[2]))
        }
        Some("c0") if args.len() == 3 => {
            let bytes = std::fs::read(&args[1]).map_err(|e| format!("{}: {e}", args[1]))?;
            let mut component =
                loadComponentWithMetadataInOrder(&bytes, &[], &|| -> Vec<Box<dyn kernel::ast::MetadataRepository>> { vec![] }).map_err(|e| format!("{}: {e}", args[1]))?;
            // Upstream reads TFA's input with no repositories added, so any
            // metadata it carries is dropped (the oracle tool does the same).
            beforeAnalysis(&mut component);
            let out = writeComponentToBytes(&component).map_err(|e| e.to_string())?;
            std::fs::write(&args[2], out).map_err(|e| format!("{}: {e}", args[2]))
        }
        _ => Err("usage: tfa_transformer keys <analysis.dill> <out.dill>".into()),
    }
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match run(&args) {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("{e}");
            ExitCode::FAILURE
        }
    }
}
