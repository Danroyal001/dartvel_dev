// Port of lib/transformations/type_flow/native_code.dart: the entry points
// pragmas declare (`PragmaEntryPointsVisitor`), what native code is known to
// reach (`NativeCodeOracle`) and `UsedFieldsCollector`.
// `NativeCodeOracle.handleNativeProcedure` is in summary_collector.rs
// (`nativeProcedureType`), where the collector calls it.
//
// The visitor does not call its listener as it goes: it returns what it
// would have told the listener, in order ([EntryPointEvent]), and the
// caller replays it. Nothing the visitor does depends on what the listener
// answers (upstream discards the `ConcreteType` `addAllocatedClass` gives
// back), so replaying afterwards is the same as calling during the walk.
//
// Upstream throws a string on a misplaced pragma; here that is an `Err`
// with the same text (the stage then declines). `@RecordUse` (package:meta)
// is not ported: `record_use.isBeingRecorded` answers false for every node
// unless some declaration carries a `RecordUse` annotation, and in that case
// the visitor returns an `Err` rather than answer.
use kernel::fx::HashSet;

use kernel::ast::*;
use kernel::reference_index::{MemberNode, NodeIndex};

use super::analysis_results::NativeCodeOracleResults;
use super::calls::CallKind;
use crate::modular::transformations::pragma::{ConstantPragmaAnnotationParser, ParsedPragma, PragmaEntryPointType, PragmaRecognizedType};

const classFlagAbstract: u32 = 1 << 0;
const procFlagStatic: u32 = 1 << 0;
const procFlagAbstract: u32 = 1 << 1;
const fieldFlagStatic: u32 = 1 << 2;

/// A selector the visitor adds a raw call by: `DirectSelector` or
/// `InterfaceSelector` of [member] (a field by its field reference).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RawCall {
    Direct { member: CnId, callKind: CallKind },
    Interface { member: CnId, callKind: CallKind },
}

/// What `PragmaEntryPointsVisitor` tells its `EntryPointsListener`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EntryPointEvent {
    AddRawCall(RawCall),
    AddAllocatedClass(CnId),
    AddDynamicallyExtendableClass(CnId),
    RecordMemberCalledDynamically { member: CnId, isGetter: bool },
}

/// `NativeCodeOracle`.
pub struct NativeCodeOracle<'a> {
    index: &'a NodeIndex<'a>,
    matcher: ConstantPragmaAnnotationParser<'a>,
    pub membersReferencedFromNativeCode: HashSet<CnId>,
    pub dynamicallyOverriddenMembers: HashSet<CnId>,
    pub classesReferencedFromNativeCode: HashSet<CnId>,
    pub classesWithPersistentShape: HashSet<CnId>,
    pub classesWithDynamicallyExtendableSubtypes: HashSet<CnId>,
    pub librariesReferencedFromNativeCode: HashSet<CnId>,
}

impl<'a> NativeCodeOracle<'a> {
    pub fn new(index: &'a NodeIndex<'a>) -> Self {
        NativeCodeOracle {
            index,
            matcher: ConstantPragmaAnnotationParser::new(index),
            membersReferencedFromNativeCode: HashSet::default(),
            dynamicallyOverriddenMembers: HashSet::default(),
            classesReferencedFromNativeCode: HashSet::default(),
            classesWithPersistentShape: HashSet::default(),
            classesWithDynamicallyExtendableSubtypes: HashSet::default(),
            librariesReferencedFromNativeCode: HashSet::default(),
        }
    }

