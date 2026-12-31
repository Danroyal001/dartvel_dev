// Port of transformer.dart's `TFADevirtualization` (with
// devirtualization.dart's `Devirtualization`) and `AnnotateKernel`, and of
// metadata/closure_id.dart's `_ClosureIndexer`: step final of the stage,
// after the tree shaker and the signature shaker.
//
// Upstream keys its metadata by node. Here a node is named while the stage
// runs by the key its offset carries (every call site, variable and local
// function the analysis knew was keyed) or, for a member, by its canonical
// name; [Annotations::into_repositories] turns those into the positions the
// binary format gives them (`metadataNodes`), once the tree is final.
//
// The kernel-level questions (`isSubInterfaceOf`, `isSubtypeOf`, standard
// upper bounds, static types) go to the class hierarchy and type
// environment of the component as the analysis saw it, as upstream's do:
// upstream never updates its hierarchy after the tree shaker.
use std::collections::BTreeMap;
use kernel::fx::{HashMap, HashSet};

use kernel::ast::*;
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::{CoreTypes, Nullability};
use kernel::reference_index::{MemberNode, NodeIndex};
use kernel::src::types::Types;
use kernel::type_algebra::{nullability, withDeclaredNullability};
use kernel::type_environment::{StaticTypeContext, TypeEnvironment};
use kernel::visitor::{Node, visitDescendants};

use super::analysis_results::{AnalysisResults, CallSite, CallSiteSelector, CallTarget, KeyedNodeKind, NodeKey};
use super::keys::{expressionFileOffset, keyOf};
use super::table_selector_assigner::TableSelectorAssigner;
use super::tree_shaker::FieldMorpher;
use super::types::{ConcreteKind, ConcreteType, TFClass, TFConstant, Type};
use super::unboxing_info::{UnboxingInfoManager, isTrivial, kUnknown};
use crate::metadata::direct_call::DirectCallMetadata;
use crate::metadata::inferred_type::InferredType;
use crate::metadata::procedure_attributes::ProcedureAttributesMetadata;
use crate::metadata::unboxing_info::{UnboxingKind, UnboxingType};

const procFlagStatic: u32 = 1 << 0;
const procFlagAbstract: u32 = 1 << 1;
const fieldFlagStatic: u32 = 1 << 2;
const representationField: u8 = 7;

/// A node metadata is attached to, while the stage runs.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum Target {
    Component,
    Member(CnId),
    Key(NodeKey),
}

/// What steps final attach, by [Target]; constants not yet tree shaken
/// (`treeShakeConstant` runs once the walks are done: it adds to the
/// constant table, which the walks read).
#[derive(Debug, Default)]
pub struct Annotations {
    pub directCall: HashMap<NodeKey, DirectCallMetadata>,
    pub inferredType: HashMap<Target, InferredType>,
    pub inferredArgType: HashMap<Target, InferredType>,
    pub inferredReturnType: HashMap<Target, InferredType>,
    pub unreachable: HashSet<Target>,
    pub procedureAttributes: HashMap<Target, ProcedureAttributesMetadata>,
    pub tableSelector: Option<crate::metadata::table_selector::TableSelectorMetadata>,
    pub closureId: HashMap<Target, u32>,
    /// The member's info, as a slot of the unboxing manager's arena (its
    /// final state is what is written).
    pub unboxing: HashMap<Target, usize>,
    /// Which members' closures have been indexed.
    indexedMembers: HashSet<CnId>,
}

impl Annotations {
    /// `ClosureIdMetadataRepository.indexClosures`.
    fn indexClosures(&mut self, index: &NodeIndex, member: CnId) -> Result<(), String> {
        let Some(m) = index.member(member) else { return Err(format!("closure member {member} is not in the component")) };
        let reference = m.reference();
        if !self.indexedMembers.insert(reference) {
            return Ok(());
        }
        let mut next = 1u32;
        let mut missing = false;
        let closureId = &mut self.closureId;
        forEachNodeOfMember(m, &mut |n| {
            let offset = match n {
                Node::Expression(e @ Expression::FunctionExpression { .. }) => expressionFileOffset(e),
                Node::Statement(Statement::FunctionDeclaration { fileOffset, .. }) => *fileOffset,
                _ => return,
            };
            match keyOf(offset as i64) {
                Some(k) => {
                    closureId.insert(Target::Key(k), next);
                }
                None => missing = true,
            }
            next += 1;
        });
        if missing {
            return Err("a local function the analysis did not key".into());
        }
        self.closureId.insert(Target::Member(reference), next - 1);
        Ok(())
    }

