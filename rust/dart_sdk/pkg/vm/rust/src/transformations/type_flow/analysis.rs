// Port of lib/transformations/type_flow/analysis.dart: `GenericInterfacesInfoImpl`,
// the `EntryPointsListener` interface, and the analysis itself (below).
use std::cell::RefCell;
use kernel::fx::HashMap;

use kernel::ast::*;
use kernel::class_hierarchy::computeNullabilityFromBound;

use super::Env;
use super::calls::Selector;
use super::types::{Closure, MemberId, RecordShape, Type};

/// `EntryPointsListener`.
pub trait EntryPointsListener {
    fn addRawCall(&self, selector: Selector);
    fn addFieldUsedInConstant(&self, field: &MemberId, instance: &Type, value: &Type);
    /// Returns the class's `ConcreteType`.
    fn addAllocatedClass(&self, c: CnId) -> Type;
    fn addAllocatedRecord(&self, shape: &RecordShape) -> Type;
    fn getRecordPositionalField(&self, shape: &RecordShape, pos: usize) -> MemberId;
    fn getRecordNamedField(&self, shape: &RecordShape, name: &str) -> MemberId;
    fn recordMemberCalledViaThis(&self, target: &MemberId);
    fn recordTearOff(&self, target: CnId);
    fn getClosureCallMethod(&self, closure: &Closure) -> MemberId;
}

/// `GenericInterfacesInfoImpl` (the part the summary collector uses).
pub struct GenericInterfacesInfoImpl<'a> {
    env: &'a Env<'a>,
    supertypeOffsetsCache: RefCell<HashMap<(CnId, CnId), usize>>,
}

/// `findOverlap`: the smallest `i` such that `list.skip(i)` is a prefix of
/// [sublist].
fn findOverlap(list: &[DartType], sublist: &[DartType]) -> usize {
    for i in 0..list.len() {
        let rest = &list[i..];
        if rest.len() <= sublist.len() && rest.iter().zip(sublist.iter()).all(|(a, b)| a == b) {
            return i;
        }
    }
    list.len()
}

impl<'a> GenericInterfacesInfoImpl<'a> {
    pub fn new(env: &'a Env<'a>) -> Self {
        GenericInterfacesInfoImpl { env, supertypeOffsetsCache: RefCell::new(HashMap::default()) }
    }

    /// `flattenedTypeArgumentsFor` (upstream never fills its cache of
    /// these, so neither does the port).
    pub fn flattenedTypeArgumentsFor(&self, klass: CnId) -> Vec<DartType> {
        let index = self.env.index;
        let class = index.class(klass).expect("class");
        let mut flattened: Vec<DartType> = class
            .typeParameters
            .iter()
            .map(|p| DartType::TypeParameter { declaredNullability: computeNullabilityFromBound(p, index), parameter: p.id })
            .collect();
        for intf in self.env.hierarchy.genericSupertypesOf(klass) {
            let offset = findOverlap(&flattened, &intf.typeArguments);
            let skip = flattened.len() - offset;
            flattened.extend(intf.typeArguments.iter().skip(skip).cloned());
            self.supertypeOffsetsCache.borrow_mut().insert((klass, intf.className), offset);
        }
        flattened
    }

    /// `genericInterfaceOffsetFor`.
    pub fn genericInterfaceOffsetFor(&self, klass: CnId, iface: CnId) -> usize {
        if klass == iface {
            return 0;
        }
        if let Some(o) = self.supertypeOffsetsCache.borrow().get(&(klass, iface)) {
            return *o;
        }
        self.flattenedTypeArgumentsFor(klass);
        *self.supertypeOffsetsCache.borrow().get(&(klass, iface)).expect("Invalid call to genericInterfaceOffsetFor.")
    }
}

// ---------------------------------------------------------------------------
// The analysis: `TFAConfiguration` (config.dart), `_DependencyTracker`,
// `_Invocation` and its subclasses, `_ReceiverTypeBuilder`,
// `_SelectorApproximation`, `_InvocationsCache`, `_FieldValue`,
// `_SharedVariableImpl`, `_DynamicTargetSet`, `_TFClassImpl`,
// `_ClassHierarchyCache`, `_WorkList` and `TypeFlowAnalysis`, with
// summary.dart's `apply` (here because it drives the call handler).
//
// Upstream's objects point at each other; here they live in arenas in
// [State] and refer to each other by index. Every set upstream iterates is
// insertion-ordered (Dart's default), so the port keeps them in
// [OrderedSet]s: the order invalidations are queued in decides the order
// the work list runs, and with it where results saturate.
// ---------------------------------------------------------------------------

use std::cell::Cell;
use std::collections::BTreeMap;
use kernel::fx::HashSet;
use std::rc::Rc;

use kernel::core_types::Nullability;
use kernel::reference_index::MemberNode;

use super::calls::CallKind;
use super::summary::{CallState, StatementKind, StmtId, Summary, TypeExpr, UnaryOp, BinaryOp, callFlags, handleNullArgument, SharedVariable};
use super::summary_collector::{LocalFunction, SharedVariableBuilder, SummaryCollector, hasReceiverArg, numTypeParams};
use super::types::{
    ConcreteKind, ConcreteType, RuntimeType, TFClass, TypeHierarchy, TypesBuilder, closureConcreteType, concreteType,
    constantBool, constantConcreteType, fromStaticType, nullableAnyType, nullableEmptyType, recordConcreteType, setType, TFConstant,
    boolType,
};

/// `TFAConfiguration` (config.dart), with upstream's defaults.
#[derive(Debug, Clone, Copy)]
pub struct TFAConfiguration {
    pub maxInterfaceInvocationsPerSelector: usize,
    pub largeSummarySize: usize,
    pub maxDirectInvocationsPerSelector: usize,
    pub maxAllocatedTypesInSetSpecialization: usize,
    pub invalidationLimit: usize,
    pub maxCallStackDepth: usize,
}

pub const defaultTFAConfiguration: TFAConfiguration = TFAConfiguration {
    maxInterfaceInvocationsPerSelector: 1000,
    largeSummarySize: 300,
    maxDirectInvocationsPerSelector: 10,
    maxAllocatedTypesInSetSpecialization: 128,
    invalidationLimit: 1000,
    maxCallStackDepth: 500,
};

/// An insertion-ordered set of indices (Dart's `Set`, and `SmallSet`).
/// Small sets (most invocations have a few dependents) are searched in
/// their list; the hash index is built once the set grows past
/// [OrderedSet::smallLimit]. Iteration is always the list, in insertion
/// order.
#[derive(Debug, Clone, Default)]
pub struct OrderedSet {
    items: Vec<usize>,
    index: HashSet<usize>,
}

impl OrderedSet {
    const smallLimit: usize = 16;

    pub fn add(&mut self, item: usize) -> bool {
        if self.items.len() < Self::smallLimit {
            if self.items.contains(&item) {
                return false;
            }
            self.items.push(item);
            return true;
        }
        if self.index.is_empty() {
            self.index.extend(self.items.iter().copied());
        }
        if self.index.insert(item) {
            self.items.push(item);
            true
        } else {
            false
        }
    }
    pub fn contains(&self, item: usize) -> bool {
        if self.index.is_empty() {
            self.items.contains(&item)
        } else {
            self.index.contains(&item)
        }
    }
    pub fn len(&self) -> usize {
        self.items.len()
    }
    pub fn is_empty(&self) -> bool {
        self.items.is_empty()
    }
    pub fn items(&self) -> &[usize] {
        &self.items
    }
}

pub type InvId = usize;

/// A key that hashes a selector and arguments as upstream's `==` compares
/// them (types by value).
#[derive(Debug, Clone)]
struct InvKey {
    selector: Selector,
    values: Vec<Type>,
    names: Vec<String>,
}

impl PartialEq for InvKey {
    fn eq(&self, other: &Self) -> bool {
        selectorEquals(&self.selector, &other.selector) && self.values == other.values && self.names == other.names
    }
}
impl Eq for InvKey {}
impl std::hash::Hash for InvKey {
    fn hash<H: std::hash::Hasher>(&self, state: &mut H) {
        selectorHash(&self.selector).hash(state);
        for v in &self.values {
            v.hashCode().hash(state);
        }
        self.names.hash(state);
    }
}

/// `Selector.==`.
pub fn selectorEquals(a: &Selector, b: &Selector) -> bool {
    match (a, b) {
        (Selector::Direct { member: m1, callKind: k1 }, Selector::Direct { member: m2, callKind: k2 }) => k1 == k2 && m1 == m2,
        (Selector::Interface { member: m1, callKind: k1 }, Selector::Interface { member: m2, callKind: k2 }) => k1 == k2 && m1 == m2,
        (Selector::Virtual { member: m1, callKind: k1 }, Selector::Virtual { member: m2, callKind: k2 }) => k1 == k2 && m1 == m2,
        (Selector::Dynamic { callKind: k1, name: n1 }, Selector::Dynamic { callKind: k2, name: n2 }) => k1 == k2 && n1 == n2,
        (Selector::Function { staticResultType: t1 }, Selector::Function { staticResultType: t2 }) => t1 == t2,
        _ => false,
    }
}

fn memberHash(m: &MemberId) -> u64 {
    match m {
        MemberId::Node(r) => *r as u64,
        MemberId::SyntheticField(n) => n.len() as u64 ^ 0x5151,
        MemberId::RecordField { cls, name } => (*cls as u64) * 7919 + name.len() as u64,
        MemberId::ClosureCall(c) => c.member as u64 ^ c.function.as_ref().map(|f| f.0 as u64).unwrap_or(0),
    }
}

fn selectorHash(s: &Selector) -> u64 {
    match s {
        Selector::Direct { member, callKind } => memberHash(member) * 31 + *callKind as u64,
        Selector::Interface { member, callKind } => memberHash(member) * 37 + *callKind as u64,
        Selector::Virtual { member, callKind } => memberHash(member) * 41 + *callKind as u64,
        Selector::Dynamic { callKind, name } => (name.text as u64) * 43 + *callKind as u64,
        Selector::Function { staticResultType } => staticResultType.hashCode() as u64,
    }
}

/// `_Invocation` (`_DirectInvocation` when [direct], else
/// `_DispatchableInvocation`).
#[derive(Debug)]
struct Invocation<'a> {
    selector: Selector,
    args: Vec<Type>,
    names: Vec<String>,
    direct: bool,
    result: Option<Type>,
    invalidatedResult: Option<Type>,
    invalidationCounter: usize,
    typeChecksNeeded: bool,
    dependents: OrderedSet,
    /// Its place in the pending queue (`LinkedListEntry.list != null`).
    pending: Option<u64>,
    // `_DispatchableInvocation`.
    isPolymorphic: bool,
    callSites: Vec<(Rc<Summary<'a>>, StmtId)>,
    monomorphicTarget: Option<MemberId>,
    /// `_monomorphicDirectInvocation` (Dart 3.14.2): the direct invocation
    /// of the single target, while there was one.
    monomorphicDirect: Option<InvId>,
}

/// `_ReceiverTypeBuilder`.
#[derive(Debug, Default, Clone)]
struct ReceiverTypeBuilder {
    ty: Option<Type>,
    list: Option<Vec<ConcreteType>>,
    nullable: bool,
}

impl ReceiverTypeBuilder {
    fn addConcreteType(&mut self, t: ConcreteType) {
        match &mut self.list {
            None => match self.ty.take() {
                None => self.ty = Some(Type::Concrete(Rc::new(t))),
                Some(Type::Concrete(ct)) => self.list = Some(vec![(*ct).clone(), t]),
                Some(other) => panic!("addConcreteType after addType({other:?})"),
            },
            Some(list) => list.push(t),
        }
    }
    fn addType(&mut self, t: Type) {
        assert!(self.ty.is_none() && self.list.is_none());
        self.ty = Some(t);
    }
    fn addNull(&mut self) {
        self.nullable = true;
    }
    fn toType(&self) -> Type {
        let t = match (&self.ty, &self.list) {
            (Some(t), _) => t.clone(),
            (None, Some(list)) => setType(list.clone()),
            (None, None) => Type::Empty,
        };
        if self.nullable { t.nullable() } else { t }
    }
}

/// `_SelectorApproximation`.
#[derive(Debug)]
struct SelectorApproximation {
    rawValues: Vec<Type>,
    rawNames: Vec<String>,
    observedFirstCall: bool,
    values: Vec<Option<Type>>,
    count: usize,
    approximation: Option<InvId>,
}

impl SelectorApproximation {
    fn new(raw: (Vec<Type>, Vec<String>)) -> Self {
        let n = raw.0.len();
        SelectorApproximation { rawValues: raw.0, rawNames: raw.1, observedFirstCall: false, values: vec![None; n], count: 0, approximation: None }
    }

    fn observeArgs(&mut self, values: &[Type], names: &[String]) {
        let positionalCount = self.rawValues.len() - self.rawNames.len();
        let argsPositional = values.len() - names.len();
        if !self.observedFirstCall {
            self.observedFirstCall = true;
            for i in 0..argsPositional {
                self.values[i] = Some(values[i].clone());
            }
            let mut observed = 0;
            for i in 0..self.rawNames.len() {
                if observed < names.len() && names[observed] == self.rawNames[i] {
                    self.values[positionalCount + i] = Some(values[argsPositional + observed].clone());
                    observed += 1;
                }
            }
            return;
        }
        let mut variedChanged = false;
        for i in 0..positionalCount {
            if let Some(current) = &self.values[i] {
                let val = if i < argsPositional { Some(&values[i]) } else { None };
                if val != Some(current) {
                    self.values[i] = None;
                    variedChanged = true;
                }
            }
        }
        let mut observed = 0;
        for i in 0..self.rawNames.len() {
            let paramIdx = positionalCount + i;
            let mut val = None;
            if observed < names.len() && names[observed] == self.rawNames[i] {
                val = Some(&values[argsPositional + observed]);
                observed += 1;
            }
            if let Some(current) = &self.values[paramIdx] {
                if val != Some(current) {
                    self.values[paramIdx] = None;
                    variedChanged = true;
                }
            }
        }
        if variedChanged && self.approximation.is_some() {
            self.approximation = None;
        }
    }

    fn approximateArgs(&self) -> (Vec<Type>, Vec<String>) {
        let mut values = self.rawValues.clone();
        for (i, v) in self.values.iter().enumerate() {
            if let Some(c) = v {
                values[i] = c.clone();
            }
        }
        (values, self.rawNames.clone())
    }
}

/// `_FieldValue`.
#[derive(Debug)]
struct FieldValue<'a> {
    field: MemberId,
    staticType: Type,
    typeGuardSummary: Option<Rc<Summary<'a>>>,
    value: Type,
    isInitialized: bool,
    isGetterUsed: bool,
    isSetterUsed: bool,
    dependents: OrderedSet,
}

/// `_SharedVariableImpl`.
#[derive(Debug)]
struct SharedVariableImpl {
    name: Rc<str>,
    value: Type,
    dependents: OrderedSet,
}

/// `_DynamicTargetSet`.
#[derive(Debug)]
struct DynamicTargetSet {
    callKind: CallKind,
    name: Name,
    targets: Vec<MemberId>,
    isObjectMember: bool,
    dependents: OrderedSet,
}

/// The analysis's half of `_TFClassImpl` (the [TFClass] is the other).
#[derive(Debug)]
struct ClassImpl {
    tf: Rc<TFClass>,
    superclass: Option<usize>,
    /// `supertypes`, in upstream's insertion order (this class last).
    supertypes: Vec<usize>,
    allocatedSubtypes: OrderedSet,
    dynamicallyExtendableSubtypes: OrderedSet,
    dispatchSetters: Option<Rc<HashMap<Name, MemberId>>>,
    dispatchNonSetters: Option<Rc<HashMap<Name, MemberId>>>,
    dependents: OrderedSet,
    hasNonTrivialNoSuchMethod: Option<bool>,
    isDynamicallyExtendable: bool,
    specializedConeType: Option<Type>,
}