    pub fn matcher(&self) -> &ConstantPragmaAnnotationParser<'a> {
        &self.matcher
    }

    /// A member by its canonical reference (a field's getter or setter
    /// reference names the field).
    fn canonical(&self, member: CnId) -> CnId {
        self.index.member(member).map(|m| m.reference()).unwrap_or(member)
    }

    pub fn setMemberReferencedFromNativeCode(&mut self, member: CnId) {
        let m = self.canonical(member);
        self.membersReferencedFromNativeCode.insert(m);
    }

    pub fn hasDynamicallyExtendableSubtypes(&self, class: CnId) -> bool {
        self.classesWithDynamicallyExtendableSubtypes.contains(&class)
    }

    /// `recognizedType`.
    pub fn recognizedType(&self, member: CnId) -> Result<Option<PragmaRecognizedType>, String> {
        let Some(m) = self.index.member(member) else { return Ok(None) };
        for a in m.annotations() {
            if let Some(ParsedPragma::Recognized(t)) = self.matcher.parsePragma(a)? {
                return Ok(Some(t));
            }
        }
        Ok(None)
    }

    /// `isRecognized(member, expectedTypes)`.
    pub fn isRecognizedOf(&self, member: CnId, expectedTypes: Option<&[PragmaRecognizedType]>) -> Result<bool, String> {
        Ok(match self.recognizedType(member)? {
            Some(t) => expectedTypes.is_none_or(|e| e.contains(&t)),
            None => false,
        })
    }

    /// `hasDisableUnboxedParameters`.
    pub fn hasDisableUnboxedParametersChecked(&self, member: CnId) -> Result<bool, String> {
        let Some(m) = self.index.member(member) else { return Ok(false) };
        for a in m.annotations() {
            if let Some(ParsedPragma::DisableUnboxedParameters) = self.matcher.parsePragma(a)? {
                let library = self.index.enclosingLibrary(member).expect("library");
                if !self.index.importUri(library).starts_with("dart:") {
                    return Err("ERROR: Cannot use @pragma(vm:disable-unboxed-parameters) outside core libraries.".into());
                }
                return Ok(true);
            }
        }
        Ok(false)
    }

    /// `UsedFieldsCollector` with `setMemberReferencedFromNativeCode` as its
    /// callback, on one annotation constant. [visited] and [visitedClasses]
    /// are the collector's (one per summary collector).
    pub fn markFieldsOfConstantAsUsed(&mut self, constant: ConstId, visited: &mut HashSet<ConstId>, visitedClasses: &mut HashSet<CnId>) {
        let constants = &self.index.component.constants;
        let mut stack = vec![constant];
        // `defaultConstant` is a pre-order walk: a constant's children are
        // visited before its own fields are reported. The set of fields
        // reported does not depend on the order, only on what is reached.
        while let Some(c) = stack.pop() {
            if !visited.insert(c) {
                continue;
            }
            let value = &constants[c as usize];
            let mut children: Vec<ConstId> = Vec::new();
            match value {
                Constant::Map { entries, .. } => {
                    for (k, v) in entries {
                        children.push(*k);
                        children.push(*v);
                    }
                }
                Constant::List { entries, .. } | Constant::Set { entries, .. } => children.extend(entries.iter().copied()),
                Constant::Record { positional, named, .. } => {
                    children.extend(positional.iter().copied());
                    children.extend(named.iter().map(|(_, v)| *v));
                }
                Constant::Instance { fieldValues, .. } => children.extend(fieldValues.iter().map(|(_, v)| *v)),
                Constant::Instantiation { tearOffConstant, .. } => children.push(*tearOffConstant),
                Constant::TypedefTearOff { tearOffConstant, .. } => children.push(*tearOffConstant),
                _ => {}
            }
            if let Constant::Instance { classReference, fieldValues, .. } = value {
                if visitedClasses.insert(*classReference) {
                    for (f, _) in fieldValues {
                        let m = self.canonical(*f);
                        self.membersReferencedFromNativeCode.insert(m);
                    }
                }
            }
            for child in children.into_iter().rev() {
                stack.push(child);
            }
        }
    }
}

impl NativeCodeOracleResults for NativeCodeOracle<'_> {
    fn isLibraryReferencedFromNativeCode(&self, library: CnId) -> bool {
        self.librariesReferencedFromNativeCode.contains(&library)
    }
    fn isClassReferencedFromNativeCode(&self, class: CnId) -> bool {
        self.classesReferencedFromNativeCode.contains(&class)
    }
    fn isClassWithPersistentShape(&self, class: CnId) -> bool {
        self.classesWithPersistentShape.contains(&class)
    }
    fn isMemberReferencedFromNativeCode(&self, member: CnId) -> bool {
        self.membersReferencedFromNativeCode.contains(&self.canonical(member))
    }
    fn isRecognized(&self, member: CnId) -> bool {
        self.isRecognizedOf(member, None).unwrap_or_else(|e| panic!("{e}"))
    }
    fn isDynamicallyOverriddenMember(&self, member: CnId) -> bool {
        self.dynamicallyOverriddenMembers.contains(&self.canonical(member))
    }
    fn hasDisableUnboxedParameters(&self, member: CnId) -> bool {
        self.hasDisableUnboxedParametersChecked(member).unwrap_or_else(|e| panic!("{e}"))
    }
}

const referenceToDocumentation: &str =
    "See https://github.com/dart-lang/sdk/blob/master/runtime/docs/compiler/aot/entry_point_pragma.md.";

