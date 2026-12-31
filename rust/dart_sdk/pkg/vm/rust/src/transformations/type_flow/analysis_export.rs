// Not a mirrored file: the analysis port's results in the form the
// transformer port reads (`AnalysisDump`, then `DumpedAnalysisResults`),
// so the tree shaker and the steps after it run on the port's own analysis
// with the code that is proven against upstream's dumped results.
//
// It does what tool/ci/tfa_transformer_oracle.dart's `_AnalysisDump` does
// with upstream's analysis: it keys every node a result is about, every
// variable and every local function (the key carried in the node's file
// offset, the original offset kept), and records every answer the
// transformer can ask. The analysis names nodes by address, and holds the
// component it analysed borrowed, so this runs in two passes: [export]
// reads the answers while the analysis is alive and lists the keyed
// nodes' addresses in key order; [applyKeys] then walks the same
// component mutably (nothing has moved) and gives those nodes their keys.
use std::collections::BTreeMap;
use kernel::fx::HashMap;
use std::rc::Rc;

use kernel::ast::*;
use kernel::visitor::Node;
use kernel::visitor_mut::NodeMut;

use super::analysis::TypeFlowAnalysis;
use super::analysis_dump::*;
use super::analysis_results::{NativeCodeOracleResults, nodeKeyBase};
use super::calls::Selector;
use super::keys::{expressionFileOffset, expressionFileOffsetMut, forEachNodeMut, initializerFileOffsetMut, statementFileOffsetMut};
use super::native_code::NativeCodeOracle;
use super::summary::NodeId;
use super::types::{Closure, ConcreteKind, ConcreteType, MemberId, TFClass, TFConstant, Type, TypesBuilder, fromStaticType};
use super::unboxing_info::{UnboxingFacts, kDouble, kInt};
use super::summary_collector::{hasReceiverArg, numTypeParams};
use crate::modular::transformations::pragma::PragmaRecognizedType;
use crate::metadata::unboxing_info::{RecordShapeData, UnboxingKind, UnboxingType};
use kernel::reference_index::{MemberNode, NodeIndex};

/// `_kindOf` of the Dart tool (the order of `KeyedNodeKind`).
pub fn kindOf(node: Node) -> u8 {
    match node {
        Node::Expression(e) => match e {
            Expression::InstanceInvocation { .. } => 0,
            Expression::DynamicInvocation { .. } => 1,
            Expression::LocalFunctionInvocation { .. } => 2,
            Expression::FunctionInvocation { .. } => 3,
            Expression::EqualsCall { .. } => 4,
            Expression::EqualsNull { .. } => 5,
            Expression::InstanceGet { .. } => 6,
            Expression::InstanceTearOff { .. } => 7,
            Expression::DynamicGet { .. } => 8,
            Expression::RecordIndexGet { .. } => 9,
            Expression::RecordNameGet { .. } => 10,
            Expression::InstanceSet { .. } => 11,
            Expression::DynamicSet { .. } => 12,
            Expression::SuperMethodInvocation { .. } => 13,
            Expression::SuperPropertyGet { .. } => 14,
            Expression::SuperPropertySet { .. } => 15,
            Expression::StaticInvocation { .. } => 16,
            Expression::StaticGet { .. } => 17,
            Expression::StaticSet { .. } => 18,
            Expression::StaticTearOff { .. } => 19,
            Expression::ConstructorInvocation { .. } => 20,
            Expression::IsExpression { .. } => 24,
            Expression::AsExpression { .. } => 25,
            Expression::NullCheck { .. } => 26,
            Expression::FunctionExpression { .. } => 27,
            _ => 30,
        },
        Node::Initializer(i) => match i {
            Initializer::Redirecting { .. } => 21,
            Initializer::Super { .. } => 22,
            Initializer::Field { .. } => 23,
            _ => 30,
        },
        Node::Statement(Statement::FunctionDeclaration { .. }) => 28,
        Node::Variable(_) => 29,
        _ => 30,
    }
}

