// Port of lib/transformations/type_flow/summary.dart: the statements of a
// summary, their text and their simplification, and `Summary`.
//
// Upstream's statements are objects that point at each other; here they
// live in their summary's arena and refer to each other by index
// (`StmtId`), and a `TypeExpr` is a type or a statement. Equality of
// statements is identity, as upstream's.
//
// Statements name the kernel nodes they stand for by identity, as
// upstream's do: a type check holds the node it checks (`TypeCheckNode`),
// a read or write of a captured variable the analysis's box for it
// (`SharedVariable`). What the analysis learns while it applies a summary
// (argument types, call-site flags and targets, type-check outcomes) lives
// in cells on the statements, because upstream applies one summary while
// another application of it is still running (a recursive call with other
// argument types). `apply` itself is in analysis.rs, beside the call
// handler it drives.
use std::cell::{Cell, RefCell};
use std::rc::Rc;

use kernel::ast::{CnId, DartType, Expression, Variable};
use kernel::reference_index::MemberNode;
use kernel::src::printer::AstPrinter;
use kernel::type_environment::StaticTypeContext;

use super::Env;
use super::calls::{Args, Selector};
use super::types::*;

pub type StmtId = usize;

/// A node of the summarised component, by identity (its address), as
/// upstream's side tables key nodes. Valid while the component is.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct NodeId(pub usize);

impl NodeId {
    pub fn expression(node: &Expression) -> Self {
        NodeId(node as *const Expression as usize)
    }
    pub fn variable(node: &Variable) -> Self {
        NodeId(node as *const Variable as usize)
    }
}

/// `SharedVariable`: the box holding a captured variable (or a captured
/// `this`), shared by the summaries that read and write it. [id] is its
/// identity, given by the `SharedVariableBuilder` that made it; [name] is
/// what upstream's `toString` prints.
#[derive(Debug, Clone)]
pub struct SharedVariable {
    pub id: usize,
    pub name: Rc<str>,
}

impl PartialEq for SharedVariable {
    fn eq(&self, other: &Self) -> bool {
        self.id == other.id
    }
}

