// Not a mirrored file: upstream's analysis results as
// tool/ci/tfa_transformer_oracle.dart dumps them (the metadata repository
// `dartvel.tfa.analysis` on the component of `analysis.dill`), read into
// [DumpedAnalysisResults], which answers [AnalysisResults] as upstream's
// `TypeFlowAnalysis` answered on that component. It lets the transformer
// port be proven against upstream's analysis before the analysis port runs.
//
// The payload, in order (the Dart tool's `writeToBinary` is the reference):
// version; the keyed nodes (kind, original offset + 1); call sites; explicit
// casts; is-tests; null tests; captured variables; local functions;
// libraries, classes and members with their flags and types; the `TFClass`es
// the types name.
use kernel::fx::{HashMap, HashSet};
use std::rc::Rc;

use kernel::ast::*;
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use super::analysis_results::*;
use super::types::{
    Closure, ConcreteKind, ConcreteType, RecordShape, RuntimeType, TFClass, TFConstant, Type, TypeAttributes,
};
use crate::metadata::{Payload, Repository};

pub const analysisDumpTag: &str = "dartvel.tfa.analysis";
pub const analysisDumpVersion: u32 = 1;

/// The repository the dump is read with.
pub fn AnalysisDumpRepository() -> Repository<AnalysisDump> {
    Repository::new(analysisDumpTag)
}

// The payload as read: plain data (the reader's repositories must be `Send`),
// turned into the analysis's types by [DumpedAnalysisResults::new].

#[derive(Debug, Clone)]
pub enum DumpType {
    Empty,
    Nullable(Box<DumpType>),
    AnyInstance,
    Unknown,
    Set(Vec<DumpConcrete>),
    Cone(u32),
    WideCone(u32),
    Concrete(Box<DumpConcrete>),
    Runtime { ty: DartType, typeArgs: Option<Vec<DumpType>> },
}

#[derive(Debug, Clone)]
pub enum DumpConcrete {
    Class { cls: u32, typeArgs: Option<(u32, Vec<DumpType>)>, constant: Option<ConstId>, closure: Option<DumpClosure> },
    Record { cls: u32, depth: u32, fieldTypes: Vec<DumpType> },
}

#[derive(Debug, Clone, PartialEq)]
pub enum DumpFunction {
    None,
    /// A local function the dump could not key (not in the tree).
    Unkeyed,
    Key(NodeKey),
}

#[derive(Debug, Clone)]
pub struct DumpClosure {
    pub member: Ref,
    pub function: DumpFunction,
}

#[derive(Debug, Clone)]
pub enum DumpCallTarget {
    Member(Ref),
    Closure(DumpClosure),
}

#[derive(Debug, Clone)]
pub struct DumpCallSite {
    pub key: NodeKey,
    pub flags: u32,
    pub resultType: Option<DumpType>,
    pub selector: u32,
    pub selectorMember: Ref,
    pub target: Option<DumpCallTarget>,
}

#[derive(Debug, Clone)]
pub struct DumpMember {
    pub member: Ref,
    pub flags: u32,
    pub fieldType: Option<DumpType>,
    pub argTypes: Option<(Vec<DumpType>, Vec<StrId>)>,
    pub unchecked: Vec<NodeKey>,
    pub resultType: Option<DumpType>,
}

#[derive(Debug, Clone)]
pub struct DumpTFClass {
    pub id: u32,
    pub classNode: Ref,
    pub recordShape: Option<(u32, Vec<StrId>)>,
    pub supertypes: Vec<u32>,
}

