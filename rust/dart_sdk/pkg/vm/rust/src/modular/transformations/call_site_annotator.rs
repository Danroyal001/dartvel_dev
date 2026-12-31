// Port of lib/modular/transformations/call_site_annotator.dart.
//
// Upstream puts a `CallSiteAttributesMetadata` on each instance set,
// instance invocation and `==` call whose interface target has a
// generic-covariant parameter, with the receiver's static type. Here the
// marks come back as the node (by address) and the type; the caller puts
// them in the repository at the nodes' metadata positions.
use kernel::ast::*;
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::CoreTypes;
use kernel::reference_index::{MemberNode, NodeIndex};
use kernel::src::printer::VariableFlags;
use kernel::type_environment::{StaticTypeContext, TypeEnvironment};
use kernel::visitor::Node;

use crate::transformations::type_flow::annotate_kernel::{forEachNodeOfMember, membersInVisitOrder};

/// `Field.FlagCovariantByClass`.
const FIELD_COVARIANT_BY_CLASS: u32 = 1 << 4;

/// `transformLibraries` over all of [component]'s libraries: each marked
/// node's address with its receiver's static type, in visit order.
pub fn annotate(component: &Component) -> Vec<(usize, DartType)> {
    let index = NodeIndex::new(component);
    let coreTypes = CoreTypes::new(&index);
    let hierarchy = ClassHierarchy::new(&index, &coreTypes);
    let env = TypeEnvironment::new(&coreTypes, &hierarchy);
    let mut marks = Vec::new();
    for member in membersInVisitOrder(component) {
        // `defaultMember`: one static type context per member, made on the
        // first call that needs it.
        let mut context: Option<StaticTypeContext> = None;
        forEachNodeOfMember(member, &mut |node| {
            let Node::Expression(e) = node else { return };
            let receiver = match e {
                Expression::InstanceSet { receiver, interfaceTarget, .. }
                | Expression::InstanceInvocation { receiver, interfaceTarget, .. } => {
                    if !hasGenericCovariantParameters(&index, interfaceTarget.target) {
                        return;
                    }
                    &**receiver
                }
                Expression::EqualsCall { left, interfaceTarget, .. } => {
                    if !hasGenericCovariantParameters(&index, interfaceTarget.target) {
                        return;
                    }
                    &**left
                }
                _ => return,
            };
            let context = context.get_or_insert_with(|| StaticTypeContext::new(member, &env));
            marks.push((e as *const Expression as usize, context.getStaticType(receiver)));
        });
    }
    marks
}

/// `hasGenericCovariantParameters`.
fn hasGenericCovariantParameters(index: &NodeIndex, member: CnId) -> bool {
    match index.member(member) {
        Some(MemberNode::Procedure(p)) => {
            containsGenericCovariantImpl(&p.function.positionalParameters) || containsGenericCovariantImpl(&p.function.namedParameters)
        }
        Some(MemberNode::Field(f)) => f.flags & FIELD_COVARIANT_BY_CLASS != 0,
        _ => false,
    }
}

/// `containsGenericCovariantImpl`.
fn containsGenericCovariantImpl(parameters: &[Variable]) -> bool {
    parameters.iter().any(|p| VariableFlags::of(p).isCovariantByClass)
}
