// Differential test of the type-schema layer (src/type_inference/) against
// upstream's lib/src/type_inference/type_schema*.dart and standard_bounds.dart
// (not a mirrored file; see ../README.md).
//
// oracle/type_schema.dart writes questions with upstream's answers:
// `corpus/<component>.types` for random schemas (types with the unknown
// type in some of their parts) over each corpus component's own classes,
// and `tests/*.types` (with each test environment's `.dill`) for the
// vectors of upstream's type_schema_elimination_nnbd_test and
// type_schema_environment_test. The port answers every question against
// one TypeSchemaEnvironment per file, in file order. The type grammar and
// the runner are pkg/kernel's (../../kernel/rust/tests/type_grammar).
//
// Environment: as tests/type_algebra_oracle.rs in pkg/kernel, with
// SCHEMA_ORACLE for the questions (default target/type_schema_oracle).
#![allow(non_snake_case)]
#[path = "../../../kernel/rust/tests/type_grammar/mod.rs"]
mod type_grammar;

use kernel::ast::*;
use kernel::binary::ast_from_binary::withDeepStack;
use kernel::core_types::Nullability;
use front_end::type_inference::type_schema::isKnown;
use front_end::type_inference::type_schema_elimination::{greatestClosure, leastClosure};
use front_end::type_inference::type_schema_environment::{TypeSchemaEnvironment, TypeSchemaHooks};
use type_grammar::*;

const TOOL: &str = "pkg/front_end/rust/oracle/type_schema.dart";

fn schema_dir() -> std::path::PathBuf {
    under_root(&std::env::var("SCHEMA_ORACLE").unwrap_or_else(|_| "target/type_schema_oracle".into()))
}

fn hooks() -> Option<Box<dyn kernel::src::types::TypesHooks>> {
    Some(Box::new(TypeSchemaHooks))
}

/// The port's answer to one question of oracle/type_schema.dart.
fn schemaAnswer(c: &Case) -> String {
    let (s, t, types) = (c.s, c.t, c.types);
    let environment = TypeSchemaEnvironment { types };
    let objectNullable = types.rawType(types.coreTypes.objectClass, Nullability::nullable);
    let b = |v: bool| if v { "true".to_string() } else { "false".to_string() };
    match c.op {
        "ssub" => b(environment.isSubtypeOf(s, t)),
        "slub" => c.write(&environment.getStandardUpperBound(s, t)),
        "sglb" => c.write(&environment.getStandardLowerBound(s, t)),
        "gclosure" => c.write(&greatestClosure(&types.scope, s, &objectNullable)),
        "lclosure" => c.write(&leastClosure(&types.scope, s, &objectNullable)),
        "isknown" => b(isKnown(&types.scope, s)),
        "envtop" => b(environment.isTop(s)),
        "binop" => c.write(&environment.getContextTypeOfSpecialCasedBinaryOperator(s, t, s)),
        "ternop" => c.write(&environment.getContextTypeOfSpecialCasedTernaryOperator(s, t, s)),
        op => panic!("unknown op {op}"),
    }
}

#[test]
fn upstream_test_vectors() {
    let dir = schema_dir().join("tests");
    if !dir.join("environment_tests.txt").exists() {
        run_oracle(TOOL, &["tests".into(), dir.display().to_string()]);
    }
    let mut names = vec!["type_schema_elimination_nnbd_test".to_string()];
    names.extend(std::fs::read_to_string(dir.join("environment_tests.txt")).unwrap().lines().map(String::from));
    let mut outcomes = Vec::new();
    for name in names {
        let dill = dir.join(format!("{name}.dill"));
        let questions = dir.join(format!("{name}.types"));
        outcomes.push((name, withDeepStack(move || checkWith(&dill, &questions, &hooks, &schemaAnswer))));
    }
    report("upstream test vectors", outcomes);
}

#[test]
fn corpus_schema_pairs() {
    let dir = schema_dir().join("corpus");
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
        let questions = dir.join(format!("{name}.types"));
        outcomes.push((name, withDeepStack(move || checkWith(&file, &questions, &hooks, &schemaAnswer))));
    }
    report("corpus schema pairs", outcomes);
}