#[derive(Debug, Clone, Default)]
pub struct AnalysisDump {
    /// For each key: the node's kind code and its original offset.
    pub keyed: Vec<(u8, Offset)>,
    pub callSites: Vec<DumpCallSite>,
    pub explicitCasts: Vec<(NodeKey, u32)>,
    pub isTests: Vec<(NodeKey, u32)>,
    pub nullTests: Vec<(NodeKey, u32)>,
    pub captured: Vec<(NodeKey, DumpType)>,
    pub localFunctions: Vec<(NodeKey, Ref, bool)>,
    pub libraries: Vec<(Ref, u32)>,
    pub classes: Vec<(Ref, u32)>,
    pub members: Vec<DumpMember>,
    pub tfClasses: Vec<DumpTFClass>,
    /// Filled by `analysis_export` only (not in the binary form): what step
    /// final asks beyond the tree shaker, `specializeTypeCone(cls,
    /// allowWideCone: true)` by class and the unboxing facts by member.
    pub specialized: Vec<(u32, DumpType)>,
    pub unboxing: Vec<(Ref, super::unboxing_info::UnboxingFacts)>,
}

type R<T> = Result<T, ParseError>;

fn readMember(s: &mut dyn BinarySource) -> R<Ref> {
    Ok(match s.readByte()? {
        0 => None,
        _ => s.readNullableCanonicalNameReference()?,
    })
}

fn readClosure(s: &mut dyn BinarySource) -> R<DumpClosure> {
    let member = readMember(s)?;
    let function = match s.readUInt30()? {
        0 => DumpFunction::None,
        1 => DumpFunction::Unkeyed,
        k => DumpFunction::Key(k - 2),
    };
    Ok(DumpClosure { member, function })
}

fn readList<T>(s: &mut dyn BinarySource, mut f: impl FnMut(&mut dyn BinarySource) -> R<T>) -> R<Vec<T>> {
    let n = s.readUInt30()? as usize;
    let mut out = Vec::with_capacity(n.min(1 << 20));
    for _ in 0..n {
        out.push(f(s)?);
    }
    Ok(out)
}

fn readType(s: &mut dyn BinarySource) -> R<DumpType> {
    Ok(match s.readByte()? {
        0 => DumpType::Empty,
        1 => DumpType::Nullable(Box::new(readType(s)?)),
        2 => DumpType::AnyInstance,
        3 => DumpType::Unknown,
        4 => DumpType::Set(readList(s, readConcrete)?),
        5 => DumpType::Cone(s.readUInt30()?),
        6 => DumpType::WideCone(s.readUInt30()?),
        7 => DumpType::Concrete(Box::new(readConcrete(s)?)),
        8 => {
            let ty = s.readDartType()?;
            let typeArgs = match s.readByte()? {
                0 => None,
                _ => Some(readList(s, readType)?),
            };
            DumpType::Runtime { ty, typeArgs }
        }
        tag => return Err(ParseError { message: format!("analysis dump: bad type tag {tag}"), byteIndex: 0 }),
    })
}

fn readConcrete(s: &mut dyn BinarySource) -> R<DumpConcrete> {
    Ok(match s.readByte()? {
        0 => {
            let cls = s.readUInt30()?;
            let typeArgs = match s.readByte()? {
                0 => None,
                _ => {
                    let immediate = s.readUInt30()?;
                    Some((immediate, readList(s, readType)?))
                }
            };
            let flags = s.readByte()?;
            let constant = if flags & 2 != 0 { Some(s.readConstantReference()?) } else { None };
            let closure = if flags & 4 != 0 { Some(readClosure(s)?) } else { None };
            DumpConcrete::Class { cls, typeArgs, constant, closure }
        }
        1 => {
            let cls = s.readUInt30()?;
            let depth = s.readUInt30()?;
            DumpConcrete::Record { cls, depth, fieldTypes: readList(s, readType)? }
        }
        tag => return Err(ParseError { message: format!("analysis dump: bad concrete type tag {tag}"), byteIndex: 0 }),
    })
}

fn readChecks(s: &mut dyn BinarySource) -> R<Vec<(NodeKey, u32)>> {
    readList(s, |s| Ok((s.readUInt30()?, s.readByte()?)))
}

impl Payload for AnalysisDump {
    fn writeToBinary(&self, _sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        Err(WriteError("the analysis dump is read only".into()))
    }

