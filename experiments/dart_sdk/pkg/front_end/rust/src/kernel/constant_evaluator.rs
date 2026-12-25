// Port of lib/src/kernel/constant_evaluator.dart: `transformLibraries`,
// `ConstantsTransformer` and `ConstantEvaluator`, for the VM target
// (`VmTarget.constantsBackend`: constants always inlined, locals and fields
// kept, VM number semantics) with `environmentDefines` given, const
// functions off and annotations evaluated, which is how the CFE runs it for
// `dart compile` and `dartvel build`.
//
// A drop-in that is not yet complete: what is ported answers exactly as
// upstream, and everything else makes the whole run decline (`Declined`),
// so that the caller keeps upstream's output. In particular this port
// declines, rather than answers, when
//
// - upstream would report an error (`Abort::Error`; the messages are
//   recorded with their upstream code so that the diagnostics can be ported
//   next, but none is reported yet);
// - the libraries hold patterns or switch expressions (upstream lowers them
//   in this transformer, with `matching_cache.dart` and the exhaustiveness
//   checker, neither ported);
// - a constant is left unevaluated (no environment defines);
// - an annotation is a `RecordUse` or a weak-reference / external-effect
//   pragma, or an environment key names a `dart.library.` (their checks are
//   not ported);
// - `const` functions, typedef tear-offs, non-const records of constants and
//   the other paths `Abort::unported` names.
//
// Upstream's nodes point at their parents and at each other; here the
// transformer rewrites a copy of each library it converts while the
// evaluator reads the component as it was (see `transformLibraries`), and
// constants live in the component's table plus the new ones in
// `Constants`, canonicalized by upstream's `Constant.==`.

use std::collections::{HashMap, HashSet};
use std::rc::Rc;

use kernel::ast::*;
use kernel::binary::tag::Tag;
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::{CoreTypes, Nullability, getClass, getMember};
use kernel::reference_index::{MemberNode, MemberParent, NodeIndex};
use kernel::type_environment::{StaticTypeContext, TypeEnvironment, computeFunctionType};

use crate::kernel::constant_int_folder::{self as folder, Folded};
use crate::kernel::types::{self, Types};

/// Why an evaluation stopped (upstream's `AbortConstant`).
#[derive(Debug, Clone, PartialEq)]
pub enum Abort {
    /// An error upstream reports, by its code and problem message.
    Error { code: &'static str, message: String },
    /// A path this port does not cover yet.
    Unported(String),
    /// `_AbortDueToInvalidExpressionConstant` and
    /// `_AbortDueToInvalidInitializerConstant`: an invalid node an earlier
    /// phase left (and reported), by its message and offset. Nothing is
    /// reported; the constant expression becomes a new invalid expression.
    Invalid { fileOffset: Offset, message: StrId },
}

impl Abort {
    pub fn error(code: &'static str, message: impl Into<String>) -> Abort {
        Abort::Error { code, message: message.into() }
    }

    pub fn unported(what: impl Into<String>) -> Abort {
        Abort::Unported(what.into())
    }
}

type R<T> = Result<T, Abort>;

/// Why the whole run declined: the caller keeps upstream's answer.
#[derive(Debug, Clone, PartialEq)]
pub struct Declined(pub String);

impl From<Abort> for Declined {
    fn from(abort: Abort) -> Declined {
        match abort {
            Abort::Error { code, message } => Declined(format!("upstream reports {code}: {message}")),
            Abort::Unported(what) => Declined(format!("not ported: {what}")),
            Abort::Invalid { .. } => Declined("an invalid expression outside a constant expression".into()),
        }
    }
}

// Flags (lib/src/ast/*.dart), as the binary format stores them.
const FIELD_CONST: u32 = 1 << 1;
const FIELD_STATIC: u32 = 1 << 2;
const CONSTRUCTOR_CONST: u8 = 1 << 0;
const CONSTRUCTOR_EXTERNAL: u8 = 1 << 1;
const PROCEDURE_ABSTRACT: u32 = 1 << 1;
const PROCEDURE_EXTERNAL: u32 = 1 << 2;
const PROCEDURE_CONST: u32 = 1 << 3;
const PROCEDURE_EXTENSION_MEMBER: u32 = 1 << 4;
const PROCEDURE_EXTENSION_TYPE_MEMBER: u32 = 1 << 7;
const PROCEDURE_WEAK_TEAROFF_REFERENCE: u32 = 1 << 8;
const PROCEDURE_EXTERNAL_EFFECT: u32 = 1 << 10;
const CLASS_ABSTRACT: u32 = 1 << 0;
const VARIABLE_CONST: u32 = 1 << 1;

/// `Variable.isConst`: false for parameters, catch and `this` variables.
fn variableIsConst(variable: &Variable) -> bool {
    match variable.kind {
        Tag::CatchVariable | Tag::PositionalParameter | Tag::NamedParameter | Tag::ThisVariable => false,
        _ => variable.flags & VARIABLE_CONST != 0,
    }
}

/// `TreeNode.fileOffset` of an expression.
pub fn expressionFileOffset(e: &Expression) -> Offset {
    use Expression::*;
    match e {
        Invalid { fileOffset, .. }
        | VariableGet { fileOffset, .. }
        | VariableSet { fileOffset, .. }
        | SuperPropertyGet { fileOffset, .. }
        | SuperPropertySet { fileOffset, .. }
        | InstanceGet { fileOffset, .. }
        | RecordIndexGet { fileOffset, .. }
        | RecordNameGet { fileOffset, .. }
        | InstanceSet { fileOffset, .. }
        | InstanceTearOff { fileOffset, .. }
        | DynamicGet { fileOffset, .. }
        | DynamicSet { fileOffset, .. }
        | StaticGet { fileOffset, .. }
        | StaticTearOff { fileOffset, .. }
        | ConstructorTearOff { fileOffset, .. }
        | RedirectingFactoryTearOff { fileOffset, .. }
        | TypedefTearOff { fileOffset, .. }
        | StaticSet { fileOffset, .. }
        | InstanceInvocation { fileOffset, .. }
        | InstanceGetterInvocation { fileOffset, .. }
        | DynamicInvocation { fileOffset, .. }
        | FunctionInvocation { fileOffset, .. }
        | FunctionTearOff { fileOffset, .. }
        | LocalFunctionInvocation { fileOffset, .. }
        | EqualsNull { fileOffset, .. }
        | EqualsCall { fileOffset, .. }
        | SuperMethodInvocation { fileOffset, .. }
        | StaticInvocation { fileOffset, .. }
        | ConstructorInvocation { fileOffset, .. }
        | RedirectingFactoryInvocation { fileOffset, .. }
        | Not { fileOffset, .. }
        | NullCheck { fileOffset, .. }
        | LogicalExpression { fileOffset, .. }
        | ConditionalExpression { fileOffset, .. }
        | StringConcatenation { fileOffset, .. }
        | ListConcatenation { fileOffset, .. }
        | SetConcatenation { fileOffset, .. }
        | MapConcatenation { fileOffset, .. }
        | InstanceCreation { fileOffset, .. }
        | FileUriExpression { fileOffset, .. }
        | IsExpression { fileOffset, .. }
        | AsExpression { fileOffset, .. }
        | StringLiteral { fileOffset, .. }
        | IntLiteral { fileOffset, .. }
        | DoubleLiteral { fileOffset, .. }
        | BoolLiteral { fileOffset, .. }
        | NullLiteral { fileOffset }
        | SymbolLiteral { fileOffset, .. }
        | TypeLiteral { fileOffset, .. }
        | ThisExpression { fileOffset }
        | Rethrow { fileOffset }
        | Throw { fileOffset, .. }
        | ListLiteral { fileOffset, .. }
        | SetLiteral { fileOffset, .. }
        | MapLiteral { fileOffset, .. }
        | RecordLiteral { fileOffset, .. }
        | AwaitExpression { fileOffset, .. }
        | FunctionExpression { fileOffset, .. }
        | Let { fileOffset, .. }
        | BlockExpression { fileOffset, .. }
        | Instantiation { fileOffset, .. }
        | LoadLibrary { fileOffset, .. }
        | CheckLibraryIsLoaded { fileOffset, .. }
        | ConstantExpression { fileOffset, .. }
        | FileUriConstantExpression { fileOffset, .. }
        | SwitchExpression { fileOffset, .. }
        | PatternAssignment { fileOffset, .. } => *fileOffset,
    }
}

/// Dart's `double.toString()` on the VM (double-conversion's shortest
/// representation, decimal between 1e-7 and 1e21, `e+` for a positive
/// exponent, a trailing `.0` on integral values).
pub fn dartDoubleToString(value: f64) -> String {
    if value.is_nan() {
        return "NaN".into();
    }
    if value.is_infinite() {
        return if value > 0.0 { "Infinity".into() } else { "-Infinity".into() };
    }
    if value == 0.0 {
        return if value.is_sign_negative() { "-0.0".into() } else { "0.0".into() };
    }
    // Rust's `{:e}` is the shortest round-trip form: d[.ddd]e<exp>.
    let text = format!("{:e}", value.abs());
    let (mantissa, exponent) = text.split_once('e').unwrap();
    let exponent: i32 = exponent.parse().unwrap();
    let digits: String = mantissa.chars().filter(|c| *c != '.').collect();
    // The decimal point sits after `point` digits.
    let point = exponent + 1;
    let mut out = String::new();
    if value < 0.0 {
        out.push('-');
    }
    if -6 < point && point <= 21 {
        let n = digits.len() as i32;
        if point <= 0 {
            out.push_str("0.");
            for _ in 0..(-point) {
                out.push('0');
            }
            out.push_str(&digits);
        } else if point >= n {
            out.push_str(&digits);
            for _ in 0..(point - n) {
                out.push('0');
            }
            out.push_str(".0");
        } else {
            out.push_str(&digits[..point as usize]);
            out.push('.');
            out.push_str(&digits[point as usize..]);
        }
    } else {
        out.push_str(&digits[..1]);
        if digits.len() > 1 {
            out.push('.');
            out.push_str(&digits[1..]);
        }
        out.push('e');
        let e = point - 1;
        if e >= 0 {
            out.push('+');
        }
        out.push_str(&e.to_string());
    }
    out
}

/// The number of UTF-16 code units of a WTF-8 string (`String.length`).
fn utf16Length(bytes: &[u8]) -> i64 {
    let mut length = 0i64;
    let mut i = 0;
    while i < bytes.len() {
        let b = bytes[i];
        let (width, units) = if b < 0x80 {
            (1, 1)
        } else if b < 0xE0 {
            (2, 1)
        } else if b < 0xF0 {
            (3, 1)
        } else {
            (4, 2)
        };
        i += width;
        length += units;
    }
    length
}

/// The component's constants with the new ones, canonicalized by upstream's
/// `Constant.==` (`canonicalize`), and the new strings they hold.
pub struct Constants<'a> {
    scope: &'a kernel::src::ast::types::Scope<'a>,
    base: &'a [Constant],
    baseStrings: &'a StringPool,
    pub extra: Vec<Constant>,
    pub extraStrings: Vec<Box<[u8]>>,
    stringIds: Option<HashMap<Box<[u8]>, StrId>>,
    canon: Option<HashMap<String, ConstId>>,
}

impl<'a> Constants<'a> {
    pub fn new(component: &'a Component, scope: &'a kernel::src::ast::types::Scope<'a>) -> Self {
        Constants {
            scope,
            base: &component.constants,
            baseStrings: &component.strings,
            extra: Vec::new(),
            extraStrings: Vec::new(),
            stringIds: None,
            canon: None,
        }
    }

    pub fn get(&self, id: ConstId) -> &Constant {
        let i = id as usize;
        if i < self.base.len() { &self.base[i] } else { &self.extra[i - self.base.len()] }
    }

    pub fn string(&self, id: StrId) -> &[u8] {
        let i = id as usize;
        if i < self.baseStrings.len() { self.baseStrings.get(id) } else { &self.extraStrings[i - self.baseStrings.len()] }
    }

    fn internString(&mut self, bytes: &[u8]) -> StrId {
        if self.stringIds.is_none() {
            let mut map = HashMap::with_capacity(self.baseStrings.len());
            for (i, s) in self.baseStrings.strings.iter().enumerate() {
                map.entry(s.clone()).or_insert(i as StrId);
            }
            self.stringIds = Some(map);
        }
        let map = self.stringIds.as_mut().unwrap();
        if let Some(&id) = map.get(bytes) {
            return id;
        }
        let id = (self.baseStrings.len() + self.extraStrings.len()) as StrId;
        self.extraStrings.push(bytes.into());
        map.insert(bytes.into(), id);
        id
    }