/// `record_use.isRecordUse` on an annotation.
fn isRecordUseAnnotation(index: &NodeIndex, annotation: &Expression) -> bool {
    let constant = match annotation {
        Expression::ConstantExpression { constant, .. } | Expression::FileUriConstantExpression { constant, .. } => *constant,
        _ => return false,
    };
    let Constant::Instance { classReference, .. } = &index.component.constants[constant as usize] else { return false };
    let Some(cls) = index.class(*classReference) else { return false };
    index.string(cls.name) == "RecordUse"
        && index.classLibrary(*classReference).is_some_and(|l| index.importUri(l) == "package:meta/meta.dart")
}

/// Whether any declaration carries `@RecordUse()`, the one case where
/// `isBeingRecorded` can answer true.
pub fn anyRecordUseAnnotation(index: &NodeIndex) -> bool {
    let has = |list: &[Expression]| list.iter().any(|a| isRecordUseAnnotation(index, a));
    for library in &index.component.libraries {
        if has(&library.annotations) {
            return true;
        }
        if library.typedefs.iter().any(|t| has(&t.annotations)) || library.extensions.iter().any(|e| has(&e.annotations)) {
            return true;
        }
        for e in &library.extensionTypeDeclarations {
            if has(&e.annotations) || e.procedures.iter().any(|p| has(&p.annotations)) {
                return true;
            }
        }
        if library.procedures.iter().any(|p| has(&p.annotations)) || library.fields.iter().any(|f| has(&f.annotations)) {
            return true;
        }
        for c in &library.classes {
            if has(&c.annotations)
                || c.procedures.iter().any(|p| has(&p.annotations))
                || c.fields.iter().any(|f| has(&f.annotations))
                || c.constructors.iter().any(|k| has(&k.annotations))
            {
                return true;
            }
        }
    }
    false
}

/// `PragmaEntryPointsVisitor`, run over the whole component
/// (`component.accept(visitor)`).
pub fn visitEntryPoints(index: &NodeIndex, oracle: &mut NativeCodeOracle) -> Result<Vec<EntryPointEvent>, String> {
    if anyRecordUseAnnotation(index) {
        return Err("@RecordUse is not ported (record_use.isBeingRecorded)".into());
    }
    let mut v = PragmaEntryPointsVisitor { index, events: Vec::new() };
    for library in &index.component.libraries {
        v.visitLibrary(library, oracle)?;
    }
    Ok(v.events)
}

struct PragmaEntryPointsVisitor<'a> {
    index: &'a NodeIndex<'a>,
    events: Vec<EntryPointEvent>,
}

impl<'a> PragmaEntryPointsVisitor<'a> {
    /// `entryPointTypesFromPragmas`.
    fn entryPointTypesFromPragmas(&self, oracle: &NativeCodeOracle, annotations: &[Expression]) -> Result<Vec<PragmaEntryPointType>, String> {
        let mut types = Vec::new();
        for a in annotations {
            if let Some(ParsedPragma::EntryPoint(t)) = oracle.matcher.parsePragma(a)? {
                types.push(t);
            }
        }
        Ok(types)
    }

    fn describe(&self, reference: CnId) -> String {
        self.index.canonicalNameText(reference)
    }

    fn visitLibrary(&mut self, library: &'a Library, oracle: &mut NativeCodeOracle) -> Result<(), String> {
        for t in self.entryPointTypesFromPragmas(oracle, &library.annotations)? {
            if t == PragmaEntryPointType::Default {
                oracle.librariesReferencedFromNativeCode.insert(library.reference);
            } else {
                return Err(format!(
                    "Error: The argument to an entry-point pragma annotation on a library must evaluate to null, true, or false.\n{referenceToDocumentation}"
                ));
            }
        }
        // `Library.visitChildren`: typedefs and extensions have no members
        // the visitor looks at.
        for c in &library.classes {
            self.visitClass(c, oracle)?;
        }
        for e in &library.extensionTypeDeclarations {
            for p in &e.procedures {
                self.visitProcedure(p, oracle)?;
            }
        }
        for p in &library.procedures {
            self.visitProcedure(p, oracle)?;
        }
        for f in &library.fields {
            self.visitField(f, oracle)?;
        }
        Ok(())
    }

