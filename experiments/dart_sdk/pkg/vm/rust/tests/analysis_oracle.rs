// The oracle for the port of lib/transformations/type_flow/analysis.dart.
//
// oracle/analysis_dump.dart runs upstream's type-flow stage up to the end of
// its analysis on a component and writes, per input, `c0.dill` (the
// component the analysis ran on), `roots.txt` (the roots it was given, in
// order) and `analysis.txt` (every answer the transformer can ask for, one
// fact per line, sorted). This test runs the port's analysis on the same
// `c0.dill` with the same roots, prints the same lines, and compares.
//
//   TFA_ANALYSIS_ORACLE  the directory holding one sub-directory per input
//                        (default ~/.cache/tfa-oracle/analysis)
#![allow(non_snake_case)]

use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;

use kernel::ast::*;
use kernel::binary::ast_from_binary::loadComponentFromBytes;
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::CoreTypes;
use kernel::reference_index::{MemberNode, NodeIndex};
use kernel::type_environment::TypeEnvironment;
use kernel::visitor::{Node, children};
use vm::transformations::type_flow::{Env, Upstream};
use vm::transformations::type_flow::analysis::{EntryPointsListener, GenericInterfacesInfoImpl, TypeFlowAnalysis, defaultTFAConfiguration};
use vm::transformations::type_flow::calls::{CallKind, Selector};
use vm::transformations::type_flow::summary::NodeId;
use vm::transformations::type_flow::analysis_results::NativeCodeOracleResults;
use vm::transformations::type_flow::native_code::{EntryPointEvent, NativeCodeOracle, RawCall, visitEntryPoints};
use vm::transformations::type_flow::rta::RapidTypeAnalysis;
use vm::transformations::type_flow::transformer::{CleanupAnnotations, MoveFieldInitializers};
use vm::transformations::type_flow::types::{MemberId, Type};

fn oracleDir() -> PathBuf {
    match std::env::var("TFA_ANALYSIS_ORACLE") {
        Ok(d) => PathBuf::from(d),
        Err(_) => PathBuf::from(std::env::var("HOME").unwrap()).join(".cache/tfa-oracle/analysis"),
    }
}

/// `CanonicalName.toStringInternal()`.
fn fullName(index: &NodeIndex, name: CnId) -> String {
    let names = &index.component.names;
    let mut parts = Vec::new();
    let mut n = name;
    while !names.isRoot(n) {
        parts.push(index.string(names.name(n)));
        n = names.parent(n).unwrap();
    }
    parts.reverse();
    parts.join("::")
}

fn bits(flags: &[(&str, bool)]) -> String {
    flags.iter().filter(|(_, b)| *b).map(|(n, _)| *n).collect::<Vec<_>>().join(",")
}

fn argsText(values: &[Type], names: &[String], env: &Env) -> String {
    let positional = values.len() - names.len();
    let mut parts = Vec::new();
    for v in &values[..positional] {
        parts.push(v.toText(env));
    }
    for (i, n) in names.iter().enumerate() {
        parts.push(format!("{n}: {}", values[positional + i].toText(env)));
    }
    format!("({})", parts.join(", "))
}

/// The pre-order numbering of analysis_dump.dart's `_Numbering`.
#[derive(Default)]
struct Numbering<'a> {
    e: usize,
    i: usize,
    v: usize,
    f: usize,
    nodes: Vec<(String, Node<'a>, bool)>,
}

impl<'a> Numbering<'a> {
    fn walk(&mut self, node: Node<'a>, parentIsLocalFunction: bool) {
        let key = match node {
            Node::Expression(_) => Some(format!("e{}", post(&mut self.e))),
            Node::Initializer(_) => Some(format!("i{}", post(&mut self.i))),
            Node::Variable(_) => Some(format!("v{}", post(&mut self.v))),
            Node::FunctionNode(_) => Some(format!("f{}", post(&mut self.f))),
            _ => None,
        };
        if let Some(k) = key {
            self.nodes.push((k, node, parentIsLocalFunction));
        }
        let isLocal = matches!(
            node,
            Node::Expression(Expression::FunctionExpression { .. }) | Node::Statement(Statement::FunctionDeclaration { .. })
        );
        for c in children(node) {
            self.walk(c, isLocal);
        }
    }
}