    fn readFromBinary(s: &mut dyn BinarySource) -> R<Self> {
        let version = s.readUInt30()?;
        if version != analysisDumpVersion {
            return Err(ParseError { message: format!("analysis dump version {version}, expected {analysisDumpVersion}"), byteIndex: 0 });
        }
        let keyed = readList(s, |s| Ok((s.readByte()? as u8, s.readUInt30()? as Offset - 1)))?;
        let callSites = readList(s, |s| {
            let key = s.readUInt30()?;
            let flags = s.readByte()?;
            let resultType = match s.readByte()? {
                0 => None,
                _ => Some(readType(s)?),
            };
            let selector = s.readByte()?;
            let selectorMember = if selector <= 1 { readMember(s)? } else { None };
            let target = match s.readByte()? {
                0 => None,
                1 => Some(DumpCallTarget::Member(readMember(s)?)),
                _ => Some(DumpCallTarget::Closure(readClosure(s)?)),
            };
            Ok(DumpCallSite { key, flags, resultType, selector, selectorMember, target })
        })?;
        let explicitCasts = readChecks(s)?;
        let isTests = readChecks(s)?;
        let nullTests = readChecks(s)?;
        let captured = readList(s, |s| Ok((s.readUInt30()?, readType(s)?)))?;
        let localFunctions = readList(s, |s| Ok((s.readUInt30()?, readMember(s)?, s.readByte()? != 0)))?;
        let libraries = readList(s, |s| Ok((s.readNullableCanonicalNameReference()?, s.readByte()?)))?;
        let classes = readList(s, |s| Ok((s.readNullableCanonicalNameReference()?, s.readByte()?)))?;
        let members = readList(s, |s| {
            let member = readMember(s)?;
            let flags = s.readUInt30()?;
            let mut m = DumpMember { member, flags, fieldType: None, argTypes: None, unchecked: vec![], resultType: None };
            if flags & flagUsed != 0 {
                // A used field writes its type, anything else its argument
                // types, unchecked parameters and result type.
                if flags & flagField != 0 {
                    m.fieldType = Some(readType(s)?);
                } else {
                    let values = readList(s, readType)?;
                    let names = readList(s, |s| s.readStringReference())?;
                    m.argTypes = Some((values, names));
                    m.unchecked = readList(s, |s| Ok(s.readUInt30()? - 1))?;
                    m.resultType = Some(readType(s)?);
                }
            }
            Ok(m)
        })?;
        let tfClasses = readList(s, |s| {
            let id = s.readUInt30()?;
            let classNode = s.readNullableCanonicalNameReference()?;
            let recordShape = match s.readByte()? {
                0 => None,
                _ => {
                    let positional = s.readUInt30()?;
                    Some((positional, readList(s, |s| s.readStringReference())?))
                }
            };
            let supertypes = readList(s, |s| s.readUInt30())?;
            Ok(DumpTFClass { id, classNode, recordShape, supertypes })
        })?;
        Ok(AnalysisDump {
            keyed,
            callSites,
            explicitCasts,
            isTests,
            nullTests,
            captured,
            localFunctions,
            libraries,
            classes,
            members,
            tfClasses,
            ..Default::default()
        })
    }
}

/// The kind code the Dart tool gives [KeyedNodeKind].
pub fn kindFromCode(code: u8) -> KeyedNodeKind {
    use KeyedNodeKind::*;
    const KINDS: [KeyedNodeKind; 31] = [
        InstanceInvocation,
        DynamicInvocation,
        LocalFunctionInvocation,
        FunctionInvocation,
        EqualsCall,
        EqualsNull,
        InstanceGet,
        InstanceTearOff,
        DynamicGet,
        RecordIndexGet,
        RecordNameGet,
        InstanceSet,
        DynamicSet,
        SuperMethodInvocation,
        SuperPropertyGet,
        SuperPropertySet,
        StaticInvocation,
        StaticGet,
        StaticSet,
        StaticTearOff,
        ConstructorInvocation,
        RedirectingInitializer,
        SuperInitializer,
        FieldInitializer,
        IsExpression,
        AsExpression,
        NullCheck,
        FunctionExpression,
        FunctionDeclaration,
        Variable,
        Other,
    ];
    KINDS.get(code as usize).copied().unwrap_or(Other)
}