/// Everything the analysis changes as it runs.
#[derive(Default)]
struct State<'a> {
    classes: HashMap<CnId, usize>,
    /// By class id - 1.
    impls: Vec<ClassImpl>,
    recordClasses: HashMap<RecordShape, usize>,
    allocatedClasses: HashSet<CnId>,
    allocatedTFClasses: OrderedSet,
    sealed: bool,
    dynamicTargets: Vec<DynamicTargetSet>,
    dynamicTargetIndex: HashMap<(u8, Name), usize>,
    invocations: Vec<Invocation<'a>>,
    invocationIndex: HashMap<InvKey, InvId>,
    interfaceApproximations: HashMap<InvKey, SelectorApproximation>,
    directApproximations: HashMap<InvKey, SelectorApproximation>,
    pending: BTreeMap<u64, InvId>,
    pendingSeq: u64,
    processing: HashSet<InvId>,
    callStack: Vec<InvId>,
    summaries: HashMap<MemberKey, Rc<Summary<'a>>>,
    summaryOrder: Vec<MemberId>,
    fieldValues: HashMap<MemberKey, FieldValue<'a>>,
    sharedVariables: Vec<SharedVariableImpl>,
    sharedByVariable: HashMap<VarId, usize>,
    sharedByThis: HashMap<CnId, usize>,
    closureByCallMethod: HashMap<MemberKey, Closure>,
    callMethodByClosure: HashMap<(CnId, Option<usize>), MemberId>,
    tearOffTaken: HashSet<MemberKey>,
    methodsAndSettersCalledDynamically: HashSet<MemberKey>,
    gettersCalledDynamically: HashSet<MemberKey>,
    calledViaInterfaceSelector: HashSet<MemberKey>,
    calledViaThis: HashSet<MemberKey>,
    localFunctions: HashMap<usize, LocalFunction<'a>>,
    dynamicallyOverridden: HashSet<CnId>,
}

/// A [MemberId] as a hash key.
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub enum MemberKey {
    Node(CnId),
    Synthetic(String),
    RecordField(i64, String),
    ClosureCall(CnId, Option<usize>),
}

impl MemberKey {
    pub fn of(m: &MemberId) -> Self {
        match m {
            MemberId::Node(r) => MemberKey::Node(*r),
            MemberId::SyntheticField(n) => MemberKey::Synthetic(n.clone()),
            MemberId::RecordField { cls, name } => MemberKey::RecordField(*cls, name.clone()),
            MemberId::ClosureCall(c) => MemberKey::ClosureCall(c.member, c.function.as_ref().map(|f| f.0)),
        }
    }
}

/// What kind of member a [MemberId] is, as the analysis asks.
#[derive(Clone, Copy)]
enum MemberInfo<'a> {
    Node(MemberNode<'a>),
    /// A closure's `call` method (`Closure.createCallMethod`), with the
    /// function it calls.
    CallMethod(&'a FunctionNode),
    /// A record field (`Field.immutable`).
    RecordField,
}

/// `TypeFlowAnalysis`.
pub struct TypeFlowAnalysis<'a> {
    pub env: &'a Env<'a>,
    /// `true`, `false` and `bool` as types, made on first use (every
    /// statement applied asks for them).
    bools: std::cell::OnceCell<(Type, Type, Type)>,
    /// `int` as a non-nullable raw type, for `_observeReceiverType`.
    intNonNullable: std::cell::OnceCell<Type>,
    /// The first static tear-off constant of each member in the table.
    staticTearOffs: std::cell::OnceCell<HashMap<CnId, ConstId>>,
    pub config: TFAConfiguration,
    gii: &'a GenericInterfacesInfoImpl<'a>,
    st: RefCell<State<'a>>,
    collector: RefCell<Option<SummaryCollector<'a>>>,
    objectNoSuchMethod: CnId,
    /// Set while a summary is being created (`createSummary` may not
    /// recurse).
    creating: Cell<bool>,
    textIdCache: RefCell<HashMap<Box<[u8]>, StrId>>,
    tables: RefCell<Option<SideTables<'a>>>,
}