fn post(n: &mut usize) -> usize {
    *n += 1;
    *n - 1
}

fn memberRoots<'a>(m: MemberNode<'a>) -> Vec<Node<'a>> {
    let mut roots: Vec<Node<'a>> = m.annotations().iter().map(Node::Expression).collect();
    match m {
        MemberNode::Field(f) => {
            if let Some(i) = &f.initializer {
                roots.push(Node::Expression(i));
            }
        }
        MemberNode::Procedure(p) => roots.push(Node::FunctionNode(&p.function)),
        MemberNode::Constructor(c) => {
            roots.extend(c.initializers.iter().map(Node::Initializer));
            roots.push(Node::FunctionNode(&c.function));
        }
    }
    roots
}

fn run(dir: &PathBuf) -> String {
    let bytes = fs::read(dir.join("c0.dill")).unwrap();
    let component = loadComponentFromBytes(&bytes).unwrap();
    let index = NodeIndex::new(&component);
    let coreTypes = CoreTypes::new(&index);
    let hierarchy = ClassHierarchy::new(&index, &coreTypes);
    let typeEnvironment = TypeEnvironment::new(&coreTypes, &hierarchy);
    // The upstream that wrote the dump (`upstream.txt`, its Dart version);
    // dumps from before that file were all written by 3.15.0-dev.
    let upstream = fs::read_to_string(dir.join("upstream.txt"))
        .ok()
        .and_then(|v| Upstream::fromText(&v))
        .unwrap_or(Upstream::Dart3_15Dev);
    let env = Env { index: &index, coreTypes: &coreTypes, hierarchy: &hierarchy, typeEnvironment: &typeEnvironment, upstream };
    let gii = GenericInterfacesInfoImpl::new(&env);
    let analysis = TypeFlowAnalysis::new(&env, &gii, defaultTFAConfiguration);
    analysis.init();

    let mut byName: HashMap<String, CnId> = HashMap::new();
    for n in 0..component.names.len() as CnId {
        if !component.names.isRoot(n) {
            byName.insert(fullName(&index, n), n);
        }
    }
    let lookup = |name: &str| *byName.get(name).unwrap_or_else(|| panic!("no canonical name {name}"));
    let callKind = |k: &str| match k {
        "Method" => CallKind::Method,
        "PropertyGet" => CallKind::PropertyGet,
        "PropertySet" => CallKind::PropertySet,
        "FieldInitializer" => CallKind::FieldInitializer,
        "SetFieldInConstructor" => CallKind::SetFieldInConstructor,
        other => panic!("call kind {other}"),
    };
    // The roots: the port's own (RTA on the input after CleanupAnnotations,
    // the entry points native_code.dart's visitor finds on c0, `main`), which
    // must be upstream's `roots.txt` line for line; `TFA_ROOTS=upstream`
    // replays roots.txt instead (to tell a roots difference from an
    // analysis one).
    let (rootLines, overridden) = if std::env::var("TFA_ROOTS").as_deref() == Ok("upstream") {
        let text = fs::read_to_string(dir.join("roots.txt")).unwrap();
        let lines: Vec<String> = text.lines().map(String::from).collect();
        let overridden: Vec<CnId> = lines.iter().filter_map(|l| l.strip_prefix("overridden ")).map(lookup).collect();
        (lines, overridden)
    } else {
        let (lines, overridden) = portRoots(dir, &bytes, &index, &coreTypes);
        let expected = fs::read_to_string(dir.join("roots.txt")).unwrap();
        let actual = format!("{}\n", lines.join("\n"));
        let _ = fs::write(dir.join("roots.rust.txt"), &actual);
        if actual != expected {
            let a: std::collections::HashSet<&str> = actual.lines().collect();
            let e: std::collections::HashSet<&str> = expected.lines().collect();
            panic!(
                "roots differ: {} lines only in the port, {} only upstream, {} vs {} lines",
                a.difference(&e).count(),
                e.difference(&a).count(),
                actual.lines().count(),
                expected.lines().count()
            );
        }
        (lines, overridden)
    };
    // The dynamically overridden members first: the oracle answers for them
    // whatever the order.
    for m in overridden {
        analysis.addDynamicallyOverriddenMember(m);
    }
    for line in &rootLines {
        let parts: Vec<&str> = line.split(' ').collect();
        match parts[0] {
            "call" => {
                let member = MemberId::Node(lookup(parts[3]));
                let kind = callKind(parts[2]);
                let selector = match parts[1] {
                    "direct" => Selector::Direct { member, callKind: kind },
                    "interface" => Selector::Interface { member, callKind: kind },
                    "virtual" => Selector::Virtual { member, callKind: kind },
                    other => panic!("selector {other}"),
                };
                analysis.addRawCall(selector);
            }
            "allocate" | "rta" => {
                analysis.addAllocatedClass(lookup(parts[1]));
            }
            "extendable" => analysis.addDynamicallyExtendableClass(lookup(parts[1])),
            "dynamic" => analysis.recordMemberCalledDynamicallyPublic(&MemberId::Node(lookup(parts[2])), parts[1] == "getter"),
            "main" => analysis.addRawCall(Selector::Direct { member: MemberId::Node(lookup(parts[1])), callKind: CallKind::Method }),
            "overridden" => {}
            other => panic!("root {other}"),
        }
    }
    let started = std::time::Instant::now();
    analysis.process();
    eprintln!("{dir:?}: analysis {:?}", started.elapsed());

    let mut lines: Vec<String> = Vec::new();
    for library in &component.libraries {
        for cls in &library.classes {
            if analysis.isClassAllocated(cls.reference) {
                lines.push(format!("allocated {}", fullName(&index, cls.reference)));
            }
        }
        let mut members: Vec<MemberNode> = Vec::new();
        members.extend(library.fields.iter().map(MemberNode::Field));
        members.extend(library.procedures.iter().map(MemberNode::Procedure));
        for cls in &library.classes {
            members.extend(cls.fields.iter().map(MemberNode::Field));
            members.extend(cls.constructors.iter().map(MemberNode::Constructor));
            members.extend(cls.procedures.iter().map(MemberNode::Procedure));
        }
        for m in members {
            dumpMember(&analysis, &env, m, &mut lines);
        }
    }
    lines.sort();
    format!("{}\n", lines.join("\n"))
}