/// Upstream's analysis results on one component (see the top of the file).
pub struct DumpedAnalysisResults {
    /// The kind and original offset of every key.
    pub keyed: Vec<(KeyedNodeKind, Offset)>,
    callSites: HashMap<NodeKey, CallSite>,
    explicitCasts: HashMap<NodeKey, TypeCheck>,
    isTests: HashMap<NodeKey, TypeCheck>,
    nullTests: HashMap<NodeKey, NullTest>,
    capturedByKey: HashMap<NodeKey, Type>,
    captured: HashMap<VarId, Type>,
    localFunctions: HashMap<(CnId, NodeKey), bool>,
    allocated: HashSet<CnId>,
    classFlags: HashMap<CnId, u32>,
    libraryFlags: HashMap<CnId, u32>,
    members: HashMap<CnId, u32>,
    fieldTypes: HashMap<CnId, Type>,
    argTypes: HashMap<CnId, ArgTypes>,
    uncheckedByKey: HashMap<CnId, Vec<NodeKey>>,
    unchecked: HashMap<CnId, Vec<VarId>>,
    resultTypes: HashMap<CnId, Type>,
    tfClassById: HashMap<u32, Rc<TFClass>>,
    tfClassByNode: HashMap<CnId, Rc<TFClass>>,
    /// By TFClass id (record classes share their class node).
    specialized: HashMap<i64, Type>,
    unboxingFacts: HashMap<CnId, super::unboxing_info::UnboxingFacts>,
    /// `VarId`s of the keyed variables, once resolved.
    pub varByKey: HashMap<NodeKey, VarId>,
}

pub const flagUsed: u32 = 1;
pub const flagFieldInitializer: u32 = 2;
pub const flagFieldGetter: u32 = 4;
pub const flagFieldSetter: u32 = 8;
pub const flagTearOff: u32 = 1 << 4;
pub const flagCalledDynamically: u32 = 1 << 5;
pub const flagGetterCalledDynamically: u32 = 1 << 6;
pub const flagCalledViaThis: u32 = 1 << 7;
pub const flagCalledNotViaThis: u32 = 1 << 8;
pub const flagNative: u32 = 1 << 9;
pub const flagRecognized: u32 = 1 << 10;
pub const flagDynamicallyOverridden: u32 = 1 << 11;
pub const flagDisableUnboxed: u32 = 1 << 12;
pub const flagField: u32 = 1 << 13;