/// The collector's side tables of every summary, merged (a later summary's
/// entry replaces an earlier one, as in upstream's single maps).
#[derive(Default)]
struct SideTables<'a> {
    callSites: HashMap<super::summary::NodeId, (Rc<Summary<'a>>, StmtId)>,
    explicitCasts: HashMap<super::summary::NodeId, (Rc<Summary<'a>>, StmtId)>,
    isTests: HashMap<super::summary::NodeId, (Rc<Summary<'a>>, StmtId)>,
    nullTests: HashMap<super::summary::NodeId, (Rc<Summary<'a>>, super::summary::NullTest)>,
}

impl<'a> TypeFlowAnalysis<'a> {
    /// `TypeFlowAnalysis(...)`, before its summary collector exists: call
    /// [init] on the value once it has its final place.
    pub fn new(env: &'a Env<'a>, gii: &'a GenericInterfacesInfoImpl<'a>, config: TFAConfiguration) -> Self {
        let objectNoSuchMethod = env
            .index
            .class(env.coreTypes.objectClass)
            .and_then(|c| c.procedures.iter().find(|p| env.index.string(p.name.text) == "noSuchMethod"))
            .map(|p| p.reference)
            .expect("Object.noSuchMethod");
        TypeFlowAnalysis {
            env,
            config,
            gii,
            st: RefCell::new(State::default()),
            collector: RefCell::new(None),
            bools: std::cell::OnceCell::new(),
            intNonNullable: std::cell::OnceCell::new(),
            staticTearOffs: std::cell::OnceCell::new(),
            objectNoSuchMethod,
            creating: Cell::new(false),
            textIdCache: RefCell::new(HashMap::default()),
            tables: RefCell::new(None),
        }
    }

    /// Makes the summary collector, which calls back into the analysis.
    pub fn init(&'a self) {
        *self.collector.borrow_mut() = Some(SummaryCollector::new(self.env, self, self, self.gii, self));
    }

    // ---- `_ClassHierarchyCache` -------------------------------------------

    fn impl_(&self, index: usize) -> std::cell::Ref<'_, ClassImpl> {
        std::cell::Ref::map(self.st.borrow(), |s| &s.impls[index])
    }

    /// `getTFClass`, as an index into the class arena.
    fn classIndex(&self, c: CnId) -> usize {
        if let Some(&i) = self.st.borrow().classes.get(&c) {
            return i;
        }
        let env = self.env;
        let class = env.index.class(c).expect("class");
        let mut supertypes: Vec<usize> = Vec::new();
        let mut seen: HashSet<usize> = HashSet::default();
        let supers = class.supertype.iter().chain(class.mixedInType.iter()).chain(class.implementedTypes.iter());
        for sup in supers {
            let si = self.classIndex(sup.className);
            let sups = self.impl_(si).supertypes.clone();
            for s in sups {
                if seen.insert(s) {
                    supertypes.push(s);
                }
            }
        }
        let superclass = class.supertype.as_ref().map(|s| self.classIndex(s.className));
        self.createClass(c, superclass, supertypes, None, Some(c))
    }

    fn createClass(&self, c: CnId, superclass: Option<usize>, mut supertypes: Vec<usize>, shape: Option<RecordShape>, key: Option<CnId>) -> usize {
        let mut st = self.st.borrow_mut();
        let index = st.impls.len();
        let id = index as i64 + 1;
        let ids: Vec<i64> = supertypes.iter().map(|&s| s as i64 + 1).collect();
        let tf = Rc::new(TFClass::fromEnv(id, c, ids, shape.clone(), self.env));
        if !supertypes.contains(&index) {
            supertypes.push(index);
        }
        st.impls.push(ClassImpl {
            tf,
            superclass,
            supertypes,
            allocatedSubtypes: OrderedSet::default(),
            dynamicallyExtendableSubtypes: OrderedSet::default(),
            dispatchSetters: None,
            dispatchNonSetters: None,
            dependents: OrderedSet::default(),
            hasNonTrivialNoSuchMethod: None,
            isDynamicallyExtendable: false,
            specializedConeType: None,
        });
        if let Some(k) = key {
            st.classes.insert(k, index);
        }
        if let Some(s) = shape {
            st.recordClasses.insert(s, index);
        }
        index
    }

    /// `getRecordClass`, as an index.
    fn recordClassIndex(&self, shape: &RecordShape) -> usize {
        if let Some(&i) = self.st.borrow().recordClasses.get(shape) {
            return i;
        }
        let c = crate::modular::target::vm::VmTarget::new(self.env.index).getRecordImplementationClass();
        let superclass = self.classIndex(c);
        let supertypes = self.impl_(superclass).supertypes.clone();
        self.createClass(c, Some(superclass), supertypes, Some(shape.clone()), None)
    }

    fn indexOf(&self, cls: &TFClass) -> usize {
        (cls.id - 1) as usize
    }

    /// `_initDispatchTargets`.
    fn dispatchTargets(&self, index: usize, setters: bool) -> Rc<HashMap<Name, MemberId>> {
        {
            let im = self.impl_(index);
            let cached = if setters { &im.dispatchSetters } else { &im.dispatchNonSetters };
            if let Some(t) = cached {
                return t.clone();
            }
        }
        let (superclass, classNode, shape, tfId) = {
            let im = self.impl_(index);
            (im.superclass, im.tf.classNode, im.tf.recordShape.clone(), im.tf.id)
        };
        let mut targets: HashMap<Name, MemberId> = match superclass {
            Some(s) => (*self.dispatchTargets(s, setters)).clone(),
            None => HashMap::default(),
        };
        let env = self.env;
        let class = env.index.class(classNode).expect("class");
        for f in &class.fields {
            if f.flags & kernel::class_hierarchy::FIELD_STATIC == 0 && (!setters || f.setterReference.is_some()) {
                targets.insert(self.canon(f.name), MemberId::Node(f.fieldReference));
            }
        }
        for p in &class.procedures {
            if p.flags & (kernel::class_hierarchy::PROCEDURE_STATIC | kernel::class_hierarchy::PROCEDURE_ABSTRACT) == 0
                && (p.kind == ProcedureKind::Setter) == setters
            {
                targets.insert(self.canon(p.name), MemberId::Node(p.reference));
            }
        }
        if let (Some(shape), false) = (&shape, setters) {
            for i in 0..shape.numFields() {
                let fieldName = shape.fieldName(i);
                let name = self.nameOf(&fieldName);
                match targets.get(&name) {
                    None => {
                        targets.insert(name, MemberId::RecordField { cls: tfId, name: fieldName });
                    }
                    Some(MemberId::Node(r)) if !matches!(env.index.member(*r), Some(MemberNode::Field(_))) => {
                        panic!("Invalid record class: {fieldName} should be a field.")
                    }
                    Some(_) => {}
                }
            }
        }
        let targets = Rc::new(targets);
        let mut st = self.st.borrow_mut();
        let im = &mut st.impls[index];
        if setters {
            im.dispatchSetters = Some(targets.clone());
        } else {
            im.dispatchNonSetters = Some(targets.clone());
        }
        targets
    }

    /// A public `Name` with [text], as the component's string pool has it
    /// (record field names and `call`; a name the pool lacks cannot be any
    /// member's).
    fn nameOf(&self, text: &str) -> Name {
        if let Some(&id) = self.textIds().get(text.as_bytes()) {
            return Name { text: id, library: None };
        }
        // A text no member of the component has (a record field name the
        // program never writes out): an id of its own past the pool's.
        let mut ids = self.textIdCache.borrow_mut();
        let next = (self.env.index.component.strings.len() + ids.len()) as StrId;
        let id = *ids.entry(text.as_bytes().into()).or_insert(next);
        Name { text: id, library: None }
    }

    /// The first id of each text in the string pool: names compare by text
    /// upstream, and the pool may hold a text more than once.
    fn textIds(&self) -> std::cell::Ref<'_, HashMap<Box<[u8]>, StrId>> {
        if self.textIdCache.borrow().is_empty() {
            let mut map = HashMap::default();
            for (i, s) in self.env.index.component.strings.strings.iter().enumerate() {
                map.entry(s.clone()).or_insert(i as StrId);
            }
            *self.textIdCache.borrow_mut() = map;
        }
        self.textIdCache.borrow()
    }

    /// [name] with the first id of its text.
    fn canon(&self, name: Name) -> Name {
        let text = self.env.index.component.strings.get(name.text);
        Name { text: *self.textIds().get(text).unwrap_or(&name.text), library: name.library }
    }

    /// `Selector.name`.
    fn selectorName(&self, selector: &Selector) -> Name {
        match selector {
            Selector::Dynamic { name, .. } => self.canon(*name),
            Selector::Function { .. } => self.nameOf("call"),
            _ => match selector.member().unwrap() {
                MemberId::Node(r) => self.canon(self.env.index.member(*r).expect("member").name()),
                MemberId::ClosureCall(_) => self.nameOf("call"),
                MemberId::RecordField { name, .. } | MemberId::SyntheticField(name) => self.nameOf(name),
            },
        }
    }

    fn selectorCallKind(selector: &Selector) -> CallKind {
        match selector {
            Selector::Direct { callKind, .. }
            | Selector::Interface { callKind, .. }
            | Selector::Virtual { callKind, .. }
            | Selector::Dynamic { callKind, .. } => *callKind,
            Selector::Function { .. } => CallKind::Method,
        }
    }

    /// `getDispatchTarget`.
    fn getDispatchTarget(&self, index: usize, selector: &Selector) -> Option<MemberId> {
        let setters = Self::selectorCallKind(selector) == CallKind::PropertySet;
        let name = self.selectorName(selector);
        self.dispatchTargets(index, setters).get(&name).cloned()
    }

    fn currentInvocation(&self) -> InvId {
        *self.st.borrow().callStack.last().expect("currentInvocation")
    }

    /// `addAllocatedClass` of the hierarchy cache.
    fn addAllocatedClassIndex(&self, index: usize) -> Type {
        let (added, classNode) = {
            let mut st = self.st.borrow_mut();
            assert!(!st.sealed);
            let classNode = st.impls[index].tf.classNode;
            (st.allocatedTFClasses.add(index), classNode)
        };
        if added {
            self.st.borrow_mut().allocatedClasses.insert(classNode);
            self.addAllocatedSubtype(index, index);
            self.invalidateClassDependents(index);
            let supertypes = self.impl_(index).supertypes.clone();
            // `cls.supertypes` holds the class itself (last), so its
            // dependents are invalidated a second time, as upstream does.
            for s in supertypes {
                self.addAllocatedSubtype(s, index);
                self.invalidateClassDependents(s);
            }
            let n = self.st.borrow().dynamicTargets.len();
            for t in 0..n {
                self.addDynamicTarget(index, t);
            }
        }
        concreteType(&self.impl_(index).tf)
    }

    fn addAllocatedSubtype(&self, cls: usize, sub: usize) {
        let mut st = self.st.borrow_mut();
        st.impls[cls].allocatedSubtypes.add(sub);
        st.impls[cls].specializedConeType = None;
    }

    fn invalidateClassDependents(&self, cls: usize) {
        let deps = self.st.borrow().impls[cls].dependents.items().to_vec();
        for d in deps {
            self.invalidateInvocation(d);
        }
    }

    /// `addDynamicallyExtendableClass` of the hierarchy cache.
    fn addDynamicallyExtendableClassIndex(&self, index: usize) {
        let supertypes = {
            let mut st = self.st.borrow_mut();
            st.impls[index].isDynamicallyExtendable = true;
            st.impls[index].supertypes.clone()
        };
        for s in supertypes {
            let mut st = self.st.borrow_mut();
            st.impls[s].tf.dynamicallyExtendableSubtypes.set(true);
            st.impls[s].dynamicallyExtendableSubtypes.add(index);
        }
    }

    /// `_hasWideCone`.
    fn hasWideCone(&self, index: usize) -> bool {
        let im = self.impl_(index);
        im.allocatedSubtypes.len() > self.config.maxAllocatedTypesInSetSpecialization || im.tf.hasDynamicallyExtendableSubtypes()
    }

    /// `specializedConeType` (`_calculateConeTypeSpecialization`).
    fn specializedConeType(&self, index: usize) -> Type {
        if let Some(t) = &self.impl_(index).specializedConeType {
            return t.clone();
        }
        let subs = self.impl_(index).allocatedSubtypes.items().to_vec();
        let t = match subs.len() {
            0 => Type::Empty,
            1 => concreteType(&self.impl_(subs[0]).tf),
            _ => {
                let mut types: Vec<ConcreteType> = subs.iter().map(|&s| super::types::rawConcreteType(&self.impl_(s).tf)).collect();
                types.sort_by_key(|t| t.cls.id);
                setType(types)
            }
        };
        self.st.borrow_mut().impls[index].specializedConeType = Some(t.clone());
        t
    }

    /// `hasNonTrivialNoSuchMethod`.
    fn hasNonTrivialNoSuchMethod(&self, index: usize) -> bool {
        if let Some(v) = self.impl_(index).hasNonTrivialNoSuchMethod {
            return v;
        }
        let nsm = self.nameOf("noSuchMethod");
        let target = self.dispatchTargets(index, false).get(&nsm).cloned();
        let v = target != Some(MemberId::Node(self.objectNoSuchMethod));
        self.st.borrow_mut().impls[index].hasNonTrivialNoSuchMethod = Some(v);
        v
    }

    /// `getDynamicTargetSet`.
    fn getDynamicTargetSet(&self, callKind: CallKind, name: Name) -> usize {
        if let Some(&i) = self.st.borrow().dynamicTargetIndex.get(&(callKind as u8, name)) {
            return i;
        }
        let selector = Selector::Dynamic { callKind, name };
        let objectIndex = self.classIndex(self.env.coreTypes.objectClass);
        let isObjectMember = self.getDispatchTarget(objectIndex, &selector).is_some();
        let index = {
            let mut st = self.st.borrow_mut();
            st.dynamicTargets.push(DynamicTargetSet { callKind, name, targets: vec![], isObjectMember, dependents: OrderedSet::default() });
            let i = st.dynamicTargets.len() - 1;
            st.dynamicTargetIndex.insert((callKind as u8, name), i);
            i
        };
        let allocated = self.st.borrow().allocatedTFClasses.items().to_vec();
        for cls in allocated {
            self.addDynamicTarget(cls, index);
        }
        index
    }

    /// `_addDynamicTarget`.
    fn addDynamicTarget(&self, cls: usize, set: usize) {
        let selector = {
            let st = self.st.borrow();
            assert!(!st.sealed);
            Selector::Dynamic { callKind: st.dynamicTargets[set].callKind, name: st.dynamicTargets[set].name }
        };
        if let Some(member) = self.getDispatchTarget(cls, &selector) {
            let added = {
                let mut st = self.st.borrow_mut();
                let t = &mut st.dynamicTargets[set];
                if t.targets.contains(&member) {
                    false
                } else {
                    t.targets.push(member);
                    true
                }
            };
            if added {
                let deps = self.st.borrow().dynamicTargets[set].dependents.items().to_vec();
                for d in deps {
                    self.invalidateInvocation(d);
                }
            }
        }
    }

    /// `isSubtype` of `TypeHierarchy`.
    fn isSubtypeClass(&self, sub: CnId, sup: CnId) -> bool {
        if sub == sup {
            return true;
        }
        let a = self.classIndex(sub);
        let b = self.classIndex(sup);
        let ta = self.impl_(a).tf.clone();
        let tb = self.impl_(b).tf.clone();
        ta.isSubtypeOf(&tb)
    }
}

impl<'a> TypesBuilder for TypeFlowAnalysis<'a> {
    fn getTFClass(&self, classNode: CnId) -> Rc<TFClass> {
        let i = self.classIndex(classNode);
        self.impl_(i).tf.clone()
    }
    fn getRecordClass(&self, shape: &RecordShape) -> Rc<TFClass> {
        let i = self.recordClassIndex(shape);
        self.impl_(i).tf.clone()
    }
}

impl<'a> TypeHierarchy for TypeFlowAnalysis<'a> {
    /// `specializeTypeCone`.
    fn specializeTypeCone(&self, base: &Rc<TFClass>, allowWideCone: bool) -> Type {
        if base.classNode == self.env.coreTypes.objectClass && base.recordShape.is_none() {
            return Type::AnyInstance;
        }
        let index = self.indexOf(base);
        if allowWideCone && self.hasWideCone(index) {
            return Type::WideCone(base.clone());
        }
        if !self.st.borrow().sealed {
            let current = self.currentInvocation();
            self.st.borrow_mut().impls[index].dependents.add(current);
        }
        self.specializedConeType(index)
    }

    /// `hasAllocatedSubtypes`.
    fn hasAllocatedSubtypes(&self, cls: &Rc<TFClass>) -> bool {
        let index = self.indexOf(cls);
        if !self.impl_(index).allocatedSubtypes.is_empty() {
            return true;
        }
        if !self.st.borrow().sealed {
            let current = self.currentInvocation();
            self.st.borrow_mut().impls[index].dependents.add(current);
        }
        false
    }
}

// ---- Members ---------------------------------------------------------------

impl<'a> TypeFlowAnalysis<'a> {
    fn memberInfo(&self, m: &MemberId) -> MemberInfo<'a> {
        match m {
            MemberId::Node(r) => MemberInfo::Node(self.env.index.member(*r).expect("member")),
            MemberId::ClosureCall(c) => MemberInfo::CallMethod(self.closureFunction(c)),
            MemberId::RecordField { .. } | MemberId::SyntheticField(_) => MemberInfo::RecordField,
        }
    }

    /// The function a closure's call method calls: its local function, or
    /// the torn-off member's.
    fn closureFunction(&self, c: &Closure) -> &'a FunctionNode {
        match &c.function {
            Some((key, _)) => self.localFunction(c.member, *key).function,
            None => self.env.index.member(c.member).and_then(|m| m.function()).expect("torn-off member function"),
        }
    }

    /// The local function at address [key] in [member].
    fn localFunction(&self, member: CnId, key: usize) -> LocalFunction<'a> {
        if let Some(f) = self.st.borrow().localFunctions.get(&key) {
            return *f;
        }
        let m = self.env.index.member(member).expect("member");
        // One walk of the member finds all its local functions.
        let mut found: Vec<(usize, LocalFunction<'a>)> = Vec::new();
        let mut roots: Vec<kernel::visitor::Node<'a>> = Vec::new();
        match m {
            MemberNode::Field(f) => {
                if let Some(i) = &f.initializer {
                    roots.push(kernel::visitor::Node::Expression(i));
                }
            }
            MemberNode::Procedure(p) => roots.push(kernel::visitor::Node::FunctionNode(&p.function)),
            MemberNode::Constructor(c) => {
                for i in &c.initializers {
                    roots.push(kernel::visitor::Node::Initializer(i));
                }
                roots.push(kernel::visitor::Node::FunctionNode(&c.function));
            }
        }
        for r in roots {
            // The root itself too: a field's initializer can be the closure.
            let mut visit = |n: kernel::visitor::Node<'a>| match n {
                kernel::visitor::Node::Expression(Expression::FunctionExpression { function, fileOffset, .. }) => {
                    found.push(((&**function) as *const FunctionNode as usize, LocalFunction { function, fileOffset: *fileOffset, variable: None }));
                }
                kernel::visitor::Node::Statement(kernel::ast::Statement::FunctionDeclaration { variable, function, fileOffset, .. }) => {
                    found.push(((&**function) as *const FunctionNode as usize, LocalFunction { function, fileOffset: *fileOffset, variable: Some(variable) }));
                }
                _ => {}
            };
            visit(r);
            kernel::visitor::visitDescendants(r, &mut visit);
        }
        let mut st = self.st.borrow_mut();
        for (k, f) in &found {
            st.localFunctions.entry(*k).or_insert(*f);
        }
        let f = st.localFunctions.get(&key).copied();
        drop(st);
        f.unwrap_or_else(|| {
            panic!("local function of a closure: no function at {key:#x} in {}", MemberId::Node(member).toText(self.env))
        })
    }

    fn isField(&self, m: &MemberId) -> bool {
        matches!(self.memberInfo(m), MemberInfo::Node(MemberNode::Field(_)) | MemberInfo::RecordField)
    }

    fn isStaticField(&self, m: &MemberId) -> bool {
        match self.memberInfo(m) {
            MemberInfo::Node(MemberNode::Field(f)) => f.flags & kernel::class_hierarchy::FIELD_STATIC != 0,
            _ => false,
        }
    }

    /// `hasReceiverArg` (utils.dart).
    fn hasReceiver(&self, m: &MemberId) -> bool {
        match self.memberInfo(m) {
            MemberInfo::Node(n) => hasReceiverArg(n, self.env),
            MemberInfo::CallMethod(_) | MemberInfo::RecordField => true,
        }
    }

    fn numTypeParameters(&self, m: &MemberId) -> usize {
        match self.memberInfo(m) {
            MemberInfo::Node(n) => numTypeParams(n),
            _ => 0,
        }
    }

    /// `Selector.memberAgreesToCallKind`.
    fn memberAgreesToCallKind(&self, callKind: CallKind, m: &MemberId) -> bool {
        let info = self.memberInfo(m);
        let (isField, isGetter, isSetter, isProcedure, isConstructor) = match info {
            MemberInfo::Node(MemberNode::Field(_)) | MemberInfo::RecordField => (true, false, false, false, false),
            MemberInfo::Node(MemberNode::Procedure(p)) => (false, p.kind == ProcedureKind::Getter, p.kind == ProcedureKind::Setter, true, false),
            MemberInfo::Node(MemberNode::Constructor(_)) => (false, false, false, false, true),
            MemberInfo::CallMethod(_) => (false, false, false, true, false),
        };
        match callKind {
            CallKind::Method => (isProcedure && !isGetter && !isSetter) || isConstructor,
            CallKind::PropertyGet => isField || (isProcedure && isGetter),
            CallKind::PropertySet => isField || (isProcedure && isSetter),
            CallKind::FieldInitializer | CallKind::SetFieldInConstructor => isField,
        }
    }

    /// `_Invocation.areArgumentsValidFor`.
    fn areArgumentsValidFor(&self, inv: InvId, member: &MemberId) -> bool {
        let (callKind, positionalCount, names) = {
            let st = self.st.borrow();
            let i = &st.invocations[inv];
            (Self::selectorCallKind(&i.selector), i.args.len() - i.names.len(), i.names.clone())
        };
        let function = match self.memberInfo(member) {
            MemberInfo::Node(MemberNode::Field(_)) | MemberInfo::RecordField => return true,
            MemberInfo::Node(MemberNode::Procedure(p)) if p.kind == ProcedureKind::Getter || p.kind == ProcedureKind::Setter => return true,
            _ if callKind == CallKind::PropertyGet => return true,
            MemberInfo::Node(n) => n.function().unwrap(),
            MemberInfo::CallMethod(f) => f,
        };
        let firstParamIndex = self.numTypeParameters(member) + if self.hasReceiver(member) { 1 } else { 0 };
        if positionalCount < firstParamIndex + function.requiredParameterCount as usize {
            return false;
        }
        if positionalCount > firstParamIndex + function.positionalParameters.len() {
            return false;
        }
        for name in &names {
            if !function.namedParameters.iter().any(|p| self.env.index.string(p.name) == *name) {
                return false;
            }
        }
        true
    }

    /// `Selector.staticReturnType`.
    fn staticReturnType(&self, selector: &Selector) -> DartType {
        let Some(member) = selector.member() else { return DartType::Dynamic };
        match Self::selectorCallKind(selector) {
            CallKind::Method => match self.memberInfo(member) {
                MemberInfo::Node(MemberNode::Procedure(p)) => p.function.returnType.clone(),
                MemberInfo::CallMethod(f) => f.returnType.clone(),
                _ => DartType::Never { nullability: Nullability::nonNullable },
            },
            CallKind::PropertyGet => match self.memberInfo(member) {
                MemberInfo::Node(n) => kernel::type_environment::getterType(n, self.env.index),
                _ => DartType::Dynamic,
            },
            _ => DartType::Never { nullability: Nullability::nonNullable },
        }
    }

    fn fromStatic(&self, t: &DartType, canBeNull: bool) -> Type {
        fromStaticType(self, self.env, t, canBeNull)
    }
}

// ---- Invocations and the work list ----------------------------------------

impl<'a> TypeFlowAnalysis<'a> {
    /// `_InvocationsCache.getInvocation`.
    fn getInvocation(&self, selector: Selector, values: Vec<Type>, names: Vec<String>) -> InvId {
        let direct = selector.isDirect();
        // Looked up without copying the arguments: most calls find one.
        let key = InvKey { selector, values, names };
        if let Some(&i) = self.st.borrow().invocationIndex.get(&key) {
            return i;
        }
        let InvKey { selector, values, names } = key;
        let selKey = InvKey { selector: selector.clone(), values: vec![], names: vec![] };
        let mut key = InvKey { selector: selector.clone(), values: values.clone(), names: names.clone() };
        if direct {
            let has = self.st.borrow().directApproximations.contains_key(&selKey);
            if has {
                let mut st = self.st.borrow_mut();
                let max = self.config.maxDirectInvocationsPerSelector;
                let sa = st.directApproximations.get_mut(&selKey).unwrap();
                sa.observeArgs(&values, &names);
                if sa.count >= max {
                    if let Some(a) = sa.approximation {
                        return a;
                    }
                    let (v, n) = sa.approximateArgs();
                    key = InvKey { selector: selector.clone(), values: v, names: n };
                    if let Some(&existing) = st.invocationIndex.get(&key) {
                        st.directApproximations.get_mut(&selKey).unwrap().approximation = Some(existing);
                        return existing;
                    }
                    let next = st.invocations.len();
                    st.directApproximations.get_mut(&selKey).unwrap().approximation = Some(next);
                } else {
                    sa.count += 1;
                }
            }
        } else if selector.isInterface() {
            if !self.st.borrow().interfaceApproximations.contains_key(&selKey) {
                let raw = self.rawArguments(&selector);
                self.st.borrow_mut().interfaceApproximations.insert(selKey.clone(), SelectorApproximation::new(raw));
            }
            let mut st = self.st.borrow_mut();
            let max = self.config.maxInterfaceInvocationsPerSelector;
            let sa = st.interfaceApproximations.get_mut(&selKey).unwrap();
            sa.observeArgs(&values, &names);
            if sa.count >= max {
                if let Some(a) = sa.approximation {
                    return a;
                }
                let (v, n) = sa.approximateArgs();
                key = InvKey { selector: selector.clone(), values: v, names: n };
                if let Some(&existing) = st.invocationIndex.get(&key) {
                    st.interfaceApproximations.get_mut(&selKey).unwrap().approximation = Some(existing);
                    return existing;
                }
                let next = st.invocations.len();
                st.interfaceApproximations.get_mut(&selKey).unwrap().approximation = Some(next);
            } else {
                sa.count += 1;
            }
        }
        let id = {
            let mut st = self.st.borrow_mut();
            st.invocations.push(Invocation {
                selector: key.selector.clone(),
                args: key.values.clone(),
                names: key.names.clone(),
                direct,
                result: None,
                invalidatedResult: None,
                invalidationCounter: 0,
                typeChecksNeeded: false,
                dependents: OrderedSet::default(),
                pending: None,
                isPolymorphic: false,
                callSites: vec![],
                monomorphicTarget: None,
                monomorphicDirect: None,
            });
            let id = st.invocations.len() - 1;
            st.invocationIndex.insert(key, id);
            id
        };
        if direct {
            self.initDirectInvocation(id);
        }
        id
    }