/// `TypeCheck.node`: the parameter, `as`/`is` expression or field (for the
/// parameter of an implicit setter) a type check is for.
#[derive(Debug, Clone, Copy)]
pub enum TypeCheckNode<'a> {
    Variable(&'a Variable),
    Expression(&'a Expression),
    Field(CnId),
    /// The function of a native procedure (its result is checked).
    Function(&'a kernel::ast::FunctionNode),
}

impl<'a> TypeCheckNode<'a> {
    pub fn id(&self) -> NodeId {
        match self {
            TypeCheckNode::Variable(v) => NodeId::variable(v),
            TypeCheckNode::Expression(e) => NodeId::expression(e),
            TypeCheckNode::Field(f) => NodeId(*f as usize),
            TypeCheckNode::Function(f) => NodeId(*f as *const kernel::ast::FunctionNode as usize),
        }
    }
}

/// The flags of a `Call` (summary.dart's `Call._flags`).
pub mod callFlags {
    pub const kMonomorphic: u8 = 1 << 0;
    pub const kPolymorphic: u8 = 1 << 1;
    pub const kNullableReceiver: u8 = 1 << 2;
    pub const kResultUsed: u8 = 1 << 3;
    pub const kReachable: u8 = 1 << 4;
    pub const kUseCheckedEntry: u8 = 1 << 5;
    pub const kReceiverMayBeInt: u8 = 1 << 6;
    pub const kInstanceCreation: u8 = 1 << 7;
}

/// What the analysis records on a `Call`: its flags (besides result used
/// and instance creation, which the collector sets and are fields of the
/// statement), its monomorphic target and its result type.
#[derive(Debug, Clone)]
pub struct CallState {
    pub flags: Cell<u8>,
    pub monomorphicTarget: RefCell<Option<MemberId>>,
    pub resultType: RefCell<Type>,
}

impl CallState {
    /// `Call(selector, ...)`: a call through anything but an interface
    /// selector uses the checked entry.
    pub fn new(selector: &Selector) -> Self {
        let flags = if selector.isInterface() { 0 } else { callFlags::kUseCheckedEntry };
        CallState { flags: Cell::new(flags), monomorphicTarget: RefCell::new(None), resultType: RefCell::new(Type::Empty) }
    }
    pub fn has(&self, flag: u8) -> bool {
        self.flags.get() & flag != 0
    }
    pub fn set(&self, flag: u8) {
        self.flags.set(self.flags.get() | flag);
    }
    /// `setPolymorphic`.
    pub fn setPolymorphic(&self) {
        self.flags.set((self.flags.get() & !callFlags::kMonomorphic) | callFlags::kPolymorphic);
        *self.monomorphicTarget.borrow_mut() = None;
    }
    /// `addTarget`.
    pub fn addTarget(&self, target: &MemberId) {
        if self.has(callFlags::kPolymorphic) {
            return;
        }
        if self.has(callFlags::kMonomorphic) {
            if self.monomorphicTarget.borrow().as_ref() != Some(target) {
                self.setPolymorphic();
            }
        } else {
            self.set(callFlags::kMonomorphic);
            *self.monomorphicTarget.borrow_mut() = Some(target.clone());
        }
    }
}

/// `NarrowNotNull`'s flags.
pub const canBeNullFlag: u8 = 1 << 0;
pub const canBeNotNullFlag: u8 = 1 << 1;

/// What `nullTests[node]` holds: a `NarrowNotNull` of the summary, or one
/// of upstream's shared instances whose outcome was known when the summary
/// was made (`alwaysNotNull`, `alwaysNull`, `unknown`), as its flags.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NullTest {
    Statement(StmtId),
    Fixed(u8),
}

/// `TypeExpr`: a type or a statement.
#[derive(Debug, Clone)]
pub enum TypeExpr {
    Type(Type),
    Stmt(StmtId),
}

impl PartialEq for TypeExpr {
    fn eq(&self, other: &Self) -> bool {
        match (self, other) {
            (TypeExpr::Type(a), TypeExpr::Type(b)) => a == b,
            (TypeExpr::Stmt(a), TypeExpr::Stmt(b)) => a == b,
            _ => false,
        }
    }
}

impl TypeExpr {
    pub fn ty(t: Type) -> Self {
        TypeExpr::Type(t)
    }
    pub fn empty() -> Self {
        TypeExpr::Type(Type::Empty)
    }
    pub fn isEmpty(&self) -> bool {
        matches!(self, TypeExpr::Type(Type::Empty))
    }
    pub fn asType(&self) -> Option<&Type> {
        match self {
            TypeExpr::Type(t) => Some(t),
            _ => None,
        }
    }
    pub fn asStmt(&self) -> Option<StmtId> {
        match self {
            TypeExpr::Stmt(s) => Some(*s),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UnaryOp {
    Move,
    IsNull,
    IsEmpty,
    Not,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BinaryOp {
    And,
    Or,
}

#[derive(Debug, Clone)]
pub enum StatementKind<'a> {
    /// `Parameter`; [argumentType] is what the analysis has seen passed.
    Parameter { name: String, staticTypeForNarrowing: Option<Type>, defaultValue: Option<Type>, argumentType: RefCell<Type> },
    Narrow { arg: TypeExpr, type_: Type },
    /// `NarrowNotNull`, a `Narrow` to `anyInstanceType`, with its flags.
    NarrowNotNull { arg: TypeExpr, flags: Cell<u8> },
    Join { name: Option<String>, staticType: DartType, values: Vec<TypeExpr> },
    Use { arg: TypeExpr },
    Call {
        selector: Selector,
        args: Args,
        staticResultType: Option<Type>,
        isInstanceCreation: bool,
        isResultUsed: bool,
        state: CallState,
    },
    Extract { arg: TypeExpr, referenceClass: CnId, paramIndex: usize, nullability: u8 },
    ApplyNullability { arg: TypeExpr, nullability: u8 },
    CreateConcreteType { cls: std::rc::Rc<TFClass>, flattenedTypeArgs: Vec<TypeExpr> },
    CreateRecordType { cls: std::rc::Rc<TFClass>, fieldTypes: Vec<TypeExpr> },
    CreateRuntimeType { klass: CnId, nullability: u8, flattenedTypeArgs: Vec<TypeExpr> },
    /// `TypeCheck`, with the outcomes the analysis records on it.
    TypeCheck {
        arg: TypeExpr,
        type_: TypeExpr,
        node: TypeCheckNode<'a>,
        staticType: Type,
        isTestedOnlyOnCheckedEntryPoint: bool,
        alwaysPass: Cell<bool>,
        alwaysFail: Cell<bool>,
    },
    Unary { op: UnaryOp, arg: TypeExpr },
    Binary { op: BinaryOp, arg1: TypeExpr, arg2: TypeExpr },
    ReadVariable { variable: SharedVariable },
    WriteVariable { variable: SharedVariable, arg: TypeExpr },
}

impl<'a> StatementKind<'a> {
    pub fn parameter(name: String, staticTypeForNarrowing: Option<Type>) -> Self {
        StatementKind::Parameter { name, staticTypeForNarrowing, defaultValue: None, argumentType: RefCell::new(Type::Empty) }
    }
    pub fn narrowNotNull(arg: TypeExpr) -> Self {
        StatementKind::NarrowNotNull { arg, flags: Cell::new(0) }
    }
    pub fn call(selector: Selector, args: Args, staticResultType: Option<Type>, isInstanceCreation: bool) -> Self {
        let state = CallState::new(&selector);
        StatementKind::Call { selector, args, staticResultType, isInstanceCreation, isResultUsed: false, state }
    }
    /// `TypeCheck(arg, type, node, staticType)`.
    pub fn typeCheck(arg: TypeExpr, type_: TypeExpr, node: TypeCheckNode<'a>, staticType: Type) -> Self {
        let isTestedOnlyOnCheckedEntryPoint = match node {
            TypeCheckNode::Variable(v) => !kernel::src::printer::VariableFlags::of(v).isCovariantByDeclaration,
            _ => false,
        };
        StatementKind::TypeCheck {
            arg,
            type_,
            node,
            staticType,
            isTestedOnlyOnCheckedEntryPoint,
            alwaysPass: Cell::new(true),
            alwaysFail: Cell::new(true),
        }
    }
}

#[derive(Debug, Clone)]
pub struct Statement<'a> {
    pub index: i64,
    pub condition: Option<TypeExpr>,
    pub kind: StatementKind<'a>,
}

impl<'a> Statement<'a> {
    pub fn new(kind: StatementKind<'a>) -> Self {
        Statement { index: -1, condition: None, kind }
    }

    /// `is Narrow` (a `NarrowNotNull` is one) and its `arg` and `type`.
    pub fn asNarrow(&self) -> Option<(&TypeExpr, Type)> {
        match &self.kind {
            StatementKind::Narrow { arg, type_ } => Some((arg, type_.clone())),
            StatementKind::NarrowNotNull { arg, .. } => Some((arg, anyInstanceType)),
            _ => None,
        }
    }
}

/// `Summary`, with the arena its statements live in, and the collector's
/// side tables for the nodes it was made from (upstream's
/// `SummaryCollector.callSites`, `explicitCasts`, `isTests` and
/// `nullTests`, kept per summary: each node belongs to one).
#[derive(Debug, Clone)]
pub struct Summary<'a> {
    pub arena: Vec<Statement<'a>>,
    pub statements: Vec<StmtId>,
    pub result: TypeExpr,
    pub parameterCount: usize,
    pub positionalParameterCount: usize,
    pub requiredParameterCount: usize,
    /// `resultType`: the union of every result an application computed.
    pub resultType: RefCell<Type>,
    /// The member whose variables the summary's type checks name (for its
    /// text only).
    pub member: Option<MemberNode<'a>>,
    pub callSites: Vec<(NodeId, StmtId)>,
    pub explicitCasts: Vec<(NodeId, StmtId)>,
    pub isTests: Vec<(NodeId, StmtId)>,
    pub nullTests: Vec<(NodeId, NullTest)>,
}

impl<'a> Summary<'a> {
    pub fn new(parameterCount: usize, positionalParameterCount: usize, requiredParameterCount: usize) -> Self {
        Summary {
            arena: Vec::new(),
            statements: Vec::new(),
            result: TypeExpr::empty(),
            parameterCount,
            positionalParameterCount,
            requiredParameterCount,
            resultType: RefCell::new(Type::Empty),
            member: None,
            callSites: Vec::new(),
            explicitCasts: Vec::new(),
            isTests: Vec::new(),
            nullTests: Vec::new(),
        }
    }

    /// A statement that is not (yet) part of the summary.
    pub fn alloc(&mut self, statement: Statement<'a>) -> StmtId {
        self.arena.push(statement);
        self.arena.len() - 1
    }

    /// `add`: a new statement, appended.
    pub fn addNew(&mut self, statement: Statement<'a>) -> StmtId {
        let id = self.alloc(statement);
        self.add(id);
        id
    }

    /// `add`: appends [id] and numbers it.
    pub fn add(&mut self, id: StmtId) -> StmtId {
        self.arena[id].index = self.statements.len() as i64;
        self.statements.push(id);
        id
    }

    pub fn reset(&mut self) {
        self.statements.clear();
    }

    pub fn st(&self, id: StmtId) -> &Statement<'a> {
        &self.arena[id]
    }

    pub fn stMut(&mut self, id: StmtId) -> &mut Statement<'a> {
        &mut self.arena[id]
    }

    /// `label`.
    pub fn label(&self, id: StmtId) -> String {
        let s = &self.arena[id];
        match &s.kind {
            StatementKind::Parameter { name, .. } => format!("%{name}"),
            StatementKind::Join { name: Some(n), .. } => n.clone(),
            _ => format!("t{}", s.index),
        }
    }

    pub fn exprText(&self, e: &TypeExpr, env: &Env) -> String {
        match e {
            TypeExpr::Type(t) => t.toText(env),
            TypeExpr::Stmt(s) => self.label(*s),
        }
    }

    fn list(&self, list: &[TypeExpr], env: &Env) -> String {
        list.iter().map(|e| self.exprText(e, env)).collect::<Vec<_>>().join(", ")
    }

    fn argsText(&self, args: &Args, env: &Env) -> String {
        let mut buf = String::from("(");
        let positional = args.positionalCount();
        for i in 0..positional {
            if i != 0 {
                buf.push_str(", ");
            }
            buf.push_str(&self.exprText(&args.values[i], env));
        }
        for (i, name) in args.names.iter().enumerate() {
            if positional + i != 0 {
                buf.push_str(", ");
            }
            buf.push_str(name);
            buf.push_str(": ");
            buf.push_str(&self.exprText(&args.values[positional + i], env));
        }
        buf.push(')');
        buf
    }

    /// `dump`.
    pub fn dump(&self, id: StmtId, env: &Env) -> String {
        let ctx = self.member.map(|m| StaticTypeContext::new(m, env.typeEnvironment));
        self.dumpWith(id, env, ctx.as_ref())
    }

    fn dumpWith(&self, id: StmtId, env: &Env, ctx: Option<&StaticTypeContext<'a>>) -> String {
        let s = &self.arena[id];
        let label = self.label(id);
        let cond = match &s.condition {
            Some(c) => format!(" {{{}}}", self.exprText(c, env)),
            None => String::new(),
        };
        let suffix = |n: u8| if n == kernel::core_types::Nullability::nullable { "?" } else { "" };
        match &s.kind {
            StatementKind::Parameter { staticTypeForNarrowing, .. } => {
                let mut text = format!("{label} = _Parameter #{}", s.index);
                if let Some(t) = staticTypeForNarrowing {
                    text.push_str(&format!(" [{}]", t.toText(env)));
                }
                text + &cond
            }
            StatementKind::Narrow { arg, type_ } => {
                format!("{label} = _Narrow ({} to {}){cond}", self.exprText(arg, env), type_.toText(env))
            }
            StatementKind::NarrowNotNull { arg, .. } => {
                format!("{label} = _Narrow ({} to {}){cond}", self.exprText(arg, env), anyInstanceType.toText(env))
            }
            StatementKind::Join { staticType, values, .. } => {
                let mut p = AstPrinter::new(env.index, None);
                p.writeType(staticType);
                format!("{label} = _Join [{}] ({}){cond}", p.getText(), self.list(values, env))
            }
            StatementKind::Use { arg } => format!("{label} = _Use ({}){cond}", self.exprText(arg, env)),
            StatementKind::Call { selector, args, isResultUsed, .. } => format!(
                "{label}{} = _Call {} {}{cond}",
                if *isResultUsed { "*" } else { "" },
                selector.toText(env),
                self.argsText(args, env)
            ),
            StatementKind::Extract { arg, referenceClass, paramIndex, nullability } => format!(
                "{label} = _Extract ({}[{}/{paramIndex}]{}){cond}",
                self.exprText(arg, env),
                AstPrinter::new(env.index, None).className(*referenceClass),
                suffix(*nullability)
            ),
            StatementKind::ApplyNullability { arg, nullability } => {
                format!("{label} = _ApplyNullability ({}, {}){cond}", self.exprText(arg, env), suffix(*nullability))
            }
            StatementKind::CreateConcreteType { cls, flattenedTypeArgs } => {
                let n = env.index.class(cls.classNode).map(|c| c.typeParameters.len()).unwrap_or(0);
                format!(
                    "{label} = _CreateConcreteType ({} @ ({})){cond}",
                    cls.toText(env),
                    self.list(&flattenedTypeArgs[..n.min(flattenedTypeArgs.len())], env)
                )
            }
            StatementKind::CreateRecordType { cls, fieldTypes } => {
                format!("{label} = _CreateRecordType ({} @ [{}]){cond}", cls.toText(env), self.list(fieldTypes, env))
            }
            StatementKind::CreateRuntimeType { klass, nullability, flattenedTypeArgs } => {
                let n = env.index.class(*klass).map(|c| c.typeParameters.len()).unwrap_or(0);
                format!(
                    "{label} = _CreateRuntimeType ({} @ ({}){}){cond}",
                    AstPrinter::new(env.index, None).className(*klass),
                    self.list(&flattenedTypeArgs[..n.min(flattenedTypeArgs.len())], env),
                    suffix(*nullability)
                )
            }
            StatementKind::TypeCheck { arg, type_, node, .. } => format!(
                "{label} = _TypeCheck ({} against {}) (for {}){cond}",
                self.exprText(arg, env),
                self.exprText(type_, env),
                nodeToText(node, env, ctx)
            ),
            StatementKind::Unary { op, arg } => format!("{label} = {:?} ({}){cond}", op, self.exprText(arg, env)),
            StatementKind::Binary { op, arg1, arg2 } => {
                format!("{label} = {:?} ({}, {}){cond}", op, self.exprText(arg1, env), self.exprText(arg2, env))
            }
            StatementKind::ReadVariable { variable } => format!("{label} = read {}{cond}", variable.name),
            StatementKind::WriteVariable { variable, arg } => format!("write {} = {}{cond}", variable.name, self.exprText(arg, env)),
        }
    }

    /// `toString`.
    pub fn toText(&self, env: &Env) -> String {
        let ctx = self.member.map(|m| StaticTypeContext::new(m, env.typeEnvironment));
        let lines: Vec<String> = self.statements.iter().map(|&s| self.dumpWith(s, env, ctx.as_ref())).collect();
        format!("{}\nRESULT: {}", lines.join("\n"), self.exprText(&self.result, env))
    }
}

