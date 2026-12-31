// Port of the tree shaker of lib/transformations/type_flow/transformer.dart
// (Dart 3.14.2, the Dart Dartvel ships): `TreeShaker`, `FieldMorpher`,
// `_TreeShakerTypeVisitor`, `_TreeShakerPass1`, `_TreeShakerPass2`,
// `_TreeShakerConstantVisitor` and `_ConstantTreeShaker`, with
// `FinalizableTypes` (finalizable_types.dart). It is step c1 of the
// transformer oracle (../../../tests/transformer_oracle.rs).
//
// How the port differs in shape (not in result) from upstream:
//
// - Upstream's nodes point at each other and the shaker changes members
//   while it walks others (an unused field gets accessors in its class,
//   using a member shakes the constants of its annotations, a stub's target
//   is replaced). Here a node owns its children, so the member being walked
//   is taken out of the tree (its annotations, function, initializers or
//   initializer) and put back when its walk ends; everything else stays in
//   place and is reached through the component.
// - `getStaticType` (folded conditionals, `!` checks) is asked of a copy of
//   the component as the shaker found it: what it looks up there (members'
//   signatures, classes, variables' declared types) does not change during
//   the walk. New accessors stand for their field in that question.
// - Nodes are named by the keys of analysis_results.rs, carried in their
//   file offsets; a node the shaker makes takes the offset (and so the key)
//   of the node it replaces, as upstream copies `fileOffset`.
// - A new accessor's canonical name is made unattached and put in its place
//   after pass 2, as upstream's writer binds the members of a class whose
//   member list changed (`Class.dirty`), after the removed fields' names
//   were unbound.
use kernel::fx::{HashMap, HashSet};

use kernel::ast::*;
use kernel::binary::tag::Tag;
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::{CoreTypes, Nullability, getClass, getMember};
use kernel::reference_index::{MemberKind, MemberLoc, MemberNode, MemberParent, NodeIndex, TypeParameterDeclaration};
use kernel::type_environment::{StaticTypeContext, TypeEnvironment};

use super::analysis_results::{AnalysisResults, KeyedNodeKind, NodeKey, nodeKeyBase};
use super::utils::{SideEffectFacts, fieldFlagFinal, fieldFlagLate, fieldFlagStatic};

// Flags (the serialized bit positions of lib/src/ast/*.dart).
const fieldCovariant: u32 = 1 << 3;
const fieldCovariantByClass: u32 = 1 << 4;
const fieldExtensionMember: u32 = 1 << 6;
const fieldExtensionTypeMember: u32 = 1 << 9;
const procStatic: u32 = 1 << 0;
const procAbstract: u32 = 1 << 1;
const procExtensionMember: u32 = 1 << 4;
const procExtensionTypeMember: u32 = 1 << 7;
const procHasWeakTearoffReferencePragma: u32 = 1 << 8;
const classAbstract: u32 = 1 << 0;
const classEnum: u32 = 1 << 1;
const classEliminatedMixin: u32 = 1 << 3;
const classHasConstConstructor: u32 = 1 << 5;
const varCovariantByClass: u32 = 1 << 4;
const varCovariantByDeclaration: u32 = 1 << 7;
const varSynthesized: u32 = 1 << 9;
const descriptorStatic: u8 = 1 << 0;
const logicalAnd: u8 = 0;
const logicalOr: u8 = 1;
const asyncMarkerSync: u8 = 0;

const unreachableCodeMessage: &[u8] = b"Attempt to execute code removed by Dart AOT compiler (TFA)";
const unreachableMethodMessage: &[u8] = b"Attempt to execute method removed by Dart AOT compiler (TFA)";

/// A set that remembers insertion order (Dart's default `Set`).
#[derive(Default, Clone, Debug)]
struct OrderedSet {
    items: Vec<CnId>,
    members: HashSet<CnId>,
}

impl OrderedSet {
    fn add(&mut self, x: CnId) -> bool {
        if self.members.insert(x) {
            self.items.push(x);
            true
        } else {
            false
        }
    }
    fn addAll(&mut self, other: &OrderedSet) {
        for &x in &other.items {
            self.add(x);
        }
    }
    fn remove(&mut self, x: CnId) {
        if self.members.remove(&x) {
            self.items.retain(|&y| y != x);
        }
    }
    fn clear(&mut self) {
        self.items.clear();
        self.members.clear();
    }
}

/// A map that remembers insertion order (Dart's default `Map`).
#[derive(Default)]
struct OrderedMap {
    keys: Vec<CnId>,
    values: HashMap<CnId, OrderedSet>,
}

impl OrderedMap {
    fn insert(&mut self, key: CnId, value: OrderedSet) {
        if self.values.insert(key, value).is_none() {
            self.keys.push(key);
        }
    }
}

/// What `TreeShaker.transformComponent` returns: `fieldMorpher` (detached
/// from the shaker) and the accessors it made.
#[derive(Default, Debug)]
pub struct FieldMorpher {
    extraMembersWithReachableBody: HashSet<CnId>,
    gettersForRemovedFields: HashMap<CnId, CnId>,
    settersForRemovedFields: HashMap<CnId, CnId>,
    /// Accessor -> the field it replaced.
    removedFields: HashMap<CnId, CnId>,
}

impl FieldMorpher {
    pub fn isExtraMemberWithReachableBody(&self, member: CnId) -> bool {
        self.extraMembersWithReachableBody.contains(&member)
    }
    /// `getMorphedMember` ([field] is a field's identity).
    pub fn getMorphedMember(&self, field: CnId, isSetter: bool) -> Option<CnId> {
        let targets = if isSetter { &self.settersForRemovedFields } else { &self.gettersForRemovedFields };
        targets.get(&field).copied()
    }
    /// `getOriginalMember`.
    pub fn getOriginalMember(&self, member: CnId) -> CnId {
        self.removedFields.get(&member).copied().unwrap_or(member)
    }
}

/// What the shaker looks up in the component as it found it.
struct Snapshot<'s> {
    index: &'s NodeIndex<'s>,
    typeEnvironment: &'s TypeEnvironment<'s>,
    unsafeCast: CnId,
    finalizableClass: Option<CnId>,
}

/// Where a named node sits in the live component: library index and index
/// in the library's list.
type Place = (usize, usize);

pub struct TreeShaker<'c, 's> {
    component: &'c mut Component,
    results: &'s dyn AnalysisResults,
    snap: Snapshot<'s>,
    treeShakeWriteOnlyFields: bool,

    usedLibraries: HashSet<CnId>,
    usedClasses: HashSet<CnId>,
    classesUsedInType: HashSet<CnId>,
    usedMembers: HashSet<CnId>,
    usedExtensions: HashSet<CnId>,
    usedExtensionTypeDeclarations: HashSet<CnId>,
    usedTypedefs: HashSet<CnId>,
    fieldMorpher: FieldMorpher,

    libraryPlaces: HashMap<CnId, usize>,
    classPlaces: HashMap<CnId, Place>,
    typedefPlaces: HashMap<CnId, Place>,
    extensionPlaces: HashMap<CnId, Place>,
    extensionTypePlaces: HashMap<CnId, Place>,
    /// Places of the members the shaker made (the rest are the snapshot's).
    accessorPlaces: HashMap<CnId, MemberLoc>,
    accessorOrder: Vec<CnId>,
    classTypeParameters: HashMap<TypeParamId, CnId>,

    sideEffects: SideEffectFacts,
    analyzedConstants: HashSet<ConstId>,
    constants: ConstantShaker,

    // Pass 1's walk.
    currentMember: Option<CnId>,
    currentLibrary: usize,
    /// `retainField` of the field being walked, whose initializer is out of
    /// the tree while it is walked.
    currentFieldRetained: Option<(CnId, bool)>,
    /// The member whose parts are out of the tree for its walk.
    detached: Option<CnId>,
    staticTypeContext: Option<StaticTypeContext<'s>>,
    localFunctionIds: u32,

    // Pass 2.
    removedLibraryDeps: HashMap<CnId, OrderedSet>,
    additionalDeps: OrderedSet,

    emptyString: StrId,
    unreachableCodeString: StrId,
    unreachableMethodString: StrId,
}

/// Runs the tree shaker on [component] with [results] (upstream's
/// `TreeShaker(...).transformComponent(component)`), returning the field
/// morpher.
pub fn treeShakeComponent(component: &mut Component, results: &dyn AnalysisResults) -> FieldMorpher {
    treeShakeComponentKeeping(component, results).0
}

/// [treeShakeComponent], also returning `treeShakeConstant` (with its cache)
/// and the component as it was before the shaker, for step final.
pub fn treeShakeComponentKeeping(component: &mut Component, results: &dyn AnalysisResults) -> (FieldMorpher, ConstantShaker, Component) {
    let snapshot = snapshotOf(component);
    let index = NodeIndex::new(&snapshot);
    let coreTypes = CoreTypes::new(&index);
    let hierarchy = ClassHierarchy::new(&index, &coreTypes);
    let typeEnvironment = TypeEnvironment::new(&coreTypes, &hierarchy);
    let (fieldMorpher, constants) = treeShakeWith(component, results, &index, &typeEnvironment);
    drop(typeEnvironment);
    drop(hierarchy);
    drop(coreTypes);
    drop(index);
    (fieldMorpher, constants, snapshot)
}

/// The component as it is before the tree shaker (what its and step
/// final's type questions see). Bodies are not copied whole: those
/// questions ask a member's signature, its variables' declared types and
/// the type parameters of the functions inside it, never its code, so each
/// body becomes a block declaring those (see [slimBody]). A full copy was
/// a second tree as large as the component.
pub fn snapshotOf(component: &Component) -> Component {
    Component {
        strings: component.strings.clone(),
        names: component.names.clone(),
        uris: component.uris.clone(),
        constants: component.constants.clone(),
        libraries: component.libraries.iter().map(slimLibrary).collect(),
        mainMethod: component.mainMethod,
        nextVar: component.nextVar,
        nextTypeParam: component.nextTypeParam,
        nextContext: component.nextContext,
        nextLabel: component.nextLabel,
        nextSwitchCase: component.nextSwitchCase,
        ..Component::default()
    }
}

/// [library], copied with its procedures' and constructors' bodies slimmed
/// (one library at a time, so the whole tree is never copied at once).
/// The full bodies are never copied: each member is built from its parts,
/// the plain fields copied (`..*x` takes only `Copy` fields).
fn slimLibrary(library: &Library) -> Library {
    fn function(f: &FunctionNode) -> FunctionNode {
        FunctionNode {
            typeParameters: f.typeParameters.clone(),
            thisVariable: f.thisVariable.clone(),
            positionalParameters: f.positionalParameters.clone(),
            namedParameters: f.namedParameters.clone(),
            returnType: f.returnType.clone(),
            emittedValueType: f.emittedValueType.clone(),
            redirectingFactoryTarget: f.redirectingFactoryTarget.clone(),
            body: f.body.as_ref().map(|b| Box::new(slimBody(b))),
            scope: f.scope.clone(),
            capturedContexts: f.capturedContexts.clone(),
            lazyBody: f.lazyBody.clone(),
            ..*f
        }
    }
    fn procedure(p: &Procedure) -> Procedure {
        Procedure {
            annotations: p.annotations.clone(),
            signatureType: p.signatureType.clone(),
            function: function(&p.function),
            ..*p
        }
    }
    fn constructor(k: &Constructor) -> Constructor {
        Constructor {
            annotations: k.annotations.clone(),
            function: function(&k.function),
            initializers: k.initializers.clone(),
            ..*k
        }
    }
    Library {
        problemsAsJson: library.problemsAsJson.clone(),
        annotations: library.annotations.clone(),
        dependencies: library.dependencies.clone(),
        additionalExports: library.additionalExports.clone(),
        parts: library.parts.clone(),
        typedefs: library.typedefs.clone(),
        classes: library
            .classes
            .iter()
            .map(|c| Class {
                annotations: c.annotations.clone(),
                typeParameters: c.typeParameters.clone(),
                supertype: c.supertype.clone(),
                mixedInType: c.mixedInType.clone(),
                implementedTypes: c.implementedTypes.clone(),
                fields: c.fields.clone(),
                constructors: c.constructors.iter().map(constructor).collect(),
                procedures: c.procedures.iter().map(procedure).collect(),
                ..*c
            })
            .collect(),
        extensions: library.extensions.clone(),
        extensionTypeDeclarations: library
            .extensionTypeDeclarations
            .iter()
            .map(|e| ExtensionTypeDeclaration {
                annotations: e.annotations.clone(),
                typeParameters: e.typeParameters.clone(),
                declaredRepresentationType: e.declaredRepresentationType.clone(),
                implements: e.implements.clone(),
                procedures: e.procedures.iter().map(procedure).collect(),
                memberDescriptors: e.memberDescriptors.clone(),
                ..*e
            })
            .collect(),
        fields: library.fields.clone(),
        procedures: library.procedures.iter().map(procedure).collect(),
        ..*library
    }
}

