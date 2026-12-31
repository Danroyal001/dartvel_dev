// Ours, not a port: the call-site annotator's marks made before the
// type-flow stage, carried over it (the Rust twin of the driver's
// call_site_marks.dart).
//
// gen_kernel runs the call-site annotator before the stage and again after
// it. A call only the first run marked (for example where the signature
// shaker then removed a covariant parameter) keeps its first mark in the
// SDK's output, because upstream keys the repository by node. The port's
// repositories are keyed by position, which the stage changes, so each mark
// is remembered by where it is: its member, the expression's kind and file
// offset, and its place among the member's expressions with that kind and
// offset. A mark whose node is gone, or whose receiver type names a
// declaration that is gone (or is a function type), is left out, as the
// driver's Dart carry leaves it out.

use std::mem::Discriminant;

use kernel::ast::*;
use kernel::fx::{HashMap, HashSet};
use kernel::reference_index::{NodeIndex, TypeParameterDeclaration};
use kernel::visitor::Node;
use vm::modular::metadata::call_site_attributes::CallSiteAttributesMetadata;
use vm::transformations::type_flow::annotate_kernel::{forEachNodeOfMember, membersInVisitOrder};
use vm::transformations::type_flow::keys::expressionFileOffset;

/// An expression's place in its member.
type Place = (Discriminant<Expression>, Offset, u32);

/// The marks of a component, by member and place.
#[derive(Default)]
pub struct CallSiteMarks {
    byMember: HashMap<CnId, HashMap<Place, DartType>>,
}

/// Calls [f] with each expression the annotator can mark (instance sets,
/// instance invocations, `==` calls) of each member of [component] in
/// [members], and its place.
fn forEachPlace<'a>(component: &'a Component, members: &HashSet<CnId>, f: &mut dyn FnMut(CnId, &'a Expression, Place)) {
    for member in membersInVisitOrder(component) {
        let reference = member.reference();
        if !members.contains(&reference) {
            continue;
        }
        let mut seen: HashMap<(Discriminant<Expression>, Offset), u32> = HashMap::default();
        forEachNodeOfMember(member, &mut |node| {
            let Node::Expression(e) = node else { return };
            if !matches!(e, Expression::InstanceSet { .. } | Expression::InstanceInvocation { .. } | Expression::EqualsCall { .. }) {
                return;
            }
            let at = (std::mem::discriminant(e), expressionFileOffset(e));
            let count = seen.entry(at).or_insert(0);
            let place = (at.0, at.1, *count);
            *count += 1;
            f(reference, e, place);
        });
    }
}

impl CallSiteMarks {
    /// The marks [marks] (by the address of the node they are on) of
    /// [component]'s expressions.
    pub fn of(component: &Component, marks: &HashMap<usize, DartType>, owners: &HashSet<CnId>) -> Self {
        let mut out = CallSiteMarks::default();
        if marks.is_empty() {
            return out;
        }
        forEachPlace(component, owners, &mut |member, e, place| {
            if let Some(t) = marks.get(&(e as *const Expression as usize)) {
                out.byMember.entry(member).or_default().insert(place, t.clone());
            }
        });
        out
    }

    /// The nodes of [component] (by address) at the marks' places, with
    /// their marks, where every declaration the receiver type names is
    /// still there.
    pub fn found(&self, component: &Component) -> Vec<(CnId, usize, CallSiteAttributesMetadata)> {
        let mut out = Vec::new();
        if self.byMember.is_empty() {
            return out;
        }
        let index = NodeIndex::new(component);
        let members: HashSet<CnId> = self.byMember.keys().copied().collect();
        forEachPlace(component, &members, &mut |member, e, place| {
            let Some(t) = self.byMember.get(&member).and_then(|m| m.get(&place)) else { return };
            if carried(&index, t) {
                out.push((member, e as *const Expression as usize, CallSiteAttributesMetadata { receiverType: t.clone() }));
            }
        });
        out
    }
}

/// Whether the driver's Dart carry could rebuild [t] over the component
/// after the stage: every class, extension type and type parameter it names
/// is still declared there, and it has no function or intersection type.
fn carried(index: &NodeIndex, t: &DartType) -> bool {
    match t {
        DartType::Dynamic | DartType::Void | DartType::Never { .. } | DartType::Null | DartType::Invalid => true,
        DartType::Interface { classReference, typeArguments, .. } => {
            index.class(*classReference).is_some() && typeArguments.iter().all(|a| carried(index, a))
        }
        DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } => {
            index.extensionType(*extensionTypeDeclarationReference).is_some() && typeArguments.iter().all(|a| carried(index, a))
        }
        DartType::FutureOr { typeArgument, .. } => carried(index, typeArgument),
        DartType::Record(r) => r.positional.iter().all(|a| carried(index, a)) && r.named.iter().all(|n| carried(index, &n.r#type)),
        DartType::TypeParameter { parameter, .. } => match index.typeParameterDeclaration(*parameter) {
            Some(TypeParameterDeclaration::Class(d))
            | Some(TypeParameterDeclaration::Procedure(d))
            | Some(TypeParameterDeclaration::Extension(d))
            | Some(TypeParameterDeclaration::ExtensionType(d))
            | Some(TypeParameterDeclaration::Typedef(d)) => {
                let declared = index.class(d).is_some() || index.member(d).is_some() || index.extension(d).is_some() || index.extensionType(d).is_some() || index.typedef(d).is_some();
                declared && index.typeParameter(*parameter).is_some()
            }
            _ => false,
        },
        DartType::Function(_) | DartType::Intersection { .. } | DartType::Typedef { .. } => false,
    }
}