impl DumpedAnalysisResults {
    /// Turns the dump of [component] into results.
    pub fn new(dump: &AnalysisDump, component: &Component) -> Self {
        let mut tfClassById = HashMap::default();
        let mut tfClassByNode = HashMap::default();
        for c in &dump.tfClasses {
            let shape = c.recordShape.as_ref().map(|(positional, named)| RecordShape {
                numPositionalFields: *positional as usize,
                namedFields: named.iter().map(|n| String::from_utf8_lossy(component.strings.get(*n)).into_owned()).collect(),
            });
            let cls = Rc::new(TFClass::new(
                c.id as i64,
                c.classNode.unwrap_or(0),
                c.supertypes.iter().map(|s| *s as i64),
                shape,
                String::new(),
            ));
            if let Some(node) = c.classNode {
                if c.recordShape.is_none() {
                    tfClassByNode.insert(node, cls.clone());
                }
            }
            tfClassById.insert(c.id, cls);
        }
        let mut results = DumpedAnalysisResults {
            keyed: dump.keyed.iter().map(|(k, o)| (kindFromCode(*k), *o)).collect(),
            callSites: HashMap::default(),
            explicitCasts: HashMap::default(),
            isTests: HashMap::default(),
            nullTests: HashMap::default(),
            capturedByKey: HashMap::default(),
            captured: HashMap::default(),
            localFunctions: HashMap::default(),
            allocated: HashSet::default(),
            classFlags: HashMap::default(),
            libraryFlags: HashMap::default(),
            members: HashMap::default(),
            fieldTypes: HashMap::default(),
            argTypes: HashMap::default(),
            uncheckedByKey: HashMap::default(),
            unchecked: HashMap::default(),
            resultTypes: HashMap::default(),
            tfClassById,
            tfClassByNode,
            specialized: HashMap::default(),
            unboxingFacts: HashMap::default(),
            varByKey: HashMap::default(),
        };
        for (cls, t) in &dump.specialized {
            let t = results.convert(t);
            results.specialized.insert(*cls as i64, t);
        }
        for (m, f) in &dump.unboxing {
            results.unboxingFacts.insert(m.unwrap_or(0), f.clone());
        }
        for site in &dump.callSites {
            let selector = match site.selector {
                0 => CallSiteSelector::Direct(site.selectorMember.unwrap_or(0)),
                1 => CallSiteSelector::Interface(site.selectorMember.unwrap_or(0)),
                2 => CallSiteSelector::Dynamic,
                _ => CallSiteSelector::Function,
            };
            let monomorphicTarget = site.target.as_ref().map(|t| match t {
                DumpCallTarget::Member(m) => CallTarget::Member(m.unwrap_or(0)),
                DumpCallTarget::Closure(c) => CallTarget::ClosureCall(results.closure(c)),
            });
            let resultType = site.resultType.as_ref().map(|t| results.convert(t)).unwrap_or(Type::Empty);
            let f = site.flags;
            results.callSites.insert(
                site.key,
                CallSite {
                    isReachable: f & 1 != 0,
                    useCheckedEntry: f & 2 != 0,
                    receiverMayBeInt: f & 4 != 0,
                    isResultUsed: f & 8 != 0,
                    isNullableReceiver: f & 16 != 0,
                    isPolymorphic: f & 32 != 0,
                    resultType,
                    selector,
                    monomorphicTarget,
                },
            );
        }
        let check = |f: u32| TypeCheck { alwaysPass: f & 1 != 0, alwaysFail: f & 2 != 0 };
        results.explicitCasts = dump.explicitCasts.iter().map(|(k, f)| (*k, check(*f))).collect();
        results.isTests = dump.isTests.iter().map(|(k, f)| (*k, check(*f))).collect();
        results.nullTests = dump
            .nullTests
            .iter()
            .map(|(k, f)| (*k, NullTest { isAlwaysNull: f & 1 != 0, isAlwaysNotNull: f & 2 != 0 }))
            .collect();
        for (k, t) in &dump.captured {
            let t = results.convert(t);
            results.capturedByKey.insert(*k, t);
        }
        for (k, member, used) in &dump.localFunctions {
            if let Some(m) = member {
                results.localFunctions.insert((*m, *k), *used);
            }
        }
        for (library, flags) in &dump.libraries {
            if let Some(l) = library {
                results.libraryFlags.insert(*l, *flags);
            }
        }
        for (class, flags) in &dump.classes {
            if let Some(c) = class {
                results.classFlags.insert(*c, *flags);
                if flags & 1 != 0 {
                    results.allocated.insert(*c);
                }
            }
        }
        for m in &dump.members {
            let Some(member) = m.member else { continue };
            results.members.insert(member, m.flags);
            if let Some(t) = &m.fieldType {
                let t = results.convert(t);
                results.fieldTypes.insert(member, t);
            }
            if let Some((values, names)) = &m.argTypes {
                let values = values.iter().map(|t| results.convert(t)).collect();
                let names = names.iter().map(|n| String::from_utf8_lossy(component.strings.get(*n)).into_owned()).collect();
                results.argTypes.insert(member, ArgTypes { values, names });
                results.uncheckedByKey.insert(member, m.unchecked.clone());
            }
            if let Some(t) = &m.resultType {
                let t = results.convert(t);
                results.resultTypes.insert(member, t);
            }
        }
        results
    }