    fn visitClass(&mut self, klass: &'a Class, oracle: &mut NativeCodeOracle) -> Result<(), String> {
        for t in self.entryPointTypesFromPragmas(oracle, &klass.annotations)? {
            match t {
                PragmaEntryPointType::Default => {
                    if klass.flags & classFlagAbstract == 0 {
                        self.events.push(EntryPointEvent::AddAllocatedClass(klass.reference));
                    }
                    oracle.classesReferencedFromNativeCode.insert(klass.reference);
                }
                PragmaEntryPointType::Extendable => {
                    self.events.push(EntryPointEvent::AddDynamicallyExtendableClass(klass.reference));
                    oracle.classesReferencedFromNativeCode.insert(klass.reference);
                    oracle.classesWithDynamicallyExtendableSubtypes.insert(klass.reference);
                }
                PragmaEntryPointType::ImplicitlyExtendable => {
                    oracle.classesWithDynamicallyExtendableSubtypes.insert(klass.reference);
                }
                PragmaEntryPointType::CanBeUsedAsType => {
                    oracle.classesReferencedFromNativeCode.insert(klass.reference);
                }
                _ => {
                    return Err(format!(
                        "Error: The argument to an entry-point pragma annotation on a class must evaluate to null, true, or false.\n{referenceToDocumentation}"
                    ));
                }
            }
        }
        // `Class.visitChildren`: constructors, procedures, fields.
        for c in &klass.constructors {
            self.visitConstructor(klass, c, oracle)?;
        }
        for p in &klass.procedures {
            self.visitProcedure(p, oracle)?;
        }
        for f in &klass.fields {
            self.visitField(f, oracle)?;
        }
        Ok(())
    }

    fn visitProcedure(&mut self, proc: &'a Procedure, oracle: &mut NativeCodeOracle) -> Result<(), String> {
        let types = self.entryPointTypesFromPragmas(oracle, &proc.annotations)?;
        if types.is_empty() {
            return Ok(());
        }
        let isInstanceMember = proc.flags & procFlagStatic == 0;
        let isGetter = proc.kind == ProcedureKind::Getter;
        let isSetter = proc.kind == ProcedureKind::Setter;
        let isFactory = proc.kind == ProcedureKind::Factory;
        let member = proc.reference;
        let selector = |ck: CallKind| {
            EntryPointEvent::AddRawCall(if isInstanceMember {
                RawCall::Interface { member, callKind: ck }
            } else {
                RawCall::Direct { member, callKind: ck }
            })
        };
        let name = self.describe(member);
        for t in types {
            match t {
                PragmaEntryPointType::CallOnly => {
                    if isGetter {
                        return Err(format!(
                            "Error: The argument to an entry-point pragma annotation on a getter ({name}) must evaluate to null, true, false, or 'get'.\n{referenceToDocumentation}"
                        ));
                    }
                    if isSetter {
                        return Err(format!(
                            "Error: The argument to an entry-point pragma annotation on a setter ({name}) must evaluate to null, true, false, or 'set'.\n{referenceToDocumentation}"
                        ));
                    }
                    self.events.push(selector(CallKind::Method));
                }
                PragmaEntryPointType::SetterOnly => {
                    if !isSetter {
                        return Err(format!("Error: cannot generate a setter for a method or getter ({name}).\n{referenceToDocumentation}"));
                    }
                    self.events.push(selector(CallKind::PropertySet));
                }
                PragmaEntryPointType::GetterOnly => {
                    if isSetter {
                        return Err(format!("Error: cannot closurize a setter ({name}).\n{referenceToDocumentation}"));
                    }
                    if isFactory {
                        return Err(format!("Error: cannot closurize a factory ({name}).\n{referenceToDocumentation}"));
                    }
                    self.events.push(selector(CallKind::PropertyGet));
                }
                PragmaEntryPointType::Default => {
                    if isGetter {
                        self.events.push(selector(CallKind::PropertyGet));
                    } else if isSetter {
                        self.events.push(selector(CallKind::PropertySet));
                    } else {
                        self.events.push(selector(CallKind::Method));
                        if !isFactory {
                            self.events.push(selector(CallKind::PropertyGet));
                        }
                    }
                }
                PragmaEntryPointType::DynamicallyCallable => {
                    if isGetter {
                        self.events.push(selector(CallKind::PropertyGet));
                        self.events.push(EntryPointEvent::RecordMemberCalledDynamically { member, isGetter: true });
                    } else if isSetter {
                        self.events.push(selector(CallKind::PropertySet));
                        self.events.push(EntryPointEvent::RecordMemberCalledDynamically { member, isGetter: false });
                    } else {
                        self.events.push(selector(CallKind::Method));
                        self.events.push(EntryPointEvent::RecordMemberCalledDynamically { member, isGetter: false });
                        if !isFactory {
                            self.events.push(selector(CallKind::PropertyGet));
                            self.events.push(EntryPointEvent::RecordMemberCalledDynamically { member, isGetter: true });
                        }
                    }
                }
                PragmaEntryPointType::Extendable | PragmaEntryPointType::ImplicitlyExtendable => {
                    return Err("Error: only class can be extendable".into());
                }
                PragmaEntryPointType::CanBeOverridden => {
                    oracle.dynamicallyOverriddenMembers.insert(member);
                }
                PragmaEntryPointType::CanBeUsedAsType => {
                    return Err("Error: only class or extension type can be used-as-type".into());
                }
                PragmaEntryPointType::InitializerOnly => {
                    return Err(format!(
                        "Error: 'init' is not a valid entry-point pragma annotation argument for the procedure {name}.\n{referenceToDocumentation}"
                    ));
                }
            }
        }
        oracle.setMemberReferencedFromNativeCode(member);
        Ok(())
    }