    /// `_DirectInvocation.init`.
    fn initDirectInvocation(&self, inv: InvId) {
        let selector = self.st.borrow().invocations[inv].selector.clone();
        let member = selector.member().unwrap().clone();
        let needed = match self.memberInfo(&member) {
            MemberInfo::Node(MemberNode::Field(f)) => {
                Self::selectorCallKind(&selector) == CallKind::PropertySet && f.flags & FIELD_COVARIANT_BY_CLASS != 0
            }
            MemberInfo::RecordField => false,
            MemberInfo::Node(n) => n.function().unwrap().typeParameters.iter().any(|tp| tp.flags & TYPE_PARAMETER_COVARIANT_BY_CLASS != 0),
            MemberInfo::CallMethod(f) => f.typeParameters.iter().any(|tp| tp.flags & TYPE_PARAMETER_COVARIANT_BY_CLASS != 0),
        };
        if needed {
            self.st.borrow_mut().invocations[inv].typeChecksNeeded = true;
        }
    }

    /// `addDirectSelectorApproximation`.
    fn addDirectSelectorApproximation(&self, selector: &Selector) {
        let selKey = InvKey { selector: selector.clone(), values: vec![], names: vec![] };
        if self.st.borrow().directApproximations.contains_key(&selKey) {
            return;
        }
        let raw = self.rawArguments(selector);
        self.st.borrow_mut().directApproximations.insert(selKey, SelectorApproximation::new(raw));
    }

    /// `SummaryCollector.rawArguments`.
    pub fn rawArguments(&self, selector: &Selector) -> (Vec<Type>, Vec<String>) {
        let member = selector.member().expect("rawArguments of a selector without member");
        let mut args = Vec::new();
        let mut names = Vec::new();
        for _ in 0..self.numTypeParameters(member) {
            args.push(Type::Unknown);
        }
        if self.hasReceiver(member) {
            match (member, self.enclosingClassOf(member)) {
                (_, Some(c)) => args.push(Type::Cone(self.getTFClass(c))),
                (MemberId::ClosureCall(_), None) => args.push(nullableAnyType()),
                _ => panic!("Unexpected member without enclosing class."),
            }
        }
        match Self::selectorCallKind(selector) {
            CallKind::Method => {
                let function = match self.memberInfo(member) {
                    MemberInfo::Node(MemberNode::Field(_)) | MemberInfo::RecordField => None,
                    MemberInfo::Node(n) => n.function(),
                    MemberInfo::CallMethod(f) => Some(f),
                };
                if let Some(function) = function {
                    for _ in 0..function.positionalParameters.len() + function.namedParameters.len() {
                        args.push(nullableAnyType());
                    }
                    for p in &function.namedParameters {
                        names.push(self.env.index.string(p.name));
                    }
                    names.sort();
                }
            }
            CallKind::PropertySet | CallKind::SetFieldInConstructor => args.push(nullableAnyType()),
            CallKind::PropertyGet | CallKind::FieldInitializer => {}
        }
        (args, names)
    }

    fn enclosingClassOf(&self, m: &MemberId) -> Option<CnId> {
        match m {
            MemberId::Node(r) => self.env.index.enclosingClass(*r),
            MemberId::RecordField { cls, .. } => Some(self.st.borrow().impls[(*cls - 1) as usize].tf.classNode),
            _ => None,
        }
    }

    /// `_WorkList.enqueueInvocation`.
    fn enqueueInvocation(&self, inv: InvId) {
        let mut st = self.st.borrow_mut();
        if let Some(seq) = st.invocations[inv].pending.take() {
            st.pending.remove(&seq);
        }
        st.pendingSeq += 1;
        let seq = st.pendingSeq;
        st.pending.insert(seq, inv);
        st.invocations[inv].pending = Some(seq);
    }

    fn removePending(&self, inv: InvId) {
        let mut st = self.st.borrow_mut();
        if let Some(seq) = st.invocations[inv].pending.take() {
            st.pending.remove(&seq);
        }
    }

    fn isPending(&self, inv: InvId) -> bool {
        self.st.borrow().invocations[inv].pending.is_some()
    }

    /// `_WorkList.invalidateInvocation`.
    fn invalidateInvocation(&self, inv: InvId) {
        {
            let mut st = self.st.borrow_mut();
            let i = &mut st.invocations[inv];
            if let Some(r) = i.result.take() {
                i.invalidatedResult = Some(r);
            }
        }
        self.enqueueInvocation(inv);
    }

    fn invalidateDependents(&self, deps: Vec<usize>) {
        for d in deps {
            self.invalidateInvocation(d);
        }
    }

    fn addDependent(&self, inv: InvId, dependent: InvId) {
        // Dart 3.14.2 never makes an invocation depend on itself.
        if self.env.is3_14() && inv == dependent {
            return;
        }
        self.st.borrow_mut().invocations[inv].dependents.add(dependent);
    }

    /// `_Invocation.setResult`.
    fn setResult(&self, inv: InvId, mut ty: Type) {
        if self.env.is3_14() {
            return self.setResult3_14(inv, ty);
        }
        let invalidated = self.st.borrow().invocations[inv].invalidatedResult.clone();
        if let Some(old) = invalidated {
            if old != ty {
                let counter = {
                    let mut st = self.st.borrow_mut();
                    st.invocations[inv].invalidationCounter += 1;
                    st.invocations[inv].invalidationCounter
                };
                if counter > self.config.invalidationLimit {
                    ty = ty.union(&old, self);
                }
                if old != ty {
                    let deps = self.st.borrow().invocations[inv].dependents.items().to_vec();
                    self.invalidateDependents(deps);
                }
            }
            self.st.borrow_mut().invocations[inv].invalidatedResult = None;
        }
        self.st.borrow_mut().invocations[inv].result = Some(ty);
    }

    /// `_Invocation.setResult` as Dart 3.14.2 has it: a changed result
    /// invalidates the dependents before any saturation, and saturation
    /// does not look at the result again.
    fn setResult3_14(&self, inv: InvId, ty: Type) {
        self.st.borrow_mut().invocations[inv].result = Some(ty.clone());
        let invalidated = self.st.borrow().invocations[inv].invalidatedResult.clone();
        if let Some(old) = invalidated {
            if old != ty {
                let deps = self.st.borrow().invocations[inv].dependents.items().to_vec();
                self.invalidateDependents(deps);
                let counter = {
                    let mut st = self.st.borrow_mut();
                    st.invocations[inv].invalidationCounter += 1;
                    st.invocations[inv].invalidationCounter
                };
                if counter > self.config.invalidationLimit {
                    let saturated = ty.union(&old, self);
                    self.st.borrow_mut().invocations[inv].result = Some(saturated);
                }
            }
            self.st.borrow_mut().invocations[inv].invalidatedResult = None;
        }
    }

    /// `resultForRecursiveInvocation` (Dart 3.14.2): the result, or for a
    /// dispatchable invocation that of its monomorphic direct invocation.
    fn resultForRecursiveInvocation(&self, inv: InvId) -> Option<Type> {
        let (result, direct, mono) = {
            let st = self.st.borrow();
            let i = &st.invocations[inv];
            (i.result.clone(), i.direct, i.monomorphicDirect)
        };
        if result.is_some() || direct {
            return result;
        }
        mono.and_then(|m| self.resultForRecursiveInvocation(m))
    }

    /// `_WorkList.process`.
    fn processWorkList(&self) {
        loop {
            let first = self.st.borrow().pending.values().next().copied();
            match first {
                None => break,
                Some(inv) => {
                    self.processInvocation(inv);
                }
            }
        }
    }

    /// `typeChecksNeeded = true` (on a dispatchable invocation it notifies
    /// its call sites).
    fn setTypeChecksNeeded(&self, inv: InvId) {
        let (already, direct) = {
            let st = self.st.borrow();
            (st.invocations[inv].typeChecksNeeded, st.invocations[inv].direct)
        };
        if already {
            return;
        }
        self.st.borrow_mut().invocations[inv].typeChecksNeeded = true;
        if !direct {
            self.notifyCallSites(inv);
        }
    }

    /// `_WorkList.processInvocation`.
    fn processInvocation(&self, inv: InvId) -> Type {
        if let Some(r) = self.st.borrow().invocations[inv].result.clone() {
            return r;
        }
        let added = self.st.borrow_mut().processing.insert(inv);
        if added {
            if self.st.borrow().callStack.len() > self.config.maxCallStackDepth {
                {
                    let mut st = self.st.borrow_mut();
                    if st.invocations[inv].invalidatedResult.is_none() {
                        st.invocations[inv].result = Some(Type::Empty);
                    }
                }
                self.setTypeChecksNeeded(inv);
                self.invalidateInvocation(inv);
                let mut st = self.st.borrow_mut();
                st.processing.remove(&inv);
                return st.invocations[inv].invalidatedResult.clone().unwrap();
            }
            self.st.borrow_mut().callStack.push(inv);
            self.removePending(inv);
            let result = self.processInv(inv);
            self.setResult(inv, result);
            let result = self.st.borrow().invocations[inv].result.clone().unwrap();
            if self.isPending(inv) {
                let mut st = self.st.borrow_mut();
                let r = st.invocations[inv].result.take();
                st.invocations[inv].invalidatedResult = r;
            }
            let mut st = self.st.borrow_mut();
            let last = st.callStack.pop();
            debug_assert_eq!(last, Some(inv));
            st.processing.remove(&inv);
            result
        } else if self.env.is3_14() {
            // A recursive invocation: its known result, else its static type.
            if let Some(r) = self.resultForRecursiveInvocation(inv) {
                return r;
            }
            let selector = self.st.borrow().invocations[inv].selector.clone();
            self.fromStatic(&self.staticReturnType(&selector), true)
        } else {
            let mut st = self.st.borrow_mut();
            if let Some(r) = st.invocations[inv].invalidatedResult.clone() {
                return r;
            }
            st.invocations[inv].invalidatedResult = Some(Type::Empty);
            Type::Empty
        }
    }

    fn processInv(&self, inv: InvId) -> Type {
        if self.st.borrow().invocations[inv].direct {
            self.processDirect(inv)
        } else {
            self.processDispatchable(inv)
        }
    }

    fn invArgs(&self, inv: InvId) -> (Selector, Vec<Type>, Vec<String>) {
        let st = self.st.borrow();
        let i = &st.invocations[inv];
        (i.selector.clone(), i.args.clone(), i.names.clone())
    }

    /// `_Invocation._processNoSuchMethod`.
    fn processNoSuchMethod(&self, inv: InvId, receiver: Type) -> Type {
        let selector = Selector::Interface { member: MemberId::Node(self.objectNoSuchMethod), callKind: CallKind::Method };
        let invocationType = self.fromStatic(&self.invocationNonNullableRawType(), false);
        let nsm = self.getInvocation(selector, vec![receiver, invocationType], vec![]);
        let t = self.processInvocation(nsm);
        self.addDependent(nsm, inv);
        t
    }

    fn invocationNonNullableRawType(&self) -> DartType {
        let invocationClass = self
            .env
            .index
            .component
            .libraries
            .iter()
            .find(|l| self.env.index.importUri(l) == "dart:core")
            .and_then(|l| l.classes.iter().find(|c| self.env.index.string(c.name) == "Invocation"))
            .map(|c| c.reference)
            .expect("dart:core Invocation");
        DartType::Interface { nullability: Nullability::nonNullable, classReference: invocationClass, typeArguments: vec![] }
    }

    /// `_Invocation._processCallWithSubstitutedReceiver`.
    fn processCallWithSubstitutedReceiver(&self, inv: InvId, receiver: Type) -> Type {
        if receiver.hasEmptySpecialization(self) {
            return Type::Empty;
        }
        let (_, args, names) = self.invArgs(inv);
        let mut values = args.clone();
        values[0] = receiver.clone();
        if let Some(closure) = receiver.closure().cloned() {
            let target = self.getClosureCallMethodId(&closure);
            if !self.areArgumentsValidFor(inv, &target) {
                return Type::Empty;
            }
            self.applyCall(None, Selector::Direct { member: target, callKind: CallKind::Method }, values, names, true, true)
        } else {
            let call = Selector::Dynamic { callKind: CallKind::Method, name: self.nameOf("call") };
            self.applyCall(None, call, values, names, false, false);
            nullableAnyType()
        }
    }

    /// `_DirectInvocation.process`.
    fn processDirect(&self, inv: InvId) -> Type {
        let (selector, _, _) = self.invArgs(inv);
        if self.isField(selector.member().unwrap()) { self.processField(inv) } else { self.processFunction(inv) }
    }

    /// `_DirectInvocation._processField`.
    fn processField(&self, inv: InvId) -> Type {
        let (selector, args, _) = self.invArgs(inv);
        let field = selector.member().unwrap().clone();
        let isStatic = self.isStaticField(&field);
        if !isStatic && args[0].hasEmptySpecialization(self) {
            return Type::Empty;
        }
        let first = if isStatic { 0 } else { 1 };
        let key = self.ensureFieldValue(&field);
        let receiver = if isStatic { None } else { Some(args[0].clone()) };
        match Self::selectorCallKind(&selector) {
            CallKind::PropertyGet => {
                self.st.borrow_mut().fieldValues.get_mut(&key).unwrap().isGetterUsed = true;
                self.getFieldValue(&key, receiver.as_ref())
            }
            kind @ (CallKind::PropertySet | CallKind::SetFieldInConstructor) => {
                if kind == CallKind::PropertySet {
                    self.st.borrow_mut().fieldValues.get_mut(&key).unwrap().isSetterUsed = true;
                }
                self.setFieldValue(&key, args[first].clone(), receiver.as_ref());
                Type::Empty
            }
            CallKind::Method => {
                self.st.borrow_mut().fieldValues.get_mut(&key).unwrap().isGetterUsed = true;
                let r = self.getFieldValue(&key, receiver.as_ref());
                self.processCallWithSubstitutedReceiver(inv, r)
            }
            CallKind::FieldInitializer => {
                let summary = self.getSummary(&field);
                let mut result = self.applySummary(&summary, &args, &[]);
                let isConst = match self.memberInfo(&field) {
                    MemberInfo::Node(MemberNode::Field(f)) => f.flags & FIELD_CONST != 0,
                    _ => false,
                };
                if isStatic && !isConst && !result.isNullable() {
                    result = result.nullable();
                }
                self.setFieldValue(&key, result, receiver.as_ref());
                self.st.borrow_mut().fieldValues.get_mut(&key).unwrap().isInitialized = true;
                Type::Empty
            }
        }
    }