fn dumpMember<'a>(analysis: &TypeFlowAnalysis<'a>, env: &Env<'a>, m: MemberNode<'a>, lines: &mut Vec<String>) {
    let index = env.index;
    let reference = m.reference();
    let name = fullName(index, reference);
    let id = MemberId::Node(reference);
    if let MemberNode::Field(_) = m {
        if let Some((t, init, get, set)) = analysis.fieldInfo(&id) {
            lines.push(format!("field {name} value={} {}", t.toText(env), bits(&[("init", init), ("get", get), ("set", set)])));
        }
    } else if analysis.isMemberUsed(&id) {
        let (values, names) = analysis.argumentTypes(&id).unwrap();
        let unchecked: Vec<String> = analysis
            .uncheckedParameters(&id)
            .unwrap()
            .iter()
            .map(|v| {
                let s = index.string(v.name);
                if s.is_empty() { "null".into() } else { s }
            })
            .collect();
        lines.push(format!(
            "member {name} args={} result={} unchecked={}",
            argsText(&values, &names, env),
            analysis.resultType(&id).unwrap().toText(env),
            unchecked.join(",")
        ));
    }
    let flags = bits(&[
        ("tearoff", analysis.isTearOffTaken(&id)),
        ("dynamic", analysis.isCalledDynamically(&id)),
        ("getter-dynamic", analysis.isGetterCalledDynamically(&id)),
        ("via-this", analysis.isCalledViaThis(&id)),
        ("not-via-this", analysis.isCalledNotViaThis(&id)),
    ]);
    if !flags.is_empty() {
        lines.push(format!("flags {name} {flags}"));
    }

    let mut numbering = Numbering::default();
    for r in memberRoots(m) {
        numbering.walk(r, false);
    }
    for (key, node, parentIsLocal) in &numbering.nodes {
        let nodeId = match node {
            Node::Expression(e) => Some(NodeId::expression(e)),
            Node::Initializer(i) => Some(NodeId(*i as *const Initializer as usize)),
            _ => None,
        };
        if let Some(nid) = nodeId {
            if let Some(site) = analysis.callSite(nid) {
                let target = match &site.monomorphicTarget {
                    None => "-".to_string(),
                    Some(MemberId::Node(r)) => fullName(index, *r),
                    Some(_) => "call".to_string(),
                };
                lines.push(format!(
                    "call {name} {key} {} target={target} result={}",
                    bits(&[
                        ("reachable", site.isReachable),
                        ("result-used", site.isResultUsed),
                        ("monomorphic", site.isMonomorphic),
                        ("polymorphic", site.isPolymorphic),
                        ("nullable-receiver", site.isNullableReceiver),
                        ("receiver-may-be-int", site.receiverMayBeInt),
                        ("checked", site.useCheckedEntry),
                    ]),
                    site.resultType.toText(env)
                ));
            }
        }
        if let Node::Expression(e) = node {
            let nid = NodeId::expression(e);
            if let Expression::AsExpression { .. } = e {
                if let Some((pass, fail)) = analysis.explicitCast(nid) {
                    lines.push(format!("cast {name} {key} pass={pass} fail={fail}"));
                }
            }
            if let Expression::IsExpression { .. } = e {
                if let Some((pass, fail)) = analysis.isTest(nid) {
                    lines.push(format!("is {name} {key} pass={pass} fail={fail}"));
                }
            }
            if let Some((n, nn)) = analysis.nullTest(nid) {
                lines.push(format!("null {name} {key} always-null={n} always-not-null={nn}"));
            }
        }
        if let Node::Variable(v) = node {
            if let Some(t) = analysis.capturedVariableType(v) {
                lines.push(format!("captured {name} {key} {}", t.toText(env)));
            }
        }
        // Only 3.15 answers this (analysis_dump.dart asks it only there).
        if let (Node::FunctionNode(f), true, false) = (node, parentIsLocal, env.is3_14()) {
            if analysis.isLocalFunctionUsed(reference, *f as *const FunctionNode as usize) {
                lines.push(format!("local {name} {key} used"));
            }
        }
    }
}