    /// `getClosureId`: -1 when the function is not in its member.
    fn getClosureId(&self, function: NodeKey) -> i64 {
        self.closureId.get(&Target::Key(function)).map(|&i| i as i64).unwrap_or(-1)
    }
}

/// The nodes under [member], in `member.accept(RecursiveVisitor)` order.
pub fn forEachNodeOfMember<'a>(member: MemberNode<'a>, f: &mut dyn FnMut(Node<'a>)) {
    fn root<'a>(n: Node<'a>, f: &mut dyn FnMut(Node<'a>)) {
        f(n);
        visitDescendants(n, f);
    }
    for a in member.annotations() {
        root(Node::Expression(a), f);
    }
    match member {
        MemberNode::Field(x) => {
            root(Node::DartType(&x.r#type), f);
            if let Some(i) = &x.initializer {
                root(Node::Expression(i), f);
            }
        }
        MemberNode::Constructor(c) => {
            for i in &c.initializers {
                root(Node::Initializer(i), f);
            }
            root(Node::FunctionNode(&c.function), f);
        }
        MemberNode::Procedure(p) => root(Node::FunctionNode(&p.function), f),
    }
}

/// The members of [component] in `visitComponent(RecursiveVisitor)` order.
pub fn membersInVisitOrder(component: &Component) -> Vec<MemberNode<'_>> {
    let mut out = Vec::new();
    for library in &component.libraries {
        for c in &library.classes {
            out.extend(c.constructors.iter().map(MemberNode::Constructor));
            out.extend(c.procedures.iter().map(MemberNode::Procedure));
            out.extend(c.fields.iter().map(MemberNode::Field));
        }
        for x in &library.extensionTypeDeclarations {
            out.extend(x.procedures.iter().map(MemberNode::Procedure));
        }
        out.extend(library.procedures.iter().map(MemberNode::Procedure));
        out.extend(library.fields.iter().map(MemberNode::Field));
    }
    out
}

/// The call site kind of [e] as `AnnotateKernel` and `Devirtualization`
/// visit it, with its interface target where they pass one.
fn callKind(e: &Expression) -> Option<(KeyedNodeKind, Option<CnId>)> {
    use Expression as E;
    Some(match e {
        E::InstanceInvocation { interfaceTarget, .. } => (KeyedNodeKind::InstanceInvocation, Some(interfaceTarget.target)),
        E::DynamicInvocation { .. } => (KeyedNodeKind::DynamicInvocation, None),
        E::LocalFunctionInvocation { .. } => (KeyedNodeKind::LocalFunctionInvocation, None),
        E::FunctionInvocation { .. } => (KeyedNodeKind::FunctionInvocation, None),
        E::EqualsCall { interfaceTarget, .. } => (KeyedNodeKind::EqualsCall, Some(interfaceTarget.target)),
        E::InstanceGet { interfaceTarget, .. } => (KeyedNodeKind::InstanceGet, Some(interfaceTarget.target)),
        E::InstanceTearOff { interfaceTarget, .. } => (KeyedNodeKind::InstanceTearOff, Some(interfaceTarget.target)),
        E::DynamicGet { .. } => (KeyedNodeKind::DynamicGet, None),
        E::InstanceSet { interfaceTarget, .. } => (KeyedNodeKind::InstanceSet, Some(interfaceTarget.target)),
        E::DynamicSet { .. } => (KeyedNodeKind::DynamicSet, None),
        E::SuperMethodInvocation { interfaceTarget, .. } => (KeyedNodeKind::SuperMethodInvocation, Some(interfaceTarget.target)),
        E::SuperPropertyGet { interfaceTarget, .. } => (KeyedNodeKind::SuperPropertyGet, Some(interfaceTarget.target)),
        E::SuperPropertySet { interfaceTarget, .. } => (KeyedNodeKind::SuperPropertySet, Some(interfaceTarget.target)),
        E::StaticInvocation { targetReference, .. } => (KeyedNodeKind::StaticInvocation, Some(*targetReference)),
        E::StaticGet { targetReference, .. } => (KeyedNodeKind::StaticGet, Some(*targetReference)),
        E::StaticSet { targetReference, .. } => (KeyedNodeKind::StaticSet, Some(*targetReference)),
        _ => return None,
    })
}

/// What the walks need of the component.
pub struct Context<'a> {
    /// The component as the stage leaves it (after the tree shaker).
    pub work: &'a NodeIndex<'a>,
    /// The component as the analysis saw it, for the type environment.
    pub snapshot: &'a NodeIndex<'a>,
    pub coreTypes: &'a CoreTypes<'a>,
    pub hierarchy: &'a ClassHierarchy<'a>,
    pub typeEnvironment: &'a TypeEnvironment<'a>,
    pub types: &'a Types<'a>,
    pub results: &'a dyn AnalysisResults,
    pub fieldMorpher: &'a FieldMorpher,
}