    /// `_DirectInvocation._processFunction`.
    fn processFunction(&self, inv: InvId) -> Type {
        let (selector, args, names) = self.invArgs(inv);
        let member = selector.member().unwrap().clone();
        let callKind = Self::selectorCallKind(&selector);
        if self.memberAgreesToCallKind(callKind, &member) {
            let closure = self.st.borrow().closureByCallMethod.get(&MemberKey::of(&member)).cloned();
            if let Some(closure) = closure.filter(|c| c.function.is_none()) {
                // Calling a tear-off.
                let target = MemberId::Node(closure.member);
                let targetNode = self.env.index.member(closure.member).expect("member");
                let mut values = args.clone();
                if let MemberNode::Constructor(_) = targetNode {
                    let cls = self.env.index.enclosingClass(closure.member).unwrap();
                    let receiver = self.addAllocatedClass(cls);
                    values[0] = receiver;
                } else if hasReceiverArg(targetNode, self.env) {
                    let receiver = self.sharedValue(self.capturedThisIndex(closure.member));
                    if receiver.hasEmptySpecialization(self) {
                        return Type::Empty;
                    }
                    values[0] = receiver;
                } else {
                    let n = numTypeParams(targetNode);
                    let mut v = vec![Type::Unknown; n];
                    v.extend(args[1..].iter().cloned());
                    values = v;
                }
                let result = self.applyCall(None, Selector::Direct { member: target, callKind: CallKind::Method }, values.clone(), names, true, true);
                return if matches!(targetNode, MemberNode::Constructor(_)) { values[0].clone() } else { result };
            }
            let summary = self.getSummary(&member);
            // Dart 3.14.2: a result known up front is set before the summary
            // runs, so recursive invocations can use it.
            if self.env.is3_14() {
                if let TypeExpr::Type(known) = &summary.result {
                    if !self.isPending(inv) {
                        self.setResult(inv, known.clone());
                    }
                }
            }
            self.applySummary(&summary, &args, &names)
        } else if callKind == CallKind::PropertyGet {
            // Taking a tear-off.
            self.addRawCall(Selector::Direct { member: member.clone(), callKind: CallKind::Method });
            self.st.borrow_mut().tearOffTaken.insert(MemberKey::of(&member));
            let MemberId::Node(r) = member else { panic!("tear-off of {member:?}") };
            let node = self.env.index.member(r).unwrap();
            let isInstance = hasReceiverArg(node, self.env);
            if isInstance {
                let i = self.capturedThisIndex(r);
                self.setSharedValue(i, args[0].clone());
            }
            match crate::modular::target::vm::VmTarget::new(self.env.index).concreteClosureClass() {
                Some(c) => {
                    let cls = self.addAllocatedClassTF(c);
                    if !isInstance {
                        constantConcreteType(&cls, self.staticTearOffConstant(r), None, self.env)
                    } else {
                        closureConcreteType(&cls, r, None)
                    }
                }
                None => nullableAnyType(),
            }
        } else {
            // Call via getter.
            let receiver = self.applyCall(None, Selector::Direct { member, callKind: CallKind::PropertyGet }, vec![args[0].clone()], vec![], true, true);
            self.processCallWithSubstitutedReceiver(inv, receiver)
        }
    }

    fn addAllocatedClassTF(&self, c: CnId) -> Rc<TFClass> {
        match self.addAllocatedClass(c) {
            Type::Concrete(ct) => ct.cls.clone(),
            other => panic!("addAllocatedClass returned {other:?}"),
        }
    }
}

// ---- Dispatch ----------------------------------------------------------------

impl<'a> TypeFlowAnalysis<'a> {
    /// `StaticTearOffConstant(member)`: the component's constant when it has
    /// one (constants are equal by value).
    fn staticTearOffConstant(&self, r: CnId) -> TFConstant {
        let index = self.staticTearOffs.get_or_init(|| {
            let mut index = HashMap::default();
            for (i, c) in self.env.index.component.constants.iter().enumerate() {
                if let Constant::StaticTearOff { targetReference } = c {
                    index.entry(*targetReference).or_insert(i as ConstId);
                }
            }
            index
        });
        match index.get(&r) {
            Some(&i) => TFConstant::Table(i),
            None => TFConstant::StaticTearOff(r),
        }
    }

    /// `_DispatchableInvocation.process`.
    fn processDispatchable(&self, inv: InvId) -> Type {
        let (selector, args, names) = self.invArgs(inv);
        let mut targets: Vec<(Option<MemberId>, ReceiverTypeBuilder)> = Vec::new();
        let mut result = Type::Empty;
        let mut hasUnknownTargets = false;
        if let Selector::Function { staticResultType } = &selector {
            if !self.collectTargetsForFunctionCall(inv, &args[0], &mut targets) {
                self.setPolymorphic(inv);
                return staticResultType.clone();
            }
        } else if !self.collectTargetsForReceiverType(inv, args[0].clone(), &mut targets) {
            hasUnknownTargets = true;
            self.setPolymorphic(inv);
            result = self.fromStatic(&self.staticReturnType(&selector), true);
        }
        if !targets.is_empty() {
            if targets.len() == 1 {
                match &targets[0].0 {
                    Some(t) if !hasUnknownTargets => self.setMonomorphicTarget(inv, t.clone()),
                    _ => self.setPolymorphic(inv),
                }
            } else {
                self.setPolymorphic(inv);
            }
            let callKind = Self::selectorCallKind(&selector);
            for (target, builder) in targets {
                let receiver = builder.toType();
                let ty = match target {
                    None => self.processNoSuchMethod(inv, receiver),
                    Some(target) => {
                        let mut directArgs = args.clone();
                        if args[0] != receiver {
                            directArgs[0] = receiver;
                        }
                        let direct = self.getInvocation(Selector::Direct { member: target.clone(), callKind }, directArgs, names.clone());
                        if self.env.is3_14() && !self.st.borrow().invocations[inv].isPolymorphic {
                            self.st.borrow_mut().invocations[inv].monomorphicDirect = Some(direct);
                        }
                        let t = self.processInvocation(direct);
                        self.addDependent(direct, inv);
                        let key = MemberKey::of(&target);
                        if callKind != CallKind::PropertyGet {
                            match &selector {
                                Selector::Dynamic { .. } => self.recordMemberCalledDynamically(&target, false),
                                Selector::Virtual { .. } => {
                                    self.st.borrow_mut().calledViaThis.insert(key);
                                }
                                _ => {
                                    self.st.borrow_mut().calledViaInterfaceSelector.insert(key);
                                }
                            }
                        } else if let Selector::Dynamic { .. } = &selector {
                            self.recordMemberCalledDynamically(&target, true);
                        }
                        if self.st.borrow().invocations[direct].typeChecksNeeded {
                            self.setTypeChecksNeeded(inv);
                        }
                        t
                    }
                };
                result = result.union(&ty, self);
            }
        }
        if let Selector::Dynamic { name, .. } = &selector {
            if self.env.index.string(name.text) == "call" {
                result = nullableAnyType();
            }
        }
        result
    }

    fn builderFor<'t>(targets: &'t mut Vec<(Option<MemberId>, ReceiverTypeBuilder)>, member: Option<MemberId>) -> &'t mut ReceiverTypeBuilder {
        let pos = match targets.iter().position(|(m, _)| *m == member) {
            Some(p) => p,
            None => {
                targets.push((member, ReceiverTypeBuilder::default()));
                targets.len() - 1
            }
        };
        &mut targets[pos].1
    }

    /// `_collectTargetsForReceiverType`.
    fn collectTargetsForReceiverType(&self, inv: InvId, mut receiver: Type, targets: &mut Vec<(Option<MemberId>, ReceiverTypeBuilder)>) -> bool {
        let isNullableReceiver = receiver.isNullable();
        if let Type::Nullable(b) = receiver {
            receiver = std::rc::Rc::unwrap_or_clone(b);
        }
        let selector = self.st.borrow().invocations[inv].selector.clone();
        if selector.isInterface() {
            let cls = self.enclosingClassOf(selector.member().unwrap()).expect("interface target class");
            let staticReceiverType = Type::Cone(self.getTFClass(cls));
            receiver = receiver.intersection(&staticReceiverType, self);
        }
        let mut dynamicallyExtendableReceiver = None;
        if let Type::Cone(cls) | Type::WideCone(cls) = &receiver {
            let cls = cls.clone();
            if cls.hasDynamicallyExtendableSubtypes() {
                dynamicallyExtendableReceiver = Some((cls.clone(), receiver.clone()));
            }
            receiver = self.specializeTypeCone(&cls, false);
        }
        let mut unknownTargets = false;
        match &receiver {
            Type::Concrete(c) => self.collectTargetsForConcreteType(inv, (**c).clone(), targets),
            Type::Set(types) => {
                for t in types.iter() {
                    self.collectTargetsForConcreteType(inv, t.clone(), targets);
                }
            }
            Type::AnyInstance => {
                self.collectTargetsForSelector(inv, targets);
                let objectIndex = self.classIndex(self.env.coreTypes.objectClass);
                unknownTargets = self.impl_(objectIndex).tf.hasDynamicallyExtendableSubtypes();
            }
            Type::Empty => {}
            other => panic!("unexpected receiver {other:?}"),
        }
        if isNullableReceiver {
            let nullIndex = self.classIndex(self.env.coreTypes.deprecatedNullClass);
            if let Some(target) = self.getDispatchTarget(nullIndex, &selector) {
                if self.areArgumentsValidFor(inv, &target) {
                    Self::builderFor(targets, Some(target)).addNull();
                }
            }
        }
        if let Some((cls, coneType)) = dynamicallyExtendableReceiver {
            return self.collectTargetsForDynamicallyExtendableType(inv, cls, coneType, targets);
        }
        !unknownTargets
    }

    /// `_collectTargetsForConcreteType`.
    fn collectTargetsForConcreteType(&self, inv: InvId, receiver: ConcreteType, targets: &mut Vec<(Option<MemberId>, ReceiverTypeBuilder)>) {
        let selector = self.st.borrow().invocations[inv].selector.clone();
        let index = self.indexOf(&receiver.cls);
        if let Some(target) = self.getDispatchTarget(index, &selector) {
            if self.areArgumentsValidFor(inv, &target) {
                Self::builderFor(targets, Some(target)).addConcreteType(receiver);
                return;
            }
            self.recordMismatchedDynamicInvocation(&selector, &target);
        }
        if self.hasNonTrivialNoSuchMethod(index) || matches!(selector, Selector::Dynamic { .. }) {
            Self::builderFor(targets, None).addConcreteType(receiver);
        }
    }

    /// `_collectTargetsForSelector`.
    fn collectTargetsForSelector(&self, inv: InvId, targets: &mut Vec<(Option<MemberId>, ReceiverTypeBuilder)>) {
        let (selector, args, _) = self.invArgs(inv);
        let callKind = Self::selectorCallKind(&selector);
        let name = self.selectorName(&selector);
        let set = self.getDynamicTargetSet(callKind, name);
        self.st.borrow_mut().dynamicTargets[set].dependents.add(inv);
        let (members, isObjectMember) = {
            let st = self.st.borrow();
            (st.dynamicTargets[set].targets.clone(), st.dynamicTargets[set].isObjectMember)
        };
        for target in members {
            if self.areArgumentsValidFor(inv, &target) {
                Self::builderFor(targets, Some(target)).addType(args[0].clone());
            } else {
                self.recordMismatchedDynamicInvocation(&selector, &target);
            }
        }
        if !isObjectMember {
            Self::builderFor(targets, None).addType(args[0].clone());
        }
    }

    /// `_collectTargetsForFunctionCall`.
    fn collectTargetsForFunctionCall(&self, inv: InvId, receiver: &Type, targets: &mut Vec<(Option<MemberId>, ReceiverTypeBuilder)>) -> bool {
        if let Some(closure) = receiver.closure().cloned() {
            let target = self.getClosureCallMethodId(&closure);
            if self.areArgumentsValidFor(inv, &target) {
                Self::builderFor(targets, Some(target)).addConcreteType(receiver.concrete().unwrap().clone());
            }
            return true;
        }
        false
    }

    /// `_collectTargetsForDynamicallyExtendableType`.
    fn collectTargetsForDynamicallyExtendableType(&self, inv: InvId, cls: Rc<TFClass>, coneType: Type, targets: &mut Vec<(Option<MemberId>, ReceiverTypeBuilder)>) -> bool {
        let selector = self.st.borrow().invocations[inv].selector.clone();
        let mut builder = ReceiverTypeBuilder::default();
        builder.addType(coneType);
        let mut isDynamicallyOverridden = false;
        let subs = self.impl_(self.indexOf(&cls)).dynamicallyExtendableSubtypes.items().to_vec();
        for sub in subs {
            match self.getDispatchTarget(sub, &selector) {
                Some(target) => {
                    if self.areArgumentsValidFor(inv, &target) {
                        match targets.iter_mut().find(|(m, _)| m.as_ref() == Some(&target)) {
                            Some(entry) => entry.1 = builder.clone(),
                            None => targets.push((Some(target.clone()), builder.clone())),
                        }
                        isDynamicallyOverridden = isDynamicallyOverridden || self.isDynamicallyOverriddenMember(&target);
                    } else {
                        self.recordMismatchedDynamicInvocation(&selector, &target);
                    }
                }
                None => isDynamicallyOverridden = true,
            }
        }
        if let Selector::Dynamic { .. } = selector {
            match targets.iter_mut().find(|(m, _)| m.is_none()) {
                Some(entry) => entry.1 = builder.clone(),
                None => targets.push((None, builder.clone())),
            }
            isDynamicallyOverridden = true;
        }
        !isDynamicallyOverridden
    }

    /// `NativeCodeOracle.isDynamicallyOverriddenMember`: a member annotated
    /// `@pragma('dyn-module:can-be-overridden')` (native_code.dart).
    fn isDynamicallyOverriddenMember(&self, member: &MemberId) -> bool {
        matches!(member, MemberId::Node(r) if self.st.borrow().dynamicallyOverridden.contains(r))
    }

    fn recordMismatchedDynamicInvocation(&self, selector: &Selector, target: &MemberId) {
        self.recordMemberCalledDynamically(target, Self::selectorCallKind(selector) == CallKind::PropertyGet);
    }

    fn recordMemberCalledDynamically(&self, target: &MemberId, isGetter: bool) {
        let key = MemberKey::of(target);
        let mut st = self.st.borrow_mut();
        if isGetter {
            st.gettersCalledDynamically.insert(key);
        } else {
            st.methodsAndSettersCalledDynamically.insert(key);
        }
    }

    /// `_setPolymorphic`.
    fn setPolymorphic(&self, inv: InvId) {
        if self.st.borrow().invocations[inv].isPolymorphic {
            return;
        }
        {
            let mut st = self.st.borrow_mut();
            let i = &mut st.invocations[inv];
            i.isPolymorphic = true;
            i.monomorphicTarget = None;
        }
        self.setTypeChecksNeededRaw(inv);
        self.notifyCallSites(inv);
        self.st.borrow_mut().invocations[inv].callSites.clear();
    }

    /// The `typeChecksNeeded = true` inside `_setPolymorphic`, whose setter
    /// notifies the call sites too.
    fn setTypeChecksNeededRaw(&self, inv: InvId) {
        self.setTypeChecksNeeded(inv);
    }

    /// `_setMonomorphicTarget`.
    fn setMonomorphicTarget(&self, inv: InvId, target: MemberId) {
        self.st.borrow_mut().invocations[inv].monomorphicTarget = Some(target);
        self.notifyCallSites(inv);
    }

    /// `addCallSite`.
    fn addCallSite(&self, inv: InvId, summary: &Rc<Summary<'a>>, call: StmtId) {
        self.notifyCallSite(inv, summary, call);
        let state = callState(summary, call);
        if !state.has(callFlags::kPolymorphic) || !state.has(callFlags::kUseCheckedEntry) {
            let mut st = self.st.borrow_mut();
            let sites = &mut st.invocations[inv].callSites;
            if !sites.iter().any(|(s, c)| Rc::ptr_eq(s, summary) && *c == call) {
                sites.push((summary.clone(), call));
            }
        }
    }

    /// `_notifyCallSite`.
    fn notifyCallSite(&self, inv: InvId, summary: &Rc<Summary<'a>>, call: StmtId) {
        let (isPolymorphic, target, typeChecksNeeded) = {
            let st = self.st.borrow();
            let i = &st.invocations[inv];
            (i.isPolymorphic, i.monomorphicTarget.clone(), i.typeChecksNeeded)
        };
        let state = callState(summary, call);
        if isPolymorphic {
            state.setPolymorphic();
        } else if let Some(t) = target {
            state.addTarget(&t);
        }
        if typeChecksNeeded {
            state.set(callFlags::kUseCheckedEntry);
        }
    }

    /// `_notifyCallSites`.
    fn notifyCallSites(&self, inv: InvId) {
        let sites = self.st.borrow().invocations[inv].callSites.clone();
        for (s, c) in sites {
            self.notifyCallSite(inv, &s, c);
        }
    }
}