    /// Resolves the keyed variables' `VarId`s from the tree (each keyed
    /// variable carries its key in its offset).
    pub fn resolveVariables(&mut self, component: &Component) {
        let mut varByKey = HashMap::default();
        crate::transformations::type_flow::keys::forEachVariable(component, &mut |v: &Variable| {
            if v.fileOffset >= nodeKeyBase {
                varByKey.insert((v.fileOffset - nodeKeyBase) as NodeKey, v.id);
            }
        });
        self.resolveVariablesWith(varByKey);
    }

    /// [resolveVariables] with the variables by key already known (as
    /// [applyKeys] finds them while it keys them).
    pub fn resolveVariablesWith(&mut self, varByKey: HashMap<NodeKey, VarId>) {
        self.captured = self.capturedByKey.iter().filter_map(|(k, t)| varByKey.get(k).map(|v| (*v, t.clone()))).collect();
        self.unchecked = self
            .uncheckedByKey
            .iter()
            .map(|(m, keys)| (*m, keys.iter().filter_map(|k| varByKey.get(k).copied()).collect()))
            .collect();
        self.varByKey = varByKey;
    }

    fn closure(&self, c: &DumpClosure) -> Closure {
        Closure {
            member: c.member.unwrap_or(0),
            function: match c.function {
                DumpFunction::None => None,
                DumpFunction::Unkeyed => Some((usize::MAX, String::new())),
                DumpFunction::Key(k) => Some((k as usize, String::new())),
            },
        }
    }

    fn tfClass(&self, id: u32) -> Rc<TFClass> {
        self.tfClassById.get(&id).cloned().expect("analysis dump: unknown TFClass")
    }

    fn convert(&self, t: &DumpType) -> Type {
        match t {
            DumpType::Empty => Type::Empty,
            DumpType::Nullable(b) => Type::Nullable(std::rc::Rc::new(self.convert(b))),
            DumpType::AnyInstance => Type::AnyInstance,
            DumpType::Unknown => Type::Unknown,
            DumpType::Set(types) => Type::Set(Rc::new(types.iter().map(|c| self.convertConcrete(c)).collect())),
            DumpType::Cone(id) => Type::Cone(self.tfClass(*id)),
            DumpType::WideCone(id) => Type::WideCone(self.tfClass(*id)),
            DumpType::Concrete(c) => Type::Concrete(Rc::new(self.convertConcrete(c))),
            DumpType::Runtime { ty, typeArgs } => {
                let numImmediateTypeArgs = match ty {
                    DartType::FutureOr { .. } => 1,
                    _ => 0,
                };
                Type::Runtime(Rc::new(RuntimeType {
                    type_: ty.clone(),
                    typeArgs: typeArgs.as_ref().map(|a| a.iter().map(|t| self.convert(t)).collect()),
                    numImmediateTypeArgs,
                }))
            }
        }
    }

    fn convertConcrete(&self, c: &DumpConcrete) -> ConcreteType {
        match c {
            DumpConcrete::Class { cls, typeArgs, constant, closure } => {
                let attributes = if constant.is_some() || closure.is_some() {
                    Some(Rc::new(TypeAttributes {
                        constant: constant.map(TFConstant::Table),
                        closure: closure.as_ref().map(|c| self.closure(c)),
                    }))
                } else {
                    None
                };
                let (numImmediateTypeArgs, typeArgs) = match typeArgs {
                    None => (0, None),
                    Some((n, args)) => (*n as usize, Some(args.iter().map(|t| self.convert(t)).collect())),
                };
                ConcreteType { hashCache: Default::default(), cls: self.tfClass(*cls), kind: ConcreteKind::Class { numImmediateTypeArgs, typeArgs, attributes } }
            }
            DumpConcrete::Record { cls, depth, fieldTypes } => ConcreteType {
                hashCache: Default::default(),
                cls: self.tfClass(*cls),
                kind: ConcreteKind::Record {
                    fieldTypes: fieldTypes.iter().map(|t| self.convert(t)).collect(),
                    depth: *depth as usize,
                    isRaw: false,
                },
            },
        }
    }

