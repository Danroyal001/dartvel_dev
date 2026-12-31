// Not a mirrored file: transformer.dart's `transformComponent`, the steps
// the port has, in upstream's order and with gen_kernel's settings (no
// protobuf tree shaking, RTA on): `CleanupAnnotations`, RTA,
// `MoveFieldInitializers`, the analysis (roots: the entry points the
// pragmas declare, `main`, RTA's classes), then the tree shaker fed by the
// analysis port through `analysis_export`. [transformComponent] adds
// step final: devirtualization, the table selectors, signature shaking
// (declining when it would change a signature), unboxing and
// `AnnotateKernel`, with the metadata in upstream's repository order.
//
// Anything the port does not cover is an `Err` (a decline); a panic inside
// is caught and turned into one, so a caller can always fall back to Dart.
use kernel::ast::*;
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::CoreTypes;
use kernel::reference_index::NodeIndex;
use kernel::type_environment::TypeEnvironment;

use super::analysis::{EntryPointsListener, GenericInterfacesInfoImpl, TypeFlowAnalysis, defaultTFAConfiguration};
use super::analysis_dump::DumpedAnalysisResults;
use super::analysis_results::NodeKey;
use super::analysis_export::{applyKeys, export};
use super::calls::Selector;
use super::keys::restoreOffsets;
use super::native_code::{EntryPointEvent, NativeCodeOracle, RawCall, visitEntryPoints};
use super::rta::RapidTypeAnalysis;
use super::transformer::{CleanupAnnotations, MoveFieldInitializers};
use super::tree_shaker::{ConstantShaker, FieldMorpher, snapshotOf, treeShakeComponent, treeShakeWith};
use super::annotate_kernel::{Annotations, Context, NULL_CONSTANT, Target};
use super::signature_shaking::{Facts as SignatureFacts, SignatureShaker, applyPlan};
use kernel::type_environment::{StaticTypeContext, constantType};
use super::table_selector_assigner::TableSelectorAssigner;
use super::unboxing_info::UnboxingInfoManager;
use kernel::src::types::Types;
use kernel::binary::ast_to_binary::{TraceOnly, metadataNodesOf};
use crate::metadata::closure_id::{ClosureId, ClosureIdMetadataRepository};
use crate::metadata::direct_call::DirectCallMetadataRepository;
use crate::metadata::inferred_type::{InferredArgTypeMetadataRepository, InferredReturnTypeMetadataRepository, InferredTypeMetadataRepository};
use crate::metadata::procedure_attributes::ProcedureAttributesMetadataRepository;
use crate::metadata::table_selector::TableSelectorMetadataRepository;
use crate::metadata::unboxing_info::{UnboxingInfoMetadata, UnboxingInfoMetadataRepository};
use crate::metadata::unreachable::{UnreachableNode, UnreachableNodeMetadataRepository};
use super::keys::{expressionFileOffset, forEachNode, keyOf};
use kernel::fx::HashMap;
use kernel::visitor::Node;
use super::types::MemberId;
use super::{Env, Upstream};

/// Runs `transformComponent` up to and including the tree shaker (step c1)
/// on [component], answering as [upstream].
pub fn transformToTreeShaken(component: &mut Component, upstream: Upstream) -> Result<(), String> {
    let caught = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run(component, upstream)));
    match caught {
        Ok(result) => result,
        Err(p) => Err(p
            .downcast_ref::<String>()
            .cloned()
            .or_else(|| p.downcast_ref::<&str>().map(|s| s.to_string()))
            .unwrap_or_else(|| "panic".into())),
    }
}

/// Runs all of `transformComponent` on [component] (step final included).
pub fn transformComponent(component: &mut Component, upstream: Upstream) -> Result<(), String> {
    let caught = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| runAll(component, upstream, true)));
    match caught {
        Ok(result) => result,
        Err(p) => Err(p
            .downcast_ref::<String>()
            .cloned()
            .or_else(|| p.downcast_ref::<&str>().map(|s| s.to_string()))
            .unwrap_or_else(|| "panic".into())),
    }
}