fn address(node: Node) -> Option<usize> {
    Some(match node {
        Node::Expression(e) => e as *const Expression as usize,
        Node::Initializer(i) => i as *const Initializer as usize,
        Node::Variable(v) => v as *const Variable as usize,
        Node::Statement(s) => s as *const Statement as usize,
        _ => return None,
    })
}

fn addressMut(node: &NodeMut) -> Option<usize> {
    Some(match node {
        NodeMut::Expression(e) => &**e as *const Expression as usize,
        NodeMut::Initializer(i) => &**i as *const Initializer as usize,
        NodeMut::Variable(v) => &**v as *const Variable as usize,
        NodeMut::Statement(s) => &**s as *const Statement as usize,
        _ => return None,
    })
}

fn originalOffset(node: Node) -> Offset {
    match node {
        Node::Expression(e) => expressionFileOffset(e),
        Node::Initializer(i) => match i {
            Initializer::Invalid { fileOffset, .. }
            | Initializer::Field { fileOffset, .. }
            | Initializer::Super { fileOffset, .. }
            | Initializer::Redirecting { fileOffset, .. }
            | Initializer::Local { fileOffset, .. }
            | Initializer::Assert { fileOffset, .. } => *fileOffset,
        },
        Node::Variable(v) => v.fileOffset,
        Node::Statement(Statement::FunctionDeclaration { fileOffset, .. }) => *fileOffset,
        _ => unreachable!("only expressions, initializers, variables and local functions are keyed"),
    }
}

/// What [export] gives [applyKeys]: the keyed nodes' addresses, by key.
pub struct KeyPlan {
    addresses: HashMap<usize, NodeKey>,
    newConstants: Vec<Constant>,
}

struct Exporter<'x, 'a> {
    analysis: &'x TypeFlowAnalysis<'a>,
    component: &'a Component,
    tfClasses: BTreeMap<i64, Rc<TFClass>>,
    /// The constants of the component's table, by value, for constants the
    /// analysis made itself.
    constantIndex: Option<HashMap<ConstantKey, ConstId>>,
    newConstants: Vec<Constant>,
    strings: HashMap<&'a [u8], StrId>,
    error: Option<String>,
}

type NodeKey = super::analysis_results::NodeKey;

impl<'x, 'a> Exporter<'x, 'a> {
    fn tfClass(&mut self, cls: &Rc<TFClass>) -> u32 {
        if !self.tfClasses.contains_key(&cls.id) {
            self.tfClasses.insert(cls.id, cls.clone());
            for s in &cls.supertypes {
                if !self.tfClasses.contains_key(s) {
                    let sup = self.analysis.tfClassById(*s);
                    self.tfClasses.insert(*s, sup);
                }
            }
        }
        cls.id as u32
    }

    fn constant(&mut self, c: &TFConstant) -> Option<ConstId> {
        let wanted = match c {
            TFConstant::Table(id) => return Some(*id),
            TFConstant::Bool(b) => Constant::Bool(*b),
            TFConstant::Int(i) => Constant::Int(*i),
            TFConstant::Double(d) => Constant::Double(*d),
            TFConstant::StaticTearOff(r) => Constant::StaticTearOff { targetReference: *r },
            TFConstant::String(s) => match self.strings.get(s.as_bytes()) {
                Some(id) => Constant::String(*id),
                None => {
                    self.error.get_or_insert_with(|| format!("a string the analysis made is not in the component: {s:?}"));
                    return None;
                }
            },
        };
        let index = self.constantIndex.get_or_insert_with(|| {
            let mut m = HashMap::default();
            for (i, k) in self.component.constants.iter().enumerate() {
                if let Some(key) = ConstantKey::of(k) {
                    m.entry(key).or_insert(i as ConstId);
                }
            }
            m
        });
        let key = ConstantKey::of(&wanted).expect("a constant the analysis makes");
        if let Some(id) = index.get(&key) {
            return Some(*id);
        }
        // A constant the analysis made (a literal's value): added to the
        // table by [applyKeys], as upstream's writer adds it when the
        // metadata refers to it (the writer writes only what is referred to).
        let id = (self.component.constants.len() + self.newConstants.len()) as ConstId;
        index.insert(key, id);
        self.newConstants.push(wanted);
        Some(id)
    }