    fn memberFlags(&self, member: CnId) -> u32 {
        self.members.get(&member).copied().unwrap_or(0)
    }

    pub fn callSiteCount(&self) -> usize {
        self.callSites.len()
    }
}

/// [KeyedNodeKind] of a node, for the lookup checks.
fn kindMatches(expected: KeyedNodeKind, actual: KeyedNodeKind) -> bool {
    expected == actual
}

impl AnalysisResults for DumpedAnalysisResults {
    fn callSite(&self, key: NodeKey, kind: KeyedNodeKind) -> Option<&CallSite> {
        let (keyedKind, _) = self.keyed.get(key as usize)?;
        if !kindMatches(*keyedKind, kind) {
            return None;
        }
        self.callSites.get(&key)
    }
    fn explicitCast(&self, key: NodeKey) -> Option<TypeCheck> {
        match self.keyed.get(key as usize) {
            Some((KeyedNodeKind::AsExpression, _)) => self.explicitCasts.get(&key).copied(),
            _ => None,
        }
    }
    fn isTest(&self, key: NodeKey) -> Option<TypeCheck> {
        match self.keyed.get(key as usize) {
            Some((KeyedNodeKind::IsExpression, _)) => self.isTests.get(&key).copied(),
            _ => None,
        }
    }
    fn nullTest(&self, key: NodeKey, kind: KeyedNodeKind) -> Option<NullTest> {
        let (keyedKind, _) = self.keyed.get(key as usize)?;
        if *keyedKind != kind {
            return None;
        }
        self.nullTests.get(&key).copied()
    }
    fn capturedVariableType(&self, variable: VarId) -> Option<&Type> {
        self.captured.get(&variable)
    }
    fn isLocalFunctionUsed(&self, enclosingMember: CnId, function: NodeKey) -> bool {
        self.localFunctions.get(&(enclosingMember, function)).copied().unwrap_or(false)
    }
    fn isClassAllocated(&self, class: CnId) -> bool {
        self.allocated.contains(&class)
    }
    fn isMemberUsed(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagUsed != 0
    }
    fn isFieldInitializerUsed(&self, field: CnId) -> bool {
        self.memberFlags(field) & flagFieldInitializer != 0
    }
    fn isFieldGetterUsed(&self, field: CnId) -> bool {
        self.memberFlags(field) & flagFieldGetter != 0
    }
    fn isFieldSetterUsed(&self, field: CnId) -> bool {
        self.memberFlags(field) & flagFieldSetter != 0
    }
    fn fieldType(&self, field: CnId) -> Option<&Type> {
        self.fieldTypes.get(&field)
    }
    fn argumentTypes(&self, member: CnId) -> Option<&ArgTypes> {
        self.argTypes.get(&member)
    }
    fn argumentType(&self, _member: CnId, _parameter: VarId) -> Option<Type> {
        // Needs the parameter's position in the member's summary; comes
        // with the signature shaker.
        None
    }
    fn uncheckedParameters(&self, member: CnId) -> Option<&[VarId]> {
        self.unchecked.get(&member).map(|v| v.as_slice())
    }
    fn resultType(&self, member: CnId) -> Option<&Type> {
        self.resultTypes.get(&member)
    }
    fn isTearOffTaken(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagTearOff != 0
    }
    fn isCalledDynamically(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagCalledDynamically != 0
    }
    fn isGetterCalledDynamically(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagGetterCalledDynamically != 0
    }
    fn isCalledViaThis(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagCalledViaThis != 0
    }
    fn isCalledNotViaThis(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagCalledNotViaThis != 0
    }
    fn getClosureByCallMethod(&self, member: &CallTarget) -> Option<Closure> {
        match member {
            CallTarget::ClosureCall(c) => Some(c.clone()),
            CallTarget::Member(_) => None,
        }
    }
    fn adjustFunctionParameters(&mut self, _member: CnId, _parameters: &[VarId]) {
        // Comes with the signature shaker.
    }
    fn getTFClass(&self, class: CnId) -> Rc<TFClass> {
        self.tfClassByNode.get(&class).cloned().expect("analysis dump: class has no TFClass")
    }
    fn specializeTypeCone(&self, base: &Rc<TFClass>, allowWideCone: bool) -> Type {
        // Exported for `allowWideCone: true` (what AnnotateKernel asks); a
        // dump read from upstream has none, and leaves the cone as it is.
        assert!(allowWideCone, "specializeTypeCone(allowWideCone: false) is not exported");
        self.specialized.get(&base.id).cloned().unwrap_or_else(|| Type::Cone(base.clone()))
    }
    fn nativeCodeOracle(&self) -> &dyn NativeCodeOracleResults {
        self
    }
}

