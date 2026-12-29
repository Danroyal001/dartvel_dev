// Not a mirrored file: transformer.dart's `transformComponent`, the steps
// the port has, in upstream's order and with gen_kernel's settings (no
// protobuf tree shaking, RTA on): `CleanupAnnotations`, RTA,
// `MoveFieldInitializers`, the analysis (roots: the entry points the
// pragmas declare, `main`, RTA's classes), then the tree shaker fed by the
// analysis port through `analysis_export`. Devirtualization, signature
// shaking, unboxing and `AnnotateKernel` are not ported yet.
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
use super::analysis_export::{applyKeys, export};
use super::calls::Selector;
use super::keys::restoreOffsets;
use super::native_code::{EntryPointEvent, NativeCodeOracle, RawCall, visitEntryPoints};
use super::rta::RapidTypeAnalysis;
use super::transformer::{CleanupAnnotations, MoveFieldInitializers};
use super::tree_shaker::treeShakeComponent;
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

fn run(component: &mut Component, upstream: Upstream) -> Result<(), String> {
    CleanupAnnotations::new(component).visitComponent(component);
    let allocatedClasses = {
        let index = NodeIndex::new(component);
        let coreTypes = CoreTypes::new(&index);
        RapidTypeAnalysis::new(&index, &coreTypes)?.allocatedClasses()
    };
    MoveFieldInitializers::transformComponent(component);

    let (dump, plan) = {
        let index = NodeIndex::new(component);
        let coreTypes = CoreTypes::new(&index);
        let hierarchy = ClassHierarchy::new(&index, &coreTypes);
        let typeEnvironment = TypeEnvironment::new(&coreTypes, &hierarchy);
        let env = Env { index: &index, coreTypes: &coreTypes, hierarchy: &hierarchy, typeEnvironment: &typeEnvironment, upstream };
        let gii = GenericInterfacesInfoImpl::new(&env);
        let analysis = TypeFlowAnalysis::new(&env, &gii, defaultTFAConfiguration);
        analysis.init();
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
        let (mut visited, mut visitedClasses) = Default::default();
        for c in analysis.annotationConstants() {
            oracle.markFieldsOfConstantAsUsed(c, &mut visited, &mut visitedClasses);
        }
        export(&analysis, &oracle, component)?
    };
    applyKeys(component, &plan);
    let mut results = DumpedAnalysisResults::new(&dump, component);
    results.resolveVariables(component);
    let original: Vec<Offset> = dump.keyed.iter().map(|(_, o)| *o).collect();
    treeShakeComponent(component, &results);
    restoreOffsets(component, &original);
    Ok(())
}