    fn closure(&mut self, c: &Closure, functionKeys: &HashMap<usize, NodeKey>) -> DumpClosure {
        DumpClosure {
            member: Some(c.member),
            function: match &c.function {
                None => DumpFunction::None,
                Some((addr, _)) => match functionKeys.get(addr) {
                    Some(k) => DumpFunction::Key(*k),
                    None => DumpFunction::Unkeyed,
                },
            },
        }
    }

    fn ty(&mut self, t: &Type, functionKeys: &HashMap<usize, NodeKey>) -> DumpType {
        match t {
            Type::Empty => DumpType::Empty,
            Type::Nullable(b) => DumpType::Nullable(Box::new(self.ty(b, functionKeys))),
            Type::AnyInstance => DumpType::AnyInstance,
            Type::Unknown => DumpType::Unknown,
            Type::Set(types) => DumpType::Set(types.iter().map(|c| self.concrete(c, functionKeys)).collect()),
            Type::Cone(c) => DumpType::Cone(self.tfClass(c)),
            Type::WideCone(c) => DumpType::WideCone(self.tfClass(c)),
            Type::Concrete(c) => DumpType::Concrete(Box::new(self.concrete(c, functionKeys))),
            Type::Runtime(r) => DumpType::Runtime {
                ty: r.type_.clone(),
                typeArgs: r.typeArgs.as_ref().map(|a| a.iter().map(|t| self.ty(t, functionKeys)).collect()),
            },
        }
    }

    fn concrete(&mut self, c: &ConcreteType, functionKeys: &HashMap<usize, NodeKey>) -> DumpConcrete {
        let cls = self.tfClass(&c.cls);
        match &c.kind {
            ConcreteKind::Class { numImmediateTypeArgs, typeArgs, attributes } => DumpConcrete::Class {
                cls,
                typeArgs: typeArgs.as_ref().map(|a| (*numImmediateTypeArgs as u32, a.iter().map(|t| self.ty(t, functionKeys)).collect())),
                constant: attributes.as_ref().and_then(|a| a.constant.as_ref()).and_then(|k| self.constant(k)),
                closure: attributes.as_ref().and_then(|a| a.closure.as_ref()).map(|k| self.closure(k, functionKeys)),
            },
            ConcreteKind::Record { fieldTypes, depth, .. } => DumpConcrete::Record {
                cls,
                depth: *depth as u32,
                fieldTypes: fieldTypes.iter().map(|t| self.ty(t, functionKeys)).collect(),
            },
        }
    }

    fn member(m: &MemberId) -> Ref {
        match m {
            MemberId::Node(r) => Some(*r),
            _ => None,
        }
    }
}

