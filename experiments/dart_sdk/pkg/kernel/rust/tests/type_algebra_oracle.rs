// Differential test of the type algebra (src/src/types.rs,
// src/src/standard_bounds.rs, src/src/norm.rs, src/src/non_null.rs, the
// substitutors and eliminators of src/type_algebra.rs) against upstream's
// lib/src/types.dart, lib/src/standard_bounds.dart, lib/src/norm.dart,
// lib/src/non_null.dart and lib/type_algebra.dart (not a mirrored file; see
// ../README.md).
//
// oracle/type_algebra.dart writes questions with upstream's answers:
// `corpus/<component>.types` for random and signature-derived type pairs
// over each corpus component's own classes, and `tests/<test>.types` (with
// the environment `tests/<test>.dill`) for the vectors of upstream's own
// tests (norm_test.dart, non_null_test.dart, shared_type_tests.dart). The
// port answers every question against one hierarchy per file, in file
// order, and must give the same text.
//
// Environment:
//   DART          the Dart executable for oracle/type_algebra.dart (default
//                 `dart` on PATH; it has to run this checkout's pkg/kernel).
//   KERNEL_CORPUS the corpus directories, `:`-separated (default
//                 target/kernel_oracle/corpus under the SDK root).
//   TYPE_ORACLE   where the questions go (default target/type_algebra_oracle).
//   TYPE_PAIRS    pairs per component (default 2000); TYPE_SEED the seed (1).
//   TYPE_CORPUS   the component names to use, `,`-separated (default:
//                 every `.dill` that is not concatenated).
#![allow(non_snake_case)]
mod type_grammar;

use std::collections::HashMap;

use kernel::ast::*;
use kernel::binary::ast_from_binary::withDeepStack;
use kernel::src::bounds_checks::{
    calculateBounds, computeVariance, convertSuperBoundedToRegularBounded, findTypeArgumentIssues, findTypeArgumentIssuesForInvocation,
    hasGenericFunctionTypeAsTypeArgument, instantiateToBounds,
};
use kernel::src::non_null::computeNonNull;
use kernel::src::norm::norm;
use kernel::type_algebra::TypeParameterEliminator;
use type_grammar::*;

const TOOL: &str = "pkg/kernel/rust/oracle/type_algebra.dart";

/// The port's answer to one question of oracle/type_algebra.dart.
fn kernelAnswer(c: &Case) -> String {
    let (op, s, t, types, coreTypes, index) = (c.op, c.s, c.t, c.types, c.coreTypes, c.index);
    let scope = &types.scope;
    let write = |ty: &DartType| c.write(ty);
    let _ = HashMap::<u8, u8>::new();
            let b = |v: bool| if v { "true".to_string() } else { "false".to_string() };
            match op {
                "sub" => b(types.isSubtypeOf(&s, &t)),
                "eq" => b(scope.equal(&s, &t)),
                "lub" => write(&types.getStandardUpperBound(&s, &t)),
                "glb" => write(&types.getStandardLowerBound(&s, &t)),
                "norm" => write(&norm(&types, &s)),
                "nonnull" => write(&computeNonNull(scope, &s)),
                "elim" => {
                    let mut nominal = Vec::new();
                    collectNominal(scope, &s, &mut nominal);
                    let mut eliminator = TypeParameterEliminator::new(vec![], nominal, coreTypes.objectClass, coreTypes.functionClass);
                    let greatest = eliminator.eliminateToGreatest(scope, &s);
                    let least = eliminator.eliminateToLeast(scope, &s);
                    let g = c.writePlain(&greatest);
                    let l = c.writePlain(&least);
                    format!("{g}~{l}")
                }
                "pred" => format!(
                    "{}{}{}{}{}",
                    nullabilityChar(scope.nullability(&s)),
                    types.isTop(&s) as u8,
                    types.isBottom(&s) as u8,
                    types.isNull(&s) as u8,
                    types.isObject(&s) as u8
                ),
                "superbounded" => match convertSuperBoundedToRegularBounded(&types, &s, kernel::src::ast::types::Variance::covariant) {
                    Some(t) => write(&t),
                    None => "null".to_string(),
                },
                "issues" => {
                    let a = issuesText(&write, &findTypeArgumentIssues(&types, &s, true, false));
                    let b = issuesText(&write, &findTypeArgumentIssues(&types, &s, false, true));
                    format!("{a}~{b}")
                }
                "variance" => {
                    let mut nominal = Vec::new();
                    collectNominal(scope, &s, &mut nominal);
                    nominal.iter().map(|p| varianceName(computeVariance(&types, *p, &s))).collect::<Vec<_>>().join(",")
                }
                "hasgen" => b(hasGenericFunctionTypeAsTypeArgument(scope, &s)),
                "invissues" => {
                    let DartType::Interface { classReference, typeArguments, .. } = &s else { panic!("invissues") };
                    let parameters = &index.class(*classReference).unwrap().typeParameters;
                    issuesText(&write, &findTypeArgumentIssuesForInvocation(&types, parameters, typeArguments, false))
                }
                "bounds" => write(&instantiateToBounds(&types, &s)),
                "calcbounds" => {
                    let DartType::Extension { extensionTypeDeclarationReference, .. } = &s else { panic!("calcbounds") };
                    let parameters = &index.extensionType(*extensionTypeDeclarationReference).unwrap().typeParameters;
                    calculateBounds(&types, parameters).iter().map(|t| write(t)).collect::<Vec<_>>().join(",")
                }
                _ => panic!("unknown op {op}"),
            }
        }))
}

#[test]
fn upstream_test_vectors() {
    let dir = oracle_dir().join("tests");
    if !dir.join("shared_type_tests.types").exists() {
        run_oracle(TOOL, &["tests".into(), dir.display().to_string()]);
    }
    let mut outcomes = Vec::new();
    for name in ["norm_test", "non_null_test", "shared_type_tests"] {
        let dill = dir.join(format!("{name}.dill"));
        let types = dir.join(format!("{name}.types"));
        outcomes.push((name.to_string(), withDeepStack(move || checkWith(&dill, &types, &|| None, &kernelAnswer))));
    }
    report("upstream test vectors", outcomes);
}

#[test]
fn corpus_type_pairs() {
    let dir = oracle_dir().join("corpus");
    let files = corpus();
    let missing: Vec<String> =
        files.iter().filter(|f| !dir.join(format!("{}.types", f.file_name().unwrap().to_str().unwrap())).exists()).map(|f| f.display().to_string()).collect();
    if !missing.is_empty() {
        let mut args = vec![
            "corpus".to_string(),
            dir.display().to_string(),
            std::env::var("TYPE_SEED").unwrap_or_else(|_| "1".into()),
            std::env::var("TYPE_PAIRS").unwrap_or_else(|_| "2000".into()),
        ];
        args.extend(missing);
        run_oracle(TOOL, &args);
    }
    let mut outcomes = Vec::new();
    for file in files {
        let name = file.file_name().unwrap().to_str().unwrap().to_string();
        let types = dir.join(format!("{name}.types"));
        outcomes.push((name, withDeepStack(move || checkWith(&file, &types, &|| None, &kernelAnswer))));
    }
    report("corpus type pairs", outcomes);
}