/// A block that declares what [body] declares: each variable (without its
/// initializer) and, for each function inside it, a function expression
/// with that function's type parameters and return type.
fn slimBody(body: &Statement) -> Statement {
    let mut statements = Vec::new();
    kernel::visitor::visitDescendants(kernel::visitor::Node::Statement(body), &mut |n| match n {
        kernel::visitor::Node::Variable(v) => {
            let variable = Variable {
                id: v.id,
                kind: v.kind,
                fileOffset: v.fileOffset,
                fileEqualsOffset: v.fileEqualsOffset,
                annotations: Vec::new(),
                flags: v.flags,
                name: v.name,
                r#type: v.r#type.clone(),
                initializer: None,
            };
            statements.push(Statement::VariableStatement {
                fileOffset: noOffset,
                declaration: VariableDeclaration { fileOffset: noOffset, capturedContexts: None, variable: Box::new(variable) },
            });
        }
        kernel::visitor::Node::Expression(Expression::FunctionExpression { id, function: f, .. })
        | kernel::visitor::Node::Statement(Statement::FunctionDeclaration { id, function: f, .. }) => {
            let function = FunctionNode {
                fileOffset: f.fileOffset,
                fileEndOffset: f.fileEndOffset,
                asyncMarker: f.asyncMarker,
                dartAsyncMarker: f.dartAsyncMarker,
                typeParameters: f.typeParameters.clone(),
                thisVariable: None,
                requiredParameterCount: 0,
                positionalParameters: Vec::new(),
                namedParameters: Vec::new(),
                returnType: f.returnType.clone(),
                emittedValueType: f.emittedValueType.clone(),
                redirectingFactoryTarget: None,
                body: None,
                scope: None,
                capturedContexts: None,
                lazyBody: LazyBody::Eager,
            };
            statements.push(Statement::Expression(Box::new(Expression::FunctionExpression { fileOffset: noOffset, id: *id, function: Box::new(function) })));
        }
        _ => {}
    });
    Statement::Block { fileOffset: noOffset, fileEndOffset: noOffset, statements, scope: None }
}


/// The tree shaker on [component], asking [index] (over the component's
/// [snapshotOf]) and [typeEnvironment] its type questions.
pub fn treeShakeWith<'s>(
    component: &mut Component,
    results: &dyn AnalysisResults,
    index: &'s NodeIndex<'s>,
    typeEnvironment: &'s TypeEnvironment<'s>,
) -> (FieldMorpher, ConstantShaker) {
    let mut clock = super::stage::PhaseClock::new();
    let snap = Snapshot {
        index,
        typeEnvironment,
        unsafeCast: getMember(index, "dart:_internal", None, "unsafeCast").expect("dart:_internal::unsafeCast"),
        finalizableClass: getClass(index, "dart:ffi", "Finalizable"),
    };
    clock.mark("tree shaker: snapshot");
    let mut shaker = TreeShaker::new(component, results, snap);
    shaker.transformComponent();
    clock.mark("tree shaker: shake");
    let mut identities = HashMap::default();
    for c in &shaker.component.constants {
        if let Constant::Instance { fieldValues, .. } = c {
            for (r, _) in fieldValues {
                identities.insert(*r, shaker.identity(*r));
            }
        }
    }
    let mut constants = std::mem::take(&mut shaker.constants);
    constants.identities = identities;
    let fieldMorpher = std::mem::take(&mut shaker.fieldMorpher);
    (fieldMorpher, constants)
}

fn keyOf(offset: Offset) -> Option<NodeKey> {
    (offset >= nodeKeyBase).then(|| (offset - nodeKeyBase) as NodeKey)
}

fn isExtendedBoolLiteral(e: &Expression) -> bool {
    match e {
        Expression::BoolLiteral { .. } => true,
        Expression::BlockExpression { value, .. } => matches!(**value, Expression::BoolLiteral { .. }),
        _ => false,
    }
}

fn extendedBoolLiteralValue(e: &Expression) -> bool {
    match e {
        Expression::BoolLiteral { value, .. } => *value,
        Expression::BlockExpression { value, .. } => match **value {
            Expression::BoolLiteral { value, .. } => value,
            _ => unreachable!(),
        },
        _ => unreachable!(),
    }
}

fn isThrowExpression(e: &Expression) -> bool {
    let mut e = e;
    loop {
        match e {
            Expression::Let { body, .. } => e = body,
            Expression::BlockExpression { value, .. } => e = value,
            _ => break,
        }
    }
    matches!(e, Expression::Throw { .. })
}

fn placeholder() -> Expression {
    Expression::NullLiteral { fileOffset: noOffset }
}

/// The arguments of a call as upstream's `_flattenArguments` lists them.
fn flattenArguments(arguments: Arguments, receiver: Option<Expression>) -> Vec<Expression> {
    let mut args = Vec::with_capacity(1 + arguments.positional.len() + arguments.named.len());
    if let Some(r) = receiver {
        args.push(r);
    }
    args.extend(arguments.positional);
    args.extend(arguments.named.into_iter().map(|n| n.value));
    args
}

fn emptyFunction() -> FunctionNode {
    FunctionNode {
        fileOffset: noOffset,
        fileEndOffset: noOffset,
        asyncMarker: 0,
        dartAsyncMarker: 0,
        typeParameters: vec![],
        thisVariable: None,
        requiredParameterCount: 0,
        positionalParameters: vec![],
        namedParameters: vec![],
        returnType: DartType::Dynamic,
        emittedValueType: None,
        redirectingFactoryTarget: None,
        body: None,
        scope: None,
        capturedContexts: None,
        lazyBody: LazyBody::Eager,
    }
}