/// `nodeToText(node)` for a type check's node, with the member's variables
/// in scope to name the variables it refers to.
fn nodeToText(node: &TypeCheckNode, env: &Env, ctx: Option<&StaticTypeContext>) -> String {
    let mut p = AstPrinter::new(env.index, ctx.map(|c| c.variables()));
    match node {
        TypeCheckNode::Expression(e) => p.writeExpression(e, None),
        TypeCheckNode::Variable(v) => p.writeVariableNode(v),
        TypeCheckNode::Field(f) => return MemberId::Node(*f).toText(env),
        TypeCheckNode::Function(_) => return "<native function>".into(),
    }
    p.getText()
}

/// `NarrowNotNull.handleArgument`: records whether [argType] can be null
/// and not null in [flags], and returns it without null.
pub fn handleNullArgument(flags: &Cell<u8>, argType: Type) -> Type {
    match argType {
        Type::Nullable(base) => {
            if matches!(*base, Type::Empty) {
                flags.set(flags.get() | canBeNullFlag);
            } else {
                flags.set(flags.get() | canBeNullFlag | canBeNotNullFlag);
            }
            std::rc::Rc::unwrap_or_clone(base)
        }
        other => {
            flags.set(flags.get() | canBeNotNullFlag);
            other
        }
    }
}