fn callState<'s, 'a>(summary: &'s Summary<'a>, call: StmtId) -> &'s CallState {
    match &summary.st(call).kind {
        StatementKind::Call { state, .. } => state,
        _ => panic!("not a call"),
    }
}

// ---- Fields and shared variables --------------------------------------------

impl<'a> TypeFlowAnalysis<'a> {
    /// `getFieldValue` (creates the `_FieldValue`); returns its key.
    fn ensureFieldValue(&self, field: &MemberId) -> MemberKey {
        let key = MemberKey::of(field);
        if self.st.borrow().fieldValues.contains_key(&key) {
            return key;
        }
        let (ty, isStatic, initializer, isLate, isCovariantByClass, classNode, fieldRef) = match self.memberInfo(field) {
            MemberInfo::Node(MemberNode::Field(f)) => (
                f.r#type.clone(),
                f.flags & kernel::class_hierarchy::FIELD_STATIC != 0,
                f.initializer.is_some(),
                f.flags & FIELD_LATE != 0,
                f.flags & FIELD_COVARIANT_BY_CLASS != 0,
                self.env.index.enclosingClass(f.fieldReference),
                Some(f.fieldReference),
            ),
            MemberInfo::RecordField => (DartType::Dynamic, false, false, false, false, self.enclosingClassOf(field), None),
            _ => panic!("not a field"),
        };
        let typeGuardSummary = if isCovariantByClass {
            let MemberInfo::Node(m) = self.memberInfo(field) else { unreachable!() };
            Some(Rc::new(self.withCollector(|c| c.createFieldGuardSummary(m))))
        } else {
            None
        };
        let staticType = self.fromStatic(&ty, true);
        let observable = !isLate
            && (isStatic || {
                let class = self.env.index.class(classNode.expect("field class")).unwrap();
                !class.constructors.iter().all(|c| {
                    c.initializers.iter().any(|i| match i {
                        Initializer::Redirecting { .. } => true,
                        Initializer::Field { fieldReference, .. } => Some(*fieldReference) == fieldRef
                            || self.env.index.member(*fieldReference).map(|m| m.reference()) == fieldRef,
                        _ => false,
                    })
                })
            });
        let value = if !initializer && kernel::type_algebra::nullability(&ty, self.env.index) == Nullability::nullable && observable {
            nullableEmptyType()
        } else {
            Type::Empty
        };
        self.st.borrow_mut().fieldValues.insert(
            key.clone(),
            FieldValue {
                field: field.clone(),
                staticType,
                typeGuardSummary,
                value,
                isInitialized: false,
                isGetterUsed: false,
                isSetterUsed: false,
                dependents: OrderedSet::default(),
            },
        );
        key
    }

    /// `_FieldValue.ensureInitialized`.
    fn ensureFieldInitialized(&self, key: &MemberKey, receiver: Option<&Type>) {
        let field = self.st.borrow().fieldValues[key].field.clone();
        let hasInitializer = match self.memberInfo(&field) {
            MemberInfo::Node(MemberNode::Field(f)) => f.initializer.is_some(),
            _ => false,
        };
        if hasInitializer {
            let args = match receiver {
                Some(r) => vec![r.clone()],
                None => vec![],
            };
            let inv = self.getInvocation(Selector::Direct { member: field, callKind: CallKind::FieldInitializer }, args, vec![]);
            self.processInvocation(inv);
        }
    }

    /// `_FieldValue.getValue`.
    fn getFieldValue(&self, key: &MemberKey, receiver: Option<&Type>) -> Type {
        if let Some(Type::Concrete(c)) = receiver {
            if let ConcreteKind::Record { fieldTypes, isRaw: false, .. } = &c.kind {
                let field = self.st.borrow().fieldValues[key].field.clone();
                let name = match &field {
                    MemberId::RecordField { name, .. } => name.clone(),
                    MemberId::Node(r) => self.env.index.string(self.env.index.member(*r).unwrap().name().text),
                    _ => unreachable!(),
                };
                return fieldTypes[c.cls.recordShape.as_ref().unwrap().fieldIndex(&name)].clone();
            }
        }
        self.ensureFieldInitialized(key, receiver);
        let current = self.currentInvocation();
        let (guard, value) = {
            let mut st = self.st.borrow_mut();
            let fv = st.fieldValues.get_mut(key).unwrap();
            fv.dependents.add(current);
            (fv.typeGuardSummary.clone(), fv.value.clone())
        };
        match guard {
            Some(g) => self.applySummary(&g, &[receiver.unwrap().clone(), value], &[]),
            None => value,
        }
    }

    /// `_FieldValue.setValue`.
    fn setFieldValue(&self, key: &MemberKey, newValue: Type, receiver: Option<&Type>) {
        let (guard, staticType, value) = {
            let st = self.st.borrow();
            let fv = &st.fieldValues[key];
            (fv.typeGuardSummary.clone(), fv.staticType.clone(), fv.value.clone())
        };
        let narrowed = match guard {
            Some(g) => self.applySummary(&g, &[receiver.unwrap().clone(), newValue], &[]).intersection(&staticType, self),
            None => newValue.specialize(self).intersection(&staticType, self),
        };
        let newType = value.union(&narrowed, self).specialize(self);
        if newType != value {
            let deps = self.st.borrow().fieldValues[key].dependents.items().to_vec();
            self.invalidateDependents(deps);
            self.st.borrow_mut().fieldValues.get_mut(key).unwrap().value = newType;
        }
    }

    fn capturedThisIndex(&self, member: CnId) -> usize {
        if let Some(&i) = self.st.borrow().sharedByThis.get(&member) {
            return i;
        }
        let name: Rc<str> = format!("{}::this", MemberId::Node(member).toText(self.env)).into();
        let mut st = self.st.borrow_mut();
        st.sharedVariables.push(SharedVariableImpl { name, value: Type::Empty, dependents: OrderedSet::default() });
        let i = st.sharedVariables.len() - 1;
        st.sharedByThis.insert(member, i);
        i
    }

    fn sharedVariableIndex(&self, variable: &Variable) -> usize {
        if let Some(&i) = self.st.borrow().sharedByVariable.get(&variable.id) {
            return i;
        }
        let text = self.env.index.string(variable.name);
        let name: Rc<str> = if text.is_empty() { "__tmp".into() } else { text.into() };
        let mut st = self.st.borrow_mut();
        st.sharedVariables.push(SharedVariableImpl { name, value: Type::Empty, dependents: OrderedSet::default() });
        let i = st.sharedVariables.len() - 1;
        st.sharedByVariable.insert(variable.id, i);
        i
    }

    /// `_SharedVariableImpl.getValue`.
    fn sharedValue(&self, i: usize) -> Type {
        let current = self.currentInvocation();
        let mut st = self.st.borrow_mut();
        st.sharedVariables[i].dependents.add(current);
        st.sharedVariables[i].value.clone()
    }

    /// `_SharedVariableImpl.setValue`.
    fn setSharedValue(&self, i: usize, newValue: Type) {
        let value = self.st.borrow().sharedVariables[i].value.clone();
        let newValue = value.union(&newValue, self).specialize(self);
        if newValue != value {
            let deps = self.st.borrow().sharedVariables[i].dependents.items().to_vec();
            self.invalidateDependents(deps);
            self.st.borrow_mut().sharedVariables[i].value = newValue;
        }
    }
}

impl<'a> SharedVariableBuilder for TypeFlowAnalysis<'a> {
    fn getSharedVariable(&self, variable: &Variable, _env: &Env) -> SharedVariable {
        let i = self.sharedVariableIndex(variable);
        SharedVariable { id: i, name: self.st.borrow().sharedVariables[i].name.clone() }
    }
    fn getSharedCapturedThis(&self, member: CnId, _env: &Env) -> SharedVariable {
        let i = self.capturedThisIndex(member);
        SharedVariable { id: i, name: self.st.borrow().sharedVariables[i].name.clone() }
    }
}

// ---- Summaries ----------------------------------------------------------------

impl<'a> TypeFlowAnalysis<'a> {
    fn withCollector<R>(&self, f: impl FnOnce(&mut SummaryCollector<'a>) -> R) -> R {
        assert!(!self.creating.replace(true), "Unable to create summary recursively");
        let mut collector = self.collector.borrow_mut().take().expect("init() not called");
        let r = f(&mut collector);
        *self.collector.borrow_mut() = Some(collector);
        self.creating.set(false);
        r
    }

    /// `getSummary`.
    fn getSummary(&self, member: &MemberId) -> Rc<Summary<'a>> {
        let key = MemberKey::of(member);
        if let Some(s) = self.st.borrow().summaries.get(&key) {
            return s.clone();
        }
        let closure = self.st.borrow().closureByCallMethod.get(&key).cloned();
        let summary = match closure {
            Some(c) => {
                let m = self.env.index.member(c.member).expect("member");
                let local = self.localFunction(c.member, c.function.as_ref().expect("local function").0);
                self.withCollector(|col| col.createSummary(m, Some(local)))
            }
            None => {
                let MemberInfo::Node(m) = self.memberInfo(member) else { panic!("summary of {member:?}") };
                self.withCollector(|col| col.createSummary(m, None))
            }
        };
        let summary = Rc::new(summary);
        {
            let mut st = self.st.borrow_mut();
            st.summaries.insert(key, summary.clone());
            st.summaryOrder.push(member.clone());
        }
        if summary.statements.len() >= self.config.largeSummarySize {
            let current = self.currentInvocation();
            let selector = self.st.borrow().invocations[current].selector.clone();
            self.addDirectSelectorApproximation(&selector);
        }
        summary
    }

    /// `Summary.apply`.
    fn applySummary(&self, summary: &Rc<Summary<'a>>, args: &[Type], names: &[String]) -> Type {
        let positionalArgCount = args.len() - names.len();
        let namedArgCount = names.len();
        let n = summary.statements.len();
        let mut types: Vec<Option<Type>> = vec![None; summary.arena.len()];
        let param = |i: usize| summary.st(summary.statements[i]);
        for i in 0..positionalArgCount {
            let id = summary.statements[i];
            if let Type::Runtime(_) = &args[i] {
                types[id] = Some(args[i].clone());
                continue;
            }
            let argType = args[i].specialize(self);
            let StatementKind::Parameter { staticTypeForNarrowing, argumentType, .. } = &param(i).kind else { panic!("parameter") };
            observeArgumentType(argumentType, &argType, self);
            types[id] = Some(match staticTypeForNarrowing {
                Some(t) => argType.intersection(t, self),
                None => argType,
            });
        }
        for i in positionalArgCount..summary.positionalParameterCount {
            types[summary.statements[i]] = Some(self.observeNotPassed(param(i)));
        }
        let mut argIndex = 0;
        for i in summary.positionalParameterCount..summary.parameterCount {
            let StatementKind::Parameter { name, staticTypeForNarrowing, argumentType, .. } = &param(i).kind else { panic!("parameter") };
            if argIndex < namedArgCount && names[argIndex] == *name {
                let argType = args[positionalArgCount + argIndex].specialize(self);
                argIndex += 1;
                observeArgumentType(argumentType, &argType, self);
                types[summary.statements[i]] = Some(match staticTypeForNarrowing {
                    Some(t) => argType.intersection(t, self),
                    None => argType,
                });
            } else {
                types[summary.statements[i]] = Some(self.observeNotPassed(param(i)));
            }
        }
        for i in summary.parameterCount..n {
            let id = summary.statements[i];
            let statement = summary.st(id);
            if let Some(c) = &statement.condition {
                let cval = computed(c, &types);
                if cval == Type::Empty || cval == self.bools().1 {
                    types[id] = Some(Type::Empty);
                    continue;
                }
            }
            types[id] = Some(self.applyStatement(summary, id, &types));
        }
        let computedType = computed(&summary.result, &types);
        let old = summary.resultType.borrow().clone();
        *summary.resultType.borrow_mut() = old.union(&computedType, self);
        computedType
    }

    /// `Parameter._observeNotPassed`.
    fn observeNotPassed(&self, p: &super::summary::Statement<'a>) -> Type {
        let StatementKind::Parameter { defaultValue, argumentType, .. } = &p.kind else { panic!("parameter") };
        let argType = defaultValue.as_ref().expect("default value").specialize(self);
        observeArgumentType(argumentType, &argType, self);
        argType
    }

    fn bools(&self) -> &(Type, Type, Type) {
        self.bools.get_or_init(|| (constantBool(self, self.env, true), constantBool(self, self.env, false), boolType(self, self.env)))
    }