fn run(component: &mut Component, upstream: Upstream) -> Result<(), String> {
    runAll(component, upstream, false)
}

fn runAll(component: &mut Component, upstream: Upstream, withFinal: bool) -> Result<(), String> {
    let mut clock = PhaseClock::new();
    CleanupAnnotations::new(component).visitComponent(component);
    clock.mark("cleanup");
    let allocatedClasses = {
        let index = NodeIndex::new(component);
        let coreTypes = CoreTypes::new(&index);
        RapidTypeAnalysis::new(&index, &coreTypes)?.allocatedClasses()
    };
    clock.mark("rta");
    MoveFieldInitializers::transformComponent(component);
    clock.mark("field initializers");

    let (dump, plan) = {
        let index = NodeIndex::new(component);
        let coreTypes = CoreTypes::new(&index);
        let hierarchy = ClassHierarchy::new(&index, &coreTypes);
        let typeEnvironment = TypeEnvironment::new(&coreTypes, &hierarchy);
        let env = Env { index: &index, coreTypes: &coreTypes, hierarchy: &hierarchy, typeEnvironment: &typeEnvironment, upstream };
        let gii = GenericInterfacesInfoImpl::new(&env);
        // Never dropped: freeing the analysis' millions of small allocations
        // one by one took about a second on a large app. The stage runs once
        // in a compiler process that exits soon after, which frees it all.
        let analysis = std::mem::ManuallyDrop::new(TypeFlowAnalysis::new(&env, &gii, defaultTFAConfiguration));
        analysis.init();
        clock.mark("analysis setup");
        // `TypeFlowAnalysis(...)`: the entry points, through its own oracle.
        let mut oracle = NativeCodeOracle::new(&index);
        let events = visitEntryPoints(&index, &mut oracle)?;
        for m in &oracle.dynamicallyOverriddenMembers {
            analysis.addDynamicallyOverriddenMember(*m);
        }
        for e in events {
            match e {
                EntryPointEvent::AddRawCall(RawCall::Direct { member, callKind }) => {
                    analysis.addRawCall(Selector::Direct { member: MemberId::Node(member), callKind })
                }
                EntryPointEvent::AddRawCall(RawCall::Interface { member, callKind }) => {
                    analysis.addRawCall(Selector::Interface { member: MemberId::Node(member), callKind })
                }
                EntryPointEvent::AddAllocatedClass(c) => {
                    analysis.addAllocatedClass(c);
                }
                EntryPointEvent::AddDynamicallyExtendableClass(c) => analysis.addDynamicallyExtendableClass(c),
                EntryPointEvent::RecordMemberCalledDynamically { member, isGetter } => {
                    analysis.recordMemberCalledDynamicallyPublic(&MemberId::Node(member), isGetter)
                }
            }
        }
        if let Some(main) = component.mainMethod {
            analysis.addRawCall(Selector::Direct { member: MemberId::Node(main), callKind: super::calls::CallKind::Method });
        }
        for c in allocatedClasses {
            analysis.addAllocatedClass(c);
        }
        analysis.process();
        clock.mark("analysis");
        let (mut visited, mut visitedClasses) = Default::default();
        for c in analysis.annotationConstants() {
            oracle.markFieldsOfConstantAsUsed(c, &mut visited, &mut visitedClasses);
        }
        export(&analysis, &oracle, component)?
    };
    // The export and the analysis scope ending (its index and hierarchy
    // freed) are timed apart from the walk that gives nodes their keys.
    clock.mark("export: built");
    let varByKey = applyKeys(component, &plan);
    clock.mark("export: apply keys");
    let mut results = DumpedAnalysisResults::new(&dump, component);
    clock.mark("export: results");
    results.resolveVariablesWith(varByKey);
    clock.mark("export");
    let original: Vec<Offset> = dump.keyed.iter().map(|(_, o)| *o).collect();
    if withFinal {
        // Upstream never updates the class hierarchy after the tree shaker:
        // step final's type questions see the component before it.
        // One index, core types and hierarchy over that snapshot serve both.
        let snapshot = snapshotOf(component);
        let snapIndex = NodeIndex::new(&snapshot);
        let snapCoreTypes = CoreTypes::new(&snapIndex);
        let snapHierarchy = ClassHierarchy::new(&snapIndex, &snapCoreTypes);
        let snapTypes = TypeEnvironment::new(&snapCoreTypes, &snapHierarchy);
        let (fieldMorpher, mut constants) = treeShakeWith(component, &results, &snapIndex, &snapTypes);
        clock.mark("tree shaker");
        finalStep(component, &snapIndex, &snapCoreTypes, &snapHierarchy, &snapTypes, &mut results, &fieldMorpher, &mut constants)?;
        clock.mark("final step");
    } else {
        treeShakeComponent(component, &results);
    }
    restoreOffsets(component, &original);
    Ok(())
}