/// A member of the live component, by mutable reference.
enum MemberMut<'a> {
    Field(&'a mut Field),
    Procedure(&'a mut Procedure),
    Constructor(&'a mut Constructor),
}

impl<'c, 's> TreeShaker<'c, 's> {
    fn new(component: &'c mut Component, results: &'s dyn AnalysisResults, snap: Snapshot<'s>) -> Self {
        let mut libraryPlaces = HashMap::default();
        let mut classPlaces = HashMap::default();
        let mut typedefPlaces = HashMap::default();
        let mut extensionPlaces = HashMap::default();
        let mut extensionTypePlaces = HashMap::default();
        let mut classTypeParameters = HashMap::default();
        for (li, library) in component.libraries.iter().enumerate() {
            libraryPlaces.insert(library.reference, li);
            for (i, c) in library.classes.iter().enumerate() {
                classPlaces.insert(c.reference, (li, i));
                for p in &c.typeParameters {
                    classTypeParameters.insert(p.id, c.reference);
                }
            }
            for (i, t) in library.typedefs.iter().enumerate() {
                typedefPlaces.insert(t.reference, (li, i));
            }
            for (i, x) in library.extensions.iter().enumerate() {
                extensionPlaces.insert(x.reference, (li, i));
            }
            for (i, x) in library.extensionTypeDeclarations.iter().enumerate() {
                extensionTypePlaces.insert(x.reference, (li, i));
            }
        }
        let sideEffects = SideEffectFacts::of(component);
        let emptyString = component.strings.intern(b"");
        let unreachableCodeString = component.strings.intern(unreachableCodeMessage);
        let unreachableMethodString = component.strings.intern(unreachableMethodMessage);
        TreeShaker {
            component,
            results,
            snap,
            treeShakeWriteOnlyFields: true,
            usedLibraries: HashSet::default(),
            usedClasses: HashSet::default(),
            classesUsedInType: HashSet::default(),
            usedMembers: HashSet::default(),
            usedExtensions: HashSet::default(),
            usedExtensionTypeDeclarations: HashSet::default(),
            usedTypedefs: HashSet::default(),
            fieldMorpher: FieldMorpher::default(),
            libraryPlaces,
            classPlaces,
            typedefPlaces,
            extensionPlaces,
            extensionTypePlaces,
            accessorPlaces: HashMap::default(),
            accessorOrder: Vec::new(),
            classTypeParameters,
            sideEffects,
            analyzedConstants: HashSet::default(),
            constants: ConstantShaker::default(),
            currentMember: None,
            currentLibrary: 0,
            currentFieldRetained: None,
            detached: None,
            staticTypeContext: None,
            localFunctionIds: 1,
            removedLibraryDeps: HashMap::default(),
            additionalDeps: OrderedSet::default(),
            emptyString,
            unreachableCodeString,
            unreachableMethodString,
        }
    }

    /// `transformComponent`.
    fn transformComponent(&mut self) {
        self.collectRemovedFields();
        self.pass1();
        self.pass2();
        self.bindAccessors();
    }

    // ---------------------------------------------------------------------
    // Members: identity, places and the questions `TreeShaker` asks.

    /// A member's identity (a field's `fieldReference`), from any of its
    /// references.
    fn identity(&self, reference: CnId) -> CnId {
        identityOf(&self.snap, &self.accessorPlaces, reference)
    }

    fn isMember(&self, reference: CnId) -> bool {
        self.accessorPlaces.contains_key(&reference) || self.snap.index.memberLoc(reference).is_some()
    }

    fn memberLoc(&self, member: CnId) -> MemberLoc {
        if let Some(loc) = self.accessorPlaces.get(&member) {
            return *loc;
        }
        self.snap.index.memberLoc(member).unwrap_or_else(|| panic!("tree shaker: no member {member}"))
    }

    fn memberAt(&mut self, loc: MemberLoc) -> MemberMut<'_> {
        let (li, container) = match loc.parent {
            MemberParent::Library(li) => (li, None),
            MemberParent::Class(li, ci) => (li, Some((false, ci))),
            MemberParent::ExtensionType(li, ei) => (li, Some((true, ei))),
        };
        let library = &mut self.component.libraries[li];
        match (container, loc.kind) {
            (None, MemberKind::Field) => MemberMut::Field(&mut library.fields[loc.index]),
            (None, MemberKind::Procedure) => MemberMut::Procedure(&mut library.procedures[loc.index]),
            (Some((false, ci)), MemberKind::Field) => MemberMut::Field(&mut library.classes[ci].fields[loc.index]),
            (Some((false, ci)), MemberKind::Procedure) => {
                MemberMut::Procedure(&mut library.classes[ci].procedures[loc.index])
            }
            (Some((false, ci)), MemberKind::Constructor) => {
                MemberMut::Constructor(&mut library.classes[ci].constructors[loc.index])
            }
            (Some((true, ei)), MemberKind::Procedure) => {
                MemberMut::Procedure(&mut library.extensionTypeDeclarations[ei].procedures[loc.index])
            }
            _ => panic!("tree shaker: no member at {loc:?}"),
        }
    }

    fn liveField(&self, field: CnId) -> &Field {
        let loc = self.memberLoc(field);
        let library = &self.component.libraries[match loc.parent {
            MemberParent::Library(li) | MemberParent::Class(li, _) | MemberParent::ExtensionType(li, _) => li,
        }];
        match (loc.parent, loc.kind) {
            (MemberParent::Library(_), MemberKind::Field) => &library.fields[loc.index],
            (MemberParent::Class(_, ci), MemberKind::Field) => &library.classes[ci].fields[loc.index],
            _ => panic!("tree shaker: {field} is not a field"),
        }
    }

    fn isField(&self, member: CnId) -> bool {
        !self.accessorPlaces.contains_key(&member)
            && self.snap.index.memberLoc(member).is_some_and(|loc| loc.kind == MemberKind::Field)
    }

    fn enclosingClass(&self, member: CnId) -> Option<CnId> {
        match self.memberLoc(member).parent {
            MemberParent::Class(li, ci) => Some(self.component.libraries[li].classes[ci].reference),
            _ => None,
        }
    }

    fn enclosingLibraryIndex(&self, member: CnId) -> usize {
        match self.memberLoc(member).parent {
            MemberParent::Library(li) | MemberParent::Class(li, _) | MemberParent::ExtensionType(li, _) => li,
        }
    }

    fn isMemberBodyReachable(&self, member: CnId) -> bool {
        self.results.isMemberUsed(member) || self.fieldMorpher.isExtraMemberWithReachableBody(member)
    }

    fn isMemberReferencedFromNativeCode(&self, member: CnId) -> bool {
        self.results.nativeCodeOracle().isMemberReferencedFromNativeCode(member)
    }

    fn isClassAllocated(&self, class: CnId) -> bool {
        self.results.isClassAllocated(class)
    }

    fn isClassWithPersistentShape(&self, class: CnId) -> bool {
        self.results.nativeCodeOracle().isClassWithPersistentShape(class)
    }

    /// `isFieldFinalizable`.
    fn isFieldFinalizable(&self, field: &Field) -> bool {
        let Some(finalizable) = self.snap.finalizableClass else { return false };
        let env = self.snap.typeEnvironment;
        let finalizableType = DartType::FutureOr {
            declaredNullability: Nullability::nullable,
            typeArgument: Box::new(DartType::Interface {
                nullability: Nullability::nullable,
                classReference: finalizable,
                typeArguments: vec![],
            }),
        };
        if !env.isSubtypeOf(&field.r#type, &finalizableType) {
            return false;
        }
        let futureOfNever = DartType::FutureOr {
            declaredNullability: Nullability::nullable,
            typeArgument: Box::new(DartType::Never { nullability: Nullability::nullable }),
        };
        !env.isSubtypeOf(&field.r#type, &futureOfNever)
    }

    /// `retainField` ([field] is a field's identity).
    fn retainField(&self, field: CnId) -> bool {
        if let Some((current, retained)) = self.currentFieldRetained {
            if current == field {
                return retained;
            }
        }
        let f = self.liveField(field);
        (self.isMemberBodyReachable(field)
            && (!self.treeShakeWriteOnlyFields
                || self.results.isFieldGetterUsed(field)
                || (f.flags & fieldFlagStatic == 0
                    && f.initializer.as_ref().is_some_and(|init| {
                        self.results.isFieldInitializerUsed(field) && self.sideEffects.mayHaveSideEffects(init)
                    }))
                || (f.flags & fieldFlagLate != 0 && f.flags & fieldFlagFinal != 0)
                || self.isFieldFinalizable(f)))
            || self.isMemberReferencedFromNativeCode(field)
    }

    // ---------------------------------------------------------------------
    // `TreeShaker`'s "add used" methods.

    /// `addClassUsedInType`.
    fn addClassUsedInType(&mut self, class: CnId) {
        if !self.classesUsedInType.insert(class) {
            return;
        }
        self.usedClasses.insert(class);
        let (li, ci) = self.classPlaces[&class];
        self.usedLibraries.insert(self.component.libraries[li].reference);
        let supers: Vec<Supertype> = {
            let c = &self.component.libraries[li].classes[ci];
            c.supertype.iter().chain(c.mixedInType.iter()).chain(c.implementedTypes.iter()).cloned().collect()
        };
        for s in &supers {
            self.visitSupertype(s);
        }
        let mut typeParameters = std::mem::take(&mut self.component.libraries[li].classes[ci].typeParameters);
        self.typeParameters(&mut typeParameters);
        self.component.libraries[li].classes[ci].typeParameters = typeParameters;
        let mut annotations = std::mem::take(&mut self.component.libraries[li].classes[ci].annotations);
        self.expressions(&mut annotations);
        self.component.libraries[li].classes[ci].annotations = annotations;
        // Preserve NSM forwarders.
        let forwarders: Vec<CnId> = self.component.libraries[li].classes[ci]
            .procedures
            .iter()
            .filter(|p| p.flags & procAbstract != 0 && p.isNoSuchMethodForwarder())
            .map(|p| p.reference)
            .collect();
        for p in forwarders {
            self.addUsedMember(p);
        }
    }

    /// `addUsedMember` ([member] is an identity).
    fn addUsedMember(&mut self, member: CnId) {
        if !self.usedMembers.insert(member) {
            return;
        }
        if self.detached == Some(member) {
            // The walk always adds its member before taking it out.
            panic!("tree shaker: member {member} used while it is out of the tree");
        }
        if let Some(c) = self.enclosingClass(member) {
            self.usedClasses.insert(c);
        }
        let li = self.enclosingLibraryIndex(member);
        self.usedLibraries.insert(self.component.libraries[li].reference);
        let loc = self.memberLoc(member);
        let mut hasFunction = true;
        let (flags, extensionMember, extensionTypeMember) = match self.memberAt(loc) {
            MemberMut::Field(f) => {
                hasFunction = false;
                let t = f.r#type.clone();
                let flags = f.flags;
                self.visitType(&t);
                (flags, flags & fieldExtensionMember != 0, flags & fieldExtensionTypeMember != 0)
            }
            MemberMut::Procedure(p) => {
                let flags = p.flags;
                let stub = p.stubTargetReference;
                let isSetter = p.kind == ProcedureKind::Setter;
                if let Some(stubTarget) = stub {
                    let target = self.identity(stubTarget);
                    let adjusted = self.adjustInstanceCallTarget(target, isSetter);
                    if adjusted != target {
                        if let MemberMut::Procedure(p) = self.memberAt(loc) {
                            p.stubTargetReference = Some(adjusted);
                        }
                    }
                    self.addUsedMember(adjusted);
                }
                (flags, flags & procExtensionMember != 0, flags & procExtensionTypeMember != 0)
            }
            MemberMut::Constructor(_) => (0, false, false),
        };
        let _ = flags;
        if hasFunction {
            let mut typeParameters = match self.memberAt(loc) {
                MemberMut::Procedure(p) => std::mem::take(&mut p.function.typeParameters),
                MemberMut::Constructor(c) => std::mem::take(&mut c.function.typeParameters),
                MemberMut::Field(_) => unreachable!(),
            };
            self.typeParameters(&mut typeParameters);
            match self.memberAt(loc) {
                MemberMut::Procedure(p) => p.function.typeParameters = typeParameters,
                MemberMut::Constructor(c) => c.function.typeParameters = typeParameters,
                MemberMut::Field(_) => unreachable!(),
            }
            for named in [false, true] {
                let count = match self.memberAt(loc) {
                    MemberMut::Procedure(p) => {
                        if named { p.function.namedParameters.len() } else { p.function.positionalParameters.len() }
                    }
                    MemberMut::Constructor(c) => {
                        if named { c.function.namedParameters.len() } else { c.function.positionalParameters.len() }
                    }
                    MemberMut::Field(_) => unreachable!(),
                };
                for i in 0..count {
                    let (mut annotations, t) = {
                        let function = match self.memberAt(loc) {
                            MemberMut::Procedure(p) => &mut p.function,
                            MemberMut::Constructor(c) => &mut c.function,
                            MemberMut::Field(_) => unreachable!(),
                        };
                        let v = if named { &mut function.namedParameters[i] } else { &mut function.positionalParameters[i] };
                        (std::mem::take(&mut v.annotations), v.r#type.clone())
                    };
                    self.expressions(&mut annotations);
                    self.visitType(&t);
                    let function = match self.memberAt(loc) {
                        MemberMut::Procedure(p) => &mut p.function,
                        MemberMut::Constructor(c) => &mut c.function,
                        MemberMut::Field(_) => unreachable!(),
                    };
                    let v = if named { &mut function.namedParameters[i] } else { &mut function.positionalParameters[i] };
                    v.annotations = annotations;
                }
            }
            let returnType = match self.memberAt(loc) {
                MemberMut::Procedure(p) => p.function.returnType.clone(),
                MemberMut::Constructor(c) => c.function.returnType.clone(),
                MemberMut::Field(_) => unreachable!(),
            };
            self.visitType(&returnType);
        }
        let mut annotations = match self.memberAt(loc) {
            MemberMut::Field(f) => std::mem::take(&mut f.annotations),
            MemberMut::Procedure(p) => std::mem::take(&mut p.annotations),
            MemberMut::Constructor(c) => std::mem::take(&mut c.annotations),
        };
        self.expressions(&mut annotations);
        match self.memberAt(loc) {
            MemberMut::Field(f) => f.annotations = annotations,
            MemberMut::Procedure(p) => p.annotations = annotations,
            MemberMut::Constructor(c) => c.annotations = annotations,
        }
        if extensionMember {
            let library = &self.component.libraries[li];
            let found = library.extensions.iter().find(|x| {
                x.memberDescriptors.iter().any(|d| {
                    d.memberReference.is_some_and(|r| self.identity(r) == member)
                        || d.tearOffReference.is_some_and(|r| self.identity(r) == member)
                })
            });
            let extension = found.expect("tree shaker: extension member without its extension").reference;
            self.addUsedExtension(extension);
        }
        if extensionTypeMember {
            let library = &self.component.libraries[li];
            let found = library.extensionTypeDeclarations.iter().find(|x| {
                x.memberDescriptors.iter().any(|d| {
                    d.memberReference.is_some_and(|r| self.identity(r) == member)
                        || d.tearOffReference.is_some_and(|r| self.identity(r) == member)
                })
            });
            let declaration = found.expect("tree shaker: extension type member without its declaration").reference;
            self.addUsedExtensionTypeDeclaration(declaration);
        }
    }

    fn addUsedExtension(&mut self, extension: CnId) {
        if !self.usedExtensions.insert(extension) {
            return;
        }
        let (li, i) = self.extensionPlaces[&extension];
        self.usedLibraries.insert(self.component.libraries[li].reference);
        self.component.libraries[li].extensions[i].annotations.clear();
        let mut typeParameters = std::mem::take(&mut self.component.libraries[li].extensions[i].typeParameters);
        self.typeParameters(&mut typeParameters);
        self.component.libraries[li].extensions[i].typeParameters = typeParameters;
        let onType = self.component.libraries[li].extensions[i].onType.clone();
        self.visitType(&onType);
    }

    fn addUsedExtensionTypeDeclaration(&mut self, declaration: CnId) {
        if !self.usedExtensionTypeDeclarations.insert(declaration) {
            return;
        }
        let (li, i) = self.extensionTypePlaces[&declaration];
        self.usedLibraries.insert(self.component.libraries[li].reference);
        self.component.libraries[li].extensionTypeDeclarations[i].annotations.clear();
        let mut typeParameters =
            std::mem::take(&mut self.component.libraries[li].extensionTypeDeclarations[i].typeParameters);
        self.typeParameters(&mut typeParameters);
        self.component.libraries[li].extensionTypeDeclarations[i].typeParameters = typeParameters;
        let representation = self.component.libraries[li].extensionTypeDeclarations[i].declaredRepresentationType.clone();
        self.visitType(&representation);
        let implements = self.component.libraries[li].extensionTypeDeclarations[i].implements.clone();
        for t in &implements {
            self.visitType(t);
        }
    }

    fn addUsedTypedef(&mut self, typedef: CnId) {
        if !self.usedTypedefs.insert(typedef) {
            return;
        }
        let Some(&(li, i)) = self.typedefPlaces.get(&typedef) else { return };
        self.usedLibraries.insert(self.component.libraries[li].reference);
        self.component.libraries[li].typedefs[i].annotations.clear();
        let mut typeParameters = std::mem::take(&mut self.component.libraries[li].typedefs[i].typeParameters);
        self.typeParameters(&mut typeParameters);
        self.component.libraries[li].typedefs[i].typeParameters = typeParameters;
        let t = self.component.libraries[li].typedefs[i].r#type.clone();
        self.visitType(&t);
    }

    // ---------------------------------------------------------------------
    // `_TreeShakerTypeVisitor`.

    fn visitSupertype(&mut self, s: &Supertype) {
        self.addClassUsedInType(s.className);
        for a in &s.typeArguments {
            self.visitType(a);
        }
    }

    fn visitType(&mut self, t: &DartType) {
        match t {
            DartType::Interface { classReference, typeArguments, .. } => {
                self.addClassUsedInType(*classReference);
                for a in typeArguments {
                    self.visitType(a);
                }
            }
            DartType::Typedef { typedefReference, typeArguments, .. } => {
                if let Some(t) = typedefReference {
                    self.addUsedTypedef(*t);
                }
                for a in typeArguments {
                    self.visitType(a);
                }
            }
            DartType::TypeParameter { parameter, .. } => {
                if let Some(&class) = self.classTypeParameters.get(parameter) {
                    self.addClassUsedInType(class);
                } else if let Some(TypeParameterDeclaration::Class(class)) = self.snap.index.typeParameterDeclaration(*parameter) {
                    self.addClassUsedInType(class);
                }
            }
            DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } => {
                self.addUsedExtensionTypeDeclaration(*extensionTypeDeclarationReference);
                for a in typeArguments {
                    self.visitType(a);
                }
            }
            DartType::Function(f) => {
                for p in &f.typeParameters {
                    self.visitType(&p.bound);
                    self.visitType(&p.defaultType);
                }
                for p in &f.positionalParameters {
                    self.visitType(p);
                }
                for n in &f.namedParameters {
                    self.visitType(&n.r#type);
                }
                self.visitType(&f.returnType);
            }
            DartType::Record(r) => {
                for p in &r.positional {
                    self.visitType(p);
                }
                for n in &r.named {
                    self.visitType(&n.r#type);
                }
            }
            DartType::FutureOr { typeArgument, .. } => self.visitType(typeArgument),
            DartType::Intersection { left, right } => {
                self.visitType(left);
                self.visitType(right);
            }
            DartType::Never { .. } | DartType::Invalid | DartType::Dynamic | DartType::Void | DartType::Null => {}
        }
    }

    // ---------------------------------------------------------------------
    // `FieldMorpher`.

    /// `adjustInstanceCallTarget` ([target] is an identity).
    fn adjustInstanceCallTarget(&mut self, target: CnId, isSetter: bool) -> CnId {
        if self.isField(target) && !self.retainField(target) {
            let existing = if isSetter {
                self.fieldMorpher.settersForRemovedFields.get(&target)
            } else {
                self.fieldMorpher.gettersForRemovedFields.get(&target)
            };
            if let Some(&accessor) = existing {
                return accessor;
            }
            let accessor = self.createAccessorForRemovedField(target, isSetter);
            return accessor;
        }
        target
    }

    /// `_createAccessorForRemovedField`.
    fn createAccessorForRemovedField(&mut self, field: CnId, isSetter: bool) -> CnId {
        let fieldLoc = self.memberLoc(field);
        let (li, ci) = match fieldLoc.parent {
            MemberParent::Class(li, ci) => (li, ci),
            _ => panic!("tree shaker: accessor for a field outside a class"),
        };
        let (name, fieldType, flags, fileOffset, fileUri) = {
            let f = self.liveField(field);
            (f.name, f.r#type.clone(), f.flags, f.fileOffset, f.fileUri)
        };
        let reference = self.component.names.newUnattached(name.text);
        let nodeId = self.component.bindings.nextId;
        self.component.bindings.nextId += 1;
        let (kind, function, isAbstract) = if isSetter {
            let isAbstract = !self.results.isFieldSetterUsed(field);
            let valueName = self.component.strings.intern(b"value");
            let mut parameterFlags = varSynthesized;
            if flags & fieldCovariant != 0 {
                parameterFlags |= varCovariantByDeclaration;
            }
            if flags & fieldCovariantByClass != 0 {
                parameterFlags |= varCovariantByClass;
            }
            let parameter = Variable {
                id: self.component.nextVar,
                kind: Tag::PositionalParameter,
                fileOffset,
                fileEqualsOffset: noOffset,
                annotations: vec![],
                flags: parameterFlags,
                name: valueName,
                r#type: fieldType,
                initializer: None,
            };
            self.component.nextVar += 1;
            let function = FunctionNode {
                fileOffset,
                requiredParameterCount: 1,
                positionalParameters: vec![parameter],
                returnType: DartType::Void,
                ..emptyFunction()
            };
            (ProcedureKind::Setter, function, isAbstract)
        } else {
            (ProcedureKind::Getter, FunctionNode { returnType: fieldType, ..emptyFunction() }, true)
        };
        let accessor = Procedure {
            nodeId,
            readSeq: 0,
            reference,
            fileUri,
            fileStartOffset: noOffset,
            fileOffset,
            fileEndOffset: noOffset,
            kind,
            stubKind: ProcedureStubKind::Regular,
            flags: if isAbstract { procAbstract } else { 0 },
            name,
            annotations: vec![],
            stubTargetReference: None,
            signatureType: None,
            function,
        };
        if isSetter && !isAbstract {
            self.fieldMorpher.extraMembersWithReachableBody.insert(reference);
        }
        let procedures = &mut self.component.libraries[li].classes[ci].procedures;
        procedures.push(accessor);
        let loc = MemberLoc { parent: MemberParent::Class(li, ci), kind: MemberKind::Procedure, index: procedures.len() - 1 };
        self.accessorPlaces.insert(reference, loc);
        self.accessorOrder.push(reference);
        if isSetter {
            self.fieldMorpher.settersForRemovedFields.insert(field, reference);
        } else {
            self.fieldMorpher.gettersForRemovedFields.insert(field, reference);
        }
        self.fieldMorpher.removedFields.insert(reference, field);
        self.addUsedMember(reference);
        reference
    }

    // ---------------------------------------------------------------------
    // Constants: `_TreeShakerConstantVisitor` and `_ConstantTreeShaker`.

    /// `_ConstantTreeShaker.collectRemovedFields`.
    fn collectRemovedFields(&mut self) {
        let mut removed = HashSet::default();
        for library in &self.component.libraries {
            for class in &library.classes {
                if class.flags & classHasConstConstructor != 0 || class.flags & classEnum != 0 {
                    for field in &class.fields {
                        if field.flags & fieldFlagStatic != 0 {
                            continue;
                        }
                        if self.retainField(field.fieldReference) {
                            continue;
                        }
                        removed.insert(field.fieldReference);
                    }
                }
            }
        }
        self.constants.removedInstanceFields = removed;
    }
    /// `treeShakeConstant`.
    fn treeShakeConstant(&mut self, constant: ConstId) -> ConstId {
        let snap = &self.snap;
        let accessorPlaces = &self.accessorPlaces;
        let identity = |r: CnId| identityOf(snap, accessorPlaces, r);
        self.constants.treeShakeConstant(&mut *self.component, &identity, constant)
    }

    /// `_TreeShakerConstantVisitor.analyzeConstant`.
    fn analyzeConstant(&mut self, id: ConstId) {
        if !self.analyzedConstants.insert(id) {
            return;
        }
        let constant = self.component.constants[id as usize].clone();
        match constant {
            Constant::Null | Constant::Bool(_) | Constant::Int(_) | Constant::Double(_) | Constant::String(_) => {}
            Constant::Set { typeArgument, entries } | Constant::List { typeArgument, entries } => {
                self.visitType(&typeArgument);
                for e in entries {
                    self.analyzeConstant(e);
                }
            }
            Constant::Symbol { libraryReference, .. } => {
                if let Some(l) = libraryReference {
                    self.usedLibraries.insert(l);
                }
            }
            Constant::Map { keyType, valueType, entries } => {
                self.visitType(&keyType);
                self.visitType(&valueType);
                for (k, v) in entries {
                    self.analyzeConstant(k);
                    self.analyzeConstant(v);
                }
            }
            Constant::Record { positional, named, recordType } => {
                self.visitType(&recordType);
                for v in positional {
                    self.analyzeConstant(v);
                }
                for (_, v) in named {
                    self.analyzeConstant(v);
                }
            }
            Constant::Instance { classReference, typeArguments, fieldValues } => {
                self.addClassUsedInType(classReference);
                for t in &typeArguments {
                    self.visitType(t);
                }
                for (fieldRef, value) in fieldValues {
                    let field = self.identity(fieldRef);
                    if !self.retainField(field) {
                        panic!("Constant {id} references field {field} which is not retained");
                    }
                    self.analyzeConstant(value);
                }
            }
            Constant::StaticTearOff { targetReference }
            | Constant::ConstructorTearOff { targetReference }
            | Constant::RedirectingFactoryTearOff { targetReference } => {
                let target = self.identity(targetReference);
                self.addUsedMember(target);
            }
            Constant::Instantiation { tearOffConstant, .. } => self.analyzeConstant(tearOffConstant),
            Constant::TypeLiteral { r#type } => self.visitType(&r#type),
            Constant::TypedefTearOff { .. } => {
                panic!("TypedefTearOffConstant is not supported (should be constant evaluated).")
            }
            Constant::Unevaluated { .. } => panic!("UnevaluatedConstant is not supported (should be constant evaluated)."),
        }
    }

    /// Pass 1's `visitConstant`.
    fn visitConstant(&mut self, constant: ConstId) -> ConstId {
        let constant = self.treeShakeConstant(constant);
        self.analyzeConstant(constant);
        constant
    }

    // ---------------------------------------------------------------------
    // Pass 1.

    fn setCurrentMember(&mut self, member: Option<CnId>) {
        self.currentMember = member;
        self.staticTypeContext = None;
        self.localFunctionIds = 1;
    }

    fn pass1(&mut self) {
        for li in 0..self.component.libraries.len() {
            self.currentLibrary = li;
            let mut annotations = std::mem::take(&mut self.component.libraries[li].annotations);
            self.expressions(&mut annotations);
            self.component.libraries[li].annotations = annotations;
            for di in 0..self.component.libraries[li].dependencies.len() {
                let mut annotations = std::mem::take(&mut self.component.libraries[li].dependencies[di].annotations);
                self.expressions(&mut annotations);
                self.component.libraries[li].dependencies[di].annotations = annotations;
            }
            for pi in 0..self.component.libraries[li].parts.len() {
                let mut annotations = std::mem::take(&mut self.component.libraries[li].parts[pi].annotations);
                self.expressions(&mut annotations);
                self.component.libraries[li].parts[pi].annotations = annotations;
            }
            for ci in 0..self.component.libraries[li].classes.len() {
                self.pass1Class(li, ci);
            }
            let mut i = 0;
            while i < self.component.libraries[li].procedures.len() {
                let loc = MemberLoc { parent: MemberParent::Library(li), kind: MemberKind::Procedure, index: i };
                self.pass1Member(loc);
                i += 1;
            }
            let mut i = 0;
            while i < self.component.libraries[li].fields.len() {
                let loc = MemberLoc { parent: MemberParent::Library(li), kind: MemberKind::Field, index: i };
                self.pass1Field(loc);
                i += 1;
            }
        }
    }

    fn pass1Class(&mut self, li: usize, ci: usize) {
        let class = self.component.libraries[li].classes[ci].reference;
        if self.isClassAllocated(class)
            || self.results.nativeCodeOracle().isClassReferencedFromNativeCode(class)
            || self.isClassWithPersistentShape(class)
        {
            self.addClassUsedInType(class);
        }
        let mut i = 0;
        while i < self.component.libraries[li].classes[ci].constructors.len() {
            self.pass1Member(MemberLoc { parent: MemberParent::Class(li, ci), kind: MemberKind::Constructor, index: i });
            i += 1;
        }
        let mut i = 0;
        while i < self.component.libraries[li].classes[ci].procedures.len() {
            self.pass1Member(MemberLoc { parent: MemberParent::Class(li, ci), kind: MemberKind::Procedure, index: i });
            i += 1;
        }
        let mut i = 0;
        while i < self.component.libraries[li].classes[ci].fields.len() {
            self.pass1Field(MemberLoc { parent: MemberParent::Class(li, ci), kind: MemberKind::Field, index: i });
            i += 1;
        }
    }

    fn memberIdAt(&mut self, loc: MemberLoc) -> CnId {
        match self.memberAt(loc) {
            MemberMut::Field(f) => f.fieldReference,
            MemberMut::Procedure(p) => p.reference,
            MemberMut::Constructor(c) => c.reference,
        }
    }

    /// Pass 1's `defaultMember` (procedures and constructors).
    fn pass1Member(&mut self, loc: MemberLoc) {
        let member = self.memberIdAt(loc);
        self.setCurrentMember(Some(member));
        if self.isMemberBodyReachable(member) {
            self.addUsedMember(member);
            self.detached = Some(member);
            match self.memberAt(loc) {
                MemberMut::Procedure(p) => {
                    let mut annotations = std::mem::take(&mut p.annotations);
                    let mut function = std::mem::replace(&mut p.function, emptyFunction());
                    let mut signatureType = p.signatureType.take();
                    self.expressions(&mut annotations);
                    self.function(&mut function);
                    if let Some(t) = &signatureType {
                        self.visitType(t);
                    }
                    if let MemberMut::Procedure(p) = self.memberAt(loc) {
                        p.annotations = annotations;
                        p.function = function;
                        p.signatureType = signatureType.take();
                    }
                }
                MemberMut::Constructor(c) => {
                    let mut annotations = std::mem::take(&mut c.annotations);
                    let mut initializers = std::mem::take(&mut c.initializers);
                    let mut function = std::mem::replace(&mut c.function, emptyFunction());
                    self.expressions(&mut annotations);
                    self.initializers(&mut initializers);
                    self.function(&mut function);
                    if let MemberMut::Constructor(c) = self.memberAt(loc) {
                        c.annotations = annotations;
                        c.initializers = initializers;
                        c.function = function;
                    }
                }
                MemberMut::Field(_) => unreachable!(),
            }
            self.detached = None;
        } else if self.isMemberReferencedFromNativeCode(member) {
            self.addUsedMember(member);
        }
        self.setCurrentMember(None);
    }

    /// Pass 1's `visitField`.
    fn pass1Field(&mut self, loc: MemberLoc) {
        let field = self.memberIdAt(loc);
        self.setCurrentMember(Some(field));
        if self.retainField(field) {
            self.addUsedMember(field);
            let hasInitializer = matches!(self.memberAt(loc), MemberMut::Field(f) if f.initializer.is_some());
            if hasInitializer {
                if self.results.isFieldInitializerUsed(field) {
                    self.currentFieldRetained = Some((field, true));
                    self.detached = Some(field);
                    let (t, mut annotations, mut initializer) = match self.memberAt(loc) {
                        MemberMut::Field(f) => (f.r#type.clone(), std::mem::take(&mut f.annotations), f.initializer.take()),
                        _ => unreachable!(),
                    };
                    self.visitType(&t);
                    self.expressions(&mut annotations);
                    if let Some(init) = &mut initializer {
                        self.expression(init);
                    }
                    if let MemberMut::Field(f) = self.memberAt(loc) {
                        f.annotations = annotations;
                        f.initializer = initializer;
                    }
                    self.currentFieldRetained = None;
                    self.detached = None;
                } else {
                    let init = self.makeUnreachableCall(vec![]);
                    if let MemberMut::Field(f) = self.memberAt(loc) {
                        f.initializer = Some(Box::new(init));
                    }
                }
                let f = match self.memberAt(loc) {
                    MemberMut::Field(f) => f.clone(),
                    _ => unreachable!(),
                };
                self.sideEffects.noteField(&f);
            }
        } else if self.results.isFieldSetterUsed(field)
            && matches!(self.memberAt(loc), MemberMut::Field(f) if f.flags & fieldFlagStatic == 0)
        {
            self.adjustInstanceCallTarget(field, true);
        }
        self.setCurrentMember(None);
    }

    fn isUnreachable(&self, offset: Offset, kind: KeyedNodeKind) -> bool {
        match keyOf(offset).and_then(|k| self.results.callSite(k, kind)) {
            Some(site) => !site.isReachable,
            None => false,
        }
    }

    fn stringLiteral(&self, value: StrId) -> Expression {
        Expression::StringLiteral { fileOffset: noOffset, value }
    }

    /// `_evaluateArguments`.
    fn evaluateArguments(&self, args: Vec<Expression>, result: Expression) -> Expression {
        let mut statements: Vec<Statement> = Vec::new();
        for arg in args {
            if self.sideEffects.mayHaveSideEffects(&arg) {
                match arg {
                    Expression::BlockExpression { body, value, .. } if !self.sideEffects.mayHaveSideEffects(&value) => {
                        statements.push(Statement::Block {
                            fileOffset: noOffset,
                            fileEndOffset: noOffset,
                            statements: body,
                            scope: None,
                        });
                    }
                    other => statements.push(Statement::Expression(Box::new(other))),
                }
            }
        }
        if statements.is_empty() {
            return result;
        }
        let value = match result {
            Expression::BlockExpression { body, value, .. } => {
                statements.extend(body);
                value
            }
            other => Box::new(other),
        };
        Expression::BlockExpression { fileOffset: noOffset, body: statements, value, scope: None }
    }

    /// `_makeUnreachableCall`.
    fn makeUnreachableCall(&self, mut args: Vec<Expression>) -> Expression {
        let node = match args.iter().position(isThrowExpression) {
            Some(first) => {
                let rest = args.split_off(first);
                rest.into_iter().next().unwrap()
            }
            None => Expression::Throw {
                fileOffset: noOffset,
                flags: 0,
                expression: Box::new(self.stringLiteral(self.unreachableCodeString)),
            },
        };
        self.evaluateArguments(args, node)
    }

    fn syntheticVariable(&mut self, r#type: DartType, initializer: Expression) -> Variable {
        let id = self.component.nextVar;
        self.component.nextVar += 1;
        Variable {
            id,
            kind: Tag::SyntheticVariable,
            fileOffset: noOffset,
            fileEqualsOffset: noOffset,
            annotations: vec![],
            flags: kernel::text::ast_to_text::VariableFlag::Synthesized,
            name: self.emptyString,
            r#type,
            initializer: Some(Box::new(initializer)),
        }
    }

    /// `_makeUnreachableInitializer`.
    fn makeUnreachableInitializer(&mut self, args: Vec<Expression>) -> Initializer {
        let value = self.makeUnreachableCall(args);
        let variable = self.syntheticVariable(DartType::Dynamic, value);
        Initializer::Local { fileOffset: noOffset, variable: Box::new(variable) }
    }

    fn unsafeCast(&self, fileOffset: Offset, operand: Expression, r#type: DartType) -> Expression {
        Expression::StaticInvocation {
            isConst: false,
            fileOffset,
            targetReference: self.snap.unsafeCast,
            arguments: Box::new(Arguments { types: vec![r#type], positional: vec![operand], named: vec![] }),
        }
    }

    /// `node.getStaticType(staticTypeContext)` of the member being walked.
    fn staticType(&mut self, e: &Expression) -> DartType {
        let member = self.currentMember.expect("static type outside a member");
        if self.staticTypeContext.is_none() {
            let node = self.snap.index.member(member).expect("tree shaker: static type in a new member");
            self.staticTypeContext = Some(StaticTypeContext::new(node, self.snap.typeEnvironment));
        }
        if self.fieldMorpher.removedFields.is_empty() {
            return self.staticTypeContext.as_ref().unwrap().getStaticType(e);
        }
        // New accessors stand for the field they replace.
        let mut copy = e.clone();
        let removed = &self.fieldMorpher.removedFields;
        let snapIndex = self.snap.index;
        let mapTarget = |t: &mut InterfaceTarget, setter: bool| {
            if let Some(&field) = removed.get(&t.target) {
                if let Some(MemberNode::Field(f)) = snapIndex.member(field) {
                    t.target = if setter { f.setterReference.unwrap_or(f.getterReference) } else { f.getterReference };
                }
            }
        };
        let mut root = kernel::visitor_mut::NodeMut::Expression(&mut copy);
        let mut visit = |n: &mut kernel::visitor_mut::NodeMut<'_>| {
            if let kernel::visitor_mut::NodeMut::Expression(e) = n {
                match e {
                    Expression::SuperPropertyGet { interfaceTarget, .. } => mapTarget(interfaceTarget, false),
                    Expression::SuperPropertySet { interfaceTarget, .. } => mapTarget(interfaceTarget, true),
                    _ => {}
                }
            }
        };
        visit(&mut root);
        kernel::visitor_mut::visitDescendants(root, &mut visit);
        self.staticTypeContext.as_ref().unwrap().getStaticType(&copy)
    }

    fn adjustTarget(&mut self, target: &mut InterfaceTarget, isSetter: bool) {
        let identity = self.identity(target.target);
        let adjusted = self.adjustInstanceCallTarget(identity, isSetter);
        if adjusted != identity {
            *target = InterfaceTarget { target: adjusted, origin: None };
        }
        self.addUsedMember(adjusted);
    }

    fn expressions(&mut self, list: &mut [Expression]) {
        for e in list.iter_mut() {
            self.expression(e);
        }
    }

    fn arguments(&mut self, a: &mut Arguments) {
        for t in &a.types {
            self.visitType(t);
        }
        for e in a.positional.iter_mut() {
            self.expression(e);
        }
        for n in a.named.iter_mut() {
            self.expression(&mut n.value);
        }
    }

    fn typeParameters(&mut self, list: &mut [TypeParameter]) {
        for p in list.iter_mut() {
            self.expressions(&mut p.annotations);
            self.visitType(&p.bound);
            self.visitType(&p.defaultType);
        }
    }

    fn variable(&mut self, v: &mut Variable) {
        self.expressions(&mut v.annotations);
        self.visitType(&v.r#type);
        if let Some(i) = &mut v.initializer {
            self.expression(i);
        }
    }

    fn function(&mut self, f: &mut FunctionNode) {
        self.typeParameters(&mut f.typeParameters);
        for p in f.positionalParameters.iter_mut() {
            self.variable(p);
        }
        for p in f.namedParameters.iter_mut() {
            self.variable(p);
        }
        self.visitType(&f.returnType);
        if let Some(v) = &mut f.thisVariable {
            self.variable(v);
        }
        if let Some(t) = &f.emittedValueType {
            self.visitType(t);
        }
        if let Some(target) = &f.redirectingFactoryTarget {
            if let Some(types) = &target.typeArguments {
                for t in types {
                    self.visitType(t);
                }
            }
        }
        if let Some(b) = &mut f.body {
            self.statement(b);
        }
    }

    fn allocateLocalFunctionId(&mut self) -> u32 {
        let id = self.localFunctionIds;
        self.localFunctionIds += 1;
        id
    }

    /// Pass 1 on an expression: its children, then what the shaker does
    /// with the node itself (which may replace it).
    fn expression(&mut self, e: &mut Expression) {
        use Expression as E;
        match e {
            E::InstanceInvocation { fileOffset, receiver, arguments, functionType, resultType, interfaceTarget, .. } => {
                self.expression(receiver);
                self.arguments(arguments);
                self.visitType(functionType);
                self.visitType(resultType);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::InstanceInvocation) {
                    if let E::InstanceInvocation { receiver, arguments, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(flattenArguments(*arguments, Some(*receiver)));
                    }
                    return;
                }
                self.adjustTarget(interfaceTarget, false);
            }
            E::DynamicInvocation { fileOffset, receiver, arguments, .. } => {
                self.expression(receiver);
                self.arguments(arguments);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::DynamicInvocation) {
                    if let E::DynamicInvocation { receiver, arguments, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(flattenArguments(*arguments, Some(*receiver)));
                    }
                }
            }
            E::LocalFunctionInvocation { fileOffset, arguments, functionType, .. } => {
                self.arguments(arguments);
                self.visitType(functionType);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::LocalFunctionInvocation) {
                    if let E::LocalFunctionInvocation { arguments, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(flattenArguments(*arguments, None));
                    }
                }
            }
            E::FunctionInvocation { fileOffset, receiver, arguments, functionType, .. } => {
                self.expression(receiver);
                self.arguments(arguments);
                self.visitType(functionType);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::FunctionInvocation) {
                    if let E::FunctionInvocation { receiver, arguments, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(flattenArguments(*arguments, Some(*receiver)));
                    }
                }
            }
            E::FunctionExpression { id, function, .. } => {
                *id = self.allocateLocalFunctionId();
                self.function(function);
            }
            E::EqualsCall { fileOffset, left, right, functionType, interfaceTarget } => {
                self.expression(left);
                self.expression(right);
                self.visitType(functionType);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::EqualsCall) {
                    if let E::EqualsCall { left, right, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(vec![*left, *right]);
                    }
                    return;
                }
                self.adjustTarget(interfaceTarget, false);
            }
            E::EqualsNull { fileOffset, expression } => {
                self.expression(expression);
                let offset = *fileOffset;
                if self.isUnreachable(offset, KeyedNodeKind::EqualsNull) {
                    if let E::EqualsNull { expression, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(vec![*expression]);
                    }
                    return;
                }
                let nullTest = keyOf(offset)
                    .and_then(|k| self.results.nullTest(k, KeyedNodeKind::EqualsNull))
                    .expect("tree shaker: EqualsNull without a null test");
                if nullTest.isAlwaysNull || nullTest.isAlwaysNotNull {
                    if let E::EqualsNull { expression, .. } = std::mem::replace(e, placeholder()) {
                        let literal = E::BoolLiteral { fileOffset: offset, value: nullTest.isAlwaysNull };
                        *e = self.evaluateArguments(vec![*expression], literal);
                    }
                }
            }
            E::InstanceGet { fileOffset, receiver, resultType, interfaceTarget, .. } => {
                self.expression(receiver);
                self.visitType(resultType);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::InstanceGet) {
                    if let E::InstanceGet { receiver, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(vec![*receiver]);
                    }
                    return;
                }
                self.adjustTarget(interfaceTarget, false);
            }
            E::InstanceTearOff { fileOffset, receiver, resultType, interfaceTarget, .. } => {
                self.expression(receiver);
                self.visitType(resultType);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::InstanceTearOff) {
                    if let E::InstanceTearOff { receiver, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(vec![*receiver]);
                    }
                    return;
                }
                self.adjustTarget(interfaceTarget, false);
            }
            E::DynamicGet { fileOffset, receiver, .. } => {
                self.expression(receiver);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::DynamicGet) {
                    if let E::DynamicGet { receiver, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(vec![*receiver]);
                    }
                }
            }
            E::InstanceSet { fileOffset, receiver, value, interfaceTarget, .. } => {
                self.expression(receiver);
                self.expression(value);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::InstanceSet) {
                    if let E::InstanceSet { receiver, value, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(vec![*receiver, *value]);
                    }
                    return;
                }
                self.adjustTarget(interfaceTarget, true);
            }
            E::DynamicSet { fileOffset, receiver, value, .. } => {
                self.expression(receiver);
                self.expression(value);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::DynamicSet) {
                    if let E::DynamicSet { receiver, value, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(vec![*receiver, *value]);
                    }
                }
            }
            E::SuperMethodInvocation { isAbstract, fileOffset, receiver, arguments, interfaceTarget, .. } => {
                self.expression(receiver);
                self.arguments(arguments);
                if *isAbstract {
                    return;
                }
                if self.isUnreachable(*fileOffset, KeyedNodeKind::SuperMethodInvocation) {
                    if let E::SuperMethodInvocation { arguments, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(flattenArguments(*arguments, None));
                    }
                    return;
                }
                self.adjustTarget(interfaceTarget, false);
            }
            E::SuperPropertyGet { isAbstract, fileOffset, receiver, interfaceTarget, .. } => {
                self.expression(receiver);
                if *isAbstract {
                    return;
                }
                if self.isUnreachable(*fileOffset, KeyedNodeKind::SuperPropertyGet) {
                    *e = self.makeUnreachableCall(vec![]);
                    return;
                }
                self.adjustTarget(interfaceTarget, false);
            }
            E::SuperPropertySet { isAbstract, fileOffset, receiver, value, interfaceTarget, .. } => {
                self.expression(receiver);
                self.expression(value);
                if *isAbstract {
                    return;
                }
                if self.isUnreachable(*fileOffset, KeyedNodeKind::SuperPropertySet) {
                    if let E::SuperPropertySet { value, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(vec![*value]);
                    }
                    return;
                }
                self.adjustTarget(interfaceTarget, true);
            }
            E::StaticInvocation { fileOffset, targetReference, arguments, .. } => {
                let isWeak = matches!(self.snap.index.member(*targetReference), Some(MemberNode::Procedure(p)) if p.flags & procHasWeakTearoffReferencePragma != 0);
                if isWeak {
                    let target = match arguments.positional.first() {
                        Some(E::ConstantExpression { constant, .. }) | Some(E::FileUriConstantExpression { constant, .. }) => {
                            match &self.component.constants[*constant as usize] {
                                Constant::StaticTearOff { targetReference } => *targetReference,
                                _ => panic!("tree shaker: weak reference to a constant that is not a static tear-off"),
                            }
                        }
                        _ => panic!("tree shaker: weak reference without a constant argument"),
                    };
                    let target = self.identity(target);
                    if self.isMemberBodyReachable(target) {
                        let mut argument = arguments.positional.swap_remove(0);
                        self.expression(&mut argument);
                        *e = argument;
                    } else {
                        *e = E::NullLiteral { fileOffset: *fileOffset };
                    }
                    return;
                }
                self.arguments(arguments);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::StaticInvocation) {
                    if let E::StaticInvocation { arguments, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(flattenArguments(*arguments, None));
                    }
                }
            }
            E::StaticGet { fileOffset, .. } => {
                if self.isUnreachable(*fileOffset, KeyedNodeKind::StaticGet) {
                    *e = self.makeUnreachableCall(vec![]);
                }
            }
            E::ConstantExpression { constant, r#type, .. } | E::FileUriConstantExpression { constant, r#type, .. } => {
                *constant = self.visitConstant(*constant);
                self.visitType(r#type);
            }
            E::StaticSet { fileOffset, targetReference, value } => {
                self.expression(value);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::StaticSet) {
                    if let E::StaticSet { value, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(vec![*value]);
                    }
                    return;
                }
                let target = self.identity(*targetReference);
                if self.isField(target) && !self.retainField(target) {
                    if let E::StaticSet { value, .. } = std::mem::replace(e, placeholder()) {
                        *e = *value;
                    }
                }
            }
            E::ConstructorInvocation { fileOffset, arguments, .. } => {
                self.arguments(arguments);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::ConstructorInvocation) {
                    if let E::ConstructorInvocation { arguments, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.makeUnreachableCall(flattenArguments(*arguments, None));
                    }
                }
            }
            E::LoadLibrary { import, .. } | E::CheckLibraryIsLoaded { import, .. } => {
                let target = self.component.libraries[self.currentLibrary].dependencies[*import as usize].targetLibrary;
                self.usedLibraries.insert(target);
            }
            E::ConditionalExpression { .. } => self.conditionalExpression(e),
            E::Not { operand, .. } => {
                self.expression(operand);
                if isExtendedBoolLiteral(operand) {
                    let value = extendedBoolLiteralValue(operand);
                    match &mut **operand {
                        E::BoolLiteral { value: v, .. } => *v = !value,
                        E::BlockExpression { value: inner, .. } => {
                            if let E::BoolLiteral { value: v, .. } = &mut **inner {
                                *v = !value;
                            }
                        }
                        _ => unreachable!(),
                    }
                    if let E::Not { operand, .. } = std::mem::replace(e, placeholder()) {
                        *e = *operand;
                    }
                }
            }
            E::LogicalExpression { left, operator, .. } => {
                self.expression(left);
                let op = *operator;
                if isExtendedBoolLiteral(left) {
                    let leftValue = extendedBoolLiteralValue(left);
                    if (leftValue && op == logicalOr) || (!leftValue && op == logicalAnd) {
                        if let E::LogicalExpression { left, .. } = std::mem::replace(e, placeholder()) {
                            *e = *left;
                        }
                        return;
                    }
                }
                if let E::LogicalExpression { left, right, .. } = e {
                    self.expression(right);
                    if isExtendedBoolLiteral(left) {
                        if let E::LogicalExpression { left, right, .. } = std::mem::replace(e, placeholder()) {
                            *e = self.evaluateArguments(vec![*left], *right);
                        }
                    }
                }
            }
            E::IsExpression { fileOffset, operand, r#type } => {
                let check = keyOf(*fileOffset).and_then(|k| self.results.isTest(k));
                if let Some(check) = check.filter(|c| c.alwaysFail || c.alwaysPass) {
                    self.expression(operand);
                    let offset = *fileOffset;
                    if let E::IsExpression { operand, .. } = std::mem::replace(e, placeholder()) {
                        let result = E::BoolLiteral { fileOffset: offset, value: !check.alwaysFail };
                        *e = self.evaluateArguments(vec![*operand], result);
                    }
                    return;
                }
                self.expression(operand);
                self.visitType(r#type);
            }
            E::AsExpression { fileOffset, operand, r#type, .. } => {
                self.expression(operand);
                self.visitType(r#type);
                let check = keyOf(*fileOffset).and_then(|k| self.results.explicitCast(k));
                if check.is_some_and(|c| c.alwaysPass) {
                    let offset = *fileOffset;
                    if let E::AsExpression { operand, r#type, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.unsafeCast(offset, *operand, r#type);
                    }
                }
            }
            E::NullCheck { fileOffset, operand } => {
                self.expression(operand);
                let offset = *fileOffset;
                let nullTest = keyOf(offset)
                    .and_then(|k| self.results.nullTest(k, KeyedNodeKind::NullCheck))
                    .expect("tree shaker: NullCheck without a null test");
                if nullTest.isAlwaysNotNull {
                    let t = self.staticType(e);
                    if let E::NullCheck { operand, .. } = std::mem::replace(e, placeholder()) {
                        *e = self.unsafeCast(offset, *operand, t);
                    }
                }
            }
            // Everything else: the children, in `transformOrRemoveChildren`
            // order.
            E::Invalid { expression, .. } => {
                if let Some(x) = expression {
                    self.expression(x);
                }
            }
            E::VariableGet { promotedType, .. } => {
                if let Some(t) = promotedType {
                    self.visitType(t);
                }
            }
            E::VariableSet { value, .. } => self.expression(value),
            E::RecordIndexGet { receiver, receiverType, .. } | E::RecordNameGet { receiver, receiverType, .. } => {
                self.expression(receiver);
                self.visitType(receiverType);
            }
            E::FunctionTearOff { receiver, .. } => self.expression(receiver),
            E::StaticTearOff { .. } | E::ConstructorTearOff { .. } | E::RedirectingFactoryTearOff { .. } => {}
            E::TypedefTearOff { expression, typeArguments, .. } => {
                self.expression(expression);
                for t in typeArguments.iter() {
                    self.visitType(t);
                }
            }
            E::InstanceGetterInvocation { receiver, arguments, functionType, .. } => {
                self.expression(receiver);
                self.arguments(arguments);
                self.visitType(functionType);
            }
            E::RedirectingFactoryInvocation { expression, .. } => self.expression(expression),
            E::Instantiation { expression, typeArguments, .. } => {
                self.expression(expression);
                for t in typeArguments.iter() {
                    self.visitType(t);
                }
            }
            E::StringConcatenation { expressions, .. } => self.expressions(expressions),
            E::ListConcatenation { typeArgument, lists: items, .. } | E::SetConcatenation { typeArgument, sets: items, .. } => {
                self.visitType(typeArgument);
                self.expressions(items);
            }
            E::MapConcatenation { keyType, valueType, maps, .. } => {
                self.visitType(keyType);
                self.visitType(valueType);
                self.expressions(maps);
            }
            E::InstanceCreation { typeArguments, fieldValues, asserts, unusedArguments, .. } => {
                for t in typeArguments.iter() {
                    self.visitType(t);
                }
                for (_, v) in fieldValues.iter_mut() {
                    self.expression(v);
                }
                for s in asserts.iter_mut() {
                    self.statement(s);
                }
                self.expressions(unusedArguments);
            }
            E::FileUriExpression { expression, .. } => self.expression(expression),
            E::StringLiteral { .. }
            | E::IntLiteral { .. }
            | E::DoubleLiteral { .. }
            | E::BoolLiteral { .. }
            | E::NullLiteral { .. }
            | E::SymbolLiteral { .. }
            | E::ThisExpression { .. }
            | E::Rethrow { .. } => {}
            E::TypeLiteral { r#type, .. } => self.visitType(r#type),
            E::Throw { expression, .. } => self.expression(expression),
            E::ListLiteral { typeArgument, expressions, .. } | E::SetLiteral { typeArgument, expressions, .. } => {
                self.visitType(typeArgument);
                self.expressions(expressions);
            }
            E::MapLiteral { keyType, valueType, entries, .. } => {
                self.visitType(keyType);
                self.visitType(valueType);
                for entry in entries.iter_mut() {
                    self.expression(&mut entry.key);
                    self.expression(&mut entry.value);
                }
            }
            E::RecordLiteral { positional, named, recordType, .. } => {
                self.expressions(positional);
                for n in named.iter_mut() {
                    self.expression(&mut n.value);
                }
                self.visitType(recordType);
            }
            E::AwaitExpression { operand, runtimeCheckType, .. } => {
                self.expression(operand);
                if let Some(t) = runtimeCheckType {
                    self.visitType(t);
                }
            }
            E::Let { variable, body, .. } => {
                self.variable(variable);
                self.expression(body);
            }
            E::BlockExpression { body, value, .. } => {
                for s in body.iter_mut() {
                    self.statement(s);
                }
                self.expression(value);
            }
            E::SwitchExpression { expression, cases, staticType, .. } => {
                self.expression(expression);
                for c in cases.iter_mut() {
                    self.patternGuard(&mut c.patternGuard);
                    self.expression(&mut c.expression);
                }
                if let Some(t) = staticType {
                    self.visitType(t);
                }
            }
            E::PatternAssignment { pattern, expression, .. } => {
                self.pattern(pattern);
                self.expression(expression);
            }
        }
    }

    /// Pass 1's `visitConditionalExpression`.
    fn conditionalExpression(&mut self, e: &mut Expression) {
        let Expression::ConditionalExpression { condition, .. } = e else { unreachable!() };
        self.expression(condition);
        if !isExtendedBoolLiteral(condition) {
            if let Expression::ConditionalExpression { then, otherwise, staticType, .. } = e {
                self.expression(then);
                self.expression(otherwise);
                if let Some(t) = staticType {
                    self.visitType(t);
                }
            }
            return;
        }
        let Expression::ConditionalExpression { fileOffset, condition, then, otherwise, staticType } =
            std::mem::replace(e, placeholder())
        else {
            unreachable!()
        };
        let value = extendedBoolLiteralValue(&condition);
        let mut chosen = if value { *then } else { *otherwise };
        self.expression(&mut chosen);
        let result = match *condition {
            Expression::BlockExpression { fileOffset, body, scope, .. } => {
                Expression::BlockExpression { fileOffset, body, value: Box::new(chosen), scope }
            }
            _ => chosen,
        };
        let nodeType = staticType.map(|t| *t).unwrap_or(DartType::Dynamic);
        if nodeType != self.staticType(&result) {
            self.visitType(&nodeType);
            *e = self.unsafeCast(fileOffset, result, nodeType);
        } else {
            *e = result;
        }
    }

    fn patternGuard(&mut self, g: &mut PatternGuard) {
        self.pattern(&mut g.pattern);
        if let Some(guard) = &mut g.guard {
            self.expression(guard);
        }
    }

    fn pattern(&mut self, p: &mut Pattern) {
        use Pattern as P;
        match p {
            P::And { left, right, .. } | P::Or { left, right, .. } => {
                self.pattern(left);
                self.pattern(right);
            }
            P::AssignedVariable { .. } => {}
            P::Cast { pattern, r#type, .. } => {
                self.pattern(pattern);
                self.visitType(r#type);
            }
            P::Constant { expression, .. } => self.expression(expression),
            P::Invalid { invalidExpression, declaredVariables, .. } => {
                self.expression(invalidExpression);
                for v in declaredVariables.iter_mut() {
                    self.variable(v);
                }
            }
            P::List { typeArgument, patterns, .. } => {
                if let Some(t) = typeArgument {
                    self.visitType(t);
                }
                for p in patterns.iter_mut() {
                    self.pattern(p);
                }
            }
            P::Map { keyType, valueType, entries, .. } => {
                if let Some(t) = keyType {
                    self.visitType(t);
                }
                if let Some(t) = valueType {
                    self.visitType(t);
                }
                for entry in entries.iter_mut() {
                    if let MapPatternEntry::Entry { key, value, keyType, .. } = entry {
                        self.expression(key);
                        if let Some(t) = keyType {
                            self.visitType(t);
                        }
                        self.pattern(value);
                    }
                }
            }
            P::Named(n) => self.pattern(&mut n.pattern),
            P::NullAssert { pattern, .. } | P::NullCheck { pattern, .. } => self.pattern(pattern),
            P::Object { requiredType, fields, .. } => {
                self.visitType(requiredType);
                for f in fields.iter_mut() {
                    self.pattern(&mut f.pattern);
                }
            }
            P::Record { patterns, .. } => {
                for p in patterns.iter_mut() {
                    self.pattern(p);
                }
            }
            P::Relational { expression, .. } => self.expression(expression),
            P::Rest { subPattern, .. } => {
                if let Some(p) = subPattern {
                    self.pattern(p);
                }
            }
            P::Variable { r#type, variable, .. } => {
                if let Some(t) = r#type {
                    self.visitType(t);
                }
                self.variable(variable);
            }
            P::Wildcard { r#type, .. } => {
                if let Some(t) = r#type {
                    self.visitType(t);
                }
            }
        }
    }

    /// Pass 1 on a statement (`visitIfStatement` may replace it).
    fn statement(&mut self, s: &mut Statement) {
        use Statement as S;
        match s {
            S::Expression(e) => self.expression(e),
            S::Block { statements, .. } | S::AssertBlock { statements } => {
                for x in statements.iter_mut() {
                    self.statement(x);
                }
            }
            S::Empty | S::Break { .. } | S::ContinueSwitch { .. } => {}
            S::Assert { condition, message, .. } => {
                self.expression(condition);
                if let Some(m) = message {
                    self.expression(m);
                }
            }
            S::Labeled { body, .. } => self.statement(body),
            S::While { condition, body, .. } => {
                self.expression(condition);
                self.statement(body);
            }
            S::Do { body, condition, .. } => {
                self.statement(body);
                self.expression(condition);
            }
            S::For { variables, condition, updates, body, .. } => {
                for v in variables.iter_mut() {
                    self.variable(&mut v.variable);
                }
                if let Some(c) = condition {
                    self.expression(c);
                }
                self.expressions(updates);
                self.statement(body);
            }
            S::ForIn { variable, iterable, body, .. } => {
                self.variable(variable);
                self.expression(iterable);
                self.statement(body);
            }
            S::Switch { expression, expressionType, cases, .. } => {
                self.expression(expression);
                for c in cases.iter_mut() {
                    self.expressions(&mut c.expressions);
                    self.statement(&mut c.body);
                }
                if let Some(t) = expressionType {
                    self.visitType(t);
                }
            }
            S::If { .. } => self.ifStatement(s),
            S::Return { expression, .. } => {
                if let Some(e) = expression {
                    self.expression(e);
                }
            }
            S::TryCatch { body, catches, .. } => {
                self.statement(body);
                for c in catches.iter_mut() {
                    self.visitType(&c.guard);
                    if let Some(v) = &mut c.exception {
                        self.variable(v);
                    }
                    if let Some(v) = &mut c.stackTrace {
                        self.variable(v);
                    }
                    self.statement(&mut c.body);
                }
            }
            S::TryFinally { body, finalizer, .. } => {
                self.statement(body);
                self.statement(finalizer);
            }
            S::Yield { expression, .. } => self.expression(expression),
            S::VariableStatement { declaration, .. } => self.variable(&mut declaration.variable),
            S::FunctionDeclaration { variable, id, function, .. } => {
                *id = self.allocateLocalFunctionId();
                self.variable(variable);
                self.function(function);
            }
            S::IfCase { expression, patternGuard, then, otherwise, .. } => {
                self.expression(expression);
                self.patternGuard(patternGuard);
                self.statement(then);
                if let Some(o) = otherwise {
                    self.statement(o);
                }
            }
            S::PatternVariableDeclaration { pattern, initializer, .. } => {
                self.pattern(pattern);
                self.expression(initializer);
            }
            S::PatternSwitch { expression, cases, .. } => {
                self.expression(expression);
                for c in cases.iter_mut() {
                    for g in c.patternGuards.iter_mut() {
                        self.patternGuard(g);
                    }
                    self.statement(&mut c.body);
                }
            }
        }
    }

    /// Pass 1's `visitIfStatement`.
    fn ifStatement(&mut self, s: &mut Statement) {
        let Statement::If { condition, .. } = s else { unreachable!() };
        self.expression(condition);
        if !isExtendedBoolLiteral(condition) {
            if let Statement::If { then, otherwise, .. } = s {
                self.statement(then);
                if let Some(o) = otherwise {
                    self.statement(o);
                }
            }
            return;
        }
        let Statement::If { condition, then, otherwise, .. } = std::mem::replace(s, Statement::Empty) else {
            unreachable!()
        };
        let conditionValue = extendedBoolLiteralValue(&condition);
        let body: Option<Statement> = if conditionValue {
            let mut then = *then;
            self.statement(&mut then);
            Some(then)
        } else {
            otherwise.map(|o| {
                let mut o = *o;
                self.statement(&mut o);
                o
            })
        };
        *s = match *condition {
            Expression::BlockExpression { body: mut statements, .. } => {
                if let Some(b) = body {
                    statements.push(b);
                }
                Statement::Block { fileOffset: noOffset, fileEndOffset: noOffset, statements, scope: None }
            }
            _ => body.unwrap_or(Statement::Empty),
        };
    }

    /// Pass 1 on a constructor's initializers (`visitFieldInitializer` may
    /// remove one).
    fn initializers(&mut self, list: &mut Vec<Initializer>) {
        let old = std::mem::take(list);
        for mut init in old {
            if let Some(kept) = self.initializer(&mut init) {
                list.push(kept);
            }
        }
    }

    fn initializer(&mut self, init: &mut Initializer) -> Option<Initializer> {
        match init {
            Initializer::Invalid { .. } => {}
            Initializer::Field { fileOffset, fieldReference, value, .. } => {
                self.expression(value);
                if self.isUnreachable(*fileOffset, KeyedNodeKind::FieldInitializer) {
                    let value = std::mem::replace(&mut **value, placeholder());
                    return Some(self.makeUnreachableInitializer(vec![value]));
                }
                let field = self.identity(*fieldReference);
                if !self.retainField(field) {
                    if self.sideEffects.mayHaveSideEffects(value) {
                        let t = self.liveField(field).r#type.clone();
                        self.visitType(&t);
                        let value = std::mem::replace(&mut **value, placeholder());
                        let variable = self.syntheticVariable(t, value);
                        return Some(Initializer::Local { fileOffset: noOffset, variable: Box::new(variable) });
                    }
                    return None;
                }
            }
            Initializer::Super { fileOffset, arguments, .. } | Initializer::Redirecting { fileOffset, arguments, .. } => {
                let offset = *fileOffset;
                self.arguments(arguments);
                let kind = if matches!(init, Initializer::Super { .. }) {
                    KeyedNodeKind::SuperInitializer
                } else {
                    KeyedNodeKind::RedirectingInitializer
                };
                let (Initializer::Super { arguments, .. } | Initializer::Redirecting { arguments, .. }) = init else {
                    unreachable!()
                };
                if self.isUnreachable(offset, kind) {
                    let arguments = std::mem::replace(
                        arguments,
                        Arguments { types: vec![], positional: vec![], named: vec![] },
                    );
                    return Some(self.makeUnreachableInitializer(flattenArguments(arguments, None)));
                }
            }
            Initializer::Local { variable, .. } => self.variable(variable),
            Initializer::Assert { statement, .. } => self.statement(statement),
        }
        Some(std::mem::replace(init, Initializer::Invalid { fileOffset: noOffset, message: 0, flags: 0 }))
    }

    // ---------------------------------------------------------------------
    // Pass 2.

    fn isLibraryUsed(&self, library: CnId) -> bool {
        self.usedLibraries.contains(&library)
    }

    fn libraryDependencies(&self, library: CnId) -> Vec<CnId> {
        match self.libraryPlaces.get(&library) {
            Some(&li) => self.component.libraries[li].dependencies.iter().map(|d| d.targetLibrary).collect(),
            None => vec![],
        }
    }

    /// `getRemovedLibraryDeps`.
    fn getRemovedLibraryDeps(&mut self, library: CnId) -> OrderedSet {
        if let Some(deps) = self.removedLibraryDeps.get(&library) {
            return deps.clone();
        }
        self.calculateRemovedLibraryDeps(library);
        self.removedLibraryDeps[&library].clone()
    }

    /// `calculateRemovedLibraryDeps`.
    fn calculateRemovedLibraryDeps(&mut self, node: CnId) {
        let mut worklist = vec![node];
        let mut deadPredecessors = OrderedMap::default();
        deadPredecessors.insert(node, OrderedSet::default());
        let mut liveSuccessors = OrderedMap::default();
        while let Some(lib) = worklist.pop() {
            liveSuccessors.insert(lib, OrderedSet::default());
            for target in self.libraryDependencies(lib) {
                if self.isLibraryUsed(target) {
                    liveSuccessors.values.get_mut(&lib).unwrap().add(target);
                } else if let Some(targetDeps) = self.removedLibraryDeps.get(&target) {
                    let targetDeps = targetDeps.clone();
                    liveSuccessors.values.get_mut(&lib).unwrap().addAll(&targetDeps);
                } else {
                    if !deadPredecessors.values.contains_key(&target) {
                        deadPredecessors.insert(target, OrderedSet::default());
                        worklist.push(target);
                    }
                    let libPreds = deadPredecessors.values[&lib].clone();
                    let preds = deadPredecessors.values.get_mut(&target).unwrap();
                    preds.add(lib);
                    preds.addAll(&libPreds);
                }
            }
        }
        for lib in deadPredecessors.keys.clone() {
            let preds = deadPredecessors.values[&lib].clone();
            let successors = liveSuccessors.values[&lib].clone();
            for &pred in &preds.items {
                liveSuccessors.values.get_mut(&pred).unwrap().addAll(&successors);
            }
        }
        for key in liveSuccessors.keys {
            let value = liveSuccessors.values.remove(&key).unwrap();
            self.removedLibraryDeps.insert(key, value);
        }
    }

    fn unbind(&mut self, reference: CnId) {
        let names = &mut self.component.names;
        if let Some(parent) = names.parent(reference) {
            let name = names.name(reference);
            if names.child(parent, name) == Some(reference) {
                names.removeChild(parent, name);
            }
        }
    }

    fn pass2(&mut self) {
        let count = self.component.libraries.len();
        let mut removedLibraries = vec![false; count];
        for li in 0..count {
            let reference = self.component.libraries[li].reference;
            let importUri = self.snap.index.canonicalNameText(reference);
            if !self.isLibraryUsed(reference)
                && !self.results.nativeCodeOracle().isLibraryReferencedFromNativeCode(reference)
                && !importUri.starts_with("dart:")
            {
                removedLibraries[li] = true;
                continue;
            }
            self.additionalDeps.clear();
            // Dependencies, compacted in place as upstream's
            // `transformLibraryDependencyList` does (the removed libraries'
            // dependencies are read while it runs).
            let length = self.component.libraries[li].dependencies.len();
            let mut store = 0;
            // Where each dependency went (None: removed).
            let mut moved: Vec<Option<u32>> = Vec::with_capacity(length);
            for i in 0..length {
                let target = self.component.libraries[li].dependencies[i].targetLibrary;
                if !self.isLibraryUsed(target) {
                    let deps = self.getRemovedLibraryDeps(target);
                    self.additionalDeps.addAll(&deps);
                    moved.push(None);
                } else {
                    let kept = self.component.libraries[li].dependencies[i].clone();
                    self.component.libraries[li].dependencies[store] = kept;
                    moved.push(Some(store as u32));
                    store += 1;
                }
            }
            self.component.libraries[li].dependencies.truncate(store);
            let usedTypedefs = &self.usedTypedefs;
            self.component.libraries[li].typedefs.retain(|t| usedTypedefs.contains(&t.reference));
            let classes = std::mem::take(&mut self.component.libraries[li].classes);
            let mut kept = Vec::with_capacity(classes.len());
            for class in classes {
                if let Some(class) = self.pass2Class(class) {
                    kept.push(class);
                }
            }
            self.component.libraries[li].classes = kept;
            let extensions = std::mem::take(&mut self.component.libraries[li].extensions);
            let mut kept = Vec::with_capacity(extensions.len());
            for mut x in extensions {
                if self.usedExtensions.contains(&x.reference) {
                    x.memberDescriptors = self.shakeDescriptors(std::mem::take(&mut x.memberDescriptors));
                    kept.push(x);
                }
            }
            self.component.libraries[li].extensions = kept;
            let declarations = std::mem::take(&mut self.component.libraries[li].extensionTypeDeclarations);
            let mut kept = Vec::with_capacity(declarations.len());
            for mut x in declarations {
                if self.usedExtensionTypeDeclarations.contains(&x.reference) {
                    x.memberDescriptors = self.shakeDescriptors(std::mem::take(&mut x.memberDescriptors));
                    x.procedures.clear();
                    kept.push(x);
                }
            }
            self.component.libraries[li].extensionTypeDeclarations = kept;
            let procedures = std::mem::take(&mut self.component.libraries[li].procedures);
            let mut kept = Vec::with_capacity(procedures.len());
            for mut p in procedures {
                if self.pass2Procedure(&mut p, false) {
                    kept.push(p);
                }
            }
            self.component.libraries[li].procedures = kept;
            let fields = std::mem::take(&mut self.component.libraries[li].fields);
            let mut kept = Vec::with_capacity(fields.len());
            for mut f in fields {
                if self.pass2Field(&mut f) {
                    kept.push(f);
                }
            }
            self.component.libraries[li].fields = kept;
            // A `LoadLibrary` names its import by its place in the list, which
            // upstream's writer works out from the object it holds; here the
            // place itself is held, so it follows the import once the members
            // the shaker drops are gone.
            if store != length {
                renumberImports(&mut self.component.libraries[li], &moved);
            }
            // `additionalExports`.
            let exports = std::mem::take(&mut self.component.libraries[li].additionalExports);
            let exports: Vec<CnId> = exports.into_iter().filter(|&r| !self.isExportRemoved(r)).collect();
            self.component.libraries[li].additionalExports = exports;
            if !self.additionalDeps.items.is_empty() {
                let existing: Vec<CnId> =
                    self.component.libraries[li].dependencies.iter().map(|d| d.targetLibrary).collect();
                for t in existing {
                    self.additionalDeps.remove(t);
                }
                let additions = std::mem::take(&mut self.additionalDeps.items);
                self.additionalDeps.clear();
                for lib in additions {
                    self.component.libraries[li].dependencies.push(LibraryDependency {
                        fileOffset: noOffset,
                        flags: 0,
                        annotations: vec![],
                        targetLibrary: lib,
                        name: self.emptyString,
                        combinators: vec![],
                    });
                }
            }
        }
        let mut i = 0;
        self.component.libraries.retain(|_| {
            let keep = !removedLibraries[i];
            i += 1;
            keep
        });
        let usedMembers = &self.usedMembers;
        let index = self.snap.index;
        for source in self.component.sources.iter_mut().flatten() {
            source.constantCoverageConstructors.retain(|&r| {
                let member = index.member(r).map(|m| m.reference()).unwrap_or(r);
                usedMembers.contains(&member)
            });
        }
    }

    fn isExportRemoved(&self, reference: CnId) -> bool {
        let index = self.snap.index;
        if index.class(reference).is_some() {
            !self.usedClasses.contains(&reference)
        } else if index.typedef(reference).is_some() {
            !self.usedTypedefs.contains(&reference)
        } else if index.extension(reference).is_some() {
            !self.usedExtensions.contains(&reference)
        } else if index.extensionType(reference).is_some() {
            !self.usedExtensionTypeDeclarations.contains(&reference)
        } else {
            !self.usedMembers.contains(&self.identity(reference))
        }
    }

    /// The member-descriptor loop of `visitExtension` and
    /// `visitExtensionTypeDeclaration`.
    fn shakeDescriptors(&self, descriptors: Vec<ExtensionMemberDescriptor>) -> Vec<ExtensionMemberDescriptor> {
        let mut kept = Vec::with_capacity(descriptors.len());
        for descriptor in descriptors {
            let used = |r: Ref| -> bool {
                match r {
                    Some(r) if self.isMember(r) => self.usedMembers.contains(&self.identity(r)),
                    _ => false,
                }
            };
            let isMemberUsed = used(descriptor.memberReference);
            let isTearOffUsed = used(descriptor.tearOffReference);
            if isMemberUsed || isTearOffUsed {
                if (!isMemberUsed && descriptor.memberReference.is_some())
                    || (!isTearOffUsed && descriptor.tearOffReference.is_some())
                {
                    kept.push(ExtensionMemberDescriptor {
                        name: descriptor.name,
                        kind: descriptor.kind,
                        flags: descriptor.flags & descriptorStatic,
                        memberReference: if isMemberUsed { descriptor.memberReference } else { None },
                        tearOffReference: if isTearOffUsed { descriptor.tearOffReference } else { None },
                    });
                } else {
                    kept.push(descriptor);
                }
            }
        }
        kept
    }

    /// Pass 2's `visitClass`.
    fn pass2Class(&mut self, mut class: Class) -> Option<Class> {
        let reference = class.reference;
        if !self.usedClasses.contains(&reference) {
            self.unbind(reference);
            return None;
        }
        if !self.classesUsedInType.contains(&reference) {
            class.supertype = Some(Supertype {
                nullability: Nullability::nonNullable,
                className: self.snap.typeEnvironment.coreTypes.objectClass,
                typeArguments: vec![],
            });
            class.implementedTypes.clear();
            class.typeParameters.clear();
            class.flags |= classAbstract;
            class.flags &= !classEnum;
            class.flags &= !classEliminatedMixin;
            class.mixedInType = None;
            class.annotations.clear();
        }
        if !self.isClassAllocated(reference) && !self.isClassWithPersistentShape(reference) {
            class.flags |= classAbstract;
            class.flags &= !classEnum;
        }
        let isAbstract = class.flags & classAbstract != 0;
        let constructors = std::mem::take(&mut class.constructors);
        for mut c in constructors {
            if self.pass2Constructor(&mut c) {
                class.constructors.push(c);
            }
        }
        let procedures = std::mem::take(&mut class.procedures);
        for mut p in procedures {
            if self.pass2Procedure(&mut p, isAbstract) {
                class.procedures.push(p);
            }
        }
        let fields = std::mem::take(&mut class.fields);
        for mut f in fields {
            if self.pass2Field(&mut f) {
                class.fields.push(f);
            }
        }
        Some(class)
    }

    fn makeUnreachableBody(&self, function: &mut FunctionNode) {
        if function.body.is_some() {
            function.body = Some(Box::new(Statement::Expression(Box::new(Expression::Throw {
                fileOffset: noOffset,
                flags: 0,
                expression: Box::new(self.stringLiteral(self.unreachableMethodString)),
            }))));
            function.lazyBody = LazyBody::Eager;
        }
    }

    fn removeDefaultValuesOfParameters(function: &mut FunctionNode) {
        for p in function.positionalParameters.iter_mut() {
            p.initializer = None;
        }
        for p in function.namedParameters.iter_mut() {
            p.initializer = None;
        }
    }

    /// Pass 2's `defaultMember` on a procedure; false when it is removed.
    fn pass2Procedure(&mut self, p: &mut Procedure, enclosingClassIsAbstract: bool) -> bool {
        let member = p.reference;
        if !self.usedMembers.contains(&member) {
            self.unbind(member);
            return false;
        }
        if !self.isMemberBodyReachable(member) {
            if p.flags & procStatic == 0 && enclosingClassIsAbstract {
                p.flags |= procAbstract;
                p.function.body = None;
                p.function.lazyBody = LazyBody::Eager;
            } else {
                self.makeUnreachableBody(&mut p.function);
            }
            Self::removeDefaultValuesOfParameters(&mut p.function);
            p.function.asyncMarker = asyncMarkerSync;
            match p.stubKind {
                ProcedureStubKind::MemberSignature
                | ProcedureStubKind::AbstractForwardingStub
                | ProcedureStubKind::ConcreteForwardingStub
                | ProcedureStubKind::AbstractMixinStub
                | ProcedureStubKind::ConcreteMixinStub => {
                    p.stubKind = ProcedureStubKind::Regular;
                    p.stubTargetReference = None;
                }
                _ => {}
            }
        }
        true
    }

    fn pass2Field(&mut self, f: &mut Field) -> bool {
        let member = f.fieldReference;
        if !self.usedMembers.contains(&member) {
            self.unbind(f.fieldReference);
            self.unbind(f.getterReference);
            if let Some(setter) = f.setterReference {
                self.unbind(setter);
            }
            return false;
        }
        if !self.isMemberBodyReachable(member) && !(f.flags & fieldFlagLate != 0 && f.flags & fieldFlagFinal != 0) {
            f.initializer = None;
        }
        true
    }

    fn pass2Constructor(&mut self, c: &mut Constructor) -> bool {
        let member = c.reference;
        if !self.usedMembers.contains(&member) {
            self.unbind(member);
            return false;
        }
        if !self.isMemberBodyReachable(member) {
            self.makeUnreachableBody(&mut c.function);
            Self::removeDefaultValuesOfParameters(&mut c.function);
            c.initializers.clear();
        }
        true
    }

    // ---------------------------------------------------------------------
    // The new accessors' canonical names and references.

    /// Gives each new accessor its canonical name, as upstream's writer
    /// binds the members of a changed class (`Class.ensureCanonicalNames`
    /// on a dirty class), and makes its reference point at it.
    fn bindAccessors(&mut self) {
        if self.accessorOrder.is_empty() {
            return;
        }
        let accessors: HashSet<CnId> = self.accessorOrder.iter().copied().collect();
        let mut found: Vec<(CnId, CnId, Name, u8, StrId, u32)> = Vec::new();
        for library in &self.component.libraries {
            for class in &library.classes {
                for p in &class.procedures {
                    if accessors.contains(&p.reference) {
                        found.push((class.reference, p.reference, p.name, p.kind, class.name, p.nodeId));
                    }
                }
            }
        }
        for (class, reference, name, kind, className, nodeId) in found {
            let qualifier: &[u8] = if kind == ProcedureKind::Setter { b"@setters" } else { b"@getters" };
            let qualifierName = self.component.strings.intern(qualifier);
            let mut parent = self.component.names.getChild(class, qualifierName);
            if self.component.strings.get(name.text).first() == Some(&b'_') {
                let library = name.library.expect("a private name without a library");
                let uri = self.component.names.name(library);
                parent = self.component.names.getChild(parent, uri);
            }
            self.component.names.attach(parent, reference).expect("tree shaker: accessor name taken");
            let size = self.component.names.len();
            let bindings = &mut self.component.bindings;
            if bindings.nodes.len() < size {
                bindings.nodes.resize(size, None);
            }
            if bindings.references.len() < size {
                bindings.references.resize(size, 0);
            }
            bindings.nodes[reference as usize] = Some(BoundNode {
                kind: NamedNodeKind::Procedure,
                id: nodeId,
                name: name.text,
                parent: Some((NamedNodeKind::Class, className)),
                cn: reference,
                region: noRegion,
                members: noRegion,
            });
        }
    }
}