#[test]
fn analysis_oracle() {
    let root = oracleDir();
    let mut names: Vec<String> = fs::read_dir(&root)
        .map(|d| d.filter_map(|e| e.ok()).filter(|e| e.path().join("analysis.txt").exists()).map(|e| e.file_name().to_string_lossy().into_owned()).collect())
        .unwrap_or_default();
    names.sort();
    if let Ok(only) = std::env::var("TFA_ORACLE_ONLY") {
        names.retain(|n| only.split(',').any(|o| n.contains(o)));
    }
    assert!(!names.is_empty(), "no oracle inputs in {root:?} (run oracle/analysis_dump.dart)");
    let mut identical = 0;
    let mut failures = Vec::new();
    for name in &names {
        let dir = root.join(name);
        let expected = fs::read_to_string(dir.join("analysis.txt")).unwrap();
        let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run(&dir)));
        match result {
            Ok(actual) => {
                let _ = fs::write(dir.join("analysis.rust.txt"), &actual);
                if actual == expected {
                    identical += 1;
                } else {
                    let a: std::collections::HashSet<&str> = actual.lines().collect();
                    let e: std::collections::HashSet<&str> = expected.lines().collect();
                    let onlyA = a.iter().filter(|l| !e.contains(*l)).count();
                    let onlyE = e.iter().filter(|l| !a.contains(*l)).count();
                    failures.push(format!("{name}: {onlyA} lines only in the port, {onlyE} only upstream (of {} upstream)", e.len()));
                }
            }
            Err(p) => {
                let msg = p.downcast_ref::<String>().cloned().or_else(|| p.downcast_ref::<&str>().map(|s| s.to_string())).unwrap_or_default();
                failures.push(format!("{name}: panicked: {msg}"));
            }
        }
    }
    eprintln!("analysis oracle: {identical} of {} inputs identical", names.len());
    for f in &failures {
        eprintln!("FAIL {f}");
    }
    assert!(failures.is_empty());
}

/// The transformer oracle's directory (its `<name>/input.dill[.gz]` is what
/// the stage is given).
fn transformerDir() -> PathBuf {
    match std::env::var("TFA_TRANSFORMER_ORACLE") {
        Ok(d) => PathBuf::from(d),
        Err(_) => PathBuf::from(std::env::var("HOME").unwrap()).join(".cache/tfa-transformer-oracle-3142"),
    }
}