/// Reads every answer of [analysis] (on [component], the component it
/// analysed) and [oracle] into an `AnalysisDump`, with the keys
/// [applyKeys] will give. `Err` when an answer cannot be carried (the
/// stage then declines).
pub fn export<'a>(analysis: &TypeFlowAnalysis<'a>, oracle: &NativeCodeOracle, component: &'a Component) -> Result<(AnalysisDump, KeyPlan), String> {
    let mut clock = super::stage::PhaseClock::new();
    // The keyed nodes, in walk order.
    let mut keyed: Vec<Node<'a>> = Vec::new();
    let mut addresses: HashMap<usize, NodeKey> = HashMap::default();
    let mut functionKeys: HashMap<usize, NodeKey> = HashMap::default();
    let mut wanted = |n: Node<'a>| -> bool {
        match n {
            Node::Expression(e) => {
                analysis.hasAnswerFor(NodeId::expression(e))
                    || matches!(e, Expression::FunctionExpression { .. })
            }
            Node::Initializer(i) => analysis.callSite(NodeId(i as *const Initializer as usize)).is_some(),
            Node::Variable(_) => true,
            Node::Statement(Statement::FunctionDeclaration { .. }) => true,
            _ => false,
        }
    };
    let mut memberOf: Vec<CnId> = Vec::new();
    forEachMemberNode(component, &mut |member, n| {
        if let Some(addr) = address(n) {
            if !addresses.contains_key(&addr) && wanted(n) {
                let key = keyed.len() as NodeKey;
                addresses.insert(addr, key);
                keyed.push(n);
                memberOf.push(member);
                match n {
                    Node::Expression(Expression::FunctionExpression { function, .. }) => {
                        functionKeys.insert(&**function as *const FunctionNode as usize, key);
                    }
                    Node::Statement(Statement::FunctionDeclaration { function, .. }) => {
                        functionKeys.insert(&**function as *const FunctionNode as usize, key);
                    }
                    _ => {}
                }
            }
        }
    });

    clock.mark("export: keys");
    let strings: HashMap<&[u8], StrId> =
        component.strings.strings.iter().enumerate().map(|(i, s)| (&**s, i as StrId)).collect();
    let mut x = Exporter {
        analysis,
        component,
        tfClasses: BTreeMap::new(),
        constantIndex: None,
        newConstants: Vec::new(),
        strings: strings.clone(),
        error: None,
    };
    let mut dump = AnalysisDump::default();
    dump.keyed = keyed.iter().map(|n| (kindOf(*n), originalOffset(*n))).collect();

    for (key, n) in keyed.iter().enumerate() {
        let key = key as NodeKey;
        let id = match n {
            Node::Expression(e) => NodeId::expression(e),
            Node::Initializer(i) => NodeId(*i as *const Initializer as usize),
            Node::Variable(v) => {
                if let Some(t) = analysis.capturedVariableType(v) {
                    let t = x.ty(&t, &functionKeys);
                    dump.captured.push((key, t));
                }
                continue;
            }
            _ => continue,
        };
        if let Some(site) = analysis.callSite(id) {
            let flags = (site.isReachable as u32)
                | (site.useCheckedEntry as u32) << 1
                | (site.receiverMayBeInt as u32) << 2
                | (site.isResultUsed as u32) << 3
                | (site.isNullableReceiver as u32) << 4
                | (site.isPolymorphic as u32) << 5;
            let resultType = (site.isReachable && site.isResultUsed).then(|| x.ty(&site.resultType, &functionKeys));
            let (selector, selectorMember) = match &site.selector {
                Selector::Direct { member, .. } => (0, Exporter::member(member)),
                Selector::Interface { member, .. } | Selector::Virtual { member, .. } => (1, Exporter::member(member)),
                Selector::Dynamic { .. } => (2, None),
                Selector::Function { .. } => (3, None),
            };
            let target = if site.isReachable {
                site.monomorphicTarget.as_ref().map(|t| match t {
                    MemberId::ClosureCall(c) => DumpCallTarget::Closure(x.closure(c, &functionKeys)),
                    m => DumpCallTarget::Member(Exporter::member(m)),
                })
            } else {
                None
            };
            dump.callSites.push(DumpCallSite { key, flags, resultType, selector, selectorMember, target });
        }
        let check = |(pass, fail): (bool, bool)| pass as u32 | (fail as u32) << 1;
        if let Some(c) = analysis.explicitCast(id) {
            dump.explicitCasts.push((key, check(c)));
        }
        if let Some(c) = analysis.isTest(id) {
            dump.isTests.push((key, check(c)));
        }
        if let Some(c) = analysis.nullTest(id) {
            dump.nullTests.push((key, check(c)));
        }
    }
    clock.mark("export: node answers");
    // Local functions: Dart 3.14.2's analysis keeps every one; 3.15 asks.
    for (key, n) in keyed.iter().enumerate() {
        let function = match n {
            Node::Expression(Expression::FunctionExpression { function, .. }) => &**function,
            Node::Statement(Statement::FunctionDeclaration { function, .. }) => &**function,
            _ => continue,
        };
        let member = memberOf[key];
        let used = analysis.isLocalFunctionUsed(member, function as *const FunctionNode as usize);
        dump.localFunctions.push((key as NodeKey, Some(member), used));
    }

    clock.mark("export: local functions");
    let index = analysis.env.index;
    for library in &component.libraries {
        dump.libraries.push((Some(library.reference), oracle.isLibraryReferencedFromNativeCode(library.reference) as u32));
        let mut members: Vec<CnId> = Vec::new();
        for c in &library.classes {
            dump.classes.push((
                Some(c.reference),
                (analysis.isClassAllocated(c.reference) as u32)
                    | (oracle.isClassReferencedFromNativeCode(c.reference) as u32) << 1
                    | (oracle.isClassWithPersistentShape(c.reference) as u32) << 2
                    | (oracle.hasDynamicallyExtendableSubtypes(c.reference) as u32) << 3,
            ));
            members.extend(c.fields.iter().map(|f| f.fieldReference));
            members.extend(c.constructors.iter().map(|k| k.reference));
            members.extend(c.procedures.iter().map(|p| p.reference));
        }
        for x in &library.extensionTypeDeclarations {
            members.extend(x.procedures.iter().map(|p| p.reference));
        }
        let classMembers = std::mem::take(&mut members);
        members.extend(library.fields.iter().map(|f| f.fieldReference));
        members.extend(library.procedures.iter().map(|p| p.reference));
        for m in classMembers.into_iter().chain(members) {
            let id = MemberId::Node(m);
            let used = analysis.isMemberUsed(&id);
            let isField = matches!(index.member(m), Some(kernel::reference_index::MemberNode::Field(_)));
            let mut flags = (used as u32)
                | (analysis.isTearOffTaken(&id) as u32) << 4
                | (analysis.isCalledDynamically(&id) as u32) << 5
                | (analysis.isGetterCalledDynamically(&id) as u32) << 6
                | (analysis.isCalledViaThis(&id) as u32) << 7
                | (analysis.isCalledNotViaThis(&id) as u32) << 8
                | (oracle.isMemberReferencedFromNativeCode(m) as u32) << 9
                | (oracle.isRecognizedOf(m, None)? as u32) << 10
                | (oracle.isDynamicallyOverriddenMember(m) as u32) << 11
                | (oracle.hasDisableUnboxedParametersChecked(m)? as u32) << 12;
            let mut member = DumpMember { member: Some(m), flags: 0, fieldType: None, argTypes: None, unchecked: Vec::new(), resultType: None };
            if isField {
                flags |= 1 << 13;
                if let Some((t, init, get, set)) = analysis.fieldInfo(&id) {
                    flags |= (init as u32) << 1 | (get as u32) << 2 | (set as u32) << 3;
                    if used {
                        member.fieldType = Some(x.ty(&t, &functionKeys));
                    }
                }
            } else if used {
                let (values, names) = analysis.argumentTypes(&id).expect("argument types of a used member");
                let values = values.iter().map(|t| x.ty(t, &functionKeys)).collect();
                let names = names.iter().map(|n| internString(&strings, n)).collect::<Result<Vec<_>, _>>()?;
                member.argTypes = Some((values, names));
                member.unchecked = analysis
                    .uncheckedParameters(&id)
                    .unwrap()
                    .iter()
                    .map(|v| *addresses.get(&(*v as *const Variable as usize)).expect("unchecked parameter keyed"))
                    .collect();
                member.resultType = Some(x.ty(&analysis.resultType(&id).unwrap(), &functionKeys));
            }
            member.flags = flags;
            dump.members.push(member);
            let node = index.member(m).ok_or("a member that is not in the index")?;
            dump.unboxing.push((Some(m), unboxingFacts(analysis, oracle, &strings, node)?));
        }
    }
    clock.mark("export: members");
    // `specializeTypeCone(cls, allowWideCone: true)` of every class the
    // dump names (AnnotateKernel asks it of inferred types' cones); the
    // answers can name more classes.
    let mut specialized: BTreeMap<i64, ()> = BTreeMap::new();
    loop {
        let pending: Vec<Rc<TFClass>> = x.tfClasses.values().filter(|c| !specialized.contains_key(&c.id)).cloned().collect();
        if pending.is_empty() {
            break;
        }
        for c in pending {
            specialized.insert(c.id, ());
            let t = super::types::TypeHierarchy::specializeTypeCone(analysis, &c, true);
            let t = x.ty(&t, &functionKeys);
            let id = x.tfClass(&c);
            dump.specialized.push((id, t));
        }
    }
    clock.mark("export: cones");
    if let Some(e) = x.error {
        return Err(e);
    }
    dump.tfClasses = x
        .tfClasses
        .values()
        .map(|c| {
            let mut supertypes: Vec<u32> = c.supertypes.iter().map(|s| *s as u32).collect();
            supertypes.sort();
            Ok(DumpTFClass {
                id: c.id as u32,
                classNode: Some(c.classNode),
                recordShape: match &c.recordShape {
                    None => None,
                    Some(s) => Some((
                        s.numPositionalFields as u32,
                        s.namedFields.iter().map(|n| internString(&strings, n)).collect::<Result<Vec<_>, String>>()?,
                    )),
                },
                supertypes,
            })
        })
        .collect::<Result<Vec<_>, String>>()?;
    Ok((dump, KeyPlan { addresses, newConstants: x.newConstants }))
}