/// `_ConstantTreeShaker` with its cache: what `treeShakeConstant` keeps
/// between the tree shaker and step final (upstream's closure over the
/// shaker). [identity] names a field by its node's reference.
#[derive(Debug, Default)]
pub struct ConstantShaker {
    removedInstanceFields: HashSet<CnId>,
    shakenConstants: HashMap<ConstId, ConstId>,
    constantIndex: Option<HashMap<String, ConstId>>,
    /// [identity] of the fields instance constants name, for step final.
    pub identities: HashMap<CnId, CnId>,
}

impl ConstantShaker {
    /// The id of [constant] in the component's table, added when no equal
    /// constant is there (upstream's writer shares equal constants).
    fn internConstant(&mut self, component: &mut Component, constant: Constant) -> ConstId {
        if self.constantIndex.is_none() {
            let mut map = HashMap::with_capacity_and_hasher(component.constants.len(), Default::default());
            for (i, c) in component.constants.iter().enumerate() {
                map.entry(format!("{c:?}")).or_insert(i as ConstId);
            }
            self.constantIndex = Some(map);
        }
        let key = format!("{constant:?}");
        if let Some(&id) = self.constantIndex.as_ref().unwrap().get(&key) {
            return id;
        }
        let id = component.constants.len() as ConstId;
        component.constants.push(constant);
        self.constantIndex.as_mut().unwrap().insert(key, id);
        id
    }