    fn visitConstructor(&mut self, cls: &'a Class, ctor: &'a Constructor, oracle: &mut NativeCodeOracle) -> Result<(), String> {
        for t in self.entryPointTypesFromPragmas(oracle, &ctor.annotations)? {
            if t != PragmaEntryPointType::Default && t != PragmaEntryPointType::CallOnly {
                return Err(format!(
                    "Error: The argument to an entry-point pragma annotation on a constructor ({}) must evaluate to null, true, false or 'call'.\n{referenceToDocumentation}",
                    self.describe(ctor.reference)
                ));
            }
            self.events.push(EntryPointEvent::AddRawCall(RawCall::Direct { member: ctor.reference, callKind: CallKind::Method }));
            if cls.flags & classFlagAbstract == 0 {
                self.events.push(EntryPointEvent::AddAllocatedClass(cls.reference));
            }
            oracle.setMemberReferencedFromNativeCode(ctor.reference);
        }
        Ok(())
    }

    fn visitField(&mut self, field: &'a Field, oracle: &mut NativeCodeOracle) -> Result<(), String> {
        let types = self.entryPointTypesFromPragmas(oracle, &field.annotations)?;
        if types.is_empty() {
            return Ok(());
        }
        let isInstanceMember = field.flags & fieldFlagStatic == 0;
        let hasSetter = field.setterReference.is_some();
        let member = field.fieldReference;
        let selector = |ck: CallKind| {
            EntryPointEvent::AddRawCall(if isInstanceMember {
                RawCall::Interface { member, callKind: ck }
            } else {
                RawCall::Direct { member, callKind: ck }
            })
        };
        let name = self.describe(member);
        for t in types {
            match t {
                PragmaEntryPointType::GetterOnly => self.events.push(selector(CallKind::PropertyGet)),
                PragmaEntryPointType::SetterOnly => {
                    if !hasSetter {
                        return Err(format!(
                            "Error: can't use 'set' in an entry-point pragma annotation for a field that has no setter ({name}).\n{referenceToDocumentation}"
                        ));
                    }
                    self.events.push(selector(CallKind::PropertySet));
                }
                PragmaEntryPointType::InitializerOnly => self
                    .events
                    .push(EntryPointEvent::AddRawCall(RawCall::Direct { member, callKind: CallKind::SetFieldInConstructor })),
                PragmaEntryPointType::Default => {
                    self.events.push(selector(CallKind::PropertyGet));
                    if hasSetter {
                        self.events.push(selector(CallKind::PropertySet));
                    }
                }
                PragmaEntryPointType::DynamicallyCallable => {
                    self.events.push(selector(CallKind::PropertyGet));
                    self.events.push(EntryPointEvent::RecordMemberCalledDynamically { member, isGetter: true });
                    if hasSetter {
                        self.events.push(selector(CallKind::PropertySet));
                        self.events.push(EntryPointEvent::RecordMemberCalledDynamically { member, isGetter: false });
                    }
                }
                PragmaEntryPointType::CallOnly => {
                    return Err(format!(
                        "Error: 'call' is not a valid entry-point pragma annotation argument for the field {name}.\n{referenceToDocumentation}"
                    ));
                }
                PragmaEntryPointType::Extendable | PragmaEntryPointType::ImplicitlyExtendable => {
                    return Err("Error: only class can be extendable".into());
                }
                PragmaEntryPointType::CanBeOverridden => {
                    oracle.dynamicallyOverriddenMembers.insert(member);
                }
                PragmaEntryPointType::CanBeUsedAsType => {
                    return Err("Error: only class or extension type can be used-as-type".into());
                }
            }
        }
        oracle.setMemberReferencedFromNativeCode(member);
        Ok(())
    }
}

/// Whether [m] is abstract (`Member.isAbstract`; fields never are).
pub fn memberIsAbstract(m: MemberNode) -> bool {
    match m {
        MemberNode::Procedure(p) => p.flags & procFlagAbstract != 0,
        _ => false,
    }
}