/// A string of the component's string table (the dump names strings by
/// id); every name the analysis gives is one.
fn internString(strings: &HashMap<&[u8], StrId>, s: &str) -> Result<StrId, String> {
    strings.get(s.as_bytes()).copied().ok_or_else(|| format!("string {s:?} is not in the component"))
}

/// Gives the nodes [plan] lists their keys, carried in their offsets.
/// Returns the keyed variables by key (what `resolveVariables` would
/// find in the tree afterwards), found in the same walk.
pub fn applyKeys(component: &mut Component, plan: &KeyPlan) -> HashMap<NodeKey, VarId> {
    let mut varByKey: HashMap<NodeKey, VarId> = HashMap::default();
    component.constants.extend(plan.newConstants.iter().cloned());
    forEachNodeMut(component, &mut |n| {
        let Some(addr) = addressMut(n) else { return };
        let Some(&key) = plan.addresses.get(&addr) else { return };
        let carried = nodeKeyBase + key as i64;
        match n {
            NodeMut::Expression(e) => *expressionFileOffsetMut(e) = carried as Offset,
            NodeMut::Initializer(i) => *initializerFileOffsetMut(i) = carried as Offset,
            NodeMut::Variable(v) => {
                v.fileOffset = carried as Offset;
                varByKey.insert(key, v.id);
            }
            NodeMut::Statement(s) => {
                if let Some(o) = statementFileOffsetMut(s) {
                    *o = carried as Offset
                }
            }
            _ => {}
        }
    });
    varByKey
}