fn isMethod(m: MemberNode) -> bool {
    matches!(m, MemberNode::Procedure(p) if p.kind != ProcedureKind::Getter)
}

fn isFieldOrGetter(m: MemberNode) -> bool {
    matches!(m, MemberNode::Field(_)) || matches!(m, MemberNode::Procedure(p) if p.kind == ProcedureKind::Getter)
}

/// `getNonNullableMemberReferenceGetter`.
fn referenceGetter(m: MemberNode) -> CnId {
    match m {
        MemberNode::Field(f) => f.getterReference,
        _ => m.reference(),
    }
}

fn isInstanceMember(m: MemberNode) -> bool {
    match m {
        MemberNode::Field(f) => f.flags & fieldFlagStatic == 0,
        MemberNode::Procedure(p) => p.flags & procFlagStatic == 0,
        MemberNode::Constructor(_) => false,
    }
}

fn isAbstract(m: MemberNode) -> bool {
    matches!(m, MemberNode::Procedure(p) if p.flags & procFlagAbstract != 0)
}

impl<'a> Context<'a> {
    /// [r]'s member; one the tree shaker removed is still the node upstream
    /// holds (an interface target), as it was before the shaker.
    fn member(&self, r: CnId) -> Result<MemberNode<'a>, String> {
        self.work.member(r).or_else(|| self.snapshot.member(r)).ok_or_else(|| {
            let was = self.snapshot.member(r).map(|m| format!(" ({} {:?}, of class {:?})", self.snapshot.string(m.name().text), std::mem::discriminant(&m), self.snapshot.enclosingClass(r).and_then(|c| self.snapshot.class(c)).map(|c| self.snapshot.string(c.name)))).unwrap_or_default();
            format!("member {r}{was} is not in the component")
        })
    }

    fn string(&self, s: StrId) -> String {
        self.work.string(s)
    }

    // TFADevirtualization.

    /// `TFADevirtualization.getDirectCall`.
    fn getDirectCall(&self, a: &mut Annotations, site: &CallSite, isFunctionInvocation: bool, setter: bool) -> Result<Option<DirectCallMetadata>, String> {
        let Some(target) = &site.monomorphicTarget else { return Ok(None) };
        // `fieldMorpher.getMorphedMember`.
        let singleTarget = match target {
            CallTarget::Member(m) => match self.member(*m)? {
                MemberNode::Field(f) => CallTarget::Member(self.fieldMorpher.getMorphedMember(f.fieldReference, setter).unwrap_or(f.fieldReference)),
                _ => CallTarget::Member(*m),
            },
            other => other.clone(),
        };
        if isFunctionInvocation {
            let closure = self.results.getClosureByCallMethod(&singleTarget).ok_or("FunctionInvocation without a closure target")?;
            let closureId = match &closure.function {
                Some((function, _)) => {
                    a.indexClosures(self.work, closure.member)?;
                    let id = if *function == usize::MAX { -1 } else { a.getClosureId(*function as NodeKey) };
                    if id < 0 {
                        return Ok(None);
                    }
                    id as u32
                }
                None => 0,
            };
            let member = self.member(closure.member)?;
            return Ok(Some(DirectCallMetadata {
                memberReference: Some(referenceGetter(member)),
                flagsAndClosureId: (closureId << DirectCallMetadata::closureIdShift)
                    | (if site.isNullableReceiver { DirectCallMetadata::checkReceiverForNullBit } else { 0 })
                    | DirectCallMetadata::closureBit,
            }));
        }
        let CallTarget::Member(m) = singleTarget else { return Ok(None) };
        let member = self.member(m)?;
        let enclosing = self.work.enclosingClass(member.reference());
        let checkReceiverForNull = site.isNullableReceiver && enclosing != Some(self.coreTypes.objectClass);
        Ok(Some(DirectCallMetadata {
            memberReference: Some(referenceGetter(member)),
            flagsAndClosureId: if checkReceiverForNull { DirectCallMetadata::checkReceiverForNullBit } else { 0 },
        }))
    }

    /// `isLegalTargetForMethodInvocation`.
    fn isLegalTargetForMethodInvocation(&self, target: MemberNode, arguments: &Arguments) -> bool {
        let Some(func) = target.function() else { return false };
        let positionalArgs = arguments.positional.len();
        if positionalArgs < func.requiredParameterCount as usize || positionalArgs > func.positionalParameters.len() {
            return false;
        }
        if !arguments.named.is_empty() || !func.namedParameters.is_empty() {
            let mut names: HashSet<StrId> = arguments.named.iter().map(|n| n.name).collect();
            for param in &func.namedParameters {
                let passed = names.remove(&param.name);
                if param.flags & kernel::src::printer::VariableFlags::FlagRequired != 0 && !passed {
                    return false;
                }
            }
            if !names.is_empty() {
                return false;
            }
        }
        if !arguments.types.is_empty() && arguments.types.len() != func.typeParameters.len() {
            return false;
        }
        true
    }

    /// `hasExtraTargetForNull`.
    fn hasExtraTargetForNull(&self, d: &DirectCallMetadata, objectMemberNames: &HashSet<(String, Ref)>) -> Result<bool, String> {
        if !d.checkReceiverForNull() {
            return Ok(false);
        }
        let m = self.member(d.memberReference.unwrap())?;
        let name = m.name();
        Ok(objectMemberNames.contains(&(self.string(name.text), name.library)))
    }

    /// `TFADevirtualization(...).visitComponent(component)`.
    pub fn devirtualize(&self, a: &mut Annotations) -> Result<(), String> {
        // `hierarchy.getInterfaceMembers(objectClass)`: Object declares them.
        let object = self.snapshot.class(self.coreTypes.objectClass).ok_or("no Object")?;
        let mut objectMemberNames: HashSet<(String, Ref)> = HashSet::default();
        for f in &object.fields {
            if f.flags & fieldFlagStatic == 0 {
                objectMemberNames.insert((self.snapshot.string(f.name.text), f.name.library));
            }
        }
        for p in &object.procedures {
            if p.flags & procFlagStatic == 0 {
                objectMemberNames.insert((self.snapshot.string(p.name.text), p.name.library));
            }
        }
        let mut error = None;
        for member in membersInVisitOrder(self.work.component) {
            forEachNodeOfMember(member, &mut |n| {
                if error.is_some() {
                    return;
                }
                if let Node::Expression(e) = n {
                    if let Err(x) = self.devirtualizeCall(a, e, &objectMemberNames) {
                        error = Some(x);
                    }
                }
            });
        }
        match error {
            Some(e) => Err(e),
            None => Ok(()),
        }
    }

    fn devirtualizeCall(&self, a: &mut Annotations, e: &Expression, objectMemberNames: &HashSet<(String, Ref)>) -> Result<(), String> {
        use Expression as E;
        let (kind, target, arguments, setter, isMethodCall, isEquals, isFunctionInvocation) = match e {
            E::InstanceInvocation { interfaceTarget, arguments, .. } => {
                (KeyedNodeKind::InstanceInvocation, Some(interfaceTarget.target), Some(&**arguments), false, true, false, false)
            }
            E::DynamicInvocation { arguments, .. } => (KeyedNodeKind::DynamicInvocation, None, Some(&**arguments), false, true, false, false),
            E::EqualsCall { interfaceTarget, .. } => (KeyedNodeKind::EqualsCall, Some(interfaceTarget.target), None, false, false, true, false),
            E::InstanceGet { interfaceTarget, .. } => (KeyedNodeKind::InstanceGet, Some(interfaceTarget.target), None, false, false, false, false),
            E::DynamicGet { .. } => (KeyedNodeKind::DynamicGet, None, None, false, false, false, false),
            E::InstanceSet { interfaceTarget, .. } => (KeyedNodeKind::InstanceSet, Some(interfaceTarget.target), None, true, false, false, false),
            E::DynamicSet { .. } => (KeyedNodeKind::DynamicSet, None, None, true, false, false, false),
            E::FunctionInvocation { .. } => (KeyedNodeKind::FunctionInvocation, None, None, false, false, false, true),
            _ => return Ok(()),
        };
        let key = keyOf(expressionFileOffset(e) as i64);
        let site = key.and_then(|k| self.results.callSite(k, kind));
        let target = match target {
            Some(t) => Some(self.member(t)?),
            None => None,
        };
        if isMethodCall {
            if let Some(t) = target {
                if !isMethod(t) {
                    return Ok(());
                }
            }
        } else if !setter && !isEquals && !isFunctionInvocation {
            if let Some(t) = target {
                if !isFieldOrGetter(t) {
                    return Ok(());
                }
            }
        }
        let Some(site) = site else { return Ok(()) };
        let Some(d) = self.getDirectCall(a, site, isFunctionInvocation, setter)? else { return Ok(()) };
        let make = if isFunctionInvocation || setter {
            true
        } else if isEquals {
            !d.checkReceiverForNull()
        } else {
            let t = self.member(d.memberReference.unwrap())?;
            let legal = if isMethodCall {
                isMethod(t) && self.isLegalTargetForMethodInvocation(t, arguments.unwrap())
            } else {
                isFieldOrGetter(t)
            };
            legal && !self.hasExtraTargetForNull(&d, objectMemberNames)?
        };
        if make {
            a.directCall.insert(key.unwrap(), d);
        }
        Ok(())
    }

    // AnnotateKernel.

    /// `_tfaTypeToApproximateDartType`.
    fn approximateDartType(&self, ty: &Type, n: u8) -> Result<(Option<DartType>, bool, bool), String> {
        let mut ty = ty.clone();
        if let Type::Cone(cls) = &ty {
            let specialized = self.results.specializeTypeCone(cls, true);
            if matches!(specialized, Type::Concrete(_)) {
                ty = specialized;
            }
        }
        Ok(match &ty {
            Type::Concrete(c) => {
                let (t, exact) = self.concreteDartType(c, n)?;
                (Some(t), true, exact)
            }
            Type::Set(types) => {
                let (mut dartType, _) = self.concreteDartType(&types[0], n)?;
                let mut isExactClass = true;
                for t in types.iter().skip(1) {
                    let (it, _) = self.concreteDartType(t, n)?;
                    if classOf(&dartType) != classOf(&it) {
                        isExactClass = false;
                    }
                    dartType = self.types.getStandardUpperBound(&dartType, &it);
                    if !matches!(dartType, DartType::Interface { .. }) {
                        return Err("a standard upper bound that is not an interface type".into());
                    }
                }
                (Some(dartType), isExactClass, false)
            }
            Type::Cone(cls) | Type::WideCone(cls) => (Some(self.withDefaultBounds(cls.classNode, n)?), false, false),
            _ => (None, false, false),
        })
    }

    /// `interfaceTypeWithDefaultBounds`.
    fn withDefaultBounds(&self, cls: CnId, n: u8) -> Result<DartType, String> {
        let class = self.snapshot.class(cls).ok_or("class not in the component")?;
        Ok(DartType::Interface {
            nullability: n,
            classReference: cls,
            typeArguments: class.typeParameters.iter().map(|p| p.defaultType.clone()).collect(),
        })
    }

    /// `_concreteTypeToApproximateDartType`.
    fn concreteDartType(&self, c: &ConcreteType, n: u8) -> Result<(DartType, bool), String> {
        let cls = c.cls.classNode;
        let class = self.snapshot.class(cls).ok_or("class not in the component")?;
        if class.typeParameters.is_empty() {
            return Ok((
                DartType::Interface { nullability: n, classReference: cls, typeArguments: Vec::new() },
                c.cls.recordShape.is_none(),
            ));
        }
        if let ConcreteKind::Class { numImmediateTypeArgs, typeArgs: Some(typeArgs), .. } = &c.kind {
            let mut isExactType = true;
            let mut args = Vec::with_capacity(*numImmediateTypeArgs);
            for i in 0..*numImmediateTypeArgs {
                match &typeArgs[i] {
                    Type::Runtime(r) => args.push(self.representedType(r)?),
                    _ => {
                        isExactType = false;
                        args.push(class.typeParameters[i].defaultType.clone());
                    }
                }
            }
            return Ok((DartType::Interface { nullability: n, classReference: cls, typeArguments: args }, isExactType));
        }
        Ok((self.withDefaultBounds(cls, n)?, false))
    }

    /// `RuntimeType.representedType`.
    fn representedType(&self, r: &super::types::RuntimeType) -> Result<DartType, String> {
        match (&r.type_, &r.typeArgs) {
            (DartType::Interface { nullability, classReference, .. }, Some(typeArgs)) => {
                let class = self.snapshot.class(*classReference).ok_or("class not in the component")?;
                let mut args = Vec::new();
                for i in 0..class.typeParameters.len() {
                    match &typeArgs[i] {
                        Type::Runtime(t) => args.push(self.representedType(t)?),
                        _ => return Err("a runtime type argument that is not a runtime type".into()),
                    }
                }
                Ok(DartType::Interface { nullability: *nullability, classReference: *classReference, typeArguments: args })
            }
            (t @ DartType::FutureOr { .. }, Some(typeArgs)) => {
                let Type::Runtime(arg) = &typeArgs[0] else { return Err("FutureOr argument".into()) };
                Ok(DartType::FutureOr {
                    declaredNullability: nullability(t, self.snapshot),
                    typeArgument: Box::new(self.representedType(arg)?),
                })
            }
            (t, _) => Ok(t.clone()),
        }
    }

    /// `_shouldKeepDartType`.
    fn shouldKeepDartType(&self, dartType: &DartType, staticType: Option<&DartType>, isExactClass: bool, isInt: bool) -> bool {
        let cls = classOf(dartType);
        if cls == Some(self.coreTypes.deprecatedNullClass) {
            return true;
        }
        if !isExactClass {
            if isInt {
                return false;
            }
            if cls == Some(self.coreTypes.objectClass) {
                return false;
            }
        }
        if let Some(st) = staticType {
            let n = match dartType {
                DartType::Interface { nullability, .. } => *nullability,
                _ => Nullability::nonNullable,
            };
            let withN = withDeclaredNullability(st, n);
            // `TypeEnvironment.isSubtypeOf` is `Types.isSubtypeOf` (src/types.dart,
            // proven by the kernel crate's types oracle): an extension type is a
            // subtype of what it implements, not of its erasure.
            if !isExactClass && self.types.isSubtypeOf(&withN, dartType) {
                return false;
            }
        }
        true
    }

    /// `_convertType`.
    fn convertType(&self, a: &mut Annotations, ty: &Type, staticType: Option<&DartType>, skipCheck: bool, receiverNotInt: bool) -> Result<Option<InferredType>, String> {
        let mut dartType: Option<DartType>;
        let mut constantValue: Option<ConstId> = None;
        let mut closureMember: Option<CnId> = None;
        let mut closureId: u32 = 0;
        let mut isInt = false;
        let isExactClass;
        let isExactType;
        let (nullable, base) = match ty {
            Type::Nullable(b) => (true, &**b),
            t => (false, t),
        };
        let n = if nullable { Nullability::nullable } else { Nullability::nonNullable };
        if nullable && matches!(base, Type::Empty) {
            dartType = Some(DartType::Interface { nullability: n, classReference: self.coreTypes.deprecatedNullClass, typeArguments: Vec::new() });
            isExactClass = true;
            isExactType = true;
            constantValue = Some(NULL_CONSTANT);
        } else {
            let (d, c, t) = self.approximateDartType(base, n)?;
            dartType = d;
            isExactClass = c;
            isExactType = t;
            if !isExactClass {
                isInt = base.isSubtypeOf(&self.intTFClass());
            }
            if let (Type::Concrete(c), false) = (base, nullable) {
                if let ConcreteKind::Class { attributes: Some(attrs), .. } = &c.kind {
                    if let Some(k) = &attrs.constant {
                        match k {
                            TFConstant::Table(id) => constantValue = Some(*id),
                            other => return Err(format!("a constant that is not in the table: {other:?}")),
                        }
                    }
                    if let Some(closure) = &attrs.closure {
                        closureMember = Some(closure.member);
                        if let Some((function, _)) = &closure.function {
                            a.indexClosures(self.work, closure.member)?;
                            let id = if *function == usize::MAX { -1 } else { a.getClosureId(*function as NodeKey) };
                            if id < 0 {
                                closureMember = None;
                                closureId = 0;
                            } else {
                                closureId = id as u32;
                            }
                        }
                    }
                }
            }
        }
        if let Some(d) = &dartType {
            if !self.shouldKeepDartType(d, staticType, isExactClass, isInt) {
                dartType = None;
            }
        }
        if dartType.is_some() || !nullable || isInt || constantValue.is_some() || skipCheck || receiverNotInt || closureMember.is_some() {
            let closureRef = match closureMember {
                Some(m) => Some(self.member(m)?.reference()),
                None => None,
            };
            let flags = (if nullable { InferredType::flagNullable } else { 0 })
                | (if isInt { InferredType::flagInt } else { 0 })
                | (if skipCheck { InferredType::flagSkipCheck } else { 0 })
                | (if constantValue.is_some() { InferredType::flagConstant } else { 0 })
                | (if receiverNotInt { InferredType::flagReceiverNotInt } else { 0 })
                | (if closureMember.is_some() { InferredType::flagClosure } else { 0 })
                | (if dartType.is_some() { InferredType::flagHasType } else { 0 })
                | (if isExactClass { InferredType::flagExactClass } else { 0 })
                | (if isExactType { InferredType::flagExactType } else { 0 });
            return Ok(Some(InferredType { flags, dartType, constantValue, closureMember: closureRef, closureId }));
        }
        Ok(None)
    }

    fn intTFClass(&self) -> std::rc::Rc<TFClass> {
        self.results.getTFClass(self.coreTypes.intClass)
    }

    /// `_annotateCallSite`.
    fn annotateCallSite(&self, a: &mut Annotations, tsa: &mut TableSelectorAssigner, ctx: &StaticTypeContext, e: &Expression) -> Result<(), String> {
        let Some((kind, target)) = callKind(e) else { return Ok(()) };
        // `visitEqualsCall` passes no interface target.
        let interfaceTarget = if kind == KeyedNodeKind::EqualsCall { None } else { target };
        let Some(key) = keyOf(expressionFileOffset(e) as i64) else { return Ok(()) };
        let Some(site) = self.results.callSite(key, kind) else { return Ok(()) };
        if !site.isReachable {
            a.unreachable.insert(Target::Key(key));
            return Ok(());
        }
        use KeyedNodeKind as K;
        let markSkipCheck = !site.useCheckedEntry && matches!(kind, K::InstanceInvocation | K::DynamicInvocation | K::EqualsCall | K::InstanceSet | K::DynamicSet);
        let mut markReceiverNotInt = false;
        if !site.receiverMayBeInt && !matches!(kind, K::StaticInvocation | K::StaticSet | K::StaticGet) {
            match interfaceTarget {
                None => markReceiverNotInt = true,
                Some(t) => {
                    let cls = self.snapshot.enclosingClass(t).or_else(|| self.work.enclosingClass(t)).ok_or("interface target outside a class")?;
                    if self.hierarchy.isSubtypeOf(self.coreTypes.intClass, cls) {
                        markReceiverNotInt = true;
                    }
                }
            }
        }
        let resultType = if site.isResultUsed { site.resultType.clone() } else { Type::Nullable(std::rc::Rc::new(Type::AnyInstance)) };
        if markSkipCheck || markReceiverNotInt || site.isResultUsed {
            let staticType = ctx.getStaticType(e);
            if let Some(t) = self.convertType(a, &resultType, Some(&staticType), markSkipCheck, markReceiverNotInt)? {
                a.inferredType.insert(Target::Key(key), t);
            }
        }
        if let CallSiteSelector::Interface(member) = &site.selector {
            if !a.directCall.contains_key(&key) {
                if matches!(kind, K::InstanceGet | K::InstanceTearOff) {
                    tsa.registerGetterCall(self.work, *member, site.isNullableReceiver);
                } else {
                    tsa.registerMethodOrSetterCall(self.work, *member, site.isNullableReceiver);
                }
            }
        }
        Ok(())
    }

    /// `_annotateMember`.
    fn annotateMember(&self, a: &mut Annotations, tsa: &mut TableSelectorAssigner, unboxing: &mut UnboxingInfoManager, member: MemberNode<'a>) -> Result<(), String> {
        let r = member.reference();
        let target = Target::Member(r);
        if self.results.isMemberUsed(r) {
            if let MemberNode::Field(f) = member {
                let t = self.results.fieldType(r).ok_or("a used field without a type")?.clone();
                if let Some(t) = self.convertType(a, &t, Some(&f.r#type), false, false)? {
                    a.inferredType.insert(target, t);
                }
            } else {
                let function = member.function().unwrap();
                // `member is Procedure && !member.isSetter`: not constructors.
                if matches!(member, MemberNode::Procedure(p) if p.kind != ProcedureKind::Setter) {
                    let t = self.results.resultType(r).ok_or("a used member without a result type")?.clone();
                    if let Some(t) = self.convertType(a, &t, Some(&function.returnType), false, false)? {
                        a.inferredReturnType.insert(target, t);
                    }
                }
                let argTypes = self.results.argumentTypes(r).ok_or("a used member without argument types")?.clone();
                let unchecked: HashSet<VarId> = self.results.uncheckedParameters(r).unwrap_or(&[]).iter().copied().collect();
                let firstParamIndex = super::summary_collector::numTypeParams(member) + self.hasReceiverArg(member) as usize;
                let positional = &function.positionalParameters;
                if argTypes.positionalCount() != firstParamIndex + positional.len() {
                    return Err("argument types do not match the parameters".into());
                }
                for (i, p) in positional.iter().enumerate() {
                    self.setInferredArgType(a, p, &argTypes.values[firstParamIndex + i], unchecked.contains(&p.id))?;
                }
                for (i, name) in argTypes.names.iter().enumerate() {
                    let p = function.namedParameters.iter().find(|p| self.string(p.name) == *name).ok_or("named parameter not found")?;
                    self.setInferredArgType(a, p, &argTypes.values[firstParamIndex + positional.len() + i], unchecked.contains(&p.id))?;
                }
            }
            if let Some(info) = unboxing.getUnboxingInfoOfMember(member) {
                if !isTrivial(&unboxing.arena[info]) {
                    a.unboxing.insert(target, info);
                }
            }
        } else {
            if !isAbstract(member) && !self.fieldMorpher.isExtraMemberWithReachableBody(r) {
                a.unreachable.insert(target);
            }
            if let Some(info) = unboxing.getUnboxingInfoOfMember(member) {
                let i = &mut unboxing.arena[info];
                if i.returnInfo.kind == UnboxingKind::unknown {
                    i.returnInfo = UnboxingType::kBoxed;
                }
                for arg in i.argsInfo.iter_mut() {
                    if arg.kind == UnboxingKind::unknown {
                        *arg = UnboxingType::kBoxed;
                    }
                }
                if !isTrivial(i) {
                    a.unboxing.insert(target, info);
                }
            }
        }
        if isInstanceMember(member) {
            let original = self.fieldMorpher.getOriginalMember(r);
            let flags = (if self.results.isCalledDynamically(original) { ProcedureAttributesMetadata::methodOrSetterCalledDynamicallyBit } else { 0 })
                | (if self.results.isCalledNotViaThis(original) { ProcedureAttributesMetadata::nonThisUsesBit } else { 0 })
                | (if self.results.isTearOffTaken(original) { ProcedureAttributesMetadata::tearOffUsesBit } else { 0 })
                | (if self.results.isCalledViaThis(original) { ProcedureAttributesMetadata::thisUsesBit } else { 0 })
                | (if self.results.isGetterCalledDynamically(original) { ProcedureAttributesMetadata::getterCalledDynamicallyBit } else { 0 });
            a.procedureAttributes.insert(
                target,
                ProcedureAttributesMetadata {
                    flags,
                    methodOrSetterSelectorId: tsa.methodOrSetterSelectorId(self.work, r) as u32,
                    getterSelectorId: tsa.getterSelectorId(self.work, r) as u32,
                },
            );
        }
        Ok(())
    }

    fn hasReceiverArg(&self, member: MemberNode) -> bool {
        match member {
            MemberNode::Field(f) => f.flags & fieldFlagStatic == 0 && self.work.enclosingClass(f.fieldReference).is_some(),
            MemberNode::Procedure(p) => p.flags & procFlagStatic == 0 && p.kind != ProcedureKind::Factory && self.work.enclosingClass(p.reference).is_some(),
            MemberNode::Constructor(_) => true,
        }
    }

    fn setInferredArgType(&self, a: &mut Annotations, p: &Variable, t: &Type, skipCheck: bool) -> Result<(), String> {
        if let Some(t) = self.convertType(a, t, Some(&p.r#type), skipCheck, false)? {
            let key = keyOf(p.fileOffset as i64).ok_or("a parameter the analysis did not key")?;
            a.inferredArgType.insert(Target::Key(key), t);
        }
        Ok(())
    }

    /// `AnnotateKernel(...).visitComponent(component)`.
    pub fn annotate(&self, a: &mut Annotations, tsa: &mut TableSelectorAssigner, unboxing: &mut UnboxingInfoManager) -> Result<(), String> {
        for member in membersInVisitOrder(self.work.component) {
            let ctx = StaticTypeContext::new(member, self.typeEnvironment);
            if !matches!(member, MemberNode::Procedure(p) if p.stubKind == representationField) {
                self.annotateMember(a, tsa, unboxing, member)?;
            }
            let mut error = None;
            forEachNodeOfMember(member, &mut |n| {
                if error.is_some() {
                    return;
                }
                let result = match n {
                    Node::Expression(e) => self.annotateCallSite(a, tsa, &ctx, e),
                    Node::Variable(v) => self.annotateVariable(a, v),
                    _ => Ok(()),
                };
                if let Err(e) = result {
                    error = Some(e);
                }
            });
            if let Some(e) = error {
                return Err(e);
            }
        }
        a.tableSelector = Some(tsa.metadata());
        Ok(())
    }

    /// `defaultVariable`.
    fn annotateVariable(&self, a: &mut Annotations, v: &Variable) -> Result<(), String> {
        if let Some(t) = self.results.capturedVariableType(v.id) {
            let t = t.clone();
            if let Some(it) = self.convertType(a, &t, Some(&v.r#type), false, false)? {
                let key = keyOf(v.fileOffset as i64).ok_or("a captured variable the analysis did not key")?;
                a.inferredType.insert(Target::Key(key), it);
            }
        }
        Ok(())
    }
}

/// A placeholder for `NullConstant()` until [resolveNullConstant] finds or
/// adds it.
pub const NULL_CONSTANT: ConstId = ConstId::MAX;

fn classOf(t: &DartType) -> Option<CnId> {
    match t {
        DartType::Interface { classReference, .. } => Some(*classReference),
        _ => None,
    }
}

/// The arena slot type of [Annotations::unboxing], resolved to the infos.
pub fn unboxingKUnknown() -> UnboxingType {
    kUnknown
}

#[allow(dead_code)]
fn sorted<K: Ord + Clone, V: Clone>(m: &HashMap<K, V>) -> BTreeMap<K, V> {
    m.iter().map(|(k, v)| (k.clone(), v.clone())).collect()
}