/// The metadata step final attached, by [Target], put on the component's
/// nodes in upstream's repository order. [arena] holds the unboxing infos
/// [Annotations::unboxing] names.
fn attachMetadata(
    component: &mut Component,
    annotations: Annotations,
    arena: &[UnboxingInfoMetadata],
    nodes: &HashMap<Target, MetadataNode>,
) -> Result<(), String> {
    let node = |t: &Target| -> Result<MetadataNode, String> {
        match t {
            Target::Component => Ok(MetadataNode::owner(MetadataOwner::Component)),
            Target::Member(m) => Ok(MetadataNode::owner(MetadataOwner::Node(*m))),
            Target::Key(_) => nodes.get(t).copied().ok_or_else(|| format!("metadata on a node that is not in the tree ({t:?})")),
        }
    };
    let mut directCall = DirectCallMetadataRepository();
    for (k, d) in &annotations.directCall {
        directCall.mapping.insert(node(&Target::Key(*k))?, *d);
    }
    let mut inferredType = InferredTypeMetadataRepository();
    for (t, v) in &annotations.inferredType {
        inferredType.mapping.insert(node(t)?, v.clone());
    }
    let mut inferredArgType = InferredArgTypeMetadataRepository();
    for (t, v) in &annotations.inferredArgType {
        inferredArgType.mapping.insert(node(t)?, v.clone());
    }
    let mut inferredReturnType = InferredReturnTypeMetadataRepository();
    for (t, v) in &annotations.inferredReturnType {
        inferredReturnType.mapping.insert(node(t)?, v.clone());
    }
    let mut unreachable = UnreachableNodeMetadataRepository();
    for t in &annotations.unreachable {
        unreachable.mapping.insert(node(t)?, UnreachableNode);
    }
    let mut procedureAttributes = ProcedureAttributesMetadataRepository();
    for (t, v) in &annotations.procedureAttributes {
        procedureAttributes.mapping.insert(node(t)?, *v);
    }
    let mut tableSelector = TableSelectorMetadataRepository();
    if let Some(m) = &annotations.tableSelector {
        tableSelector.mapping.insert(node(&Target::Component)?, m.clone());
    }
    let mut closureId = ClosureIdMetadataRepository();
    for (t, v) in &annotations.closureId {
        closureId.mapping.insert(node(t)?, ClosureId(*v));
    }
    let mut unboxing = UnboxingInfoMetadataRepository();
    for (t, slot) in &annotations.unboxing {
        unboxing.mapping.insert(node(t)?, arena[*slot].clone());
    }
    component.addMetadataRepository(Box::new(directCall));
    component.addMetadataRepository(Box::new(inferredType));
    component.addMetadataRepository(Box::new(inferredArgType));
    component.addMetadataRepository(Box::new(inferredReturnType));
    component.addMetadataRepository(Box::new(unreachable));
    component.addMetadataRepository(Box::new(procedureAttributes));
    component.addMetadataRepository(Box::new(tableSelector));
    component.addMetadataRepository(Box::new(closureId));
    component.addMetadataRepository(Box::new(unboxing));
    Ok(())
}