    /// Each statement's `apply`.
    fn applyStatement(&self, summary: &Rc<Summary<'a>>, id: StmtId, types: &[Option<Type>]) -> Type {
        let (constantTrue, constantFalse, boolT) = self.bools();
        match &summary.st(id).kind {
            StatementKind::Parameter { .. } => panic!("Unable to apply _Parameter"),
            StatementKind::Use { .. } => panic!("Use statements should be removed during summary normalization"),
            StatementKind::Narrow { arg, type_ } => computed(arg, types).intersection(type_, self),
            StatementKind::NarrowNotNull { arg, flags } => handleNullArgument(flags, computed(arg, types)),
            StatementKind::Join { values, .. } => {
                let mut t: Option<Type> = None;
                for v in values {
                    let vt = computed(v, types);
                    t = Some(match t {
                        Some(t) => t.union(&vt, self),
                        None => vt,
                    });
                }
                t.expect("join with values")
            }
            StatementKind::Call { selector, args, staticResultType, isInstanceCreation, isResultUsed, state } => {
                let mut argTypes = Vec::with_capacity(args.values.len());
                for v in &args.values {
                    let t = computed(v, types);
                    if t.hasEmptySpecialization(self) {
                        return Type::Empty;
                    }
                    argTypes.push(t);
                }
                state.set(callFlags::kReachable);
                if !selector.isDirect() {
                    // `_observeReceiverType`.
                    let receiver = &argTypes[0];
                    if receiver.isNullable() {
                        state.set(callFlags::kNullableReceiver);
                    }
                    if !state.has(callFlags::kReceiverMayBeInt) {
                        let intType = self.intNonNullable.get_or_init(|| self.fromStatic(&self.env.coreTypes.intNonNullableRawType(), false));
                        if receiver.intersection(intType, self) != Type::Empty {
                            state.set(callFlags::kReceiverMayBeInt);
                        }
                    }
                }
                if *isInstanceCreation {
                    let cls = argTypes[0].concrete().expect("instance creation receiver").cls.classNode;
                    self.addAllocatedClass(cls);
                }
                let created = if *isInstanceCreation { Some(argTypes[0].clone()) } else { None };
                let mut result = self.applyCall(Some((summary, id)), selector.clone(), argTypes, args.names.clone(), *isResultUsed, true);
                if let Some(created) = created {
                    result = created;
                } else if *isResultUsed {
                    if let Some(s) = staticResultType {
                        result = result.intersection(s, self);
                    }
                    result = result.specialize(self);
                    let old = state.resultType.borrow().clone();
                    *state.resultType.borrow_mut() = old.union(&result, self);
                }
                result
            }
            StatementKind::Extract { arg, referenceClass, paramIndex, nullability } => {
                let argType = computed(arg, types);
                let mut extracted: Option<Type> = None;
                let mut extract = |c: &ConcreteType| {
                    let typeArgs = match &c.kind {
                        ConcreteKind::Class { typeArgs, .. } => typeArgs.clone(),
                        _ => None,
                    };
                    match typeArgs {
                        None => extracted = Some(Type::Unknown),
                        Some(typeArgs) => {
                            let offset = self.gii.genericInterfaceOffsetFor(c.cls.classNode, *referenceClass);
                            let typeArg = typeArgs[offset + paramIndex].clone();
                            let e = match &typeArg {
                                Type::Runtime(rt) => Type::Runtime(Rc::new(applyNullability(rt, *nullability))),
                                _ => typeArg,
                            };
                            extracted = Some(match &extracted {
                                None => e,
                                Some(x) if *x == e => e,
                                Some(_) => Type::Unknown,
                            });
                        }
                    }
                };
                match &argType {
                    Type::Concrete(c) => extract(c),
                    Type::Set(ts) => ts.iter().for_each(&mut extract),
                    _ => {}
                }
                extracted.unwrap_or(Type::Unknown)
            }
            StatementKind::ApplyNullability { arg, nullability } => match computed(arg, types) {
                Type::Runtime(rt) => Type::Runtime(Rc::new(applyNullability(&rt, *nullability))),
                other => other,
            },
            StatementKind::CreateConcreteType { cls, flattenedTypeArgs } => {
                let mut hasRuntime = false;
                let ts: Vec<Type> = flattenedTypeArgs
                    .iter()
                    .map(|a| {
                        let t = computed(a, types);
                        if let Type::Runtime(_) = t {
                            hasRuntime = true;
                        }
                        t
                    })
                    .collect();
                if hasRuntime {
                    super::types::classConcreteType(cls, ts, None, self.env)
                } else {
                    concreteType(cls)
                }
            }
            StatementKind::CreateRecordType { cls, fieldTypes } => {
                let mut ts = Vec::with_capacity(fieldTypes.len());
                for f in fieldTypes {
                    let t = computed(f, types).specialize(self);
                    if t == Type::Empty {
                        return Type::Empty;
                    }
                    ts.push(t);
                }
                recordConcreteType(cls, ts)
            }
            StatementKind::CreateRuntimeType { klass, nullability, flattenedTypeArgs } => {
                let mut ts = Vec::new();
                for a in flattenedTypeArgs {
                    match computed(a, types) {
                        Type::Unknown => return Type::Unknown,
                        Type::Empty => return Type::Empty,
                        t => ts.push(t),
                    }
                }
                let dartType = if *klass == self.env.coreTypes.deprecatedFutureOrClass {
                    DartType::FutureOr { declaredNullability: *nullability, typeArgument: Box::new(DartType::Dynamic) }
                } else {
                    let n = self.env.index.class(*klass).map(|c| c.typeParameters.len()).unwrap_or(0);
                    DartType::Interface { nullability: *nullability, classReference: *klass, typeArguments: vec![DartType::Dynamic; n] }
                };
                Type::Runtime(Rc::new(RuntimeType::new(dartType, Some(ts), self.env)))
            }
            StatementKind::TypeCheck { arg, type_, staticType, isTestedOnlyOnCheckedEntryPoint, alwaysPass, alwaysFail, .. } => {
                let mut argType = computed(arg, types);
                let checkType = computed(type_, types);
                if argType == Type::Empty || checkType == Type::Empty {
                    return Type::Empty;
                }
                let pass = match &checkType {
                    Type::Unknown => false,
                    Type::Runtime(rt) => {
                        let p = self.isSubtypeOfRuntimeType(&argType, rt);
                        argType = argType.intersection(&self.fromStatic(&rt.type_, true), self);
                        p
                    }
                    other => panic!("Cannot see {other:?} on RHS of TypeCheck."),
                };
                if !pass {
                    alwaysPass.set(false);
                    if *isTestedOnlyOnCheckedEntryPoint {
                        let current = self.currentInvocation();
                        self.setTypeChecksNeeded(current);
                    }
                }
                argType = argType.intersection(staticType, self).specialize(self);
                if argType != Type::Empty {
                    alwaysFail.set(false);
                }
                argType
            }
            StatementKind::Unary { op, arg } => {
                let a = computed(arg, types);
                match op {
                    UnaryOp::Move => a,
                    UnaryOp::IsNull => match &a {
                        Type::Empty => Type::Empty,
                        Type::Nullable(b) => {
                            if b.hasEmptySpecialization(self) { constantTrue.clone() } else { boolT.clone() }
                        }
                        _ => constantFalse.clone(),
                    },
                    UnaryOp::IsEmpty => {
                        if a.hasEmptySpecialization(self) { constantTrue.clone() } else { boolT.clone() }
                    }
                    UnaryOp::Not => {
                        if a == Type::Empty {
                            Type::Empty
                        } else if a == *constantTrue {
                            constantFalse.clone()
                        } else if a == *constantFalse {
                            constantTrue.clone()
                        } else {
                            boolT.clone()
                        }
                    }
                }
            }
            StatementKind::Binary { op, arg1, arg2 } => {
                let left = computed(arg1, types);
                if left == Type::Empty {
                    return Type::Empty;
                }
                let (short, cont) = match op {
                    BinaryOp::Or => (constantTrue, constantFalse),
                    BinaryOp::And => (constantFalse, constantTrue),
                };
                if left == *short {
                    return short.clone();
                }
                if left == *cont {
                    let right = computed(arg2, types);
                    if right == Type::Empty {
                        return Type::Empty;
                    } else if right == *constantTrue {
                        return constantTrue.clone();
                    } else if right == *constantFalse {
                        return constantFalse.clone();
                    }
                }
                boolT.clone()
            }
            StatementKind::ReadVariable { variable } => self.sharedValue(variable.id),
            StatementKind::WriteVariable { variable, arg } => {
                self.setSharedValue(variable.id, computed(arg, types));
                Type::Empty
            }
        }
    }
}

fn computed(e: &TypeExpr, types: &[Option<Type>]) -> Type {
    match e {
        TypeExpr::Type(t) => t.clone(),
        TypeExpr::Stmt(s) => types[*s].clone().expect("statement computed before use"),
    }
}

/// `Parameter._observeArgumentType`.
fn observeArgumentType(argumentType: &RefCell<Type>, argType: &Type, h: &dyn TypeHierarchy) {
    let old = argumentType.borrow().clone();
    *argumentType.borrow_mut() = old.union(argType, h);
}

/// `RuntimeType.applyNullability`.
fn applyNullability(rt: &RuntimeType, nullability: u8) -> RuntimeType {
    let this = rt.nullability();
    if this != nullability {
        let result = if this == Nullability::nullable || nullability == Nullability::nullable { Nullability::nullable } else { Nullability::nonNullable };
        if this != result {
            return RuntimeType { type_: withDeclaredNullability(&rt.type_, result), typeArgs: rt.typeArgs.clone(), numImmediateTypeArgs: rt.numImmediateTypeArgs };
        }
    }
    rt.clone()
}

fn withDeclaredNullability(t: &DartType, n: u8) -> DartType {
    match t {
        DartType::Interface { classReference, typeArguments, .. } => {
            DartType::Interface { nullability: n, classReference: *classReference, typeArguments: typeArguments.clone() }
        }
        DartType::FutureOr { typeArgument, .. } => DartType::FutureOr { declaredNullability: n, typeArgument: typeArgument.clone() },
        DartType::Never { .. } => DartType::Never { nullability: n },
        other => other.clone(),
    }
}

// ---- Runtime type checks (types.dart's `isSubtypeOfRuntimeType`) --------------

impl<'a> TypeFlowAnalysis<'a> {
    fn isObjectInterface(&self, t: &DartType) -> bool {
        matches!(t, DartType::Interface { classReference, .. } if *classReference == self.env.coreTypes.objectClass)
    }

    fn flattenedTypeArgumentsForNonGeneric(&self, klass: CnId) -> Vec<Type> {
        // `GenericInterfacesInfoImpl.flattenedTypeArgumentsForNonGeneric`,
        // through the closed-type translator.
        let flattened = self.gii.flattenedTypeArgumentsFor(klass);
        self.withCollector(|c| c.translateClosed(&flattened))
    }

    /// `Type.isSubtypeOfRuntimeType`.
    pub fn isSubtypeOfRuntimeType(&self, t: &Type, other: &RuntimeType) -> bool {
        let rhs = &other.type_;
        match t {
            Type::Empty => true,
            Type::Nullable(b) => {
                if other.nullability() == Nullability::nonNullable {
                    return false;
                }
                self.isSubtypeOfRuntimeType(b, other)
            }
            Type::AnyInstance => matches!(rhs, DartType::Dynamic | DartType::Void) || self.isObjectInterface(rhs),
            Type::Unknown => {
                matches!(rhs, DartType::Dynamic | DartType::Void)
                    || matches!(rhs, DartType::Interface { classReference, nullability, .. }
                        if *classReference == self.env.coreTypes.objectClass && *nullability != Nullability::nonNullable)
            }
            Type::Set(ts) => ts.iter().all(|c| self.concreteIsSubtypeOfRuntimeType(c, other)),
            Type::Cone(cls) | Type::WideCone(cls) => match rhs {
                DartType::Dynamic | DartType::Void => true,
                DartType::Interface { classReference, .. } => {
                    self.env.index.class(cls.classNode).map(|c| c.typeParameters.is_empty()).unwrap_or(true)
                        && self.isSubtypeClass(cls.classNode, *classReference)
                }
                _ => false,
            },
            Type::Concrete(c) => self.concreteIsSubtypeOfRuntimeType(c, other),
            Type::Runtime(rt) => self.runtimeIsSubtypeOfRuntimeType(rt, other),
        }
    }

    fn concreteIsSubtypeOfRuntimeType(&self, c: &ConcreteType, runtimeType: &RuntimeType) -> bool {
        let rhs = &runtimeType.type_;
        if matches!(rhs, DartType::Dynamic | DartType::Void) {
            return true;
        }
        let core = self.env.coreTypes;
        if let ConcreteKind::Record { .. } = &c.kind {
            return match rhs {
                DartType::Interface { classReference, .. } => self.isSubtypeClass(c.cls.classNode, *classReference),
                DartType::FutureOr { .. } => self.isSubtypeOfRuntimeType(&Type::Concrete(Rc::new(c.clone())), runtimeArg0(runtimeType)),
                _ => false,
            };
        }
        let ConcreteKind::Class { typeArgs, .. } = &c.kind else { unreachable!() };
        match rhs {
            DartType::Interface { classReference, typeArguments, .. } => {
                if *classReference == core.functionClass {
                    return false;
                }
                if !self.isSubtypeClass(c.cls.classNode, *classReference) {
                    return false;
                }
                if typeArguments.is_empty() {
                    return true;
                }
                let usable = match typeArgs {
                    Some(a) => a.clone(),
                    None => {
                        if self.env.index.class(c.cls.classNode).unwrap().typeParameters.is_empty() {
                            self.flattenedTypeArgumentsForNonGeneric(c.cls.classNode)
                        } else {
                            return false;
                        }
                    }
                };
                let offset = self.gii.genericInterfaceOffsetFor(c.cls.classNode, *classReference);
                let rargs = runtimeType.typeArgs.as_ref().unwrap();
                for i in 0..runtimeType.numImmediateTypeArgs {
                    let ta = &usable[i + offset];
                    match ta {
                        Type::Unknown => return false,
                        Type::Runtime(_) => {}
                        _ => {}
                    }
                    let Type::Runtime(r) = &rargs[i] else { panic!("runtime type argument") };
                    if !self.isSubtypeOfRuntimeType(ta, r) {
                        return false;
                    }
                }
                true
            }
            DartType::FutureOr { .. } => {
                if self.isSubtypeClass(c.cls.classNode, core.futureClass) {
                    let typeArg = match typeArgs {
                        None => Type::Unknown,
                        Some(a) => a[self.gii.genericInterfaceOffsetFor(c.cls.classNode, core.futureClass)].clone(),
                    };
                    let lhs = match typeArg {
                        Type::Runtime(r) => (*r).clone(),
                        _ => RuntimeType::new(DartType::Dynamic, None, self.env),
                    };
                    self.runtimeIsSubtypeOfRuntimeType(&lhs, runtimeArg0(runtimeType))
                } else {
                    self.isSubtypeOfRuntimeType(&Type::Concrete(Rc::new(c.clone())), runtimeArg0(runtimeType))
                }
            }
            _ => false,
        }
    }

    fn runtimeIsSubtypeOfRuntimeType(&self, this: &RuntimeType, runtimeType: &RuntimeType) -> bool {
        let rhs = &runtimeType.type_;
        let core = self.env.coreTypes;
        let thisN = kernel::type_algebra::nullability(&this.type_, self.env.index);
        let rhsN = kernel::type_algebra::nullability(rhs, self.env.index);
        if thisN == Nullability::nullable && rhsN == Nullability::nonNullable {
            return false;
        }
        if matches!(rhs, DartType::Dynamic | DartType::Void) || matches!(this.type_, DartType::Never { .. }) {
            return true;
        }
        if let DartType::Null = this.type_ {
            return rhsN == Nullability::nullable;
        }
        if matches!(rhs, DartType::Never { .. } | DartType::Null) {
            return false;
        }
        if matches!(this.type_, DartType::Dynamic | DartType::Void) {
            return self.isObjectInterface(rhs);
        }
        if let DartType::FutureOr { .. } = rhs {
            match &this.type_ {
                DartType::Interface { classReference, .. } => {
                    if *classReference == core.futureClass {
                        return self.isSubtypeOfRuntimeType(&this.typeArgs.as_ref().unwrap()[0], runtimeArg0(runtimeType));
                    }
                    return self.runtimeIsSubtypeOfRuntimeType(this, runtimeArg0(runtimeType));
                }
                DartType::FutureOr { .. } => {
                    return self.isSubtypeOfRuntimeType(&this.typeArgs.as_ref().unwrap()[0], runtimeArg0(runtimeType));
                }
                _ => {}
            }
        }
        if let DartType::FutureOr { .. } = this.type_ {
            return self.isObjectInterface(rhs);
        }
        let DartType::Interface { classReference: thisClass, .. } = &this.type_ else { panic!("runtime type {this:?}") };
        let DartType::Interface { classReference: otherClass, .. } = rhs else { panic!("runtime type {rhs:?}") };
        if !self.isSubtypeClass(*thisClass, *otherClass) {
            return false;
        }
        if runtimeType.numImmediateTypeArgs == 0 {
            return true;
        }
        let usable = match &this.typeArgs {
            Some(a) => a.clone(),
            None => self.flattenedTypeArgumentsForNonGeneric(*thisClass),
        };
        let offset = self.gii.genericInterfaceOffsetFor(*thisClass, *otherClass);
        let rargs = runtimeType.typeArgs.as_ref().unwrap();
        for i in 0..runtimeType.numImmediateTypeArgs {
            let Type::Runtime(r) = &rargs[i] else { panic!("runtime type argument") };
            if !self.isSubtypeOfRuntimeType(&usable[offset + i], r) {
                return false;
            }
        }
        true
    }
}