impl NativeCodeOracleResults for DumpedAnalysisResults {
    fn isLibraryReferencedFromNativeCode(&self, library: CnId) -> bool {
        self.libraryFlags.get(&library).copied().unwrap_or(0) & 1 != 0
    }
    fn isClassReferencedFromNativeCode(&self, class: CnId) -> bool {
        self.classFlags.get(&class).copied().unwrap_or(0) & 2 != 0
    }
    fn isClassWithPersistentShape(&self, class: CnId) -> bool {
        self.classFlags.get(&class).copied().unwrap_or(0) & 4 != 0
    }
    fn isMemberReferencedFromNativeCode(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagNative != 0
    }
    fn isRecognized(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagRecognized != 0
    }
    fn isDynamicallyOverriddenMember(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagDynamicallyOverridden != 0
    }
    fn hasDisableUnboxedParameters(&self, member: CnId) -> bool {
        self.memberFlags(member) & flagDisableUnboxed != 0
    }
}

impl DumpedAnalysisResults {
    /// What `UnboxingInfoManager` asks the analysis about [member] (a
    /// member the analysis did not know, such as an accessor the tree
    /// shaker made, is unused).
    pub fn unboxingFacts(&self, member: CnId) -> super::unboxing_info::UnboxingFacts {
        self.unboxingFacts.get(&member).cloned().unwrap_or(super::unboxing_info::UnboxingFacts::Unused)
    }
}

impl DumpedAnalysisResults {
    /// `Summary.adjustFunctionParameters` after the signature shaker moved
    /// or removed [member]'s parameters: the argument types by name in the
    /// new order (the summary keeps only its parameters, so no parameter
    /// is unchecked any more), and the unboxing facts the same way.
    pub fn adjustFunctionParameters(&mut self, member: CnId, implicit: usize, oldPositional: &[String], newPositional: &[String], newNamed: &[String]) -> Result<(), String> {
        let Some(args) = self.argTypes.get_mut(&member) else { return Ok(()) };
        let oldNames: Vec<String> = oldPositional.iter().chain(args.names.iter()).cloned().collect();
        let byName = |values: &[Type], name: &String| -> Result<Type, String> {
            let i = oldNames.iter().position(|n| n == name).ok_or_else(|| format!("parameter {name} is not in the summary"))?;
            Ok(values[implicit + i].clone())
        };
        let mut values: Vec<Type> = args.values[..implicit].to_vec();
        for n in newPositional.iter().chain(newNamed.iter()) {
            values.push(byName(&args.values, n)?);
        }
        args.values = values;
        args.names = newNamed.to_vec();
        self.unchecked.insert(member, Vec::new());
        if let Some(super::unboxing_info::UnboxingFacts::Typed { args: facts, .. }) = self.unboxingFacts.get_mut(&member) {
            let mut moved = Vec::new();
            for n in newPositional.iter().chain(newNamed.iter()) {
                let i = oldNames.iter().position(|x| x == n).unwrap();
                moved.push(facts.get(i).cloned().ok_or("unboxing facts shorter than the parameters")?);
            }
            *facts = moved;
        }
        Ok(())
    }
}