/// The position in the binary format of every keyed node of [component]
/// (keys still in the offsets).
fn keyedMetadataNodes(component: &Component, keyed: &[(super::analysis_results::KeyedNodeKind, Offset)]) -> Result<HashMap<Target, MetadataNode>, String> {
    // The keyed nodes first, then where the writer puts only those: a
    // record of every node's position was most of this step's memory.
    let mut found: Vec<(usize, NodeKey)> = Vec::new();
    forEachNode(component, &mut |n| {
        let (address, offset) = match n {
            Node::Expression(e) => (e as *const Expression as usize, expressionFileOffset(e)),
            Node::Variable(v) => (v as *const Variable as usize, v.fileOffset),
            Node::Statement(s @ Statement::FunctionDeclaration { fileOffset, .. }) => (s as *const Statement as usize, *fileOffset),
            _ => return,
        };
        let Some(key) = keyOf(offset as i64) else { return };
        // A node made from a keyed one (a let around a hoisted argument,
        // its variable and read) carries the same offset: only the node
        // of the kind the key was given to counts.
        if keyed.get(key as usize).map(|(k, _)| *k) != Some(super::analysis_dump::kindFromCode(super::analysis_export::kindOf(n))) {
            return;
        }
        found.push((address, key));
    });
    let addresses: kernel::fx::HashSet<usize> = found.iter().map(|f| f.0).collect();
    let positions: HashMap<usize, MetadataNode> = metadataNodesOf(component, TraceOnly::Addresses(addresses)).map_err(|e| e.0)?.into_iter().collect();
    let mut out = HashMap::default();
    let mut duplicate = None;
    for (address, key) in found {
        let Some(position) = positions.get(&address) else { continue };
        if out.insert(Target::Key(key), *position).is_some() {
            duplicate = Some(key);
        }
    }
    match duplicate {
        Some(k) => Err(format!("key {k} is on two nodes")),
        None => Ok(out),
    }
}

/// `NullConstant()` in [component]'s table (upstream's writer shares
/// equal constants).
fn nullConstant(component: &mut Component) -> ConstId {
    match component.constants.iter().position(|c| matches!(c, Constant::Null)) {
        Some(i) => i as ConstId,
        None => {
            component.constants.push(Constant::Null);
            (component.constants.len() - 1) as ConstId
        }
    }
}