/// Every node of [component] under a member, with the member's reference
/// (a field by its field reference): what `forEachNode` reaches below the
/// members, with their names.
fn forEachMemberNode<'a>(component: &'a Component, f: &mut dyn FnMut(CnId, Node<'a>)) {
    fn root<'a>(member: CnId, n: Node<'a>, f: &mut dyn FnMut(CnId, Node<'a>)) {
        f(member, n);
        kernel::visitor::visitDescendants(n, &mut |d| f(member, d));
    }
    fn field<'a>(x: &'a Field, f: &mut dyn FnMut(CnId, Node<'a>)) {
        let m = x.fieldReference;
        for a in &x.annotations {
            root(m, Node::Expression(a), f);
        }
        if let Some(v) = &x.thisVariable {
            root(m, Node::Variable(v), f);
        }
        if let Some(i) = &x.initializer {
            root(m, Node::Expression(i), f);
        }
    }
    fn procedure<'a>(p: &'a Procedure, f: &mut dyn FnMut(CnId, Node<'a>)) {
        for a in &p.annotations {
            root(p.reference, Node::Expression(a), f);
        }
        root(p.reference, Node::FunctionNode(&p.function), f);
    }
    for library in &component.libraries {
        for c in &library.classes {
            for x in &c.fields {
                field(x, f);
            }
            for k in &c.constructors {
                for a in &k.annotations {
                    root(k.reference, Node::Expression(a), f);
                }
                for i in &k.initializers {
                    root(k.reference, Node::Initializer(i), f);
                }
                root(k.reference, Node::FunctionNode(&k.function), f);
            }
            for p in &c.procedures {
                procedure(p, f);
            }
        }
        for x in &library.extensionTypeDeclarations {
            for p in &x.procedures {
                procedure(p, f);
            }
        }
        for x in &library.fields {
            field(x, f);
        }
        for p in &library.procedures {
            procedure(p, f);
        }
    }
}