    /// A key equal for two constants exactly when upstream's `==` holds
    /// (children are canonical, so they compare by id); `None` where this
    /// port cannot say (function types with type parameters).
    fn key(&self, c: &Constant) -> Option<String> {
        let scope = self.scope;
        let ty = |t: &DartType| -> Option<String> { Some(types::typeKey(scope, t)) };
        Some(match c {
            Constant::Null => "N".into(),
            Constant::Bool(b) => format!("B{b}"),
            Constant::Int(v) => format!("I{v}"),
            Constant::Double(v) => format!("D{}", v.to_bits()),
            Constant::String(s) => format!("S{:?}", self.string(*s)),
            Constant::Symbol { libraryReference, name } => format!("Y{libraryReference:?}{:?}", self.string(*name)),
            Constant::Map { keyType, valueType, entries } => format!("M{}|{}|{entries:?}", ty(keyType)?, ty(valueType)?),
            Constant::List { typeArgument, entries } => format!("L{}|{entries:?}", ty(typeArgument)?),
            Constant::Set { typeArgument, entries } => format!("E{}|{entries:?}", ty(typeArgument)?),
            // `RecordConstant.==` ignores the record type; `named` is a map.
            Constant::Record { positional, named, .. } => {
                let mut named: Vec<(Vec<u8>, ConstId)> = named.iter().map(|(n, v)| (self.string(*n).to_vec(), *v)).collect();
                named.sort();
                format!("R{positional:?}|{named:?}")
            }
            // `fieldValues` is a map.
            Constant::Instance { classReference, typeArguments, fieldValues } => {
                let mut fields = fieldValues.clone();
                fields.sort();
                let types: Option<Vec<String>> = typeArguments.iter().map(|t| ty(t)).collect();
                format!("O{classReference}|{:?}|{fields:?}", types?)
            }
            Constant::Instantiation { tearOffConstant, types } => {
                let types: Option<Vec<String>> = types.iter().map(|t| ty(t)).collect();
                format!("A{tearOffConstant}|{:?}", types?)
            }
            Constant::StaticTearOff { targetReference } => format!("T{targetReference}"),
            Constant::ConstructorTearOff { targetReference } => format!("C{targetReference}"),
            Constant::RedirectingFactoryTearOff { targetReference } => format!("F{targetReference}"),
            Constant::TypeLiteral { r#type } => format!("Z{}", ty(r#type)?),
            Constant::Unevaluated { .. } | Constant::TypedefTearOff { .. } => return None,
        })
    }

    /// `canonicalize`.
    pub fn canonicalize(&mut self, c: Constant) -> R<ConstId> {
        if self.canon.is_none() {
            let mut map = HashMap::with_capacity(self.base.len());
            for (i, existing) in self.base.iter().enumerate() {
                if let Some(k) = self.key(existing) {
                    map.entry(k).or_insert(i as ConstId);
                }
            }
            self.canon = Some(map);
        }
        let key = self.key(&c).ok_or_else(|| Abort::unported("canonicalizing a constant with a generic function type"))?;
        if let Some(&id) = self.canon.as_ref().unwrap().get(&key) {
            return Ok(id);
        }
        let id = (self.base.len() + self.extra.len()) as ConstId;
        self.extra.push(c);
        self.canon.as_mut().unwrap().insert(key, id);
        Ok(id)
    }

    pub fn stringConstant(&mut self, bytes: &[u8]) -> R<ConstId> {
        let id = self.internString(bytes);
        self.canonicalize(Constant::String(id))
    }
}

/// `EvaluationEnvironment` (const functions are off, so environments do not
/// nest).
#[derive(Default, Clone)]
struct EvaluationEnvironment {
    typeParameters: HashMap<TypeParamId, DartType>,
    variables: HashMap<VarId, ConstId>,
}


/// `InstanceBuilder`: the fields in the order they were first set.
struct InstanceBuilder {
    fields: Vec<(CnId, ConstId)>,
}

impl InstanceBuilder {
    fn setFieldValue(&mut self, field: CnId, value: ConstId) {
        match self.fields.iter_mut().find(|(f, _)| *f == field) {
            Some(entry) => entry.1 = value,
            None => self.fields.push((field, value)),
        }
    }
}

/// The static type context and file the evaluator works in: upstream's
/// `_staticTypeContext` (its member, for variables and types, and its
/// library) and the nearest `FileUriNode` of the node evaluated.
#[derive(Clone)]
pub struct Context<'a> {
    pub stc: Rc<StaticTypeContext<'a>>,
    pub library: &'a Library,
    pub file: UriId,
}

pub struct ConstantEvaluator<'a> {
    pub index: &'a NodeIndex<'a>,
    pub core: &'a CoreTypes<'a>,
    pub hierarchy: &'a ClassHierarchy<'a>,
    pub tenv: &'a TypeEnvironment<'a>,
    pub types: &'a Types<'a>,
    pub constants: Constants<'a>,
    environmentDefines: HashMap<String, String>,
    env: EvaluationEnvironment,
    instanceBuilder: Option<InstanceBuilder>,
    pub ctx: Context<'a>,
    /// Nodes being evaluated, by address (upstream's `nodeCache` sentinel).
    inProgress: HashSet<usize>,
    primitiveEqualCache: HashMap<CnId, bool>,
    primitiveHashCodeCache: HashMap<CnId, bool>,
    memberContexts: HashMap<CnId, Rc<StaticTypeContext<'a>>>,
    internalSymbolClass: Option<CnId>,
    pragmaClass: Option<CnId>,
    pragmaName: Option<CnId>,
    pub recordUseClass: Option<CnId>,
    /// `_constructorCoverage`, in insertion order.
    pub coverage: Vec<(UriId, Vec<CnId>)>,
}

impl<'a> ConstantEvaluator<'a> {
    pub fn new(
        index: &'a NodeIndex<'a>,
        core: &'a CoreTypes<'a>,
        hierarchy: &'a ClassHierarchy<'a>,
        tenv: &'a TypeEnvironment<'a>,
        types: &'a Types<'a>,
        environmentDefines: HashMap<String, String>,
    ) -> Self {
        let component = index.component;
        let mut primitiveEqualCache = HashMap::new();
        let internalSymbolClass = getClass(index, "dart:_internal", "Symbol");
        for (class, value) in [
            (Some(core.boolClass), true),
            (Some(core.doubleClass), false),
            (Some(core.intClass), true),
            (internalSymbolClass, true),
            (Some(core.listClass), true),
            (Some(core.mapClass), true),
            (Some(core.objectClass), true),
            (Some(core.setClass), true),
            (Some(core.stringClass), true),
            (Some(core.symbolClass), true),
            (Some(core.typeClass), true),
        ] {
            if let Some(class) = class {
                primitiveEqualCache.insert(class, value);
            }
        }
        let primitiveHashCodeCache = primitiveEqualCache.clone();
        let library = &component.libraries[0];
        ConstantEvaluator {
            index,
            core,
            hierarchy,
            tenv,
            types,
            constants: Constants::new(component, &types.scope),
            environmentDefines,
            env: EvaluationEnvironment::default(),
            instanceBuilder: None,
            ctx: Context { stc: Rc::new(annotationContext(tenv)), library, file: library.fileUri },
            inProgress: HashSet::new(),
            primitiveEqualCache,
            primitiveHashCodeCache,
            memberContexts: HashMap::new(),
            internalSymbolClass,
            pragmaClass: getClass(index, "dart:core", "pragma"),
            pragmaName: getMember(index, "dart:core", Some("pragma"), "name"),
            recordUseClass: getClass(index, "package:meta/meta.dart", "RecordUse"),
            coverage: Vec::new(),
        }
    }

    /// `new StaticTypeContext(member, typeEnvironment)`, cached.
    pub fn memberContext(&mut self, member: MemberNode<'a>) -> Rc<StaticTypeContext<'a>> {
        let tenv = self.tenv;
        self.memberContexts.entry(member.reference()).or_insert_with(|| Rc::new(StaticTypeContext::new(member, tenv))).clone()
    }

    fn string(&self, id: StrId) -> &[u8] {
        self.constants.string(id)
    }

    fn text(&self, id: StrId) -> String {
        String::from_utf8_lossy(self.string(id)).into_owned()
    }

    fn enablePrimitiveEquality(&self) -> bool {
        self.ctx.library.languageVersionMajor >= 3
    }

    fn bool_(&mut self, value: bool) -> R<ConstId> {
        self.constants.canonicalize(Constant::Bool(value))
    }

    fn null(&mut self) -> R<ConstId> {
        self.constants.canonicalize(Constant::Null)
    }

    fn folded(&mut self, value: Folded) -> R<ConstId> {
        self.constants.canonicalize(match value {
            Folded::Int(v) => Constant::Int(v),
            Folded::Double(v) => Constant::Double(v),
            Folded::Bool(v) => Constant::Bool(v),
        })
    }

    fn withNewEnvironment<T>(&mut self, f: impl FnOnce(&mut Self) -> T) -> T {
        let old = std::mem::take(&mut self.env);
        let result = f(self);
        self.env = old;
        result
    }

    fn withFile<T>(&mut self, file: UriId, f: impl FnOnce(&mut Self) -> T) -> T {
        let old = std::mem::replace(&mut self.ctx.file, file);
        let result = f(self);
        self.ctx.file = old;
        result
    }

    fn withContext<T>(&mut self, ctx: Context<'a>, f: impl FnOnce(&mut Self) -> T) -> T {
        let old = std::mem::replace(&mut self.ctx, ctx);
        let result = f(self);
        self.ctx = old;
        result
    }

    /// The context of a member: its static type context, library and file.
    pub fn contextOf(&mut self, reference: CnId) -> R<Context<'a>> {
        let member = self.index.member(reference).ok_or_else(|| Abort::unported("a reference to a member not in the component"))?;
        let library = self.index.enclosingLibrary(reference).unwrap();
        Ok(Context { stc: self.memberContext(member), library, file: member.fileUri() })
    }

    // Evaluation.

    /// `evaluate`/`_evaluate`: the constant of [node] in the current context.
    pub fn evaluate(&mut self, node: &Expression) -> R<ConstId> {
        let result = self.evaluateSubexpression(node)?;
        if matches!(self.constants.get(result), Constant::Unevaluated { .. }) {
            return Err(Abort::unported("an unevaluated constant"));
        }
        Ok(result)
    }

    /// `_evaluateSubexpression`.
    fn evaluateSubexpression(&mut self, node: &Expression) -> R<ConstId> {
        use Expression::*;
        match node {
            ConstantExpression { .. }
            | FileUriConstantExpression { .. }
            | StringLiteral { .. }
            | IntLiteral { .. }
            | DoubleLiteral { .. }
            | BoolLiteral { .. }
            | NullLiteral { .. } => return self.visit(node),
            _ => {}
        }
        let address = node as *const Expression as usize;
        if !self.inProgress.insert(address) {
            return Err(Abort::error("ConstEvalCircularity", "Constant expression depends on itself."));
        }
        let result = self.visit(node);
        self.inProgress.remove(&address);
        result
    }

    fn evaluateNullableSubexpression(&mut self, node: Option<&Expression>) -> R<ConstId> {
        match node {
            Some(e) => self.evaluateSubexpression(e),
            None => self.null(),
        }
    }

    fn notAConstantExpression(&self) -> Abort {
        Abort::error("NotAConstantExpression", "Not a constant expression.")
    }

    fn notConstantExpression(description: &str) -> Abort {
        Abort::error("NotConstantExpression", format!("{description} is not a constant expression."))
    }