/// Step final on [component] (tree shaken, keys in the offsets).
#[allow(clippy::too_many_arguments)]
fn finalStep<'s>(
    component: &mut Component,
    snapIndex: &'s NodeIndex<'s>,
    coreTypes: &'s CoreTypes<'s>,
    hierarchy: &'s ClassHierarchy<'s>,
    typeEnvironment: &'s TypeEnvironment<'s>,
    results: &mut DumpedAnalysisResults,
    fieldMorpher: &FieldMorpher,
    constants: &mut ConstantShaker,
) -> Result<(), String> {
    let mut clock = PhaseClock::new();
    let types = Types::new(coreTypes, hierarchy);
    let identities = constants.identities.clone();
    let identity = |r: CnId| identities.get(&r).copied().unwrap_or(r);
    let mut annotations = Annotations::default();
    let (mut tsa, plan, mut facts) = {
        let work = NodeIndex::new(component);
        let ctx = Context {
            work: &work,
            snapshot: &snapIndex,
            coreTypes: &coreTypes,
            hierarchy: &hierarchy,
            typeEnvironment: &typeEnvironment,
            types: &types,
            results: &*results,
            fieldMorpher,
        };
        ctx.devirtualize(&mut annotations)?;
        clock.mark("final: devirtualize");
        let mut tsa = TableSelectorAssigner::new(&work);
        tsa.rememberDetached(&snapIndex, &work);
        let plan = SignatureShaker::new(&work, &*results).transformComponent(&mut tsa)?;
        clock.mark("final: signature shaker");
        (tsa, plan, SignatureFacts::new(&work))
    };
    // `_Transform`: eliminated parameters' values go through
    // `treeShakeConstant`; their reads take the constant's static type.
    let mut null = None;
    applyPlan(
        component,
        &plan,
        &mut facts,
        &mut |component, c| match c {
            None => *null.get_or_insert_with(|| nullConstant(component)),
            Some(c) => constants.treeShakeConstant(component, &identity, c),
        },
        &|component, c, member| {
            let ctx = StaticTypeContext::new(snapIndex.member(member).expect("a member the analysis saw"), &typeEnvironment);
            constantType(&component.constants[c as usize], &ctx)
        },
        &|e, member, extra| {
            let mut ctx = StaticTypeContext::new(snapIndex.member(member).expect("a member the analysis saw"), &typeEnvironment);
            for (id, v) in extra {
                ctx.variablesMut().insert(*id, v);
            }
            ctx.getStaticType(e)
        },
    )?;
    clock.mark("final: apply plan");
    for (member, m) in &plan.members {
        results.adjustFunctionParameters(*member, m.implicit, &m.oldPositional, &m.newPositional, &m.newNamed)?;
    }
    let (arena, nodes) = {
        let work = NodeIndex::new(component);
        let ctx = Context {
            work: &work,
            snapshot: &snapIndex,
            coreTypes: &coreTypes,
            hierarchy: &hierarchy,
            typeEnvironment: &typeEnvironment,
            types: &types,
            results: &*results,
            fieldMorpher,
        };
        let mut unboxing = UnboxingInfoManager::analyzeComponent(&work, &mut tsa, &|m| results.unboxingFacts(m));
        ctx.annotate(&mut annotations, &mut tsa, &mut unboxing)?;
        clock.mark("final: annotate");
        (unboxing.arena, keyedMetadataNodes(component, &results.keyed)?)
    };
    // `treeShakeConstant` on the inferred types' constants.
    for map in [&mut annotations.inferredType, &mut annotations.inferredArgType, &mut annotations.inferredReturnType] {
        for t in map.values_mut() {
            if let Some(c) = t.constantValue {
                t.constantValue = Some(if c == NULL_CONSTANT {
                    *null.get_or_insert_with(|| nullConstant(component))
                } else {
                    constants.treeShakeConstant(component, &identity, c)
                });
            }
        }
    }
    clock.mark("final: keyed nodes");
    attachMetadata(component, annotations, &arena, &nodes)
}

/// Where the stage's time goes, on stderr, when `DARTVEL_TFA_TIMES` is set
/// (for profiling; the stage's answer never depends on it).
pub struct PhaseClock {
    on: bool,
    last: std::time::Instant,
}

impl PhaseClock {
    pub fn new() -> Self {
        PhaseClock { on: std::env::var_os("DARTVEL_TFA_TIMES").is_some(), last: std::time::Instant::now() }
    }

    pub fn mark(&mut self, phase: &str) {
        if self.on {
            let now = std::time::Instant::now();
            // With the memory the process holds now and at most so far.
            let status = std::fs::read_to_string("/proc/self/status").unwrap_or_default();
            let field = |name: &str| status.lines().find(|l| l.starts_with(name)).map(|l| l[name.len()..].trim().trim_end_matches(" kB").trim().parse::<u64>().unwrap_or(0) / 1024).unwrap_or(0);
            eprintln!("dartvel_tfa phase {phase}: {} ms (rss {} MB, peak {} MB)", (now - self.last).as_millis(), field("VmRSS:"), field("VmHWM:"));
            self.last = now;
        }
    }
}