fn runtimeArg0(rt: &RuntimeType) -> &RuntimeType {
    match &rt.typeArgs.as_ref().expect("FutureOr type argument")[0] {
        Type::Runtime(r) => r,
        other => panic!("runtime type argument {other:?}"),
    }
}

// ---- The call handler, the entry points listener, the public API --------------

impl<'a> TypeFlowAnalysis<'a> {
    /// `applyCall`.
    fn applyCall(
        &self,
        callSite: Option<(&Rc<Summary<'a>>, StmtId)>,
        selector: Selector,
        values: Vec<Type>,
        names: Vec<String>,
        isResultUsed: bool,
        processImmediately: bool,
    ) -> Type {
        let inv = self.getInvocation(selector, values, names);
        if let Some((s, c)) = callSite {
            if !self.st.borrow().invocations[inv].direct {
                self.addCallSite(inv, s, c);
            }
        }
        if processImmediately {
            if self.env.is3_14() {
                // The dependency first, then the processing.
                if isResultUsed {
                    let current = self.currentInvocation();
                    self.addDependent(inv, current);
                }
                return self.processInvocation(inv);
            }
            let result = self.processInvocation(inv);
            if isResultUsed {
                let current = self.currentInvocation();
                self.addDependent(inv, current);
            }
            result
        } else {
            if self.st.borrow().invocations[inv].result.is_none() {
                self.enqueueInvocation(inv);
            }
            Type::Empty
        }
    }

    /// `getClosureCallMethod`.
    fn getClosureCallMethodId(&self, closure: &Closure) -> MemberId {
        let key = (closure.member, closure.function.as_ref().map(|f| f.0));
        if let Some(m) = self.st.borrow().callMethodByClosure.get(&key) {
            return m.clone();
        }
        let m = MemberId::ClosureCall(Box::new(closure.clone()));
        let mut st = self.st.borrow_mut();
        st.closureByCallMethod.insert(MemberKey::of(&m), closure.clone());
        st.callMethodByClosure.insert(key, m.clone());
        m
    }

    /// `process`.
    pub fn process(&self) {
        self.processWorkList();
        self.st.borrow_mut().sealed = true;
    }

    /// `addAllocatedClass` (entry points: RTA's classes).
    pub fn addAllocatedClassPublic(&self, c: CnId) -> Type {
        self.addAllocatedClass(c)
    }

    /// `addDynamicallyExtendableClass`.
    pub fn addDynamicallyExtendableClass(&self, c: CnId) {
        let i = self.classIndex(c);
        self.addDynamicallyExtendableClassIndex(i);
    }

    /// `recordMemberCalledViaInterfaceSelector`.
    pub fn recordMemberCalledViaInterfaceSelector(&self, target: &MemberId) {
        self.st.borrow_mut().calledViaInterfaceSelector.insert(MemberKey::of(target));
    }
}

impl<'a> EntryPointsListener for TypeFlowAnalysis<'a> {
    fn addRawCall(&self, selector: Selector) {
        let (values, names) = self.rawArguments(&selector);
        self.applyCall(None, selector, values, names, false, false);
    }

    fn addFieldUsedInConstant(&self, field: &MemberId, instance: &Type, value: &Type) {
        let key = self.ensureFieldValue(field);
        self.setFieldValue(&key, value.clone(), Some(instance));
        let (getterUsed, newValue) = {
            let st = self.st.borrow();
            (st.fieldValues[&key].isGetterUsed, st.fieldValues[&key].value.clone())
        };
        if !getterUsed {
            let hasConstant = matches!(&newValue, Type::Concrete(c) if c.attributes().is_some_and(|a| a.constant.is_some()));
            if !hasConstant {
                self.st.borrow_mut().fieldValues.get_mut(&key).unwrap().isGetterUsed = true;
            }
        }
    }

    fn addAllocatedClass(&self, c: CnId) -> Type {
        let i = self.classIndex(c);
        self.addAllocatedClassIndex(i)
    }

    fn addAllocatedRecord(&self, shape: &RecordShape) -> Type {
        let i = self.recordClassIndex(shape);
        self.addAllocatedClassIndex(i)
    }

    fn getRecordPositionalField(&self, shape: &RecordShape, pos: usize) -> MemberId {
        self.getRecordNamedField(shape, &shape.fieldName(pos))
    }

    fn getRecordNamedField(&self, shape: &RecordShape, name: &str) -> MemberId {
        let i = self.recordClassIndex(shape);
        let n = self.nameOf(name);
        self.dispatchTargets(i, false).get(&n).cloned().expect("record field")
    }

    fn recordMemberCalledViaThis(&self, target: &MemberId) {
        self.st.borrow_mut().calledViaThis.insert(MemberKey::of(target));
    }

    fn recordTearOff(&self, target: CnId) {
        self.st.borrow_mut().tearOffTaken.insert(MemberKey::Node(target));
    }

    fn getClosureCallMethod(&self, closure: &Closure) -> MemberId {
        self.getClosureCallMethodId(closure)
    }
}

const FIELD_CONST: u32 = 1 << 1;
const FIELD_COVARIANT_BY_CLASS: u32 = 1 << 4;
const FIELD_LATE: u32 = 1 << 5;
const TYPE_PARAMETER_COVARIANT_BY_CLASS: u8 = 1 << 0;

// ---- What the transformer asks (`TypeFlowAnalysis`'s queries) -------------------

/// A `Call` statement's inferred information (summary.dart).
#[derive(Debug, Clone)]
pub struct CallSiteInfo {
    pub isReachable: bool,
    pub isResultUsed: bool,
    pub isMonomorphic: bool,
    pub isPolymorphic: bool,
    pub isNullableReceiver: bool,
    pub receiverMayBeInt: bool,
    pub useCheckedEntry: bool,
    pub monomorphicTarget: Option<MemberId>,
    pub resultType: Type,
    pub selector: Selector,
}

impl<'a> TypeFlowAnalysis<'a> {
    /// The summaries' side tables, merged in creation order (upstream's
    /// collector keeps one map; a later entry replaces an earlier one).
    /// The merged side tables, built once the analysis has run.
    fn sideTables(&self) -> std::cell::Ref<'_, SideTables<'a>> {
        if self.tables.borrow().is_none() {
            let mut t = SideTables::default();
            let st = self.st.borrow();
            for m in &st.summaryOrder {
                let s = &st.summaries[&MemberKey::of(m)];
                for (n, v) in &s.callSites {
                    t.callSites.insert(*n, (s.clone(), *v));
                }
                for (n, v) in &s.explicitCasts {
                    t.explicitCasts.insert(*n, (s.clone(), *v));
                }
                for (n, v) in &s.isTests {
                    t.isTests.insert(*n, (s.clone(), *v));
                }
                for (n, v) in &s.nullTests {
                    t.nullTests.insert(*n, (s.clone(), *v));
                }
            }
            drop(st);
            *self.tables.borrow_mut() = Some(t);
        }
        std::cell::Ref::map(self.tables.borrow(), |t| t.as_ref().unwrap())
    }

    fn findInSummaries<T: Clone>(&self, node: super::summary::NodeId, pick: impl for<'s> Fn(&'s SideTables<'a>) -> &'s HashMap<super::summary::NodeId, (Rc<Summary<'a>>, T)>) -> Option<(Rc<Summary<'a>>, T)> {
        pick(&self.sideTables()).get(&node).cloned()
    }

    /// Whether [callSite], [explicitCast], [isTest] or [nullTest] would
    /// answer for [node], without building the answers: one look in each
    /// side table.
    pub fn hasAnswerFor(&self, node: super::summary::NodeId) -> bool {
        let t = self.sideTables();
        if let Some((s, id)) = t.callSites.get(&node) {
            if matches!(&s.st(*id).kind, StatementKind::Call { .. }) {
                return true;
            }
        }
        t.explicitCasts.contains_key(&node) || t.isTests.contains_key(&node) || t.nullTests.contains_key(&node)
    }

    /// `callSite(node)`.
    pub fn callSite(&self, node: super::summary::NodeId) -> Option<CallSiteInfo> {
        let (s, id) = self.findInSummaries(node, |s| &s.callSites)?;
        let StatementKind::Call { selector, isResultUsed, isInstanceCreation, state, .. } = &s.st(id).kind else { return None };
        let _ = isInstanceCreation;
        Some(CallSiteInfo {
            isReachable: state.has(callFlags::kReachable),
            isResultUsed: *isResultUsed,
            isMonomorphic: state.has(callFlags::kMonomorphic),
            isPolymorphic: state.has(callFlags::kPolymorphic),
            isNullableReceiver: state.has(callFlags::kNullableReceiver),
            receiverMayBeInt: state.has(callFlags::kReceiverMayBeInt),
            useCheckedEntry: state.has(callFlags::kUseCheckedEntry),
            monomorphicTarget: state.monomorphicTarget.borrow().clone(),
            resultType: state.resultType.borrow().clone(),
            selector: selector.clone(),
        })
    }

    fn typeCheckAt(&self, s: &Summary<'a>, id: StmtId) -> (bool, bool) {
        match &s.st(id).kind {
            StatementKind::TypeCheck { alwaysPass, alwaysFail, .. } => (alwaysPass.get(), alwaysFail.get()),
            _ => panic!("not a type check"),
        }
    }

    /// `explicitCast(node)`: (alwaysPass, alwaysFail).
    pub fn explicitCast(&self, node: super::summary::NodeId) -> Option<(bool, bool)> {
        let (s, id) = self.findInSummaries(node, |s| &s.explicitCasts)?;
        Some(self.typeCheckAt(&s, id))
    }

    /// `isTest(node)`: (alwaysPass, alwaysFail).
    pub fn isTest(&self, node: super::summary::NodeId) -> Option<(bool, bool)> {
        let (s, id) = self.findInSummaries(node, |s| &s.isTests)?;
        Some(self.typeCheckAt(&s, id))
    }

    /// `nullTest(node)`: (isAlwaysNull, isAlwaysNotNull).
    pub fn nullTest(&self, node: super::summary::NodeId) -> Option<(bool, bool)> {
        let (s, t) = self.findInSummaries(node, |s| &s.nullTests)?;
        let flags = match t {
            super::summary::NullTest::Fixed(f) => f,
            super::summary::NullTest::Statement(id) => match &s.st(id).kind {
                StatementKind::NarrowNotNull { flags, .. } => flags.get(),
                _ => panic!("not a null test"),
            },
        };
        Some((flags & super::summary::canBeNotNullFlag == 0, flags & super::summary::canBeNullFlag == 0))
    }

    pub fn isClassAllocated(&self, c: CnId) -> bool {
        self.st.borrow().allocatedClasses.contains(&c)
    }

    /// `isMemberUsed`.
    pub fn isMemberUsed(&self, m: &MemberId) -> bool {
        let key = MemberKey::of(m);
        let isField = self.isField(m);
        let st = self.st.borrow();
        if isField { st.fieldValues.contains_key(&key) } else { st.summaries.contains_key(&key) }
    }

    /// `fieldType`, `isFieldInitializerUsed`, `isFieldGetterUsed`,
    /// `isFieldSetterUsed`.
    pub fn fieldInfo(&self, field: &MemberId) -> Option<(Type, bool, bool, bool)> {
        let st = self.st.borrow();
        st.fieldValues.get(&MemberKey::of(field)).map(|f| (f.value.clone(), f.isInitialized, f.isGetterUsed, f.isSetterUsed))
    }

    /// `argumentTypes(member)`: values and names.
    pub fn argumentTypes(&self, m: &MemberId) -> Option<(Vec<Type>, Vec<String>)> {
        let s = self.st.borrow().summaries.get(&MemberKey::of(m)).cloned()?;
        let mut values = Vec::new();
        let mut names = Vec::new();
        for i in 0..s.parameterCount {
            let StatementKind::Parameter { name, argumentType, .. } = &s.st(s.statements[i]).kind else { panic!("parameter") };
            values.push(argumentType.borrow().clone());
            if i >= s.positionalParameterCount {
                names.push(name.clone());
            }
        }
        Some((values, names))
    }

    /// `resultType(member)`.
    pub fn resultType(&self, m: &MemberId) -> Option<Type> {
        self.st.borrow().summaries.get(&MemberKey::of(m)).map(|s| s.resultType.borrow().clone())
    }

    /// `uncheckedParameters(member)`: the parameters whose checks always pass.
    pub fn uncheckedParameters(&self, m: &MemberId) -> Option<Vec<&'a Variable>> {
        let s = self.st.borrow().summaries.get(&MemberKey::of(m)).cloned()?;
        let mut out = Vec::new();
        for &id in &s.statements {
            if let StatementKind::TypeCheck { node: super::summary::TypeCheckNode::Variable(v), alwaysPass, .. } = &s.st(id).kind {
                if alwaysPass.get() {
                    out.push(*v);
                }
            }
        }
        Some(out)
    }

    pub fn isTearOffTaken(&self, m: &MemberId) -> bool {
        self.st.borrow().tearOffTaken.contains(&MemberKey::of(m))
    }
    pub fn isCalledDynamically(&self, m: &MemberId) -> bool {
        self.st.borrow().methodsAndSettersCalledDynamically.contains(&MemberKey::of(m))
    }
    pub fn isGetterCalledDynamically(&self, m: &MemberId) -> bool {
        self.st.borrow().gettersCalledDynamically.contains(&MemberKey::of(m))
    }
    pub fn isCalledViaThis(&self, m: &MemberId) -> bool {
        self.st.borrow().calledViaThis.contains(&MemberKey::of(m))
    }
    pub fn isCalledNotViaThis(&self, m: &MemberId) -> bool {
        let k = MemberKey::of(m);
        let st = self.st.borrow();
        st.methodsAndSettersCalledDynamically.contains(&k) || st.calledViaInterfaceSelector.contains(&k)
    }

    /// `capturedVariableType(variable)`.
    pub fn capturedVariableType(&self, v: &Variable) -> Option<Type> {
        let st = self.st.borrow();
        st.sharedByVariable.get(&v.id).map(|&i| st.sharedVariables[i].value.clone())
    }

    /// `isLocalFunctionUsed(member, function)`, the function by address.
    /// Dart 3.14.2 has no such question: its tree shaker keeps every local
    /// function, so the answer there is yes.
    pub fn isLocalFunctionUsed(&self, member: CnId, function: usize) -> bool {
        if self.env.is3_14() {
            return true;
        }
        let m = self.st.borrow().callMethodByClosure.get(&(member, Some(function))).cloned();
        match m {
            Some(m) => self.isMemberUsed(&m),
            None => false,
        }
    }

    /// The `TFClass` with [id] (`TFClass.id`, one more than its index).
    pub fn tfClassById(&self, id: i64) -> Rc<TFClass> {
        self.st.borrow().impls[(id - 1) as usize].tf.clone()
    }

    /// The constants of every annotation the summary collector visited.
    pub fn annotationConstants(&self) -> Vec<ConstId> {
        self.collector.borrow().as_ref().map(|c| c.annotationConstants().to_vec()).unwrap_or_default()
    }

    /// Marks [member] as `@pragma('dyn-module:can-be-overridden')` (what
    /// native_code.dart's visitor tells its oracle).
    pub fn addDynamicallyOverriddenMember(&self, member: CnId) {
        self.st.borrow_mut().dynamicallyOverridden.insert(member);
    }

    /// `recordMemberCalledDynamically` (an entry point).
    pub fn recordMemberCalledDynamicallyPublic(&self, target: &MemberId, isGetter: bool) {
        self.recordMemberCalledDynamically(target, isGetter);
    }
}
