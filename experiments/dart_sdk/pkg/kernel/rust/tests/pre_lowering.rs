// The constant-evaluator oracle's pre-lowering pattern encoding (not a
// mirrored file; see ../README.md, "The pre-lowering pattern encoding").
//
// fixtures/patterns-pre-lowering.dill is a program full of patterns as
// constant evaluation gets it (before the CFE lowers them), written by
// pkg/front_end/rust/oracle/pre_lowering_binary.dart without the platform
// (fixtures/README.md says how). Upstream's format cannot hold such a tree,
// so format 141's reader must keep refusing it as upstream's does, and the
// separate entry point must read it whole.
use kernel::ast::*;
use kernel::binary::ast_from_binary::{loadComponentFromBytes, loadPreLoweringComponentFromBytes};
use kernel::visitor::{Node, children};

const fixture: &[u8] = include_bytes!("fixtures/patterns-pre-lowering.dill");

fn patterns(component: &Component) -> Vec<&Pattern> {
    let mut found = Vec::new();
    let mut stack: Vec<Node> = component.libraries.iter().flat_map(|l| &l.procedures).map(|p| Node::FunctionNode(&p.function)).collect();
    while let Some(node) = stack.pop() {
        if let Node::Pattern(p) = node {
            found.push(p);
        }
        stack.extend(children(node));
    }
    found
}

#[test]
fn format_141s_reader_still_refuses_pre_lowering_patterns_as_upstream_does() {
    assert!(loadComponentFromBytes(fixture).is_err());
}

#[test]
fn the_pre_lowering_reader_reads_every_pattern() {
    let component = loadPreLoweringComponentFromBytes(fixture).unwrap();
    let found = patterns(&component);
    let joint = found
        .iter()
        .find_map(|p| match p {
            Pattern::Or { orPatternJointVariables, jointVariableDeclarations, .. } if !jointVariableDeclarations.is_empty() => Some((orPatternJointVariables, jointVariableDeclarations)),
            _ => None,
        })
        .expect("an OrPattern declaring its joint variable");
    assert_eq!(joint.0, &joint.1.iter().map(|v| v.id).collect::<Vec<_>>());
    for kind in ["Constant", "Relational", "Variable", "List", "Map", "Object", "Record", "Rest", "Wildcard"] {
        assert!(
            found.iter().any(|p| format!("{p:?}").starts_with(kind)),
            "no {kind} pattern read"
        );
    }
}

#[test]
fn the_format_141_writer_refuses_joint_variable_declarations() {
    let component = loadPreLoweringComponentFromBytes(fixture).unwrap();
    let error = kernel::binary::ast_to_binary::writeComponentToBytes(&component).unwrap_err();
    assert!(error.0.contains("pre-lowering"), "{}", error.0);
}