// What step final asks the analysis beyond the tree shaker's questions
// (`AnnotateKernel`'s cone specializations, `UnboxingInfoManager`'s type
// tests), answered while the analysis is alive.

/// `_getUnboxingType`.
fn unboxingType(
    analysis: &TypeFlowAnalysis,
    strings: &HashMap<&[u8], StrId>,
    inferred: &Type,
    staticType: &DartType,
    isReturn: bool,
) -> Result<UnboxingType, String> {
    if !matches!(inferred, Type::Nullable(_)) {
        let compatible = || {
            let st = fromStaticType(analysis, analysis.env, staticType, true);
            !inferred.intersection(&st, analysis).hasEmptySpecialization(analysis)
        };
        let int = TypesBuilder::getTFClass(analysis, analysis.env.coreTypes.intClass);
        if inferred.isSubtypeOf(&int) && compatible() {
            return Ok(kInt);
        }
        let double = TypesBuilder::getTFClass(analysis, analysis.env.coreTypes.doubleClass);
        if inferred.isSubtypeOf(&double) && compatible() {
            return Ok(kDouble);
        }
        if isReturn {
            if let Type::Concrete(c) = inferred {
                if let Some(shape) = &c.cls.recordShape {
                    if shape.numPositionalFields + shape.namedFields.len() == UNBOXED_RECORD_FIELDS {
                        let namedFields = shape.namedFields.iter().map(|n| internString(strings, n)).collect::<Result<Vec<_>, _>>()?;
                        return Ok(UnboxingType {
                            kind: UnboxingKind::record,
                            recordShape: Some(RecordShapeData { numPositionalFields: shape.numPositionalFields as u32, namedFields }),
                        });
                    }
                }
            }
        }
    }
    Ok(UnboxingType::kBoxed)
}

/// `UnboxingInfoManager.numRecordFieldsForReturnValueUnboxing`.
const UNBOXED_RECORD_FIELDS: usize = 2;

/// `getExternalName(coreTypes, member) != null`.
fn isNative(index: &NodeIndex, member: MemberNode) -> bool {
    let external = match member {
        MemberNode::Procedure(p) => p.flags & (1 << 2) != 0,
        MemberNode::Constructor(c) => c.flags & (1 << 1) != 0,
        MemberNode::Field(_) => false,
    };
    if !external {
        return false;
    }
    let Some(core) = index.component.libraries.iter().find(|l| index.importUri(l) == "dart:core") else { return false };
    let Some(pragma) = core.classes.iter().find(|c| index.string(c.name) == "pragma") else { return false };
    let field = |name: &str| pragma.fields.iter().find(|f| index.string(f.name.text) == name).map(|f| f.fieldReference);
    let (Some(nameField), optionsField) = (field("name"), field("options")) else { return false };
    let identity = |r: CnId| index.member(r).map(|m| m.reference()).unwrap_or(r);
    for a in member.annotations() {
        let (Expression::ConstantExpression { constant, .. } | Expression::FileUriConstantExpression { constant, .. }) = a else { continue };
        let Constant::Instance { classReference, fieldValues, .. } = &index.component.constants[*constant as usize] else { continue };
        if *classReference != pragma.reference {
            continue;
        }
        let value = |f: Option<CnId>| {
            let f = f?;
            fieldValues.iter().find(|(r, _)| identity(*r) == f).map(|(_, v)| &index.component.constants[*v as usize])
        };
        let Some(Constant::String(name)) = value(Some(nameField)) else { continue };
        if index.component.strings.get(*name) == b"vm:external-name" && matches!(value(optionsField), Some(Constant::String(_))) {
            return true;
        }
    }
    false
}