    fn visit(&mut self, node: &Expression) -> R<ConstId> {
        use Expression::*;
        match node {
            FileUriExpression { fileUri, expression, .. } => self.withFile(*fileUri, |this| this.evaluateSubexpression(expression)),
            NullLiteral { .. } => self.null(),
            BoolLiteral { value, .. } => self.bool_(*value),
            IntLiteral { value, .. } => self.constants.canonicalize(Constant::Int(*value)),
            DoubleLiteral { value, .. } => self.constants.canonicalize(Constant::Double(*value)),
            StringLiteral { value, .. } => {
                let bytes = self.string(*value).to_vec();
                self.constants.stringConstant(&bytes)
            }
            TypeLiteral { r#type, .. } => {
                let t = self.evaluateDartType(r#type)?;
                let t = self.convertType(&t)?;
                self.constants.canonicalize(Constant::TypeLiteral { r#type: t })
            }
            ConstantExpression { constant, .. } | FileUriConstantExpression { constant, .. } => {
                if matches!(self.constants.get(*constant), Constant::Unevaluated { .. }) {
                    return Err(Abort::unported("an unevaluated constant in the input"));
                }
                Ok(*constant)
            }
            ListLiteral { isConst, typeArgument, expressions, .. } => {
                if !isConst {
                    return Err(Self::notConstantExpression("Non-constant list literal"));
                }
                let t = self.evaluateDartType(typeArgument)?;
                let t = self.convertType(&t)?;
                self.buildList(t, expressions)
            }
            SetLiteral { isConst, typeArgument, expressions, .. } => {
                if !isConst {
                    return Err(Self::notConstantExpression("Non-constant set literal"));
                }
                let t = self.evaluateDartType(typeArgument)?;
                let t = self.convertType(&t)?;
                self.buildSet(t, expressions)
            }
            MapLiteral { isConst, keyType, valueType, entries, .. } => {
                if !isConst {
                    return Err(Self::notConstantExpression("Non-constant map literal"));
                }
                let k = self.evaluateDartType(keyType)?;
                let v = self.evaluateDartType(valueType)?;
                let k = self.convertType(&k)?;
                let v = self.convertType(&v)?;
                self.buildMap(k, v, entries)
            }
            ListConcatenation { typeArgument, lists, .. } => {
                let t = self.evaluateDartType(typeArgument)?;
                let t = self.convertType(&t)?;
                self.buildListConcatenation(t, lists)
            }
            SetConcatenation { typeArgument, sets, .. } => {
                let t = self.evaluateDartType(typeArgument)?;
                let t = self.convertType(&t)?;
                self.buildSetConcatenation(t, sets)
            }
            MapConcatenation { keyType, valueType, maps, .. } => {
                let k = self.evaluateDartType(keyType)?;
                let v = self.evaluateDartType(valueType)?;
                let k = self.convertType(&k)?;
                let v = self.convertType(&v)?;
                self.buildMapConcatenation(k, v, maps)
            }
            RecordLiteral { positional, named, .. } => {
                let positional = self.evaluatePositionalArguments(positional)?;
                let named = self.evaluateNamedArguments(named)?;
                self.recordConstant(positional, named)
            }
            ConstructorInvocation { isConst, targetReference, arguments, .. } => {
                if !isConst {
                    return Err(Self::notConstantExpression("New expression"));
                }
                self.visitConstructorInvocation(*targetReference, arguments)
            }
            InstanceInvocation { receiver, name, arguments, .. } => {
                if !arguments.types.is_empty() || !arguments.named.is_empty() {
                    return Err(Self::notConstantExpression("Instance invocation"));
                }
                let receiver = self.evaluateSubexpression(receiver)?;
                let positional = self.evaluatePositionalArguments(&arguments.positional)?;
                let op = self.text(name.text);
                self.handleInvocation(&op, receiver, &positional)
            }
            EqualsCall { left, right, .. } => {
                let left = self.evaluateSubexpression(left)?;
                let right = self.evaluateSubexpression(right)?;
                self.handleEquals(left, right)
            }
            EqualsNull { expression, .. } => {
                let value = self.evaluateSubexpression(expression)?;
                let null = self.null()?;
                self.handleEquals(value, null)
            }
            LogicalExpression { left, operator, right, .. } => {
                let left = self.evaluateSubexpression(left)?;
                let (op, isOr) = if *operator == 1 { ("||", true) } else { ("&&", false) };
                match self.constants.get(left).clone() {
                    Constant::Bool(value) => {
                        if value == isOr {
                            return self.bool_(isOr);
                        }
                        let right = self.evaluateSubexpression(right)?;
                        match self.constants.get(right) {
                            Constant::Bool(_) => Ok(right),
                            _ => Err(Abort::error("ConstEvalInvalidBinaryOperandType", format!("Binary operator '{op}' on a constant: the right operand is not a bool."))),
                        }
                    }
                    _ => Err(Abort::error("ConstEvalInvalidMethodInvocation", format!("The method '{op}' can't be invoked on a constant that is not a bool."))),
                }
            }
            ConditionalExpression { condition, then, otherwise, .. } => {
                let condition = self.evaluateSubexpression(condition)?;
                match self.constants.get(condition) {
                    Constant::Bool(true) => self.evaluateSubexpression(then),
                    Constant::Bool(false) => self.evaluateSubexpression(otherwise),
                    _ => Err(Abort::error("ConstEvalInvalidType", "The condition of a constant conditional is not a bool.")),
                }
            }
            Not { operand, .. } => {
                let value = self.evaluateSubexpression(operand)?;
                match self.constants.get(value) {
                    Constant::Bool(b) => {
                        let b = !*b;
                        self.bool_(b)
                    }
                    _ => Err(Abort::error("ConstEvalInvalidType", "The operand of a constant '!' is not a bool.")),
                }
            }
            InstanceGet { receiver, name, .. } => {
                if matches!(**receiver, ThisExpression { .. }) {
                    return Err(self.notAConstantExpression());
                }
                let receiver = self.evaluateSubexpression(receiver)?;
                let property = self.text(name.text);
                match self.constants.get(receiver).clone() {
                    Constant::String(s) if property == "length" => {
                        let length = utf16Length(self.string(s));
                        self.constants.canonicalize(Constant::Int(length))
                    }
                    Constant::Null => Err(Abort::error("ConstEvalNullValue", "Null value during constant evaluation.")),
                    _ => Err(Abort::error("ConstEvalInvalidPropertyGet", format!("The property '{property}' can't be accessed on a constant."))),
                }
            }
            Let { variable, body, .. } => {
                let value = self.evaluateNullableSubexpression(variable.initializer.as_deref())?;
                self.env.variables.insert(variable.id, value);
                self.evaluateSubexpression(body)
            }
            VariableGet { variable, .. } => self.visitVariableGet(*variable),
            StaticGet { targetReference, .. } => self.visitStaticGet(*targetReference),
            StaticTearOff { targetReference, .. } => self.constants.canonicalize(Constant::StaticTearOff { targetReference: *targetReference }),
            ConstructorTearOff { targetReference, .. } => self.constants.canonicalize(Constant::ConstructorTearOff { targetReference: *targetReference }),
            RedirectingFactoryTearOff { targetReference, .. } => {
                self.constants.canonicalize(Constant::RedirectingFactoryTearOff { targetReference: *targetReference })
            }
            StringConcatenation { expressions, .. } => self.visitStringConcatenation(expressions),
            StaticInvocation { targetReference, arguments, .. } => self.visitStaticInvocation(*targetReference, arguments),
            AsExpression { operand, r#type, .. } => {
                let value = self.evaluateSubexpression(operand)?;
                let t = self.evaluateDartType(r#type)?;
                self.ensureIsSubtype(value, &t)
            }
            IsExpression { operand, r#type, .. } => {
                let value = self.evaluateSubexpression(operand)?;
                let t = self.evaluateDartType(r#type)?;
                let result = self.isSubtype(value, &t)?;
                self.bool_(result)
            }
            SymbolLiteral { value, .. } => {
                let bytes = self.string(*value).to_vec();
                let libraryReference = if bytes.first() == Some(&b'_') { Some(self.ctx.library.reference) } else { None };
                let name = self.constants.internString(&bytes);
                self.constants.canonicalize(Constant::Symbol { libraryReference, name })
            }
            Instantiation { expression, typeArguments, .. } => {
                let constant = self.evaluateSubexpression(expression)?;
                let count = match self.constants.get(constant) {
                    Constant::StaticTearOff { targetReference } | Constant::RedirectingFactoryTearOff { targetReference } => {
                        self.index.member(*targetReference).and_then(|m| m.function()).map(|f| f.typeParameters.len())
                    }
                    Constant::ConstructorTearOff { targetReference } => {
                        self.index.enclosingClass(*targetReference).and_then(|c| self.index.class(c)).map(|c| c.typeParameters.len())
                    }
                    Constant::TypedefTearOff { .. } => return Err(Abort::unported("instantiating a typedef tear-off")),
                    _ => None,
                };
                match count {
                    Some(n) if n == typeArguments.len() => {
                        let mut types = Vec::with_capacity(n);
                        for t in typeArguments {
                            let t = self.evaluateDartType(t)?;
                            types.push(self.convertType(&t)?);
                        }
                        self.constants.canonicalize(Constant::Instantiation { tearOffConstant: constant, types })
                    }
                    _ => Err(Abort::error("ConstEvalError", "Only tear-off constants can be partially instantiated.")),
                }
            }
            RedirectingFactoryInvocation { expression, .. } => self.visit(expression),
            NullCheck { .. } | Throw { .. } => Err(self.notAConstantExpression()),
            CheckLibraryIsLoaded { .. } => Err(Abort::error("ConstEvalDeferredLibrary", "A deferred library can't be used in a constant expression.")),
            FunctionExpression { .. } => Err(Self::notConstantExpression("Function expression")),
            Invalid { fileOffset, message, .. } => Err(Abort::Invalid { fileOffset: *fileOffset, message: *message }),
            TypedefTearOff { .. } => Err(Abort::unported("a typedef tear-off")),
            InstanceCreation { .. } => Err(Abort::unported("re-evaluating an unevaluated instance")),
            SwitchExpression { .. } | PatternAssignment { .. } => Err(Abort::unported("patterns")),
            DynamicGet { receiver, name, .. } => {
                let receiver = self.evaluateSubexpression(receiver)?;
                let property = self.text(name.text);
                match self.constants.get(receiver).clone() {
                    Constant::String(s) if property == "length" => {
                        let length = utf16Length(self.string(s));
                        self.constants.canonicalize(Constant::Int(length))
                    }
                    Constant::Null => Err(Abort::error("ConstEvalNullValue", "Null value during constant evaluation.")),
                    _ => Err(Abort::error("ConstEvalInvalidPropertyGet", format!("The property '{property}' can't be accessed on a constant."))),
                }
            }
            DynamicInvocation { .. } | FunctionInvocation { .. } | LocalFunctionInvocation { .. } | RecordIndexGet { .. } | RecordNameGet { .. } => {
                Err(Abort::unported("an invocation or property get that needs const functions or records"))
            }
            _ => Err(Abort::error("NotAConstantExpression", format!("Not a constant expression. [{}]", kernel::binary::ast_from_binary::expressionRuntimeType(node)))),
        }
    }

    fn visitVariableGet(&mut self, variable: VarId) -> R<ConstId> {
        if let Some(&value) = self.env.variables.get(&variable) {
            return Ok(value);
        }
        let declaration = match self.ctx.stc.variables.get(&variable) {
            Some(v) => *v,
            None => return Err(Abort::unported("a variable outside the current member")),
        };
        match declaration.kind {
            Tag::PositionalParameter | Tag::NamedParameter => {
                return Err(Abort::error("ConstEvalNonConstantVariableGet", "The variable is not a constant expression."));
            }
            _ => {}
        }
        if variableIsConst(declaration) {
            if let Some(initializer) = &declaration.initializer {
                return self.evaluateSubexpression(initializer);
            }
        }
        Err(Self::notConstantExpression("Read of a non-const variable"))
    }

    fn visitStaticGet(&mut self, target: CnId) -> R<ConstId> {
        match self.index.member(target) {
            Some(MemberNode::Field(field)) if field.flags & FIELD_CONST != 0 => {
                let initializer = field.initializer.as_deref().ok_or_else(|| Abort::unported("a const field without an initializer"))?;
                let ctx = self.contextOf(target)?;
                self.withNewEnvironment(|this| this.withContext(ctx, |this| this.evaluateSubexpression(initializer)))
            }
            Some(MemberNode::Procedure(p)) if p.kind == ProcedureKind::Method => self.constants.canonicalize(Constant::StaticTearOff { targetReference: target }),
            _ => Err(Abort::error("ConstEvalInvalidStaticInvocation", "The invocation is not allowed in a constant expression.")),
        }
    }

    fn visitStringConcatenation(&mut self, expressions: &[Expression]) -> R<ConstId> {
        let mut out: Vec<u8> = Vec::new();
        for e in expressions {
            let c = self.evaluateSubexpression(e)?;
            match self.constants.get(c) {
                Constant::Null => out.extend_from_slice(b"null"),
                Constant::Bool(b) => out.extend_from_slice(if *b { b"true" } else { b"false" }),
                Constant::Int(v) => out.extend_from_slice(v.to_string().as_bytes()),
                Constant::Double(v) => out.extend_from_slice(dartDoubleToString(*v).as_bytes()),
                Constant::String(s) => {
                    let s = *s;
                    out.extend_from_slice(self.string(s));
                }
                _ => return Err(Abort::error("ConstEvalInvalidStringInterpolationOperand", "The constant is not a valid string interpolation operand.")),
            }
        }
        self.constants.stringConstant(&out)
    }

    fn evaluatePositionalArguments(&mut self, positional: &[Expression]) -> R<Vec<ConstId>> {
        positional.iter().map(|e| self.evaluateSubexpression(e)).collect()
    }

    fn evaluateNamedArguments(&mut self, named: &[NamedExpression]) -> R<Vec<(StrId, ConstId)>> {
        let mut result: Vec<(StrId, ConstId)> = Vec::with_capacity(named.len());
        for n in named {
            let value = self.evaluateSubexpression(&n.value)?;
            match result.iter_mut().find(|(name, _)| self.constants.string(*name) == self.constants.string(n.name)) {
                Some(entry) => entry.1 = value,
                None => result.push((n.name, value)),
            }
        }
        Ok(result)
    }

    fn namedValue(&self, named: &[(StrId, ConstId)], name: &[u8]) -> Option<ConstId> {
        named.iter().find(|(n, _)| self.constants.string(*n) == name).map(|(_, v)| *v)
    }

    /// `RecordConstant.fromTypeContext`.
    fn recordConstant(&mut self, positional: Vec<ConstId>, named: Vec<(StrId, ConstId)>) -> R<ConstId> {
        let mut positionalTypes = Vec::with_capacity(positional.len());
        for &c in &positional {
            positionalTypes.push(self.constantType(c)?);
        }
        let mut namedTypes = Vec::with_capacity(named.len());
        for &(name, c) in &named {
            namedTypes.push(NamedType { name, r#type: self.constantType(c)?, isRequired: false });
        }
        let recordType = DartType::Record(Box::new(RecordType { nullability: Nullability::nonNullable, positional: positionalTypes, named: namedTypes }));
        self.constants.canonicalize(Constant::Record { positional, named, recordType })
    }

    // Constructors.

    fn visitConstructorInvocation(&mut self, constructor: CnId, arguments: &Arguments) -> R<ConstId> {
        let ctor = match self.index.member(constructor) {
            Some(MemberNode::Constructor(c)) => c,
            _ => return Err(Abort::unported("a constructor not in the component")),
        };
        self.checkConstructorConst(ctor, "NonConstConstructor")?;
        let classRef = self.index.enclosingClass(constructor).unwrap();
        let class = self.index.class(classRef).unwrap();
        if class.flags & CLASS_ABSTRACT != 0 {
            return Err(Abort::error("AbstractClassInstantiation", "The class is abstract and can't be instantiated."));
        }
        let positional = self.evaluatePositionalArguments(&arguments.positional)?;
        let named = self.evaluateNamedArguments(&arguments.named)?;
        if Some(classRef) == self.internalSymbolClass {
            return match positional.first().map(|c| self.constants.get(*c).clone()) {
                Some(Constant::String(s)) if positional.len() == 1 => {
                    let name = self.string(s).to_vec();
                    let name = self.constants.internString(&name);
                    self.constants.canonicalize(Constant::Symbol { libraryReference: None, name })
                }
                _ => Err(Abort::error("ConstEvalInvalidSymbolName", "The symbol name must be a valid public Dart member name.")),
            };
        }
        let mut typeArguments = Vec::with_capacity(arguments.types.len());
        for t in &arguments.types {
            let t = self.evaluateDartType(t)?;
            typeArguments.push(self.convertType(&t)?);
        }
        while typeArguments.len() < class.typeParameters.len() {
            typeArguments.push(DartType::Dynamic);
        }
        let old = self.instanceBuilder.replace(InstanceBuilder { fields: Vec::new() });
        let caller = self.ctx.file;
        let result = self.handleConstructorInvocation(constructor, &typeArguments, &positional, &named, caller);
        let builder = std::mem::replace(&mut self.instanceBuilder, old).unwrap();
        result?;
        self.constants.canonicalize(Constant::Instance { classReference: classRef, typeArguments, fieldValues: builder.fields })
    }

    fn checkConstructorConst(&self, ctor: &Constructor, codeIfNonConst: &'static str) -> R<()> {
        if ctor.flags & CONSTRUCTOR_CONST == 0 {
            return Err(Abort::error(codeIfNonConst, "The constructor is not const."));
        }
        if let Some(body) = &ctor.function.body {
            if !matches!(**body, Statement::Empty) {
                return Err(Abort::error("ConstConstructorWithBody", "A const constructor can't have a body."));
            }
        }
        if ctor.flags & CONSTRUCTOR_EXTERNAL != 0 {
            return Err(Abort::error("ConstEvalExternalConstructor", "External constructors can't be evaluated in constant expressions."));
        }
        Ok(())
    }

    fn recordCoverage(&mut self, file: UriId, constructor: CnId) {
        match self.coverage.iter_mut().find(|(f, _)| *f == file) {
            Some((_, set)) => {
                if !set.contains(&constructor) {
                    set.push(constructor);
                }
            }
            None => self.coverage.push((file, vec![constructor])),
        }
    }

    /// `handleConstructorInvocation`.
    fn handleConstructorInvocation(
        &mut self,
        constructor: CnId,
        typeArguments: &[DartType],
        positional: &[ConstId],
        named: &[(StrId, ConstId)],
        caller: UriId,
    ) -> R<()> {
        let ctor = match self.index.member(constructor) {
            Some(MemberNode::Constructor(c)) => c,
            _ => return Err(Abort::unported("a constructor not in the component")),
        };
        let classRef = self.index.enclosingClass(constructor).unwrap();
        let class = self.index.class(classRef).unwrap();
        self.withNewEnvironment(|this| -> R<()> {
            this.recordCoverage(caller, constructor);
            for (p, t) in class.typeParameters.iter().zip(typeArguments) {
                this.env.typeParameters.insert(p.id, t.clone());
            }
            let function = &ctor.function;
            for (i, parameter) in function.positionalParameters.iter().enumerate() {
                let value = match positional.get(i) {
                    Some(v) => *v,
                    None => this.withFile(ctor.fileUri, |this| this.evaluateNullableSubexpression(parameter.initializer.as_deref()))?,
                };
                this.env.variables.insert(parameter.id, value);
            }
            for parameter in &function.namedParameters {
                let name = this.string(parameter.name).to_vec();
                let value = match this.namedValue(named, &name) {
                    Some(v) => v,
                    None => this.withFile(ctor.fileUri, |this| this.evaluateNullableSubexpression(parameter.initializer.as_deref()))?,
                };
                this.env.variables.insert(parameter.id, value);
            }
            for field in &class.fields {
                if field.flags & FIELD_STATIC == 0 {
                    let value = this.withFile(field.fileUri, |this| this.evaluateNullableSubexpression(field.initializer.as_deref()))?;
                    this.instanceBuilder.as_mut().unwrap().setFieldValue(field.fieldReference, value);
                }
            }
            for init in &ctor.initializers {
                match init {
                    Initializer::Field { fieldReference, value, .. } => {
                        let value = this.withFile(ctor.fileUri, |this| this.evaluateSubexpression(value))?;
                        this.instanceBuilder.as_mut().unwrap().setFieldValue(*fieldReference, value);
                    }
                    Initializer::Local { variable, .. } => {
                        let value = this.withFile(ctor.fileUri, |this| this.evaluateNullableSubexpression(variable.initializer.as_deref()))?;
                        this.env.variables.insert(variable.id, value);
                    }
                    Initializer::Super { targetReference, arguments, .. } => {
                        let target = match this.index.member(*targetReference) {
                            Some(MemberNode::Constructor(c)) => c,
                            _ => return Err(Abort::unported("a super constructor not in the component")),
                        };
                        this.checkConstructorConst(target, "ConstConstructorWithNonConstSuper")?;
                        let supertype = class.supertype.as_ref().unwrap();
                        let mut types = Vec::with_capacity(supertype.typeArguments.len());
                        for t in &supertype.typeArguments {
                            types.push(this.evaluateDartType(t)?);
                        }
                        let (positional, named) = this.withFile(ctor.fileUri, |this| -> R<_> {
                            Ok((this.evaluatePositionalArguments(&arguments.positional)?, this.evaluateNamedArguments(&arguments.named)?))
                        })?;
                        this.handleConstructorInvocation(*targetReference, &types, &positional, &named, caller)?;
                    }
                    Initializer::Redirecting { targetReference, arguments, .. } => {
                        let target = match this.index.member(*targetReference) {
                            Some(MemberNode::Constructor(c)) => c,
                            _ => return Err(Abort::unported("a redirection target not in the component")),
                        };
                        this.checkConstructorConst(target, "ConstConstructorRedirectionToNonConst")?;
                        let (positional, named) = this.withFile(ctor.fileUri, |this| -> R<_> {
                            Ok((this.evaluatePositionalArguments(&arguments.positional)?, this.evaluateNamedArguments(&arguments.named)?))
                        })?;
                        this.handleConstructorInvocation(*targetReference, typeArguments, &positional, &named, caller)?;
                    }
                    Initializer::Assert { statement, .. } => this.withFile(ctor.fileUri, |this| this.checkAssert(statement))?,
                    Initializer::Invalid { fileOffset, message, .. } => return Err(Abort::Invalid { fileOffset: *fileOffset, message: *message }),
                }
            }
            Ok(())
        })
    }

    /// `checkAssert`.
    fn checkAssert(&mut self, statement: &Statement) -> R<()> {
        let (condition, message) = match statement {
            Statement::Assert { condition, message, .. } => (condition, message),
            _ => return Err(Abort::unported("an assert initializer that is not an assert statement")),
        };
        let value = self.evaluateSubexpression(condition)?;
        match self.constants.get(value) {
            Constant::Bool(true) => Ok(()),
            Constant::Bool(false) => {
                if let Some(message) = message {
                    let _ = self.evaluateSubexpression(message)?;
                }
                Err(Abort::error("ConstEvalFailedAssertion", "This assertion failed."))
            }
            _ => Err(Abort::error("ConstEvalInvalidType", "The assert condition is not a bool.")),
        }
    }

    // Invocations.

    fn handleEquals(&mut self, left: ConstId, right: ConstId) -> R<ConstId> {
        if !self.enablePrimitiveEquality() {
            let primitive = matches!(self.constants.get(left), Constant::Null | Constant::Bool(_) | Constant::Int(_) | Constant::Double(_) | Constant::String(_))
                || matches!(self.constants.get(right), Constant::Null);
            if primitive {
                if let Some(result) = self.doubleSpecialCases(left, right) {
                    return self.bool_(result);
                }
                return self.bool_(left == right);
            }
            return Err(Abort::error("ConstEvalInvalidEqualsOperandType", "The receiver of '==' is not a primitive constant."));
        }
        let leftIsDouble = matches!(self.constants.get(left), Constant::Double(_));
        let rightIsNull = matches!(self.constants.get(right), Constant::Null);
        if self.hasPrimitiveEqual(left)? || leftIsDouble || rightIsNull {
            if let Some(result) = self.doubleSpecialCases(left, right) {
                return self.bool_(result);
            }
            return self.bool_(left == right);
        }
        Err(Abort::error("ConstEvalEqualsOperandNotPrimitiveEquality", "The receiver of '==' does not have primitive equality."))
    }

    fn doubleSpecialCases(&self, a: ConstId, b: ConstId) -> Option<bool> {
        match (self.constants.get(a), self.constants.get(b)) {
            (Constant::Double(x), Constant::Double(y)) => {
                if x.is_nan() && y.is_nan() {
                    return Some(false);
                }
                if *x == 0.0 && *y == 0.0 {
                    return Some(true);
                }
                None
            }
            (Constant::Double(x), Constant::Int(y)) => Some(*x == *y as f64),
            (Constant::Int(x), Constant::Double(y)) => Some(*x as f64 == *y),
            _ => None,
        }
    }

    fn numText(&self, c: ConstId) -> String {
        match self.constants.get(c) {
            Constant::Int(v) => v.to_string(),
            Constant::Double(v) => dartDoubleToString(*v),
            _ => String::new(),
        }
    }

    /// `_handleInvocation`.
    fn handleInvocation(&mut self, op: &str, receiver: ConstId, positional: &[ConstId]) -> R<ConstId> {
        if positional.len() == 1 && op == "==" {
            return self.handleEquals(receiver, positional[0]);
        }
        let invalid = |op: &str| Abort::error("ConstEvalInvalidMethodInvocation", format!("The method '{op}' can't be invoked in a constant expression."));
        match self.constants.get(receiver).clone() {
            Constant::String(s) => {
                if positional.len() == 1 && op == "+" {
                    if let Constant::String(t) = self.constants.get(positional[0]).clone() {
                        let mut bytes = self.string(s).to_vec();
                        bytes.extend_from_slice(self.string(t));
                        return self.constants.stringConstant(&bytes);
                    }
                    return Err(Abort::error("ConstEvalInvalidBinaryOperandType", "Binary operator '+' on a String constant requires a String operand."));
                }
                Err(invalid(op))
            }
            Constant::Int(a) => {
                if positional.is_empty() {
                    let folded = folder::vmFoldUnaryOperator(op, a)?;
                    return self.folded(folded);
                }
                if positional.len() == 1 {
                    let other = positional[0];
                    match self.constants.get(other).clone() {
                        Constant::Int(b) => {
                            let folded = folder::vmFoldBinaryOperator(op, a, b)?;
                            return self.folded(folded);
                        }
                        Constant::Double(b) => {
                            if matches!(op, "|" | "&" | "^" | "<<" | ">>" | ">>>") {
                                return Err(Abort::error("ConstEvalInvalidBinaryOperandType", format!("Binary operator '{op}' requires an int operand.")));
                            }
                            let text = (a.to_string(), self.numText(other));
                            return self.evaluateBinaryNumericOperation(op, a as f64, b, &text.0, &text.1);
                        }
                        _ => {}
                    }
                    return Err(Abort::error("ConstEvalInvalidBinaryOperandType", format!("Binary operator '{op}' requires a num operand.")));
                }
                Err(invalid(op))
            }
            Constant::Double(a) => {
                if matches!(op, "|" | "&" | "^" | "<<" | ">>" | ">>>") {
                    return Err(Abort::error("ConstEvalInvalidBinaryOperandType", format!("Binary operator '{op}' requires an int receiver.")));
                }
                if positional.is_empty() {
                    if op == "unary-" {
                        return self.constants.canonicalize(Constant::Double(-a));
                    }
                } else if positional.len() == 1 {
                    let other = positional[0];
                    let b = match self.constants.get(other) {
                        Constant::Int(b) => *b as f64,
                        Constant::Double(b) => *b,
                        _ => return Err(Abort::error("ConstEvalInvalidBinaryOperandType", format!("Binary operator '{op}' requires a num operand."))),
                    };
                    let text = (self.numText(receiver), self.numText(other));
                    return self.evaluateBinaryNumericOperation(op, a, b, &text.0, &text.1);
                }
                Err(invalid(op))
            }
            Constant::Bool(a) => {
                if positional.len() == 1 {
                    if let Constant::Bool(b) = self.constants.get(positional[0]).clone() {
                        match op {
                            "|" => return self.bool_(a || b),
                            "&" => return self.bool_(a && b),
                            "^" => return self.bool_(a != b),
                            _ => {}
                        }
                    }
                }
                Err(invalid(op))
            }
            Constant::Null => Err(Abort::error("ConstEvalNullValue", "Null value during constant evaluation.")),
            _ => Err(invalid(op)),
        }
    }

    /// `evaluateBinaryNumericOperation`: one side is a double.
    fn evaluateBinaryNumericOperation(&mut self, op: &str, a: f64, b: f64, aText: &str, bText: &str) -> R<ConstId> {
        let value = match op {
            "+" => Folded::Double(a + b),
            "-" => Folded::Double(a - b),
            "*" => Folded::Double(a * b),
            "/" => Folded::Double(a / b),
            "~/" => {
                if b == 0.0 {
                    return Err(Abort::error("ConstEvalZeroDivisor", format!("Binary operator '{op}' on '{aText}' requires non-zero divisor, but divisor was '0'.")));
                }
                folder::vmTruncatingDivide(a, b, aText, bText)?
            }
            "%" => Folded::Double(folder::doubleModulo(a, b)),
            "<" => Folded::Bool(a < b),
            "<=" => Folded::Bool(a <= b),
            ">=" => Folded::Bool(a >= b),
            ">" => Folded::Bool(a > b),
            _ => return Err(Self::notConstantExpression(&format!("Binary '{op}' operation"))),
        };
        self.folded(value)
    }

    fn visitStaticInvocation(&mut self, target: CnId, arguments: &Arguments) -> R<ConstId> {
        let procedure = match self.index.member(target) {
            Some(MemberNode::Procedure(p)) => p,
            _ => return Err(Abort::unported("a static invocation of something that is not a procedure")),
        };
        let mut typeArguments = Vec::with_capacity(arguments.types.len());
        for t in &arguments.types {
            let t = self.evaluateDartType(t)?;
            typeArguments.push(self.convertType(&t)?);
        }
        let positional = self.evaluatePositionalArguments(&arguments.positional)?;
        let named = self.evaluateNamedArguments(&arguments.named)?;
        let library = self.index.enclosingLibrary(target).unwrap();
        let inCore = self.index.importUri(library) == "dart:core";
        let name = self.text(procedure.name.text);
        if procedure.kind == ProcedureKind::Factory {
            if procedure.flags & PROCEDURE_CONST != 0 {
                if inCore && positional.len() == 1 && (name == "fromEnvironment" || name == "hasEnvironment") {
                    return match self.constants.get(positional[0]).clone() {
                        Constant::String(key) => {
                            let key = self.text(key);
                            if name == "fromEnvironment" {
                                self.handleFromEnvironment(target, &key, &named)
                            } else {
                                let has = self.hasEnvironmentKey(&key)?;
                                self.bool_(has)
                            }
                        }
                        Constant::Null => Err(Abort::error("ConstEvalNullValue", "Null value during constant evaluation.")),
                        _ => Err(Abort::unported("an environment constant whose name is not a string")),
                    };
                } else if procedure.flags & PROCEDURE_EXTERNAL != 0 {
                    return Err(Abort::error("ConstEvalExternalFactory", "External factory constructors can't be evaluated in constant expressions."));
                }
                return Err(Self::notConstantExpression("Non-redirecting const factory invocation"));
            }
            return Err(Self::notConstantExpression("New expression"));
        } else if name == "identical" {
            let topLevelInCore = inCore && matches!(self.index.memberLoc(target).map(|l| l.parent), Some(MemberParent::Library(_)));
            if topLevelInCore {
                return self.bool_(positional[0] == positional[1]);
            }
        } else if procedure.flags & PROCEDURE_EXTENSION_TYPE_MEMBER != 0 {
            return Err(Abort::unported("an extension type member"));
        } else if procedure.flags & PROCEDURE_EXTENSION_MEMBER != 0 {
            return Err(Abort::error("ConstEvalExtension", "Extension operations can't be used in constant expressions."));
        }
        Err(Self::notConstantExpression("Static invocation"))
    }

    fn lookupEnvironment(&self, key: &str) -> R<Option<String>> {
        if key.starts_with("dart.library.") {
            return Err(Abort::unported("a dart.library. environment key"));
        }
        Ok(self.environmentDefines.get(key).cloned())
    }

    fn hasEnvironmentKey(&self, key: &str) -> R<bool> {
        if key.starts_with("dart.library.") {
            return Err(Abort::unported("a dart.library. environment key"));
        }
        Ok(self.environmentDefines.contains_key(key))
    }

    /// `_getFromEnvironmentDefaultValue`.
    fn fromEnvironmentDefaultValue(&mut self, target: CnId) -> R<ConstId> {
        let procedure = match self.index.member(target) {
            Some(MemberNode::Procedure(p)) => p,
            _ => unreachable!(),
        };
        let parameter = procedure
            .function
            .namedParameters
            .iter()
            .find(|v| self.string(v.name) == b"defaultValue")
            .ok_or_else(|| Abort::unported("fromEnvironment without defaultValue"))?;
        let initializer = parameter.initializer.as_deref().ok_or_else(|| Abort::unported("defaultValue without a default"))?;
        let ctx = self.contextOf(target)?;
        self.withContext(ctx, |this| this.evaluateSubexpression(initializer))
    }

    /// `_handleFromEnvironment`.
    fn handleFromEnvironment(&mut self, target: CnId, key: &str, named: &[(StrId, ConstId)]) -> R<ConstId> {
        let value = self.lookupEnvironment(key)?;
        let defaultValue = self.namedValue(named, b"defaultValue");
        let class = self.index.enclosingClass(target);
        if class == Some(self.core.boolClass) {
            if value.as_deref() == Some("true") {
                return self.bool_(true);
            } else if value.as_deref() == Some("false") {
                return self.bool_(false);
            }
            return match defaultValue {
                Some(d) => match self.constants.get(d) {
                    Constant::Bool(b) => {
                        let b = *b;
                        self.bool_(b)
                    }
                    Constant::Null => self.null(),
                    _ => self.bool_(false),
                },
                None => self.fromEnvironmentDefaultValue(target),
            };
        } else if class == Some(self.core.intClass) {
            if let Some(v) = &value {
                return match dartIntTryParse(v) {
                    Some(i) => self.constants.canonicalize(Constant::Int(i)),
                    None => match defaultValue {
                        Some(d) if matches!(self.constants.get(d), Constant::Int(_)) => Ok(d),
                        Some(_) => self.null(),
                        None => self.fromEnvironmentDefaultValue(target),
                    },
                };
            }
            return match defaultValue {
                Some(d) if matches!(self.constants.get(d), Constant::Int(_)) => Ok(d),
                Some(_) => self.null(),
                None => self.fromEnvironmentDefaultValue(target),
            };
        } else if class == Some(self.core.stringClass) {
            if let Some(v) = value {
                return self.constants.stringConstant(v.as_bytes());
            }
            return match defaultValue {
                Some(d) if matches!(self.constants.get(d), Constant::String(_)) => Ok(d),
                Some(_) => self.null(),
                None => self.fromEnvironmentDefaultValue(target),
            };
        }
        Err(Abort::unported("fromEnvironment on another class"))
    }

    // Types.

    /// `Constant.getType`.
    pub fn constantType(&self, c: ConstId) -> R<DartType> {
        let core = self.core;
        Ok(match self.constants.get(c) {
            Constant::Null => DartType::Null,
            Constant::Bool(_) => core.nonNullableRawType(core.boolClass),
            Constant::Int(_) => core.nonNullableRawType(core.intClass),
            Constant::Double(_) => core.nonNullableRawType(core.doubleClass),
            Constant::String(_) => core.nonNullableRawType(core.stringClass),
            Constant::Symbol { .. } => core.nonNullableRawType(core.symbolClass),
            Constant::Map { keyType, valueType, .. } => self.tenv.mapType(keyType, valueType),
            Constant::List { typeArgument, .. } => self.tenv.listType(typeArgument),
            Constant::Set { typeArgument, .. } => self.tenv.setType(typeArgument),
            Constant::Record { recordType, .. } => recordType.clone(),
            Constant::Instance { classReference, typeArguments, .. } => {
                DartType::Interface { nullability: Nullability::nonNullable, classReference: *classReference, typeArguments: typeArguments.clone() }
            }
            Constant::TypeLiteral { .. } => core.nonNullableRawType(core.typeClass),
            Constant::StaticTearOff { targetReference } | Constant::ConstructorTearOff { targetReference } | Constant::RedirectingFactoryTearOff { targetReference } => {
                self.memberFunctionType(*targetReference)?
            }
            Constant::Instantiation { tearOffConstant, types } => match self.constantType(*tearOffConstant)? {
                t @ DartType::Function(_) => self.instantiate(t, types),
                _ => return Err(Abort::unported("instantiating a constant that is not a function")),
            },
            _ => return Err(Abort::unported("the type of an unevaluated constant or typedef tear-off")),
        })
    }

    /// `FunctionNode.computeFunctionType(nonNullable)`: a generic function's
    /// type parameters become fresh structural parameters
    /// (`getFreshStructuralParametersFromTypeParameters`).
    fn computeFunctionType(&self, function: &FunctionNode) -> DartType {
        self.computeFunctionTypeWith(function, &function.typeParameters)
    }

    /// `computeThisFunctionType` of a member: a constructor's function type
    /// takes its class's type parameters.
    fn memberFunctionType(&self, member: CnId) -> R<DartType> {
        match self.index.member(member) {
            Some(MemberNode::Constructor(c)) => {
                let class = self.index.class(self.index.enclosingClass(member).unwrap()).unwrap();
                Ok(self.computeFunctionTypeWith(&c.function, &class.typeParameters))
            }
            Some(m) => Ok(self.computeFunctionType(m.function().unwrap())),
            None => Err(Abort::unported("a tear-off of a member not in the component")),
        }
    }

    /// `FunctionTypeInstantiator.instantiate`.
    fn instantiate(&self, t: DartType, typeArguments: &[DartType]) -> DartType {
        match t {
            DartType::Function(f) => {
                let instantiator = kernel::type_algebra::FunctionTypeInstantiator::fromInstantiation(&f, typeArguments.to_vec());
                let bare = DartType::Function(Box::new(FunctionType { typeParameters: vec![], ..(*f).clone() }));
                instantiator.substitute(&self.types.scope, &bare)
            }
            other => other,
        }
    }

    /// `Expression.getStaticType` for the tear-offs and instantiations,
    /// where the kernel crate's version does not give constructors their
    /// class's type parameters; the kernel crate's for the rest.
    pub fn staticType(&self, node: &Expression) -> R<DartType> {
        match node {
            Expression::StaticTearOff { targetReference, .. }
            | Expression::ConstructorTearOff { targetReference, .. }
            | Expression::RedirectingFactoryTearOff { targetReference, .. } => self.memberFunctionType(*targetReference),
            Expression::Instantiation { expression, typeArguments, .. } => Ok(self.instantiate(self.staticType(expression)?, typeArguments)),
            Expression::FileUriExpression { expression, .. } => self.staticType(expression),
            _ => {
                let stc = self.ctx.stc.clone();
                std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| stc.getStaticType(node)))
                    .map_err(|_| Abort::unported("a static type kernel's getStaticType does not compute"))
            }
        }
    }

    fn computeFunctionTypeWith(&self, function: &FunctionNode, typeParameters: &[TypeParameter]) -> DartType {
        let plain = computeFunctionType(function, Nullability::nonNullable, self.index);
        if typeParameters.is_empty() {
            return plain;
        }
        let scope = &self.types.scope;
        let fresh: Vec<TypeParamId> =
            typeParameters.iter().map(|p| scope.newParameter(p, DartType::Dynamic, DartType::Dynamic, true)).collect();
        let mut map = HashMap::new();
        for (old, new) in typeParameters.iter().zip(&fresh) {
            map.insert(old.id, DartType::TypeParameter { declaredNullability: scope.computeNullabilityFromBound(old.id), parameter: *new });
        }
        for (old, new) in typeParameters.iter().zip(&fresh) {
            scope.setBound(*new, types::substitute(self.types, &old.bound, &map));
            scope.setDefaultType(*new, types::substitute(self.types, &old.defaultType, &map));
        }
        let DartType::Function(f) = plain else { unreachable!() };
        let bare = DartType::Function(Box::new(FunctionType { typeParameters: vec![], ..(*f).clone() }));
        let DartType::Function(g) = types::substitute(self.types, &bare, &map) else { unreachable!() };
        DartType::Function(Box::new(FunctionType { typeParameters: scope.parameters(&fresh), ..*g }))
    }

    /// `isSubtype`.
    pub(crate) fn isSubtype(&self, c: ConstId, t: &DartType) -> R<bool> {
        if let (DartType::Record(rt), Constant::Record { positional, named, .. }) = (t, self.constants.get(c)) {
            if rt.positional.len() != positional.len()
                || rt.named.len() != named.len()
                || !rt.named.iter().all(|n| named.iter().any(|(m, _)| self.string(*m) == self.string(n.name)))
            {
                return Ok(false);
            }
            for (ft, fv) in rt.positional.iter().zip(positional.iter()) {
                if !self.isSubtype(*fv, ft)? {
                    return Ok(false);
                }
            }
            for n in &rt.named {
                let value = named.iter().find(|(m, _)| self.string(*m) == self.string(n.name)).unwrap().1;
                if !self.isSubtype(value, &n.r#type)? {
                    return Ok(false);
                }
            }
            return Ok(true);
        }
        let constantType = types::extensionTypeErasure(self.types, &self.constantType(c)?);
        Ok(types::isSubtypeOf(self.types, &constantType, t))
    }

    /// `ensureIsSubtype`.
    fn ensureIsSubtype(&self, c: ConstId, t: &DartType) -> R<ConstId> {
        if self.isSubtype(c, t)? {
            Ok(c)
        } else {
            Err(Abort::error("ConstEvalInvalidType", "The constant does not have the expected type."))
        }
    }

    /// `_evaluateDartType`: substitutes the environment's type parameters.
    fn evaluateDartType(&self, t: &DartType) -> R<DartType> {
        let erased = types::extensionTypeErasure(self.types, t);
        let result = types::substitute(self.types, &erased, &self.env.typeParameters);
        if types::hasFreeTypeParameter(&self.types.scope, &result) {
            return Err(Abort::error("TypeVariableInConstantContext", "Type variables can't be used as constants."));
        }
        Ok(result)
    }

    /// `convertType`: `norm`.
    fn convertType(&self, t: &DartType) -> R<DartType> {
        Ok(types::norm(self.types, t))
    }

    /// `hasPrimitiveEqual`.
    pub fn hasPrimitiveEqual(&mut self, c: ConstId) -> R<bool> {
        match self.constants.get(c).clone() {
            Constant::Int(_) => return Ok(true),
            Constant::Record { positional, named, .. } => {
                for field in positional.iter().chain(named.iter().map(|(_, v)| v)) {
                    if !self.hasPrimitiveEqual(*field)? {
                        return Ok(false);
                    }
                }
            }
            _ => {}
        }
        match self.constantType(c)? {
            DartType::Interface { classReference, .. } => {
                let mut result = self.classHasPrimitiveEqual(classReference);
                if result && self.enablePrimitiveEquality() {
                    result = self.classHasPrimitiveHashCode(classReference);
                }
                Ok(result)
            }
            _ => Ok(true),
        }
    }

    fn classHasPrimitiveEqual(&mut self, class: CnId) -> bool {
        if let Some(&cached) = self.primitiveEqualCache.get(&class) {
            return cached;
        }
        let klass = self.index.class(class).unwrap();
        for procedure in &klass.procedures {
            if procedure.kind == ProcedureKind::Operator
                && self.string(procedure.name.text) == b"=="
                && procedure.flags & PROCEDURE_ABSTRACT == 0
                && !isForwardingStub(procedure)
            {
                self.primitiveEqualCache.insert(class, false);
                return false;
            }
        }
        let superclass = match &klass.supertype {
            Some(s) => s.className,
            None => return true,
        };
        let result = self.classHasPrimitiveEqual(superclass);
        self.primitiveEqualCache.insert(class, result);
        result
    }

    fn classHasPrimitiveHashCode(&mut self, class: CnId) -> bool {
        if let Some(&cached) = self.primitiveHashCodeCache.get(&class) {
            return cached;
        }
        let klass = self.index.class(class).unwrap();
        for procedure in &klass.procedures {
            if procedure.kind == ProcedureKind::Getter
                && self.string(procedure.name.text) == b"hashCode"
                && procedure.flags & PROCEDURE_ABSTRACT == 0
                && !isForwardingStub(procedure)
            {
                self.primitiveHashCodeCache.insert(class, false);
                return false;
            }
        }
        for field in &klass.fields {
            if self.string(field.name.text) == b"hashCode" {
                self.primitiveHashCodeCache.insert(class, false);
                return false;
            }
        }
        let superclass = match &klass.supertype {
            Some(s) => s.className,
            None => return true,
        };
        let result = self.classHasPrimitiveHashCode(superclass);
        self.primitiveHashCodeCache.insert(class, result);
        result
    }

    /// `isAnnotatedWithPragma` for the evaluated annotations of a node.
    pub fn hasPragma(&self, annotations: &[Expression], name: &[u8]) -> bool {
        let (pragma, nameField) = match (self.pragmaClass, self.pragmaName) {
            (Some(p), Some(n)) => (p, n),
            _ => return false,
        };
        annotations.iter().any(|a| match a {
            Expression::ConstantExpression { constant, .. } | Expression::FileUriConstantExpression { constant, .. } => match self.constants.get(*constant) {
                Constant::Instance { classReference, fieldValues, .. } if *classReference == pragma => fieldValues
                    .iter()
                    .any(|(f, v)| *f == nameField && matches!(self.constants.get(*v), Constant::String(s) if self.string(*s) == name)),
                _ => false,
            },
            _ => false,
        })
    }
}

fn isForwardingStub(p: &Procedure) -> bool {
    p.stubKind == ProcedureStubKind::AbstractForwardingStub || p.stubKind == ProcedureStubKind::ConcreteForwardingStub
}

/// Dart's `int.tryParse` (decimal, optional sign, or `0x` hex), as the
/// environment lookup uses it.
fn dartIntTryParse(text: &str) -> Option<i64> {
    let t = text.trim();
    let (negative, digits) = match t.as_bytes().first() {
        Some(b'-') => (true, &t[1..]),
        Some(b'+') => (false, &t[1..]),
        _ => (false, t),
    };
    if digits.is_empty() {
        return None;
    }
    let (radix, digits) = if digits.len() > 2 && (digits.starts_with("0x") || digits.starts_with("0X")) { (16, &digits[2..]) } else { (10, digits) };
    if digits.is_empty() || !digits.chars().all(|c| c.is_digit(radix)) {
        return None;
    }
    let magnitude = u128::from_str_radix(digits, radix).ok()?;
    if negative {
        if magnitude > (i64::MAX as u128) + 1 {
            return None;
        }
        Some((magnitude as i128).wrapping_neg() as i64)
    } else if radix == 16 && magnitude <= u64::MAX as u128 {
        // Hex literals up to 2^64 - 1 wrap, as int.parse does on the VM.
        Some(magnitude as u64 as i64)
    } else if magnitude <= i64::MAX as u128 {
        Some(magnitude as i64)
    } else {
        None
    }
}

/// `StaticTypeContext.forAnnotations`: no member, so no `this` and no
/// variables.
pub fn annotationContext<'a>(tenv: &'a TypeEnvironment<'a>) -> StaticTypeContext<'a> {
    StaticTypeContext { env: tenv, thisType: None, variables: HashMap::new() }
}

// The transformer.

/// `ConstantsTransformer`: rewrites the constant expressions of the
/// libraries it converts into `ConstantExpression`s.
pub struct ConstantsTransformer<'a> {
    pub ev: ConstantEvaluator<'a>,
    /// The libraries being converted (their fields are rewritten in their
    /// own visit; upstream's `visitStaticGet` rewrites them earlier, to the
    /// same result).
    targets: HashSet<CnId>,
}

fn isNullExpression(c: &Constants, e: &Expression) -> bool {
    match e {
        Expression::NullLiteral { .. } => true,
        Expression::ConstantExpression { constant, .. } => matches!(c.get(*constant), Constant::Null),
        _ => false,
    }
}

impl<'a> ConstantsTransformer<'a> {
    /// `makeConstantExpression`.
    fn makeConstantExpression(&self, constant: ConstId, node: &Expression) -> R<Expression> {
        let r#type = self.ev.staticType(node)?;
        let fileOffset = expressionFileOffset(node);
        Ok(match node {
            Expression::FileUriExpression { fileUri, .. } | Expression::FileUriConstantExpression { fileUri, .. } => {
                Expression::FileUriConstantExpression { fileOffset, fileUri: *fileUri, r#type, constant }
            }
            _ => Expression::ConstantExpression { fileOffset, r#type, constant },
        })
    }

    /// `evaluateAndTransformWithContext`, in place.
    fn evaluateAndReplace(&mut self, e: &mut Expression) -> R<()> {
        let constant = match self.ev.evaluate(e) {
            Ok(c) => c,
            // `makeConstantExpression` of an `UnevaluatedConstant` holding
            // an `InvalidExpression`: that expression replaces the node.
            Err(Abort::Invalid { fileOffset, message }) => {
                *e = Expression::Invalid { fileOffset, message, expression: None };
                return Ok(());
            }
            Err(other) => return Err(other),
        };
        *e = self.makeConstantExpression(constant, e)?;
        Ok(())
    }

    fn withMember<T>(&mut self, reference: CnId, f: impl FnOnce(&mut Self) -> R<T>) -> R<T> {
        let ctx = self.ev.contextOf(reference)?;
        let old = std::mem::replace(&mut self.ev.ctx, ctx);
        let result = f(self);
        self.ev.ctx = old;
        result
    }

    fn withAnnotationContext<T>(&mut self, library: &'a Library, file: UriId, f: impl FnOnce(&mut Self) -> R<T>) -> R<T> {
        let ctx = Context { stc: Rc::new(annotationContext(self.ev.tenv)), library, file };
        let old = std::mem::replace(&mut self.ev.ctx, ctx);
        let result = f(self);
        self.ev.ctx = old;
        result
    }

    /// `transformAnnotations`. [member] says whether the annotated node is
    /// a procedure (for the pragma checks).
    fn transformAnnotations(&mut self, annotations: &mut [Expression], isProcedure: bool) -> R<()> {
        if annotations.is_empty() {
            return Ok(());
        }
        // `transformExpressions`: in a new environment.
        let old = std::mem::take(&mut self.ev.env);
        let mut result = Ok(());
        for a in annotations.iter_mut() {
            result = self.evaluateAndReplace(a);
            if result.is_err() {
                break;
            }
        }
        self.ev.env = old;
        result?;
        let _ = isProcedure;
        if self.ev.hasPragma(annotations, b"weak-tearoff-reference") || self.ev.hasPragma(annotations, b"external-effect") {
            return Err(Abort::unported("the weak-reference / external-effect pragma checks"));
        }
        if let Some(recordUse) = self.ev.recordUseClass {
            for a in annotations.iter() {
                if let Expression::ConstantExpression { constant, .. } | Expression::FileUriConstantExpression { constant, .. } = a {
                    if matches!(self.ev.constants.get(*constant), Constant::Instance { classReference, .. } if *classReference == recordUse) {
                        return Err(Abort::unported("RecordUse annotations"));
                    }
                }
            }
        }
        Ok(())
    }

    fn transformTypeParameters(&mut self, parameters: &mut [TypeParameter]) -> R<()> {
        for p in parameters {
            self.transformAnnotations(&mut p.annotations, false)?;
        }
        Ok(())
    }

    // Declarations.

    /// `convertLibrary`.
    pub fn convertLibrary(&mut self, original: &'a Library, library: &mut Library) -> R<()> {
        self.withAnnotationContext(original, original.fileUri, |this| {
            this.transformAnnotations(&mut library.annotations, false)?;
            for d in &mut library.dependencies {
                this.transformAnnotations(&mut d.annotations, false)?;
            }
            for p in &mut library.parts {
                this.transformAnnotations(&mut p.annotations, false)?;
            }
            for t in &mut library.typedefs {
                this.withFileOnly(t.fileUri, |this| {
                    this.transformAnnotations(&mut t.annotations, false)?;
                    this.transformTypeParameters(&mut t.typeParameters)
                })?;
            }
            for c in &mut library.classes {
                this.visitClass(original, c)?;
            }
            for e in &mut library.extensions {
                this.withFileOnly(e.fileUri, |this| {
                    this.transformAnnotations(&mut e.annotations, false)?;
                    this.transformTypeParameters(&mut e.typeParameters)
                })?;
            }
            for e in &mut library.extensionTypeDeclarations {
                this.withFileOnly(e.fileUri, |this| {
                    this.transformAnnotations(&mut e.annotations, false)?;
                    this.transformTypeParameters(&mut e.typeParameters)
                })?;
                for p in &mut e.procedures {
                    this.visitProcedure(p)?;
                }
            }
            for p in &mut library.procedures {
                this.visitProcedure(p)?;
            }
            for f in &mut library.fields {
                this.visitField(f)?;
            }
            Ok(())
        })
    }

    fn withFileOnly<T>(&mut self, file: UriId, f: impl FnOnce(&mut Self) -> R<T>) -> R<T> {
        let old = std::mem::replace(&mut self.ev.ctx.file, file);
        let result = f(self);
        self.ev.ctx.file = old;
        result
    }

    fn visitClass(&mut self, library: &'a Library, class: &mut Class) -> R<()> {
        self.withAnnotationContext(library, class.fileUri, |this| -> R<()> {
            this.transformAnnotations(&mut class.annotations, false)?;
            Ok(())
        })?;
        for f in &mut class.fields {
            self.visitField(f)?;
        }
        self.withAnnotationContext(library, class.fileUri, |this| this.transformTypeParameters(&mut class.typeParameters))?;
        for c in &mut class.constructors {
            self.visitConstructor(c)?;
        }
        for p in &mut class.procedures {
            self.visitProcedure(p)?;
        }
        Ok(())
    }

    fn visitProcedure(&mut self, p: &mut Procedure) -> R<()> {
        self.withMember(p.reference, |this| {
            this.transformAnnotations(&mut p.annotations, true)?;
            this.visitFunctionNode(&mut p.function)
        })
    }

    fn visitConstructor(&mut self, c: &mut Constructor) -> R<()> {
        self.withMember(c.reference, |this| {
            this.transformAnnotations(&mut c.annotations, false)?;
            for init in &mut c.initializers {
                this.visitInitializer(init)?;
            }
            this.visitFunctionNode(&mut c.function)
        })
    }

    fn visitField(&mut self, f: &mut Field) -> R<()> {
        self.withMember(f.fieldReference, |this| {
            this.transformAnnotations(&mut f.annotations, false)?;
            if let Some(initializer) = &mut f.initializer {
                if f.flags & FIELD_CONST != 0 {
                    this.evaluateAndReplace(initializer)?;
                } else {
                    this.transformExpression(initializer)?;
                }
            }
            Ok(())
        })
    }

    fn visitInitializer(&mut self, init: &mut Initializer) -> R<()> {
        match init {
            Initializer::Invalid { .. } => Ok(()),
            Initializer::Field { value, .. } => self.transformExpression(value),
            Initializer::Super { arguments, .. } | Initializer::Redirecting { arguments, .. } => self.transformArguments(arguments),
            Initializer::Local { variable, .. } => self.defaultVariable(variable),
            Initializer::Assert { statement, .. } => self.transformStatement(statement),
        }
    }

    /// `visitFunctionNode`.
    fn visitFunctionNode(&mut self, function: &mut FunctionNode) -> R<()> {
        self.transformTypeParameters(&mut function.typeParameters)?;
        for parameter in function.positionalParameters.iter_mut().chain(function.namedParameters.iter_mut()) {
            self.transformAnnotations(&mut parameter.annotations, false)?;
            if let Some(defaultValue) = &mut parameter.initializer {
                self.evaluateAndReplace(defaultValue)?;
            }
        }
        if let Some(body) = &mut function.body {
            self.transformStatement(body)?;
        }
        Ok(())
    }

    /// `defaultVariable`.
    fn defaultVariable(&mut self, variable: &mut Variable) -> R<()> {
        self.transformAnnotations(&mut variable.annotations, false)?;
        let isConst = variableIsConst(variable);
        if let Some(initializer) = &mut variable.initializer {
            if isConst {
                self.evaluateAndReplace(initializer)?;
            } else {
                self.transformExpression(initializer)?;
            }
        }
        Ok(())
    }

    fn transformArguments(&mut self, arguments: &mut Arguments) -> R<()> {
        for e in &mut arguments.positional {
            self.transformExpression(e)?;
        }
        for n in &mut arguments.named {
            self.transformExpression(&mut n.value)?;
        }
        Ok(())
    }

    fn transformExpressions(&mut self, list: &mut [Expression]) -> R<()> {
        for e in list {
            self.transformExpression(e)?;
        }
        Ok(())
    }

    // Statements.

    fn transformStatement(&mut self, s: &mut Statement) -> R<()> {
        match s {
            Statement::Expression(e) => {
                self.transformExpression(e)?;
                if matches!(**e, Expression::BlockExpression { .. }) {
                    return Err(Abort::unported("a block expression as a statement"));
                }
                Ok(())
            }
            Statement::Block { statements, .. } | Statement::AssertBlock { statements } => {
                for s in statements {
                    self.transformStatement(s)?;
                }
                Ok(())
            }
            Statement::Empty | Statement::Break { .. } | Statement::ContinueSwitch { .. } => Ok(()),
            Statement::Assert { condition, message, .. } => {
                self.transformExpression(condition)?;
                if let Some(m) = message {
                    self.transformExpression(m)?;
                }
                Ok(())
            }
            Statement::Labeled { body, .. } => self.transformStatement(body),
            Statement::While { condition, body, .. } => {
                self.transformExpression(condition)?;
                self.transformStatement(body)
            }
            Statement::Do { body, condition, .. } => {
                self.transformStatement(body)?;
                self.transformExpression(condition)
            }
            Statement::For { variables, condition, updates, body, .. } => {
                for v in variables {
                    self.defaultVariable(&mut v.variable)?;
                }
                if let Some(c) = condition {
                    self.transformExpression(c)?;
                }
                self.transformExpressions(updates)?;
                self.transformStatement(body)
            }
            Statement::ForIn { variable, iterable, body, .. } => {
                self.defaultVariable(variable)?;
                self.transformExpression(iterable)?;
                self.transformStatement(body)
            }
            Statement::Switch { expression, cases, .. } => {
                self.transformExpression(expression)?;
                for case in cases {
                    for e in &mut case.expressions {
                        self.evaluateAndReplace(e)?;
                    }
                    self.transformStatement(&mut case.body)?;
                }
                Ok(())
            }
            Statement::If { condition, then, otherwise, .. } => {
                self.transformExpression(condition)?;
                self.transformStatement(then)?;
                if let Some(o) = otherwise {
                    self.transformStatement(o)?;
                }
                Ok(())
            }
            Statement::Return { expression, .. } => {
                if let Some(e) = expression {
                    self.transformExpression(e)?;
                }
                Ok(())
            }
            Statement::TryCatch { body, catches, .. } => {
                self.transformStatement(body)?;
                for c in catches {
                    if let Some(v) = &mut c.exception {
                        self.defaultVariable(v)?;
                    }
                    if let Some(v) = &mut c.stackTrace {
                        self.defaultVariable(v)?;
                    }
                    self.transformStatement(&mut c.body)?;
                }
                Ok(())
            }
            Statement::TryFinally { body, finalizer, .. } => {
                self.transformStatement(body)?;
                self.transformStatement(finalizer)
            }
            Statement::Yield { expression, .. } => self.transformExpression(expression),
            Statement::VariableStatement { declaration, .. } => self.defaultVariable(&mut declaration.variable),
            Statement::FunctionDeclaration { variable, function, .. } => {
                self.defaultVariable(variable)?;
                self.visitFunctionNode(function)
            }
            Statement::IfCase { .. } | Statement::PatternVariableDeclaration { .. } | Statement::PatternSwitch { .. } => {
                Err(Abort::unported("patterns (lowered by this transformer upstream)"))
            }
        }
    }

    // Expressions.

    fn transformExpression(&mut self, e: &mut Expression) -> R<()> {
        use Expression::*;
        match e {
            SymbolLiteral { .. } | StaticTearOff { .. } | ConstructorTearOff { .. } | RedirectingFactoryTearOff { .. } => self.evaluateAndReplace(e),
            TypedefTearOff { .. } => Err(Abort::unported("typedef tear-offs")),
            EqualsCall { left, right, fileOffset, .. } => {
                self.transformExpression(left)?;
                self.transformExpression(right)?;
                let fileOffset = *fileOffset;
                if isNullExpression(&self.ev.constants, left) {
                    let other = std::mem::replace(&mut **right, NullLiteral { fileOffset: noOffset });
                    *e = EqualsNull { fileOffset, expression: Box::new(other) };
                } else if isNullExpression(&self.ev.constants, right) {
                    let other = std::mem::replace(&mut **left, NullLiteral { fileOffset: noOffset });
                    *e = EqualsNull { fileOffset, expression: Box::new(other) };
                }
                Ok(())
            }
            StaticGet { targetReference, .. } => {
                match self.ev.index.member(*targetReference) {
                    Some(MemberNode::Field(field)) if field.flags & FIELD_CONST != 0 => {
                        let library = self.ev.index.enclosingLibrary(*targetReference).unwrap();
                        if !self.targets.contains(&library.reference) {
                            // Upstream rewrites the target's initializer in
                            // place; for an evaluated one that changes nothing.
                            match field.initializer.as_deref() {
                                Some(ConstantExpression { constant, .. } | FileUriConstantExpression { constant, .. })
                                    if !matches!(self.ev.constants.get(*constant), Constant::Unevaluated { .. }) => {}
                                _ => return Err(Abort::unported("a const field of a library not being converted that is not evaluated")),
                            }
                        }
                        self.evaluateAndReplace(e)
                    }
                    Some(MemberNode::Procedure(p)) if p.kind == ProcedureKind::Method => self.evaluateAndReplace(e),
                    _ => Ok(()),
                }
            }
            Instantiation { expression, typeArguments, .. } => {
                self.transformExpression(expression)?;
                if matches!(**expression, ConstantExpression { .. } | FileUriConstantExpression { .. })
                    && typeArguments.iter().all(|t| !types::hasFreeTypeParameter(&self.ev.types.scope, t))
                {
                    return self.evaluateAndReplace(e);
                }
                Ok(())
            }
            VariableGet { variable, .. } => {
                let isConst = self.ev.ctx.stc.variables.get(variable).map(|v| variableIsConst(v));
                match isConst {
                    Some(true) => self.evaluateAndReplace(e),
                    Some(false) => Ok(()),
                    None => Err(Abort::unported("a variable outside the current member")),
                }
            }
            ListLiteral { isConst: true, .. } | SetLiteral { isConst: true, .. } | MapLiteral { isConst: true, .. } | RecordLiteral { isConst: true, .. } => {
                self.evaluateAndReplace(e)
            }
            ListLiteral { expressions, .. } | SetLiteral { expressions, .. } => self.transformExpressions(expressions),
            MapLiteral { entries, .. } => {
                for entry in entries {
                    self.transformExpression(&mut entry.key)?;
                    self.transformExpression(&mut entry.value)?;
                }
                Ok(())
            }
            RecordLiteral { positional, named, .. } => {
                self.transformExpressions(positional)?;
                for n in named.iter_mut() {
                    self.transformExpression(&mut n.value)?;
                }
                let allConstant = positional.iter().chain(named.iter().map(|n| &n.value)).all(|e| matches!(e, ConstantExpression { .. }));
                if allConstant {
                    let constantOf = |x: &Expression| match x {
                        ConstantExpression { constant, .. } => *constant,
                        _ => unreachable!(),
                    };
                    let positionalValues: Vec<ConstId> = positional.iter().map(constantOf).collect();
                    let namedValues: Vec<(StrId, ConstId)> = named.iter().map(|n| (n.name, constantOf(&n.value))).collect();
                    let constant = self.ev.recordConstant(positionalValues, namedValues)?;
                    *e = self.makeConstantExpression(constant, e)?;
                }
                Ok(())
            }
            StringConcatenation { expressions, .. } => {
                let mut allConstant = true;
                for x in expressions.iter_mut() {
                    self.transformExpression(x)?;
                    if allConstant {
                        allConstant = match x {
                            ConstantExpression { r#type, .. } => match r#type {
                                DartType::Null => true,
                                DartType::Interface { classReference, .. } => {
                                    let core = self.ev.core;
                                    [core.boolClass, core.intClass, core.doubleClass, core.stringClass].contains(classReference)
                                }
                                _ => false,
                            },
                            StringLiteral { .. } | IntLiteral { .. } | DoubleLiteral { .. } | BoolLiteral { .. } | NullLiteral { .. } => true,
                            _ => false,
                        };
                    }
                }
                if allConstant {
                    return self.evaluateAndReplace(e);
                }
                Ok(())
            }
            ListConcatenation { .. } | SetConcatenation { .. } | MapConcatenation { .. } => self.evaluateAndReplace(e),
            TypeLiteral { r#type, .. } => {
                if !types::hasFreeTypeParameter(&self.ev.types.scope, r#type) {
                    return self.evaluateAndReplace(e);
                }
                Ok(())
            }
            ConstructorInvocation { isConst: true, .. } | StaticInvocation { isConst: true, .. } => self.evaluateAndReplace(e),
            ConstructorInvocation { arguments, .. } => self.transformArguments(arguments),
            StaticInvocation { arguments, targetReference, .. } => {
                self.transformArguments(arguments)?;
                if let Some(MemberNode::Procedure(p)) = self.ev.index.member(*targetReference) {
                    if p.flags & (PROCEDURE_WEAK_TEAROFF_REFERENCE | PROCEDURE_EXTERNAL_EFFECT) != 0 {
                        return Err(Abort::unported("weak-reference checks"));
                    }
                }
                Ok(())
            }
            RedirectingFactoryInvocation { expression, .. } => {
                self.transformExpression(expression)?;
                let inner = std::mem::replace(&mut **expression, NullLiteral { fileOffset: noOffset });
                *e = inner;
                Ok(())
            }
            ConstantExpression { constant, .. } | FileUriConstantExpression { constant, .. } => {
                if matches!(self.ev.constants.get(*constant), Constant::Unevaluated { .. }) {
                    return Err(Abort::unported("an unevaluated constant in the input"));
                }
                Ok(())
            }
            SwitchExpression { .. } | PatternAssignment { .. } => Err(Abort::unported("patterns (lowered by this transformer upstream)")),
            FunctionExpression { function, .. } => self.visitFunctionNode(function),
            Let { variable, body, .. } => {
                self.defaultVariable(variable)?;
                self.transformExpression(body)
            }
            BlockExpression { body, value, .. } => {
                for s in body {
                    self.transformStatement(s)?;
                }
                self.transformExpression(value)
            }
            // Nodes whose children are transformed as they are.
            Invalid { expression, .. } => {
                if let Some(x) = expression {
                    self.transformExpression(x)?;
                }
                Ok(())
            }
            VariableSet { value, .. } | StaticSet { value, .. } => self.transformExpression(value),
            SuperPropertyGet { receiver, .. }
            | InstanceGet { receiver, .. }
            | RecordIndexGet { receiver, .. }
            | RecordNameGet { receiver, .. }
            | InstanceTearOff { receiver, .. }
            | DynamicGet { receiver, .. }
            | FunctionTearOff { receiver, .. } => self.transformExpression(receiver),
            SuperPropertySet { receiver, value, .. } | InstanceSet { receiver, value, .. } | DynamicSet { receiver, value, .. } => {
                self.transformExpression(receiver)?;
                self.transformExpression(value)
            }
            InstanceInvocation { receiver, arguments, .. }
            | InstanceGetterInvocation { receiver, arguments, .. }
            | DynamicInvocation { receiver, arguments, .. }
            | FunctionInvocation { receiver, arguments, .. }
            | SuperMethodInvocation { receiver, arguments, .. } => {
                self.transformExpression(receiver)?;
                self.transformArguments(arguments)
            }
            LocalFunctionInvocation { arguments, .. } => self.transformArguments(arguments),
            EqualsNull { expression, .. } => self.transformExpression(expression),
            Not { operand, .. } | NullCheck { operand, .. } | IsExpression { operand, .. } | AsExpression { operand, .. } => self.transformExpression(operand),
            AwaitExpression { operand, .. } => self.transformExpression(operand),
            LogicalExpression { left, right, .. } => {
                self.transformExpression(left)?;
                self.transformExpression(right)
            }
            ConditionalExpression { condition, then, otherwise, .. } => {
                self.transformExpression(condition)?;
                self.transformExpression(then)?;
                self.transformExpression(otherwise)
            }
            InstanceCreation { .. } => Err(Abort::unported("an instance creation in the input")),
            FileUriExpression { fileUri, expression, .. } => {
                let file = *fileUri;
                self.withFileOnly(file, |this| this.transformExpression(expression))
            }
            Throw { expression, .. } => self.transformExpression(expression),
            StringLiteral { .. }
            | IntLiteral { .. }
            | DoubleLiteral { .. }
            | BoolLiteral { .. }
            | NullLiteral { .. }
            | ThisExpression { .. }
            | Rethrow { .. }
            | LoadLibrary { .. }
            | CheckLibraryIsLoaded { .. } => Ok(()),
        }
    }
}

/// `ConstantCoverage` and `ConstantEvaluationData.coverage`: by file URI
/// id, the constructors evaluated, in the order first met.
pub type ConstantCoverage = Vec<(UriId, Vec<CnId>)>;

/// `transformLibraries` for the VM target with the given
/// `environmentDefines`: converts [libraries] (by reference) of [component]
/// in place, adds the constructor coverage to the component's sources as
/// `KernelTarget.runBuildTransformations` does, and returns the coverage.
/// On `Declined` the component is unchanged.
pub fn transformLibraries(
    component: &mut Component,
    libraries: &[CnId],
    environmentDefines: HashMap<String, String>,
) -> Result<ConstantCoverage, Declined> {
    let (converted, newConstants, newStrings, coverage) = {
        let comp: &Component = component;
        let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| -> Result<_, Declined> {
            let index = NodeIndex::new(comp);
            let core = CoreTypes::new(&index);
            let hierarchy = ClassHierarchy::new(&index, &core);
            let tenv = TypeEnvironment::new(&core, &hierarchy);
            let types = Types::new(&core, &hierarchy);
            let ev = ConstantEvaluator::new(&index, &core, &hierarchy, &tenv, &types, environmentDefines);
            if let Some(recordUse) = ev.recordUseClass {
                if comp.constants.iter().any(|c| matches!(c, Constant::Instance { classReference, .. } if *classReference == recordUse)) {
                    return Err(Declined("not ported: RecordUse annotations".into()));
                }
            }
            let mut transformer = ConstantsTransformer { ev, targets: libraries.iter().copied().collect() };
            let mut converted = Vec::with_capacity(libraries.len());
            for &reference in libraries {
                let li = index.libraryIndex(reference).ok_or_else(|| Declined(format!("no library {reference}")))?;
                let original = &comp.libraries[li];
                let mut library = original.clone();
                transformer.convertLibrary(original, &mut library)?;
                converted.push((li, library));
            }
            let ev = transformer.ev;
            Ok((converted, ev.constants.extra, ev.constants.extraStrings, ev.coverage))
        }));
        match outcome {
            Ok(result) => result?,
            Err(_) => return Err(Declined("a panic in a kernel helper this port relies on".into())),
        }
    };
    // New strings join the pool (each is new: `internString` looked the
    // pool up), so the ids the new constants hold stay valid.
    for s in newStrings {
        let before = component.strings.len();
        let id = component.strings.intern(&s);
        assert_eq!(id as usize, before, "a new constant string was already in the pool");
    }
    component.constants.extend(newConstants);
    for (li, library) in converted {
        component.libraries[li] = library;
    }
    for (file, constructors) in &coverage {
        if let Some(Some(source)) = component.sources.get_mut(*file as usize) {
            for c in constructors {
                if !source.constantCoverageConstructors.contains(c) {
                    source.constantCoverageConstructors.push(*c);
                }
            }
        }
    }
    Ok(coverage)
}

/// What oracle/capture.dart writes beside `<out>.pre.dill`: whether an error
/// was reported before constant evaluation, and the libraries it converts.
pub struct CapturedLibraries {
    pub hasSeenError: bool,
    /// `environmentDefines`; `None` when constant evaluation ran without.
    pub environmentDefines: Option<HashMap<String, String>>,
    pub importUris: Vec<String>,
}

impl CapturedLibraries {
    pub fn parse(text: &str) -> Self {
        let mut lines = text.lines();
        let hasSeenError = lines.next() == Some("hasSeenError=true");
        let mut environmentDefines = Some(HashMap::new());
        let mut importUris = Vec::new();
        for line in lines.filter(|l| !l.is_empty()) {
            if line == "nodefines" {
                environmentDefines = None;
            } else if let Some(define) = line.strip_prefix("define ") {
                let (key, value) = define.split_once('=').unwrap();
                environmentDefines.as_mut().unwrap().insert(key.to_string(), value.to_string());
            } else {
                importUris.push(line.to_string());
            }
        }
        CapturedLibraries { hasSeenError, environmentDefines, importUris }
    }
}

/// Reads a captured component, runs [transformLibraries] with no
/// environment defines (as capture.dart compiles) and writes the result,
/// or says why the port declined.
pub fn transformComponentBytes(bytes: &[u8], libraries: &CapturedLibraries) -> Result<Vec<u8>, Declined> {
    // capture.dart writes .pre.dill in the oracle's pre-lowering encoding
    // (format 141 wherever there is no pattern).
    use kernel::binary::ast_from_binary::loadPreLoweringComponentFromBytes;
    use kernel::binary::ast_to_binary::writeComponentToBytes;
    let mut component = loadPreLoweringComponentFromBytes(bytes).map_err(|e| Declined(format!("the kernel reader refused the input: {e:?}")))?;
    let references = {
        let index = NodeIndex::new(&component);
        let mut references = Vec::with_capacity(libraries.importUris.len());
        for uri in &libraries.importUris {
            match component.libraries.iter().find(|l| index.importUri(l) == *uri) {
                Some(l) => references.push(l.reference),
                None => return Err(Declined(format!("no library {uri} in the component"))),
            }
        }
        references
    };
    // `hasSeenError` only changes what upstream does after an error, and
    // the port declines on every error.
    let defines = libraries.environmentDefines.clone().ok_or_else(|| Declined("not ported: constant evaluation without environment defines".into()))?;
    transformLibraries(&mut component, &references, defines)?;
    writeComponentToBytes(&component).map_err(|e| Declined(format!("the kernel writer refused the result: {}", e.0)))
}