    /// `treeShakeConstant`.
    pub fn treeShakeConstant(&mut self, component: &mut Component, identity: &dyn Fn(CnId) -> CnId, constant: ConstId) -> ConstId {
        if self.removedInstanceFields.is_empty() {
            return constant;
        }
        if let Some(&shaken) = self.shakenConstants.get(&constant) {
            return shaken;
        }
        let shaken = self.shakeConstant(component, identity, constant);
        self.shakenConstants.insert(constant, shaken);
        shaken
    }

    fn shakeList(&mut self, component: &mut Component, identity: &dyn Fn(CnId) -> CnId, entries: &[ConstId]) -> Option<Vec<ConstId>> {
        let mut changed: Option<Vec<ConstId>> = None;
        for (i, &entry) in entries.iter().enumerate() {
            let result = self.treeShakeConstant(component, identity, entry);
            if let Some(list) = &mut changed {
                list[i] = result;
            } else if result != entry {
                let mut list = entries.to_vec();
                list[i] = result;
                changed = Some(list);
            }
        }
        changed
    }

    /// `constant.accept(_ConstantTreeShaker)`.
    fn shakeConstant(&mut self, component: &mut Component, identity: &dyn Fn(CnId) -> CnId, id: ConstId) -> ConstId {
        let constant = component.constants[id as usize].clone();
        match constant {
            Constant::Set { typeArgument, entries } => match self.shakeList(component, identity, &entries) {
                None => id,
                Some(entries) => self.internConstant(component, Constant::Set { typeArgument, entries }),
            },
            Constant::List { typeArgument, entries } => match self.shakeList(component, identity, &entries) {
                None => id,
                Some(entries) => self.internConstant(component, Constant::List { typeArgument, entries }),
            },
            Constant::Map { keyType, valueType, entries } => {
                let mut changed: Option<Vec<(ConstId, ConstId)>> = None;
                for (i, &(k, v)) in entries.iter().enumerate() {
                    let nk = self.shakeConstant(component, identity, k);
                    let nv = self.shakeConstant(component, identity, v);
                    let result = (nk, nv);
                    if let Some(list) = &mut changed {
                        list[i] = result;
                    } else if result != (k, v) {
                        let mut list = entries.clone();
                        list[i] = result;
                        changed = Some(list);
                    }
                }
                match changed {
                    None => id,
                    Some(entries) => self.internConstant(component, Constant::Map { keyType, valueType, entries }),
                }
            }
            Constant::Record { positional, named, recordType } => {
                let newPositional = self.shakeList(component, identity, &positional);
                let mut newNamed: Option<Vec<(StrId, ConstId)>> = None;
                for (i, &(name, value)) in named.iter().enumerate() {
                    let result = self.treeShakeConstant(component, identity, value);
                    if let Some(list) = &mut newNamed {
                        list[i] = (name, result);
                    } else if result != value {
                        let mut list = named.clone();
                        list[i] = (name, result);
                        newNamed = Some(list);
                    }
                }
                if newPositional.is_none() && newNamed.is_none() {
                    return id;
                }
                self.internConstant(component, Constant::Record {
                    positional: newPositional.unwrap_or(positional),
                    named: newNamed.unwrap_or(named),
                    recordType,
                })
            }
            Constant::Instance { classReference, typeArguments, fieldValues } => {
                let mut newValues = Vec::with_capacity(fieldValues.len());
                let mut changed = false;
                for &(fieldRef, value) in &fieldValues {
                    if self.removedInstanceFields.contains(&identity(fieldRef)) {
                        changed = true;
                        continue;
                    }
                    let newValue = self.treeShakeConstant(component, identity, value);
                    newValues.push((fieldRef, newValue));
                    if newValue != value {
                        changed = true;
                    }
                }
                if !changed {
                    return id;
                }
                self.internConstant(component, Constant::Instance { classReference, typeArguments, fieldValues: newValues })
            }
            Constant::Unevaluated { .. } => panic!("UnevaluatedConstant is not supported (should be constant evaluated)."),
            Constant::TypedefTearOff { .. } => {
                panic!("TypedefTearOffConstant is not supported (should be constant evaluated).")
            }
            _ => id,
        }
    }
}