/// `UnboxingInfoManager._updateUnboxingInfoOfMember`, the analysis half.
fn unboxingFacts(
    analysis: &TypeFlowAnalysis,
    oracle: &NativeCodeOracle,
    strings: &HashMap<&[u8], StrId>,
    member: MemberNode,
) -> Result<UnboxingFacts, String> {
    let r = member.reference();
    let id = MemberId::Node(r);
    let index = analysis.env.index;
    if oracle.isDynamicallyOverriddenMember(r) {
        return Ok(UnboxingFacts::FullyBoxed);
    }
    if !analysis.isMemberUsed(&id) {
        return Ok(UnboxingFacts::Unused);
    }
    let isInstance = match member {
        MemberNode::Field(f) => f.flags & (1 << 2) == 0,
        MemberNode::Procedure(p) => p.flags & 1 == 0,
        MemberNode::Constructor(_) => false,
    };
    let cannotUnbox = isNative(index, member)
        || oracle.isMemberReferencedFromNativeCode(r)
        || oracle.isRecognizedOf(r, Some(&[PragmaRecognizedType::AsmIntrinsic, PragmaRecognizedType::Other]))?
        || oracle.hasDisableUnboxedParametersChecked(r)?
        || (isInstance && index.enclosingClass(r).is_some_and(|c| oracle.hasDynamicallyExtendableSubtypes(c)));
    if cannotUnbox {
        return Ok(UnboxingFacts::FullyBoxed);
    }
    let dynamic = DartType::Dynamic;
    match member {
        MemberNode::Field(f) => {
            let (t, _, _, _) = analysis.fieldInfo(&id).ok_or("a used field without a value")?;
            let mut args = Vec::new();
            let mut clearArgs = false;
            if f.setterReference.is_some() {
                let flags = f.flags;
                if flags & (1 << 3) != 0 || flags & (1 << 4) != 0 {
                    clearArgs = true;
                } else {
                    args.push(unboxingType(analysis, strings, &t, &f.r#type, false)?);
                }
            }
            let ret = unboxingType(analysis, strings, &t, &dynamic, true)?;
            Ok(UnboxingFacts::Typed { args, ret, clearArgs })
        }
        _ => {
            let function = member.function().unwrap();
            let (values, names) = analysis.argumentTypes(&id).ok_or("a used member without argument types")?;
            let first = numTypeParams(member) + hasReceiverArg(member, analysis.env) as usize;
            let positional = &function.positionalParameters;
            let mut args = Vec::new();
            for (i, p) in positional.iter().enumerate() {
                args.push(unboxingType(analysis, strings, &values[first + i], &p.r#type, false)?);
            }
            for (i, name) in names.iter().enumerate() {
                let p = function.namedParameters.iter().find(|p| index.string(p.name) == *name).ok_or("named parameter not found")?;
                args.push(unboxingType(analysis, strings, &values[first + positional.len() + i], &p.r#type, false)?);
            }
            let result = analysis.resultType(&id).ok_or("a used member without a result type")?;
            let ret = unboxingType(analysis, strings, &result, &dynamic, true)?;
            Ok(UnboxingFacts::Typed { args, ret, clearArgs: false })
        }
    }
}

/// The constants the analysis makes itself, by value, as equal as their
/// `{:?}` text is (a double by its bits, every NaN alike).
#[derive(PartialEq, Eq, Hash)]
enum ConstantKey {
    Bool(bool),
    Int(i64),
    Double(u64),
    String(StrId),
    StaticTearOff(CnId),
}

impl ConstantKey {
    fn of(c: &Constant) -> Option<ConstantKey> {
        Some(match c {
            Constant::Bool(b) => ConstantKey::Bool(*b),
            Constant::Int(i) => ConstantKey::Int(*i),
            Constant::Double(d) => ConstantKey::Double(if d.is_nan() { f64::NAN.to_bits() } else { d.to_bits() }),
            Constant::String(s) => ConstantKey::String(*s),
            Constant::StaticTearOff { targetReference } => ConstantKey::StaticTearOff(*targetReference),
            _ => return None,
        })
    }
}