fn readInput(name: &str) -> Vec<u8> {
    let dir = transformerDir().join(name);
    let plain = dir.join("input.dill");
    if plain.exists() {
        return fs::read(plain).unwrap();
    }
    let gz = dir.join("input.dill.gz");
    let out = std::process::Command::new("gzip").arg("-dc").arg(&gz).output().unwrap_or_else(|e| panic!("{gz:?}: {e}"));
    assert!(out.status.success(), "no input for {name} in {:?}", transformerDir());
    out.stdout
}

/// The roots the port finds, as analysis_dump.dart prints them: the stage
/// up to the analysis run by the port on `input.dill` (CleanupAnnotations,
/// RTA, MoveFieldInitializers, whose result must equal [c0Bytes]), then
/// the entry-point visitor on c0, `main` and RTA's classes. Also every
/// member the pragmas mark dynamically overridden.
fn portRoots(dir: &std::path::Path, c0Bytes: &[u8], index: &NodeIndex, coreTypes: &CoreTypes) -> (Vec<String>, Vec<CnId>) {
    let name = dir.file_name().unwrap().to_string_lossy().into_owned();
    let input = readInput(&name);
    let mut component = kernel::binary::ast_from_binary::loadComponentWithMetadataInOrder(&input, &[], &|| -> Vec<Box<dyn kernel::ast::MetadataRepository>> {
        vec![]
    })
    .unwrap();
    CleanupAnnotations::new(&component).visitComponent(&mut component);
    let rtaNames: Vec<String> = {
        let inputIndex = NodeIndex::new(&component);
        let inputCore = CoreTypes::new(&inputIndex);
        let rta = RapidTypeAnalysis::new(&inputIndex, &inputCore).unwrap_or_else(|e| panic!("RTA declined: {e}"));
        rta.allocatedClasses().into_iter().map(|c| fullName(&inputIndex, c)).collect()
    };
    MoveFieldInitializers::transformComponent(&mut component);
    let c0 = kernel::binary::ast_to_binary::writeComponentToBytes(&component).unwrap();
    assert!(c0 == c0Bytes, "the port's c0 differs from c0.dill");
    let _ = coreTypes;

    let mut lines = Vec::new();
    let mut oracle = NativeCodeOracle::new(index);
    let events = visitEntryPoints(index, &mut oracle).unwrap_or_else(|e| panic!("entry points declined: {e}"));
    let kindName = |k: CallKind| match k {
        CallKind::Method => "Method",
        CallKind::PropertyGet => "PropertyGet",
        CallKind::PropertySet => "PropertySet",
        CallKind::FieldInitializer => "FieldInitializer",
        CallKind::SetFieldInConstructor => "SetFieldInConstructor",
    };
    for e in events {
        lines.push(match e {
            EntryPointEvent::AddRawCall(RawCall::Direct { member, callKind }) => {
                format!("call direct {} {}", kindName(callKind), fullName(index, member))
            }
            EntryPointEvent::AddRawCall(RawCall::Interface { member, callKind }) => {
                format!("call interface {} {}", kindName(callKind), fullName(index, member))
            }
            EntryPointEvent::AddAllocatedClass(c) => format!("allocate {}", fullName(index, c)),
            EntryPointEvent::AddDynamicallyExtendableClass(c) => format!("extendable {}", fullName(index, c)),
            EntryPointEvent::RecordMemberCalledDynamically { member, isGetter } => {
                format!("dynamic {} {}", if isGetter { "getter" } else { "method" }, fullName(index, member))
            }
        });
    }
    for library in &index.component.libraries {
        for cls in &library.classes {
            let members = cls
                .fields
                .iter()
                .map(|f| f.fieldReference)
                .chain(cls.procedures.iter().map(|p| p.reference))
                .chain(cls.constructors.iter().map(|c| c.reference));
            for m in members {
                if oracle.isDynamicallyOverriddenMember(m) {
                    lines.push(format!("overridden {}", fullName(index, m)));
                }
            }
        }
    }
    if let Some(main) = index.component.mainMethod {
        lines.push(format!("main {}", fullName(index, main)));
    }
    for n in rtaNames {
        lines.push(format!("rta {n}"));
    }
    let overridden = oracle.dynamicallyOverriddenMembers.iter().copied().collect();
    (lines, overridden)
}