/// `TreeShaker.identity`: a member by its node's reference (an accessor the
/// shaker made is its own).
fn identityOf(snap: &Snapshot, accessorPlaces: &HashMap<CnId, MemberLoc>, reference: CnId) -> CnId {
    if accessorPlaces.contains_key(&reference) {
        return reference;
    }
    match snap.index.member(reference) {
        Some(m) => m.reference(),
        None => reference,
    }
}

/// Points every `LoadLibrary` and `CheckLibraryIsLoaded` in [library] at
/// its import's new place in the library's dependency list ([moved]: old
/// place -> new place, None for an import the shaker removed). Code the
/// shaker keeps only loads libraries it keeps, so an import that was
/// removed is a broken invariant: the stage panics, which declines it.
fn renumberImports(library: &mut Library, moved: &[Option<u32>]) {
    use kernel::visitor_mut::{self, NodeMut};
    let mut renumber = |n: &mut NodeMut<'_>| {
        if let NodeMut::Expression(Expression::LoadLibrary { import, .. } | Expression::CheckLibraryIsLoaded { import, .. }) = n {
            match moved.get(*import as usize).copied().flatten() {
                Some(place) => *import = place,
                None => panic!("tree shaker: a kept LoadLibrary names import {} that was removed", import),
            }
        }
    };
    let mut roots = Vec::new();
    super::keys::libraryRootsMut(&mut roots, library);
    for mut root in roots {
        renumber(&mut root);
        visitor_mut::visitDescendants(root, &mut renumber);
    }
}
