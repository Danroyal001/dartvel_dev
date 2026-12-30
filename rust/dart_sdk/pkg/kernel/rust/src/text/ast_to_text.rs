// Port of lib/text/ast_to_text.dart: `Printer`, the multi-line text form of
// a component (`writeComponentFile`), with its `NameSystem`, `Namer`s,
// `Disambiguator` and `Precedence`.
//
// Upstream's printer is a visitor that writes to a sink, with an outer
// printer and inner printers (`createInner`) that share the sink and the
// names but keep their own indentation, spacing state and import table.
// Here the sink and the names are [Out], which every printer borrows in
// turn, and a printer's own state is [PState], kept between uses.
//
// Nodes upstream compares by identity are keyed by their ids: variables,
// type parameters, labels, switch cases and variable contexts by the ids
// the reader gave them, constants by their index in the component's
// constant table (which the binary format already shares by value), and
// references by their canonical names.
//
// Patterns, switch expressions, if-case statements and pattern statements
// have no printer methods upstream; they print as their class names
// (`defaultExpression`, `defaultStatement`), as here.
use crate::fx::{HashMap, HashSet};

use crate::ast::*;
use crate::binary::tag::Tag;
use crate::core_types::Nullability;
use crate::import_table::LibraryImportTable;
use crate::reference_index::{MemberNode, MemberParent, NodeIndex, TypeParameterDeclaration};
use crate::src::printer::{doubleToString, escapeString};
use crate::visitor::{Node, visitDescendants};

/// `Namer`.
pub struct Namer<T: std::hash::Hash + Eq + Copy> {
    pub index: usize,
    pub map: HashMap<T, String>,
    pub prefix: &'static str,
}

impl<T: std::hash::Hash + Eq + Copy> Namer<T> {
    pub fn new(prefix: &'static str) -> Self {
        Namer { index: 0, map: HashMap::default(), prefix }
    }

    pub fn getName(&mut self, key: T) -> String {
        if let Some(name) = self.map.get(&key) {
            return name.clone();
        }
        self.index += 1;
        let name = format!("{}{}", self.prefix, self.index);
        self.map.insert(key, name.clone());
        name
    }
}

/// `VariableNamer`.
pub struct VariableNamer {
    pub namer: Namer<VarId>,
    pub infix: &'static str,
    /// `disambiguation`: the variables given each name, in order.
    pub disambiguation: HashMap<String, Vec<VarId>>,
}

impl VariableNamer {
    /// `getVariableName`.
    pub fn getVariableName(&mut self, variable: VarId, cosmeticName: Option<String>) -> String {
        match cosmeticName {
            None => self.namer.getName(variable),
            Some(name) => {
                if let Some(n) = self.namer.map.get(&variable) {
                    return n.clone();
                }
                let n = self.disambiguate(variable, name);
                self.namer.map.insert(variable, n.clone());
                n
            }
        }
    }

    fn disambiguate(&mut self, variable: VarId, name: String) -> String {
        match self.disambiguation.get_mut(&name) {
            Some(set) => {
                let disambiguated = format!("{name}{}{}", self.infix, set.len());
                if !set.contains(&variable) {
                    set.push(variable);
                }
                disambiguated
            }
            None => {
                self.disambiguation.insert(name.clone(), vec![variable]);
                name
            }
        }
    }

    /// `clearDisambiguations`.
    pub fn clearDisambiguations(&mut self) {
        for set in self.disambiguation.values() {
            for variable in set {
                self.namer.map.remove(variable);
            }
        }
        self.disambiguation.clear();
    }
}

/// `ConstantNamer`: names in the order upstream's map holds them.
pub struct ConstantNamer {
    pub index: usize,
    pub map: HashMap<ConstId, String>,
    pub order: Vec<ConstId>,
}

/// `Disambiguator<Reference, CanonicalName>`: upstream always has the
/// reference (a canonical name's `reference` is never null), so one map.
pub struct Disambiguator {
    pub names: HashMap<CnId, String>,
    pub usedNames: HashSet<String>,
}

impl Disambiguator {
    fn disambiguate(&mut self, key: CnId, proposeName: impl FnOnce() -> String) -> String {
        if let Some(r) = self.names.get(&key) {
            return r.clone();
        }
        let proposed = proposeName();
        let name = if self.usedNames.insert(proposed.clone()) {
            proposed
        } else {
            let mut i = 2;
            while !self.usedNames.insert(format!("{proposed}{i}")) {
                i += 1;
            }
            format!("{proposed}{i}")
        };
        self.names.insert(key, name.clone());
        name
    }
}

/// A label (`LabeledStatement`) or a switch case, which share a namer.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum LabelKey {
    Label(LabelId),
    SwitchCase(SwitchCaseId),
}

/// `NameSystem`.
pub struct NameSystem {
    pub variables: VariableNamer,
    pub libraries: Namer<CnId>,
    pub typeParameters: Namer<TypeParamId>,
    pub structuralParameters: Namer<TypeParamId>,
    pub labels: Namer<LabelKey>,
    pub constants: ConstantNamer,
    pub contexts: Namer<ContextId>,
    pub prefixes: Disambiguator,
}

impl NameSystem {
    pub fn new() -> Self {
        NameSystem {
            variables: VariableNamer { namer: Namer::new("#t"), infix: "##", disambiguation: HashMap::default() },
            libraries: Namer::new("#lib"),
            typeParameters: Namer::new("#T"),
            structuralParameters: Namer::new("#T"),
            labels: Namer::new("#L"),
            constants: ConstantNamer { index: 0, map: HashMap::default(), order: Vec::new() },
            contexts: Namer::new("#ctx"),
            prefixes: Disambiguator { names: HashMap::default(), usedNames: HashSet::default() },
        }
    }
}

/// `NameSystem.abbreviateName`.
pub fn abbreviateName(name: &str) -> String {
    let name = match name.rfind(['.', ':']) {
        Some(dot) => &name[dot + 1..],
        None => name,
    };
    let units: Vec<u16> = name.encode_utf16().collect();
    if units.len() > 4 { String::from_utf16_lossy(&units[..3]) } else { name.to_string() }
}

/// Percent-decoding of a URI component (`Uri.pathSegments`).
fn percentDecode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && i + 2 < bytes.len()
            && let (Some(h), Some(l)) = ((bytes[i + 1] as char).to_digit(16), (bytes[i + 2] as char).to_digit(16))
        {
            out.push((h * 16 + l) as u8);
            i += 3;
            continue;
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// The path of a URI string (`Uri.path`).
fn uriPath(uri: &str) -> &str {
    // scheme
    let rest = match uri.find(':') {
        Some(colon) if uri[..colon].chars().all(|c| c.is_ascii_alphanumeric() || "+-.".contains(c)) && colon > 0 => {
            &uri[colon + 1..]
        }
        _ => uri,
    };
    // authority
    let rest = match rest.strip_prefix("//") {
        Some(r) => match r.find(['/', '?', '#']) {
            Some(i) => &r[i..],
            None => "",
        },
        None => rest,
    };
    match rest.find(['?', '#']) {
        Some(i) => &rest[..i],
        None => rest,
    }
}

/// `Uri.pathSegments.last` (or the whole URI when the path is empty).
fn lastPathSegmentOrUri(uri: &str) -> String {
    let path = uriPath(uri);
    if path.is_empty() {
        return uri.to_string();
    }
    let path = path.strip_prefix('/').unwrap_or(path);
    let last = path.rsplit('/').next().unwrap_or("");
    percentDecode(last)
}

/// `Precedence`.
pub mod Precedence {
    pub const EXPRESSION: i32 = 1;
    pub const CONDITIONAL: i32 = 2;
    pub const LOGICAL_NULL_AWARE: i32 = 3;
    pub const LOGICAL_OR: i32 = 4;
    pub const LOGICAL_AND: i32 = 5;
    pub const EQUALITY: i32 = 6;
    pub const RELATIONAL: i32 = 7;
    pub const BITWISE_OR: i32 = 8;
    pub const BITWISE_XOR: i32 = 9;
    pub const BITWISE_AND: i32 = 10;
    pub const SHIFT: i32 = 11;
    pub const ADDITIVE: i32 = 12;
    pub const MULTIPLICATIVE: i32 = 13;
    pub const PREFIX: i32 = 14;
    pub const POSTFIX: i32 = 15;
    pub const TYPE_LITERAL: i32 = 19;
    pub const PRIMARY: i32 = 20;
    pub const CALLEE: i32 = 21;
}

/// `logicalExpressionOperatorToString`.
fn logicalOperator(op: u8) -> &'static str {
    if op == 0 { "&&" } else { "||" }
}

/// `Precedence.of`.
pub fn precedenceOf(e: &Expression) -> i32 {
    use Expression as E;
    use Precedence::*;
    match e {
        E::Invalid { .. }
        | E::InstanceInvocation { .. }
        | E::InstanceGetterInvocation { .. }
        | E::DynamicInvocation { .. }
        | E::FunctionInvocation { .. }
        | E::LocalFunctionInvocation { .. }
        | E::SuperMethodInvocation { .. }
        | E::StaticInvocation { .. }
        | E::ConstructorInvocation { .. }
        | E::RedirectingFactoryInvocation { .. }
        | E::ThisExpression { .. }
        | E::StringLiteral { .. }
        | E::IntLiteral { .. }
        | E::DoubleLiteral { .. }
        | E::BoolLiteral { .. }
        | E::NullLiteral { .. } => CALLEE,
        E::EqualsCall { .. } | E::EqualsNull { .. } => EQUALITY,
        E::Not { .. } | E::AwaitExpression { .. } => PREFIX,
        E::LogicalExpression { operator, .. } => {
            if *operator == 0 {
                LOGICAL_AND
            } else {
                LOGICAL_OR
            }
        }
        E::ConditionalExpression { .. } => CONDITIONAL,
        E::IsExpression { .. } | E::AsExpression { .. } => RELATIONAL,
        E::NullCheck { .. }
        | E::StringConcatenation { .. }
        | E::SymbolLiteral { .. }
        | E::TypeLiteral { .. }
        | E::Rethrow { .. }
        | E::ListLiteral { .. }
        | E::SetLiteral { .. }
        | E::MapLiteral { .. }
        | E::RecordLiteral { .. }
        | E::VariableGet { .. }
        | E::InstanceGet { .. }
        | E::DynamicGet { .. }
        | E::InstanceTearOff { .. }
        | E::FunctionTearOff { .. }
        | E::SuperPropertyGet { .. }
        | E::RecordIndexGet { .. }
        | E::RecordNameGet { .. }
        | E::StaticGet { .. }
        | E::StaticTearOff { .. }
        | E::ConstructorTearOff { .. }
        | E::RedirectingFactoryTearOff { .. }
        | E::ConstantExpression { .. }
        | E::FileUriConstantExpression { .. }
        | E::SwitchExpression { .. } => PRIMARY,
        E::Throw { .. }
        | E::FunctionExpression { .. }
        | E::VariableSet { .. }
        | E::SuperPropertySet { .. }
        | E::StaticSet { .. }
        | E::TypedefTearOff { .. }
        | E::Let { .. }
        | E::BlockExpression { .. }
        | E::CheckLibraryIsLoaded { .. }
        | E::DynamicSet { .. }
        | E::FileUriExpression { .. }
        | E::InstanceCreation { .. }
        | E::InstanceSet { .. }
        | E::Instantiation { .. }
        | E::ListConcatenation { .. }
        | E::LoadLibrary { .. }
        | E::MapConcatenation { .. }
        | E::SetConcatenation { .. }
        | E::PatternAssignment { .. } => EXPRESSION,
    }
}

/// `procedureKindToString`.
pub fn procedureKindToString(kind: u8) -> &'static str {
    match kind {
        ProcedureKind::Method => "method",
        ProcedureKind::Getter => "get",
        ProcedureKind::Setter => "set",
        ProcedureKind::Operator => "operator",
        _ => "factory",
    }
}

/// `getAsyncMarkerKeyword`.
fn asyncMarkerKeyword(marker: u8) -> &'static str {
    match marker {
        0 => "sync",
        1 => "sync*",
        2 => "async",
        _ => "async*",
    }
}

const SPACE: u8 = 0;
const WORD: u8 = 1;
const SYMBOL: u8 = 2;

/// `Printer.emptyNameString`.
pub const emptyNameString: &str = "•";

/// `ImportTable`: none, a `ComponentImportTable` (every library of the
/// component), or a `LibraryImportTable` (the libraries in [order]).
#[derive(Clone)]
pub enum ImportTable {
    None,
    Component,
    Library { order: Vec<CnId>, paths: HashMap<CnId, String> },
}

/// What upstream's printers share: the sink and the names.
pub struct Out {
    pub sink: String,
    pub names: NameSystem,
}

/// A printer's own state.
#[derive(Clone)]
pub struct PState {
    pub indentation: usize,
    pub state: u8,
    pub importTable: ImportTable,
    pub currentLibrary: Option<CnId>,
    /// Whether the printer has the component's metadata (`createInner`).
    pub hasMetadata: bool,
}

impl PState {
    pub fn new(importTable: ImportTable, hasMetadata: bool) -> Self {
        PState { indentation: 0, state: SPACE, importTable, currentLibrary: None, hasMetadata }
    }
}

/// The text of a node's metadata, by repository tag (upstream's
/// `component.metadata`); keyed by the node's address in the component.
pub trait MetadataSource {
    /// The `[@tag=value]` entries of the node at [address], in the order of
    /// the component's repositories.
    fn lookup(&self, address: usize) -> Vec<(String, String)>;
}

/// What a printer reads: the component, its index and its variables.
pub struct Ctx<'a> {
    pub index: &'a NodeIndex<'a>,
    pub variables: HashMap<VarId, &'a Variable>,
    /// Structural parameters the index does not reach (those of function
    /// types in the constant table).
    pub structuralParameters: HashMap<TypeParamId, &'a TypeParameter>,
    pub showMetadata: bool,
    pub metadata: Option<&'a dyn MetadataSource>,
}

impl<'a> Ctx<'a> {
    pub fn new(index: &'a NodeIndex<'a>, showMetadata: bool) -> Self {
        let mut variables = HashMap::default();
        let mut structuralParameters = HashMap::default();
        {
            let mut add = |node: Node<'a>| match node {
                Node::Variable(v) => {
                    variables.insert(v.id, v);
                }
                Node::DartType(t) => scanStructural(t, &mut structuralParameters),
                Node::TypeParameter(p) => {
                    scanStructural(&p.bound, &mut structuralParameters);
                    scanStructural(&p.defaultType, &mut structuralParameters);
                }
                _ => {}
            };
            let mut function = |f: &'a FunctionNode, add: &mut dyn FnMut(Node<'a>)| {
                if let Some(t) = &f.thisVariable {
                    add(Node::Variable(t));
                }
                visitDescendants(Node::FunctionNode(f), add);
            };
            for library in &index.component.libraries {
                walkLibrary(library, &mut add, &mut function);
            }
        }
        for constant in &index.component.constants {
            constantTypes(constant, &mut |t| scanStructural(t, &mut structuralParameters));
        }
        Ctx { index, variables, structuralParameters, showMetadata, metadata: None }
    }

    fn str(&self, id: StrId) -> String {
        self.index.string(id)
    }

    fn uri(&self, id: UriId) -> String {
        String::from_utf8_lossy(self.index.component.uris.get(id)).into_owned()
    }
}

fn walkLibrary<'a>(
    library: &'a Library,
    add: &mut dyn FnMut(Node<'a>),
    function: &mut dyn FnMut(&'a FunctionNode, &mut dyn FnMut(Node<'a>)),
) {
    let mut exprs = |list: &'a [Expression], add: &mut dyn FnMut(Node<'a>)| {
        for e in list {
            add(Node::Expression(e));
            visitDescendants(Node::Expression(e), add);
        }
    };
    let field = |f: &'a Field, add: &mut dyn FnMut(Node<'a>), exprs: &mut dyn FnMut(&'a [Expression], &mut dyn FnMut(Node<'a>))| {
        exprs(&f.annotations, add);
        add(Node::DartType(&f.r#type));
        if let Some(t) = &f.thisVariable {
            add(Node::Variable(t));
        }
        if let Some(i) = &f.initializer {
            add(Node::Expression(i));
            visitDescendants(Node::Expression(i), add);
        }
    };
    exprs(&library.annotations, add);
    let typeParameters = |list: &'a [TypeParameter], add: &mut dyn FnMut(Node<'a>)| {
        for p in list {
            add(Node::TypeParameter(p));
        }
    };
    for t in &library.typedefs {
        typeParameters(&t.typeParameters, add);
        add(Node::DartType(&t.r#type));
    }
    for c in &library.classes {
        typeParameters(&c.typeParameters, add);
        for s in c.supertype.iter().chain(c.mixedInType.iter()).chain(c.implementedTypes.iter()) {
            for a in &s.typeArguments {
                add(Node::DartType(a));
            }
        }
    }
    for e in &library.extensions {
        typeParameters(&e.typeParameters, add);
        add(Node::DartType(&e.onType));
    }
    for e in &library.extensionTypeDeclarations {
        typeParameters(&e.typeParameters, add);
        add(Node::DartType(&e.declaredRepresentationType));
        for t in &e.implements {
            add(Node::DartType(t));
        }
    }
    for p in library.procedures.iter().chain(library.classes.iter().flat_map(|c| c.procedures.iter())) {
        if let Some(t) = &p.signatureType {
            add(Node::DartType(t));
        }
    }
    for f in &library.fields {
        field(f, add, &mut exprs);
    }
    for p in &library.procedures {
        exprs(&p.annotations, add);
        function(&p.function, add);
    }
    for c in &library.classes {
        exprs(&c.annotations, add);
        for f in &c.fields {
            field(f, add, &mut exprs);
        }
        for k in &c.constructors {
            exprs(&k.annotations, add);
            function(&k.function, add);
            for i in &k.initializers {
                add(Node::Initializer(i));
                visitDescendants(Node::Initializer(i), add);
            }
        }
        for p in &c.procedures {
            exprs(&p.annotations, add);
            function(&p.function, add);
        }
    }
    for e in &library.extensionTypeDeclarations {
        for p in &e.procedures {
            exprs(&p.annotations, add);
            function(&p.function, add);
        }
    }
}

/// The name passed to `writeFunction`.
pub enum FunctionName {
    None,
    Text(String),
    Name(Name),
}

/// Variable flags (`Variable.Flag*`).
pub mod VariableFlag {
    pub const Final: u32 = 1 << 0;
    pub const Const: u32 = 1 << 1;
    pub const HasDeclaredInitializer: u32 = 1 << 2;
    pub const InitializingFormal: u32 = 1 << 3;
    pub const CovariantByClass: u32 = 1 << 4;
    pub const Late: u32 = 1 << 5;
    pub const Required: u32 = 1 << 6;
    pub const CovariantByDeclaration: u32 = 1 << 7;
    pub const Lowered: u32 = 1 << 8;
    pub const Synthesized: u32 = 1 << 9;
    pub const Hoisted: u32 = 1 << 10;
    pub const Wildcard: u32 = 1 << 11;
    pub const SuperInitializingFormal: u32 = 1 << 12;
    pub const ErroneouslyInitialized: u32 = 1 << 13;
    pub const RenamedPrivateNamedParameter: u32 = 1 << 14;
}

/// The flags each kind of variable reads from its bits (the others are
/// constant `false` upstream; a `ThisVariable` is always final).
fn variableFlags(v: &Variable) -> u32 {
    use VariableFlag as F;
    let declared = F::Final | F::Wildcard | F::Const | F::Late | F::Lowered | F::Hoisted | F::ErroneouslyInitialized | F::HasDeclaredInitializer;
    let mask = match v.kind {
        Tag::LocalVariable | Tag::LateVariable | Tag::ConstVariable => declared,
        Tag::LocalFunctionVariable => declared | F::Synthesized,
        Tag::CatchVariable => F::Final | F::Wildcard | F::Synthesized,
        Tag::PositionalParameter => {
            F::Final
                | F::Wildcard
                | F::CovariantByClass
                | F::CovariantByDeclaration
                | F::InitializingFormal
                | F::SuperInitializingFormal
                | F::Required
                | F::Lowered
                | F::HasDeclaredInitializer
                | F::Synthesized
                | F::ErroneouslyInitialized
        }
        Tag::NamedParameter => {
            F::Final
                | F::Wildcard
                | F::CovariantByClass
                | F::CovariantByDeclaration
                | F::InitializingFormal
                | F::SuperInitializingFormal
                | F::Required
                | F::Lowered
                | F::HasDeclaredInitializer
                | F::Synthesized
                | F::ErroneouslyInitialized
                | F::RenamedPrivateNamedParameter
        }
        Tag::ThisVariable => return F::Final,
        Tag::SyntheticVariable => F::Final | F::Lowered | F::Hoisted | F::HasDeclaredInitializer | F::Synthesized | F::Const | F::Late,
        _ => 0,
    };
    v.flags & mask
}

/// The node at [x]'s address, for metadata.
fn addr<T>(x: &T) -> usize {
    x as *const T as usize
}

pub struct Printer<'a, 'o> {
    pub ctx: &'a Ctx<'a>,
    pub out: &'o mut Out,
    pub st: PState,
}

impl<'a, 'o> Printer<'a, 'o> {
    pub fn new(ctx: &'a Ctx<'a>, out: &'o mut Out, st: PState) -> Self {
        Printer { ctx, out, st }
    }

    /// Runs [f] as the printer with state [st] (an inner printer), which is
    /// kept for its next use.
    fn with<R>(&mut self, st: &mut PState, f: impl FnOnce(&mut Printer<'a, '_>) -> R) -> R {
        let mut p = Printer { ctx: self.ctx, out: &mut *self.out, st: std::mem::replace(st, PState::new(ImportTable::None, false)) };
        let r = f(&mut p);
        *st = p.st;
        r
    }

    fn index(&self) -> &'a NodeIndex<'a> {
        self.ctx.index
    }

    fn str(&self, id: StrId) -> String {
        self.ctx.str(id)
    }

    // ---- naming -------------------------------------------------------

    /// `getLibraryName`.
    fn getLibraryName(&mut self, reference: CnId) -> String {
        if let Some(library) = self.index().library(reference)
            && let Some(name) = self.index().libraryName(library)
        {
            return name;
        }
        self.out.names.libraries.getName(reference)
    }

    /// `getLibraryReference`.
    fn getLibraryReference(&mut self, reference: CnId) -> String {
        let useTable = match &self.st.importTable {
            ImportTable::None => false,
            ImportTable::Component => true,
            ImportTable::Library { paths, .. } => self.index().library(reference).is_none() || paths.contains_key(&reference),
        };
        if useTable {
            return self.nameLibraryPrefix(reference, None);
        }
        self.getLibraryName(reference)
    }

    /// `NameSystem.nameLibraryPrefix`.
    pub fn nameLibraryPrefix(&mut self, reference: CnId, proposedName: Option<&str>) -> String {
        let index = self.index();
        let propose = || {
            if let Some(p) = proposedName {
                return p.to_string();
            }
            match index.library(reference) {
                Some(library) => {
                    if let Some(name) = index.libraryName(library) {
                        return abbreviateName(&name);
                    }
                    let mut path = lastPathSegmentOrUri(&index.importUri(library));
                    if path.ends_with(".dart") {
                        path.truncate(path.len() - 5);
                    }
                    abbreviateName(&path)
                }
                None => nameFromLibraryCanonicalName(index, reference),
            }
        };
        self.out.names.prefixes.disambiguate(reference, propose)
    }

    fn getClassReference(&mut self, class: CnId) -> String {
        let library = self.index().classLibrary(class).unwrap().reference;
        let name = self.str(self.index().class(class).unwrap().name);
        let lib = self.getLibraryReference(library);
        format!("{lib}::{name}")
    }

    fn getExtensionTypeDeclarationReference(&mut self, reference: CnId) -> String {
        let library = self.index().extensionTypeLibrary(reference).unwrap().reference;
        let name = self.str(self.index().extensionType(reference).unwrap().name);
        let lib = self.getLibraryReference(library);
        format!("{lib}::{name}")
    }

    fn getTypedefReference(&mut self, reference: CnId) -> String {
        let library = self.index().typedefLibrary(reference).unwrap().reference;
        let name = self.str(self.index().typedef(reference).unwrap().name);
        let lib = self.getLibraryReference(library);
        format!("{lib}::{name}")
    }

    /// `getMemberName(node).text`.
    fn memberNameText(&self, name: Name) -> String {
        let text = self.str(name.text);
        if text.is_empty() { emptyNameString.to_string() } else { text }
    }

    /// `getMemberReference`.
    fn getMemberReference(&mut self, reference: CnId) -> String {
        let member = self.index().member(reference).unwrap();
        let name = self.memberNameText(member.name());
        let loc = self.index().memberLoc(reference).unwrap();
        match loc.parent {
            MemberParent::Class(li, ci) => {
                let class = self.index().component.libraries[li].classes[ci].reference;
                let c = self.getClassReference(class);
                format!("{c}::{name}")
            }
            MemberParent::ExtensionType(li, ei) => {
                let e = self.index().component.libraries[li].extensionTypeDeclarations[ei].reference;
                let d = self.getExtensionTypeDeclarationReference(e);
                format!("{d}::{name}")
            }
            MemberParent::Library(li) => {
                let library = self.index().component.libraries[li].reference;
                let lib = self.getLibraryReference(library);
                format!("{lib}::{name}")
            }
        }
    }

    fn cosmeticName(&self, v: &Variable) -> Option<String> {
        match v.kind {
            Tag::ThisVariable => Some("this".into()),
            Tag::SyntheticVariable => {
                let name = self.str(v.name);
                if name.is_empty() { None } else { Some(name) }
            }
            _ => Some(self.str(v.name)),
        }
    }

    /// `getVariableName`.
    fn getVariableName(&mut self, id: VarId) -> String {
        let cosmetic = match self.ctx.variables.get(&id) {
            Some(v) => self.cosmeticName(v),
            None => None,
        };
        self.out.names.variables.getVariableName(id, cosmetic)
    }

    /// `getVariableReference`.
    fn getVariableReference(&mut self, id: VarId) -> String {
        if let Some(v) = self.ctx.variables.get(&id)
            && v.kind == Tag::ThisVariable
        {
            return "this-variable".into();
        }
        self.getVariableName(id)
    }

    fn typeParameterName(&mut self, p: &TypeParameter, structural: bool) -> String {
        let name = self.str(p.name);
        if !name.is_empty() {
            return name;
        }
        if structural { self.out.names.structuralParameters.getName(p.id) } else { self.out.names.typeParameters.getName(p.id) }
    }

    /// `getTypeParameterReference` / `getStructuralParameterReference`.
    fn typeParameterReference(&mut self, id: TypeParamId) -> String {
        let index = self.index();
        let Some(parameter) = index.typeParameter(id) else {
            let parameter = self.ctx.structuralParameters.get(&id).unwrap_or_else(|| panic!("type parameter {id}"));
            return self.typeParameterName(parameter, true);
        };
        match index.typeParameterDeclaration(id).unwrap() {
            TypeParameterDeclaration::Structural => self.typeParameterName(parameter, true),
            TypeParameterDeclaration::Class(c) => {
                let name = self.typeParameterName(parameter, false);
                let class = self.getClassReference(c);
                format!("{class}::{name}")
            }
            TypeParameterDeclaration::Procedure(p) => {
                let name = self.typeParameterName(parameter, false);
                let member = self.getMemberReference(p);
                format!("{member}::{name}")
            }
            _ => self.typeParameterName(parameter, false),
        }
    }

    fn nameConstant(&mut self, id: ConstId) -> String {
        if !self.out.names.constants.map.contains_key(&id) {
            let constants = &self.index().component.constants;
            match &constants[id as usize] {
                Constant::Instance { fieldValues, .. } => {
                    for (_, value) in fieldValues {
                        self.nameConstant(*value);
                    }
                }
                Constant::StaticTearOff { .. }
                | Constant::ConstructorTearOff { .. }
                | Constant::RedirectingFactoryTearOff { .. } => {}
                Constant::List { entries, .. } | Constant::Set { entries, .. } => {
                    for e in entries {
                        self.nameConstant(*e);
                    }
                }
                Constant::Map { entries, .. } => {
                    for (k, v) in entries {
                        self.nameConstant(*k);
                        self.nameConstant(*v);
                    }
                }
                Constant::Record { positional, named, .. } => {
                    for p in positional {
                        self.nameConstant(*p);
                    }
                    for (_, v) in named {
                        self.nameConstant(*v);
                    }
                }
                Constant::Instantiation { tearOffConstant, .. } | Constant::TypedefTearOff { tearOffConstant, .. } => {
                    self.nameConstant(*tearOffConstant);
                }
                Constant::Unevaluated { expression } => {
                    let mut found = Vec::new();
                    let mut visit = |node: Node| {
                        if let Node::Expression(
                            Expression::ConstantExpression { constant, .. } | Expression::FileUriConstantExpression { constant, .. },
                        ) = node
                        {
                            found.push(*constant);
                        }
                    };
                    visit(Node::Expression(expression));
                    visitDescendants(Node::Expression(expression), &mut visit);
                    for c in found {
                        self.nameConstant(c);
                    }
                }
                _ => {}
            }
        }
        let constants = &mut self.out.names.constants;
        if let Some(name) = constants.map.get(&id) {
            return name.clone();
        }
        constants.index += 1;
        let name = format!("#C{}", constants.index);
        constants.map.insert(id, name.clone());
        constants.order.push(id);
        name
    }

    // ---- output primitives ---------------------------------------------

    pub fn write(&mut self, s: &str) {
        self.out.sink.push_str(s);
    }

    fn writeSpace(&mut self) {
        self.write(" ");
        self.st.state = SPACE;
    }

    fn writeSpaceString(&mut self, s: &str) {
        self.write(s);
        self.st.state = SPACE;
    }

    fn ensureSpace(&mut self) {
        if self.st.state != SPACE {
            self.writeSpace();
        }
    }

    fn writeSymbol(&mut self, s: &str) {
        self.write(s);
        self.st.state = SYMBOL;
    }

    fn writeSpaced(&mut self, s: &str) {
        self.ensureSpace();
        self.write(s);
        self.writeSpace();
    }

    fn writeComma(&mut self) {
        self.writeCommaString(",");
    }

    fn writeCommaString(&mut self, s: &str) {
        self.write(s);
        self.writeSpace();
    }

    pub fn writeWord(&mut self, s: &str) {
        if s.is_empty() {
            return;
        }
        self.ensureWordBoundary();
        self.write(s);
        self.st.state = WORD;
    }

    fn ensureWordBoundary(&mut self) {
        if self.st.state == WORD {
            self.writeSpace();
        }
    }

    fn writeIndentation(&mut self) {
        let s = "  ".repeat(self.st.indentation);
        self.writeSpaceString(&s);
    }

    pub fn endLine(&mut self, s: &str) {
        self.write(s);
        self.write("\n");
        self.st.state = SPACE;
    }

    fn writeModifier(&mut self, isThere: bool, name: &str) {
        if isThere {
            self.writeWord(name);
        }
    }

    /// `writeMetadata`.
    fn writeMetadata(&mut self, address: usize, separateLines: bool) {
        if !self.st.hasMetadata {
            return;
        }
        let Some(source) = self.ctx.metadata else { return };
        let mut needsLeadingNewLine = separateLines;
        for (tag, value) in source.lookup(address) {
            if needsLeadingNewLine {
                self.endLine("");
                needsLeadingNewLine = false;
            }
            if separateLines {
                self.writeIndentation();
            }
            self.writeWord(&format!("[@{tag}={value}]"));
            if separateLines {
                self.endLine("");
            }
        }
    }

    /// `writeNode`'s metadata step for a tree node.
    fn nodeMetadata(&mut self, address: usize, separateLines: bool) {
        if self.ctx.showMetadata {
            self.writeMetadata(address, separateLines);
        }
    }

    // ---- component and libraries ----------------------------------------

    /// `writeComponentFile`.
    pub fn writeComponentFile(&mut self) {
        let component = self.index().component;
        let mut inner = PState::new(ImportTable::Component, true);
        self.writeWord("main");
        self.writeSpaced("=");
        self.with(&mut inner, |p| p.writeMemberReferenceFromReference(component.mainMethod));
        self.endLine(";");
        if self.ctx.showMetadata {
            self.with(&mut inner, |p| p.writeMetadata(addr(component), false));
        }
        self.writeProblemsAsJson("Problems in component", component.problemsAsJson.as_deref());
        for library in &component.libraries {
            if self.ctx.showMetadata {
                self.with(&mut inner, |p| p.writeMetadata(addr(library), true));
            }
            self.writeAnnotationList(&library.annotations, true);
            self.writeWord("library");
            if let Some(name) = self.index().libraryName(library) {
                self.writeWord(&name);
            }
            self.writeSpaced("from");
            let uri = self.index().importUri(library);
            self.writeWord(&format!("\"{uri}\""));
            let prefix = self.nameLibraryPrefix(library.reference, None);
            self.writeSpaced("as");
            self.writeWord(&prefix);
            self.endLine(" {");
            inner.indentation += 1;
            self.with(&mut inner, |p| p.writeStandardLibraryContent(library));
            inner.indentation -= 1;
            self.endLine("}");
        }
        self.writeConstantTable();
    }

    /// `writeLibraryFile`.
    pub fn writeLibraryFile(&mut self, library: &'a Library) {
        self.writeAnnotationList(&library.annotations, true);
        self.writeWord("library");
        if let Some(name) = self.index().libraryName(library) {
            self.writeWord(&name);
        }
        let importUri = self.index().importUri(library);
        if library.flags & (1 << 1) == 0 && importUri.starts_with("dart:") {
            self.writeWord("/*!conditionalImportSupported*/");
        }
        self.endLine(";");
        let imports = LibraryImportTable::new(library, self.index());
        let mut inner = PState::new(
            ImportTable::Library { order: imports.importedLibraries.clone(), paths: imports.importPaths.clone() },
            true,
        );
        // `writeStandardLibraryContent(library, outerPrinter: this,
        // importsToPrint: imports)` on the inner printer.
        inner.currentLibrary = Some(library.reference);
        self.writeProblemsAsJson("Problems in library", library.problemsAsJson.as_deref());
        self.printLibraryImportTable(&imports);
        self.with(&mut inner, |p| p.writeLibraryBody(library));
    }

    /// `printLibraryImportTable`.
    fn printLibraryImportTable(&mut self, imports: &LibraryImportTable) {
        for &library in &imports.importedLibraries {
            let importPath = &imports.importPaths[&library];
            if importPath.is_empty() {
                let prefix = self.nameLibraryPrefix(library, Some("self"));
                self.endLine(&format!("import self as {prefix};"));
            } else {
                let prefix = self.nameLibraryPrefix(library, None);
                self.endLine(&format!("import \"{importPath}\" as {prefix};"));
            }
        }
    }

    /// `writeConstantTable`.
    pub fn writeConstantTable(&mut self) {
        if self.out.names.constants.map.is_empty() {
            return;
        }
        let mut inner = PState::new(ImportTable::Component, true);
        self.writeWord("constants ");
        self.endLine(" {");
        inner.indentation += 1;
        let order = self.out.names.constants.order.clone();
        for id in order {
            self.with(&mut inner, |p| p.writeConstant(id));
        }
        inner.indentation -= 1;
        self.endLine("}");
    }

    /// `writeProblemsAsJson`.
    fn writeProblemsAsJson(&mut self, header: &str, problems: Option<&[Box<[u8]>]>) {
        let Some(problems) = problems else { return };
        if problems.is_empty() {
            return;
        }
        self.endLine("//");
        self.write("// ");
        self.write(header);
        self.endLine(":");
        self.endLine("//");
        for s in problems {
            let text = String::from_utf8_lossy(s);
            let formatted = json::plainTextFormatted(&text);
            let joined = formatted.join("\n");
            let lines: Vec<&str> = joined.split('\n').collect();
            for line in &lines {
                self.write("//");
                let trimmed = line.trim_end_matches(|c: char| c.is_whitespace());
                if !trimmed.is_empty() {
                    self.write(" ");
                }
                self.endLine(trimmed);
            }
            if !lines.is_empty() {
                self.endLine("//");
            }
        }
    }

    /// `writeStandardLibraryContent` (component form: no imports printed).
    pub fn writeStandardLibraryContent(&mut self, library: &'a Library) {
        self.st.currentLibrary = Some(library.reference);
        self.writeProblemsAsJson("Problems in library", library.problemsAsJson.as_deref());
        self.writeLibraryBody(library);
    }

    fn writeLibraryBody(&mut self, library: &'a Library) {
        self.writeAdditionalExports(&library.additionalExports);
        self.endLine("");
        for d in &library.dependencies {
            self.writeLibraryDependency(d);
        }
        if !library.dependencies.is_empty() {
            self.endLine("");
        }
        for part in &library.parts {
            self.writeAnnotationList(&part.annotations, true);
            self.writeIndentation();
            self.writeWord("part");
            let uri = self.str(part.partUri);
            self.writeWord(&uri);
            self.endLine(";");
        }
        for t in &library.typedefs {
            self.visitTypedef(library, t);
        }
        for c in &library.classes {
            self.visitClass(library, c);
        }
        for e in &library.extensions {
            self.visitExtension(library, e);
        }
        for e in &library.extensionTypeDeclarations {
            self.visitExtensionTypeDeclaration(library, e);
        }
        for f in &library.fields {
            self.visitField(library.fileUri, f);
        }
        for p in &library.procedures {
            self.visitProcedure(library.fileUri, p);
        }
        self.st.currentLibrary = None;
    }

    fn writeAdditionalExports(&mut self, exports: &[CnId]) {
        if exports.is_empty() {
            return;
        }
        self.write("additionalExports = (");
        let index = self.index();
        for (i, &reference) in exports.iter().enumerate() {
            let (library, name) = if let Some(c) = index.class(reference) {
                (index.classLibrary(reference).map(|l| l.reference), Some(self.str(c.name)))
            } else if let Some(e) = index.extension(reference) {
                (index.extensionLibrary(reference).map(|l| l.reference), Some(self.str(e.name)))
            } else if let Some(e) = index.extensionType(reference) {
                (index.extensionTypeLibrary(reference).map(|l| l.reference), Some(self.str(e.name)))
            } else if let Some(t) = index.typedef(reference) {
                (index.typedefLibrary(reference).map(|l| l.reference), Some(self.str(t.name)))
            } else if let Some(m) = index.member(reference) {
                (index.enclosingLibrary(reference).map(|l| l.reference), Some(self.str(m.name().text)))
            } else {
                (None, None)
            };
            match (library, name) {
                (Some(library), Some(name)) => {
                    let prefix = self.nameLibraryPrefix(library, None);
                    self.write(&format!("{prefix}::{name}"));
                }
                _ => {
                    let text = canonicalNameToString(index, reference);
                    self.write(&text);
                }
            }
            if i + 1 == exports.len() {
                self.endLine(")");
            } else {
                self.endLine(",");
                self.write("  ");
            }
        }
    }

    fn writeLibraryDependency(&mut self, node: &'a LibraryDependency) {
        self.writeAnnotationList(&node.annotations, true);
        self.writeIndentation();
        let isExport = node.flags & 1 != 0;
        self.writeWord(if isExport { "export" } else { "import" });
        let uriString = match self.index().library(node.targetLibrary) {
            Some(library) => self.index().importUri(library),
            None => self.index().canonicalNameText(node.targetLibrary),
        };
        self.writeWord(&format!("\"{uriString}\""));
        if node.flags & 2 != 0 {
            self.writeWord("deferred");
        }
        let name = self.str(node.name);
        if !name.is_empty() {
            self.writeWord("as");
            self.writeWord(&name);
        }
        let mut last: Option<bool> = None;
        for combinator in &node.combinators {
            if combinator.isShow && last != Some(true) {
                last = Some(true);
                self.writeWord("show");
            } else if !combinator.isShow && last != Some(false) {
                last = Some(false);
                self.writeWord("hide");
            }
            let mut first = true;
            for n in &combinator.names {
                if !first {
                    self.writeComma();
                }
                let s = self.str(*n);
                self.writeWord(&s);
                first = false;
            }
        }
        self.endLine(";");
    }

    // ---- references ----------------------------------------------------

    fn writeClassReferenceFromReference(&mut self, reference: CnId) {
        let s = self.getClassReferenceFromReference(reference);
        self.writeWord(&s);
    }

    fn getClassReferenceFromReference(&mut self, reference: CnId) -> String {
        if self.index().class(reference).is_some() {
            return self.getClassReference(reference);
        }
        self.getCanonicalNameString(reference)
    }

    fn writeMemberReferenceFromReference(&mut self, reference: Ref) {
        let s = self.getMemberReferenceFromReference(reference);
        self.writeWord(&s);
    }

    fn getMemberReferenceFromReference(&mut self, reference: Ref) -> String {
        let Some(reference) = reference else { return "<No Member>".into() };
        if self.index().member(reference).is_some() {
            return self.getMemberReference(reference);
        }
        self.getCanonicalNameString(reference)
    }

    /// `getCanonicalNameString`.
    fn getCanonicalNameString(&mut self, name: CnId) -> String {
        let index = self.index();
        let names = &index.component.names;
        assert!(!names.isRoot(name), "unexpected root");
        let text = |n: CnId| index.canonicalNameText(n);
        assert!(!text(name).starts_with('@'), "unexpected @");
        let parent = names.parent(name).unwrap();
        if names.isRoot(parent) {
            return self.libraryString(name);
        }
        if names.isRoot(names.parent(parent).unwrap()) {
            return self.classString(name);
        }
        let mut atNode = parent;
        while !text(atNode).starts_with('@') {
            atNode = names.parent(atNode).unwrap();
        }
        let atParent = names.parent(atNode).unwrap();
        let parentString = if names.isRoot(names.parent(atParent).unwrap()) {
            self.libraryString(atParent)
        } else {
            self.classString(atParent)
        };
        let n = text(name);
        if n.is_empty() {
            return format!("{parentString}::{emptyNameString}");
        }
        format!("{parentString}::{n}")
    }

    fn libraryString(&mut self, lib: CnId) -> String {
        if self.index().library(lib).is_some() {
            return self.getLibraryReference(lib);
        }
        let index = self.index();
        self.out.names.prefixes.disambiguate(lib, || nameFromLibraryCanonicalName(index, lib))
    }

    fn classString(&mut self, cls: CnId) -> String {
        let parent = self.index().component.names.parent(cls).unwrap();
        let lib = self.libraryString(parent);
        format!("{lib}::{}", self.index().canonicalNameText(cls))
    }

    // ---- members --------------------------------------------------------

    fn features(&self, enclosingFileUri: UriId, fileUri: UriId) -> Option<String> {
        if enclosingFileUri != fileUri { Some(format!("/* from {} */", self.ctx.uri(fileUri))) } else { None }
    }

    fn visitField(&mut self, enclosingFileUri: UriId, node: &'a Field) {
        self.nodeMetadata(addr(node), true);
        self.writeAnnotationList(&node.annotations, true);
        self.writeIndentation();
        let f = node.flags;
        let isFinal = f & (1 << 0) != 0;
        self.writeModifier(f & (1 << 8) != 0, "enum-element");
        self.writeModifier(f & (1 << 5) != 0, "late");
        self.writeModifier(f & (1 << 2) != 0, "static");
        self.writeModifier(f & (1 << 3) != 0, "covariant-by-declaration");
        self.writeModifier(f & (1 << 4) != 0, "covariant-by-class");
        self.writeModifier(isFinal, "final");
        self.writeModifier(f & (1 << 1) != 0, "const");
        self.writeModifier(f & (1 << 10) != 0, "erroneous");
        if isFinal {
            self.writeModifier(node.setterReference.is_some(), "[setter]");
        }
        self.writeWord("field");
        self.writeSpace();
        self.writeType(&node.r#type);
        self.writeName(node.name, true);
        if let Some(scope) = &node.scope {
            self.writeScope(scope);
        }
        if let Some(initializer) = &node.initializer {
            self.writeSpaced("=");
            self.writeExpression(initializer, None);
        }
        if let Some(features) = self.features(enclosingFileUri, node.fileUri) {
            self.writeWord(&features);
        }
        self.endLine(";");
        self.out.names.variables.clearDisambiguations();
    }

    fn visitProcedure(&mut self, enclosingFileUri: UriId, node: &'a Procedure) {
        self.nodeMetadata(addr(node), true);
        self.writeAnnotationList(&node.annotations, true);
        self.writeIndentation();
        let f = node.flags;
        let isSynthetic = f & (1 << 5) != 0;
        let isForwardingStub = node.stubKind == ProcedureStubKind::AbstractForwardingStub
            || node.stubKind == ProcedureStubKind::ConcreteForwardingStub;
        self.writeModifier(f & (1 << 2) != 0, "external");
        self.writeModifier(f & (1 << 0) != 0, "static");
        self.writeModifier(f & (1 << 1) != 0, "abstract");
        self.writeModifier(isForwardingStub, "forwarding-stub");
        self.writeModifier(!isSynthetic && isForwardingStub, "forwarding-semi-stub");
        self.writeModifier(f & (1 << 4) != 0, "extension-member");
        self.writeModifier(f & (1 << 7) != 0, "extension-type-member");
        self.writeModifier(isSynthetic, "synthetic");
        self.writeModifier(f & (1 << 3) != 0, "const");
        self.writeModifier(f & (1 << 9) != 0, "erroneous");
        self.writeModifier(f & (1 << 10) != 0, "external-effect");
        match node.stubKind {
            3 => self.writeWord("no-such-method-forwarder"),
            4 => self.writeWord("member-signature"),
            5 => self.writeWord("mixin-stub"),
            6 => self.writeWord("mixin-super-stub"),
            7 => self.writeWord("representation-field"),
            _ => {}
        }
        self.writeWord(procedureKindToString(node.kind));
        if let Some(features) = self.features(enclosingFileUri, node.fileUri) {
            self.writeWord(&features);
        }
        if let Some(signatureType) = &node.signatureType {
            self.writeWord("/* signature-type:");
            self.writeType(signatureType);
            self.writeWord("*/");
        }
        match node.stubKind {
            4 | 5 => {
                self.writeFunction(&node.function, FunctionName::Name(node.name), None, false);
                if matches!(node.function.body.as_deref(), Some(Statement::Return { .. })) {
                    self.writeSymbol(";");
                }
                self.writeSymbol(" -> ");
                self.writeMemberReferenceFromReference(node.stubTargetReference);
                self.endLine("");
            }
            _ => self.writeFunction(&node.function, FunctionName::Name(node.name), None, true),
        }
        self.out.names.variables.clearDisambiguations();
    }

    fn visitConstructor(&mut self, enclosingFileUri: UriId, node: &'a Constructor) {
        self.nodeMetadata(addr(node), true);
        self.writeAnnotationList(&node.annotations, true);
        self.writeIndentation();
        let f = node.flags;
        self.writeModifier(f & (1 << 1) != 0, "external");
        self.writeModifier(f & (1 << 0) != 0, "const");
        self.writeModifier(f & (1 << 2) != 0, "synthetic");
        self.writeModifier(f & (1 << 3) != 0, "erroneous");
        self.writeWord("constructor");
        if let Some(features) = self.features(enclosingFileUri, node.fileUri) {
            self.writeWord(&features);
        }
        self.writeFunction(&node.function, FunctionName::Name(node.name), Some(&node.initializers), true);
        self.out.names.variables.clearDisambiguations();
    }

    fn visitClass(&mut self, library: &'a Library, node: &'a Class) {
        self.nodeMetadata(addr(node), false);
        self.writeAnnotationList(&node.annotations, true);
        self.writeIndentation();
        let f = node.flags;
        self.writeModifier(f & (1 << 0) != 0, "abstract");
        self.writeModifier(f & (1 << 6) != 0, "sealed");
        self.writeModifier(f & (1 << 8) != 0, "base");
        self.writeModifier(f & (1 << 9) != 0, "interface");
        self.writeModifier(f & (1 << 10) != 0, "final");
        self.writeModifier(f & (1 << 7) != 0, "mixin");
        self.writeWord("class");
        let name = self.str(node.name);
        self.writeWord(&name);
        self.writeTypeParameterList(&node.typeParameters, false);
        if let Some(mixedIn) = &node.mixedInType {
            self.writeSpaced("=");
            self.visitSupertype(node.supertype.as_ref().unwrap());
            self.writeSpaced("with");
            self.visitSupertype(mixedIn);
        } else if let Some(s) = &node.supertype {
            self.writeSpaced("extends");
            self.visitSupertype(s);
        }
        if !node.implementedTypes.is_empty() {
            self.writeSpaced("implements");
            for (i, t) in node.implementedTypes.iter().enumerate() {
                if i > 0 {
                    self.writeComma();
                }
                self.visitSupertype(t);
            }
        }
        let mut features = Vec::new();
        if f & (1 << 1) != 0 {
            features.push("isEnum");
        }
        if f & (1 << 2) != 0 {
            features.push("isAnonymousMixin");
        }
        if f & (1 << 3) != 0 {
            features.push("isEliminatedMixin");
        }
        if f & (1 << 4) != 0 {
            features.push("isMixinDeclaration");
        }
        if f & (1 << 5) != 0 {
            features.push("hasConstConstructor");
        }
        if !features.is_empty() {
            self.writeSpaced(&format!("/*{}*/", features.join(",")));
        }
        let mut endLineString = " {".to_string();
        if library.fileUri != node.fileUri {
            endLineString.push_str(&format!(" // from {}", self.ctx.uri(node.fileUri)));
        }
        self.endLine(&endLineString);
        self.st.indentation += 1;
        for field in &node.fields {
            self.visitField(node.fileUri, field);
        }
        for c in &node.constructors {
            self.visitConstructor(node.fileUri, c);
        }
        for p in &node.procedures {
            self.visitProcedure(node.fileUri, p);
        }
        self.st.indentation -= 1;
        self.writeIndentation();
        self.endLine("}");
    }

    fn writeDescriptorReference(&mut self, d: &ExtensionMemberDescriptor, kind: &str, reference: CnId, isTearOff: bool) {
        self.writeIndentation();
        self.writeModifier(d.flags & 1 != 0, "static");
        self.writeModifier(d.flags & 2 != 0, "impl");
        self.writeWord(kind);
        if isTearOff {
            self.writeWord("tearoff");
        }
        self.writeName(d.name, false);
        self.writeSpaced("=");
        if let Some(MemberNode::Procedure(p)) = self.index().member(reference) {
            if p.kind == ProcedureKind::Getter {
                self.writeWord("get");
            } else if p.kind == ProcedureKind::Setter {
                self.writeWord("set");
            }
        }
        self.writeMemberReferenceFromReference(Some(reference));
        self.endLine(";");
    }

    fn writeDescriptors(&mut self, descriptors: &[ExtensionMemberDescriptor], kindName: impl Fn(u8) -> &'static str) {
        for d in descriptors {
            let kind = kindName(d.kind);
            if let Some(r) = d.memberReference {
                self.writeDescriptorReference(d, kind, r, false);
            }
            if let Some(r) = d.tearOffReference {
                self.writeDescriptorReference(d, kind, r, true);
            }
        }
    }

    fn visitExtension(&mut self, library: &'a Library, node: &'a Extension) {
        self.nodeMetadata(addr(node), false);
        self.writeAnnotationList(&node.annotations, true);
        self.writeIndentation();
        self.writeWord("extension");
        if node.flags & 1 != 0 {
            self.writeWord("/* unnamed */");
        }
        let name = self.str(node.name);
        self.writeWord(&name);
        self.writeTypeParameterList(&node.typeParameters, false);
        self.writeSpaced("on");
        self.writeType(&node.onType);
        let mut endLineString = " {".to_string();
        if library.fileUri != node.fileUri {
            endLineString.push_str(&format!(" // from {}", self.ctx.uri(node.fileUri)));
        }
        self.endLine(&endLineString);
        self.st.indentation += 1;
        self.writeDescriptors(&node.memberDescriptors, |k| match k {
            0 => "field",
            1 => "method",
            2 => "get",
            3 => "set",
            _ => "operator",
        });
        self.st.indentation -= 1;
        self.writeIndentation();
        self.endLine("}");
    }

    fn visitExtensionTypeDeclaration(&mut self, library: &'a Library, node: &'a ExtensionTypeDeclaration) {
        self.nodeMetadata(addr(node), false);
        self.writeAnnotationList(&node.annotations, true);
        self.writeIndentation();
        self.writeWord("extension type");
        let name = self.str(node.name);
        self.writeWord(&name);
        self.writeTypeParameterList(&node.typeParameters, false);
        self.writeSymbol("(");
        self.writeType(&node.declaredRepresentationType);
        let representationName = self.str(node.representationName);
        self.writeWord(&representationName);
        self.writeSymbol(")");
        if !node.implements.is_empty() {
            self.writeSpaced("implements");
            for (i, t) in node.implements.iter().enumerate() {
                if i > 0 {
                    self.writeComma();
                }
                self.writeType(t);
            }
        }
        let mut endLineString = " {".to_string();
        if library.fileUri != node.fileUri {
            endLineString.push_str(&format!(" // from {}", self.ctx.uri(node.fileUri)));
        }
        self.endLine(&endLineString);
        self.st.indentation += 1;
        // `enclosingClass` is null for an extension type's members, so they
        // compare with the library's file.
        for p in &node.procedures {
            self.visitProcedure(library.fileUri, p);
        }
        self.writeDescriptors(&node.memberDescriptors, |k| match k {
            0 => "constructor",
            1 => "factory",
            2 => "field",
            3 => "method",
            4 => "get",
            5 => "set",
            6 => "operator",
            _ => "redirecting-factory",
        });
        self.st.indentation -= 1;
        self.writeIndentation();
        self.endLine("}");
    }

    fn visitTypedef(&mut self, library: &'a Library, node: &'a Typedef) {
        self.nodeMetadata(addr(node), false);
        self.writeAnnotationList(&node.annotations, true);
        self.writeIndentation();
        self.writeWord("typedef");
        if library.fileUri != node.fileUri {
            let s = format!("/* from {} */", self.ctx.uri(node.fileUri));
            self.writeWord(&s);
        }
        let name = self.str(node.name);
        self.writeWord(&name);
        self.writeTypeParameterList(&node.typeParameters, false);
        self.writeSpaced("=");
        match &node.r#type {
            DartType::Function(f) => self.writeFunctionType(f),
            t => self.writeTypeNode(t),
        }
        self.endLine(";");
        self.out.names.variables.clearDisambiguations();
    }

    fn visitSupertype(&mut self, t: &'a Supertype) {
        self.writeClassReferenceFromReference(t.className);
        if !t.typeArguments.is_empty() {
            self.writeSymbol("<");
            self.writeTypeList(&t.typeArguments);
            self.writeSymbol(">");
        }
    }

    // ---- names, scopes, functions ----------------------------------------

    /// `writeName`.
    fn writeName(&mut self, name: Name, showLibrary: bool) {
        let text = self.str(name.text);
        if showLibrary && text.starts_with('_') && name.library != self.st.currentLibrary {
            let lib = self.getLibraryReference(name.library.unwrap());
            self.writeWord(&format!("{lib}::{text}"));
        } else if text.is_empty() {
            self.writeWord(emptyNameString);
        } else {
            self.writeWord(&text);
        }
    }

    fn writeContexts(&mut self, contexts: &Option<Vec<ContextId>>) {
        if let Some(contexts) = contexts
            && !contexts.is_empty()
        {
            self.ensureSpace();
            self.writeWord("/*");
            for c in contexts {
                let name = self.out.names.contexts.getName(*c);
                self.writeWord(&name);
            }
            self.writeWord("*/");
        }
    }

    /// `writeScope`.
    fn writeScope(&mut self, scope: &'a Scope) {
        self.endLine("/* scope=[");
        self.st.indentation += 1;
        for context in &scope.contexts {
            self.writeVariableContext(context);
        }
        self.st.indentation -= 1;
        self.writeIndentation();
        self.writeWord("] */");
    }

    fn writeVariableContext(&mut self, context: &'a VariableContext) {
        self.writeIndentation();
        let name = self.out.names.contexts.getName(context.id);
        self.writeWord(&format!("{name}:"));
        match context.captureKind {
            0 => self.writeWord("not-captured"),
            1 => self.writeWord("direct-captured"),
            _ => self.writeWord("assert-captured"),
        }
        self.ensureSpace();
        self.writeSymbol("[");
        let mut needsComma = false;
        for v in &context.variables {
            if needsComma {
                self.writeSymbol(",");
            }
            let n = self.getVariableName(*v);
            self.writeWord(&n);
            needsComma = true;
        }
        self.endLine("],");
    }

    /// `writeFunction`.
    fn writeFunction(&mut self, function: &'a FunctionNode, name: FunctionName, initializers: Option<&'a [Initializer]>, terminateLine: bool) {
        match name {
            FunctionName::Text(s) => self.writeWord(&s),
            FunctionName::Name(n) => self.writeName(n, true),
            FunctionName::None => {}
        }
        self.writeTypeParameterList(&function.typeParameters, false);
        self.writeParameterList(&function.positionalParameters, &function.namedParameters, function.requiredParameterCount as usize);
        self.writeContexts(&function.capturedContexts);
        self.writeSpaced("→");
        self.writeType(&function.returnType);
        if let Some(initializers) = initializers
            && !initializers.is_empty()
        {
            self.endLine("");
            self.st.indentation += 1;
            self.writeIndentation();
            self.writeCommaString(":");
            for (i, init) in initializers.iter().enumerate() {
                if i > 0 {
                    self.writeComma();
                }
                self.writeInitializer(init);
            }
            self.st.indentation -= 1;
        }
        if function.asyncMarker != 0 {
            self.writeSpaced(asyncMarkerKeyword(function.asyncMarker));
        }
        if let Some(t) = &function.emittedValueType {
            self.writeSpaced("/* emittedValueType=");
            self.writeTypeNode(t);
            self.writeSpaced("*/");
        }
        if function.dartAsyncMarker != 0 && function.dartAsyncMarker != function.asyncMarker {
            self.writeSpaced("/* originally");
            self.writeSpaced(asyncMarkerKeyword(function.dartAsyncMarker));
            self.writeSpaced("*/");
        }
        if let Some(target) = &function.redirectingFactoryTarget
            && let Some(reference) = target.targetReference
            && self.index().member(reference).is_some()
        {
            self.writeWord("/* redirection-target:");
            self.writeMemberReferenceFromReference(Some(reference));
            let typeArguments = target.typeArguments.as_ref().unwrap();
            if !typeArguments.is_empty() {
                self.writeSymbol("<");
                self.writeTypeList(typeArguments);
                self.writeSymbol(">");
            }
            self.writeWord("*/");
        }
        if let Some(scope) = &function.scope {
            self.writeScope(scope);
        }
        match &function.body {
            Some(body) => self.writeFunctionBody(body, terminateLine),
            None => {
                if terminateLine {
                    self.endLine(";");
                } else {
                    self.writeSymbol(";");
                }
            }
        }
    }

    fn writeFunctionBody(&mut self, body: &'a Statement, terminateLine: bool) {
        match body {
            Statement::Block { statements, scope, .. } => {
                if statements.is_empty() {
                    self.ensureSpace();
                    self.writeSymbol("{}");
                    self.st.state = WORD;
                    if terminateLine {
                        self.endLine("");
                    }
                } else {
                    self.ensureSpace();
                    if let Some(scope) = scope {
                        self.writeScope(scope);
                    }
                    self.ensureSpace();
                    self.endLine("{");
                    self.st.indentation += 1;
                    for s in statements {
                        self.writeStatement(s);
                    }
                    self.st.indentation -= 1;
                    self.writeIndentation();
                    self.writeSymbol("}");
                    self.st.state = WORD;
                    if terminateLine {
                        self.endLine("");
                    }
                }
            }
            Statement::Return { expression, .. } if !terminateLine => {
                self.writeSpaced("=>");
                self.writeExpression(expression.as_ref().expect("Null check operator used on a null value"), None);
            }
            _ => self.writeBody(body),
        }
    }

    fn writeFunctionType(&mut self, node: &'a FunctionType) {
        if self.st.state == WORD {
            self.ensureSpace();
        }
        self.writeTypeParameterList(&node.typeParameters, true);
        self.writeSymbol("(");
        let positional = &node.positionalParameters;
        let required = node.requiredParameterCount as usize;
        self.writeTypeList(&positional[..required.min(positional.len())]);
        if required < positional.len() {
            if required > 0 {
                self.writeComma();
            }
            self.writeSymbol("[");
            self.writeTypeList(&positional[required..]);
            self.writeSymbol("]");
        }
        if !node.namedParameters.is_empty() {
            if !positional.is_empty() {
                self.writeComma();
            }
            self.writeSymbol("{");
            for (i, n) in node.namedParameters.iter().enumerate() {
                if i > 0 {
                    self.writeComma();
                }
                self.visitNamedType(n);
            }
            self.writeSymbol("}");
        }
        self.writeSymbol(")");
        self.ensureSpace();
        self.write("→");
        self.writeNullability(node.nullability, false);
        self.writeSpace();
        self.writeType(&node.returnType);
    }

    fn writeBody(&mut self, body: &'a Statement) {
        if let Statement::Block { statements, scope, .. } = body {
            if let Some(scope) = scope {
                self.writeScope(scope);
            }
            self.endLine(" {");
            self.st.indentation += 1;
            for s in statements {
                self.writeStatement(s);
            }
            self.st.indentation -= 1;
            self.writeIndentation();
            self.endLine("}");
        } else {
            self.endLine("");
            self.st.indentation += 1;
            self.writeStatement(body);
            self.st.indentation -= 1;
        }
    }

    fn writeTypeParameterList(&mut self, typeParameters: &'a [TypeParameter], structural: bool) {
        if typeParameters.is_empty() {
            return;
        }
        self.writeSymbol("<");
        for (i, p) in typeParameters.iter().enumerate() {
            if i > 0 {
                self.writeComma();
            }
            self.visitTypeParameter(p, structural);
        }
        self.writeSymbol(">");
        self.st.state = WORD;
    }

    fn writeParameterList(&mut self, positional: &'a [Variable], named: &'a [Variable], required: usize) {
        self.writeSymbol("(");
        let required = required.min(positional.len());
        for (i, p) in positional[..required].iter().enumerate() {
            if i > 0 {
                self.writeComma();
            }
            self.writeVariable(p);
        }
        if required < positional.len() {
            if required > 0 {
                self.writeComma();
            }
            self.writeSymbol("[");
            for (i, p) in positional[required..].iter().enumerate() {
                if i > 0 {
                    self.writeComma();
                }
                self.writeVariable(p);
            }
            self.writeSymbol("]");
        }
        if !named.is_empty() {
            if !positional.is_empty() {
                self.writeComma();
            }
            self.writeSymbol("{");
            for (i, p) in named.iter().enumerate() {
                if i > 0 {
                    self.writeComma();
                }
                self.writeVariable(p);
            }
            self.writeSymbol("}");
        }
        self.writeSymbol(")");
    }

    fn writeTypeList(&mut self, types: &'a [DartType]) {
        for (i, t) in types.iter().enumerate() {
            if i > 0 {
                self.writeComma();
            }
            self.writeType(t);
        }
    }

    fn writeExpressionList(&mut self, list: &'a [Expression]) {
        for (i, e) in list.iter().enumerate() {
            if i > 0 {
                self.writeComma();
            }
            self.writeExpressionNode(e);
        }
    }

    // ---- annotations, variables ---------------------------------------

    fn writeAnnotation(&mut self, node: &'a Expression) {
        self.writeSymbol("@");
        if let Expression::ConstructorInvocation { targetReference, arguments, .. } = node {
            self.writeMemberReferenceFromReference(Some(*targetReference));
            self.visitArguments(arguments);
        } else {
            self.writeExpression(node, None);
        }
    }

    fn writeAnnotationList(&mut self, nodes: &'a [Expression], separateLines: bool) {
        for node in nodes {
            if separateLines {
                self.writeIndentation();
            }
            self.writeAnnotation(node);
            if separateLines {
                self.endLine("");
            } else {
                self.writeSpace();
            }
        }
    }

    /// `writeVariable`.
    fn writeVariable(&mut self, node: &'a Variable) {
        use VariableFlag as F;
        if self.ctx.showMetadata {
            self.writeMetadata(addr(node), false);
        }
        self.writeAnnotationList(&node.annotations, false);
        let f = variableFlags(node);
        let has = |bit: u32| f & bit != 0;
        self.writeModifier(has(F::Lowered), "lowered");
        self.writeModifier(has(F::Late), "late");
        self.writeModifier(has(F::Required), "required");
        self.writeModifier(has(F::CovariantByDeclaration), "covariant-by-declaration");
        self.writeModifier(has(F::CovariantByClass), "covariant-by-class");
        self.writeModifier(has(F::Final), "final");
        self.writeModifier(has(F::Const), "const");
        let cosmetic = self.cosmeticName(node);
        self.writeModifier(has(F::Synthesized) && cosmetic.is_some(), "synthesized");
        self.writeModifier(has(F::Hoisted), "hoisted");
        self.writeModifier(has(F::Wildcard), "wildcard");
        self.writeModifier(has(F::InitializingFormal), "initializing-formal");
        self.writeModifier(has(F::SuperInitializingFormal), "super-initializing-formal");
        self.writeModifier(has(F::RenamedPrivateNamedParameter), "renamed-private-named-parameter");
        self.writeModifier(has(F::ErroneouslyInitialized), "erroneously-initialized");
        let hasImplicitInitializer = match node.initializer.as_deref() {
            Some(Expression::NullLiteral { .. }) => true,
            Some(Expression::ConstantExpression { constant, .. } | Expression::FileUriConstantExpression { constant, .. }) => {
                matches!(self.index().component.constants[*constant as usize], Constant::Null)
            }
            _ => false,
        };
        let hasDeclaredInitializer = has(F::HasDeclaredInitializer);
        if (node.initializer.is_none() || hasImplicitInitializer) && hasDeclaredInitializer {
            self.writeModifier(true, "has-declared-initializer");
        } else if node.initializer.is_some() && !hasImplicitInitializer && !hasDeclaredInitializer {
            self.writeModifier(false, "has-no-declared-initializer");
        }
        self.writeType(&node.r#type);
        let name = self.getVariableName(node.id);
        self.writeWord(&name);
        if let Some(initializer) = &node.initializer {
            self.writeSpaced("=");
            self.writeExpression(initializer, None);
        }
    }

    // ---- expressions -----------------------------------------------------

    /// `writeExpression`.
    fn writeExpression(&mut self, node: &'a Expression, minimumPrecedence: Option<i32>) {
        let needsParentheses = matches!(minimumPrecedence, Some(m) if precedenceOf(node) < m);
        if needsParentheses {
            self.writeSymbol("(");
        }
        self.writeExpressionNode(node);
        if needsParentheses {
            self.writeSymbol(")");
        }
    }

    /// `writeNode` of an expression.
    fn writeExpressionNode(&mut self, node: &'a Expression) {
        self.nodeMetadata(addr(node), false);
        self.visitExpression(node);
    }

    fn writeInterfaceTarget(&mut self, target: &InterfaceTarget) {
        self.writeSymbol("{");
        self.writeMemberReferenceFromReference(Some(target.target));
        self.writeSymbol("}");
    }

    fn writeDynamicAccessKind(&mut self, kind: u8) {
        self.writeSymbol(match kind {
            0 => "{dynamic}",
            1 => "{Never}",
            2 => "{<invalid>}",
            _ => "{<unresolved>}",
        });
    }

    fn writeInstanceAccessKind(&mut self, kind: u8) {
        match kind {
            1 => self.writeSymbol("{<object>}."),
            2 => self.writeSymbol("{<inapplicable>}."),
            3 => self.writeSymbol("{<nullable>}."),
            _ => {}
        }
    }

    fn writeFunctionAccessKind(&mut self, kind: u8) {
        match kind {
            2 => self.writeSymbol("{<inapplicable>}."),
            3 => self.writeSymbol("{<nullable>}."),
            _ => {}
        }
    }

    fn writeBraced(&mut self, t: &'a DartType) {
        self.writeSymbol("{");
        self.writeType(t);
        self.writeSymbol("}");
    }

    fn writeSuperReceiver(&mut self, receiver: &'a Expression) {
        self.writeWord("super");
        if !matches!(receiver, Expression::ThisExpression { .. }) {
            self.writeSymbol("{");
            self.writeExpressionNode(receiver);
            self.writeSymbol("}");
        }
        self.writeSymbol(".");
    }

    fn visitExpression(&mut self, node: &'a Expression) {
        use Expression as E;
        match node {
            E::Invalid { message, expression, .. } => {
                self.writeWord("invalid-expression");
                let m = escapeString(&self.str(*message));
                self.writeWord(&format!("\"{m}\""));
                if let Some(e) = expression {
                    self.writeSpaced("in");
                    self.writeExpressionNode(e);
                }
            }
            E::DynamicInvocation { kind, flags, receiver, name, arguments, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeDynamicAccessKind(*kind);
                if flags & 1 == 0 {
                    self.writeSymbol(".");
                    self.writeName(*name, false);
                }
                self.visitArgumentsNode(arguments);
            }
            E::FunctionInvocation { kind, receiver, arguments, functionType, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeFunctionAccessKind(*kind);
                self.visitArgumentsNode(arguments);
                if !matches!(**functionType, DartType::Dynamic) {
                    self.writeBraced(functionType);
                }
            }
            E::LocalFunctionInvocation { variable, arguments, functionType, .. } => {
                let v = self.getVariableReference(*variable);
                self.writeWord(&v);
                self.visitArgumentsNode(arguments);
                self.writeBraced(functionType);
            }
            E::InstanceInvocation { kind, flags, receiver, arguments, functionType, interfaceTarget, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeSymbol(".");
                self.writeInterfaceTarget(interfaceTarget);
                self.writeInstanceAccessKind(*kind);
                let mut f = Vec::new();
                if flags & 1 != 0 {
                    f.push("Invariant");
                }
                if flags & 2 != 0 {
                    f.push("BoundsSafe");
                }
                if !f.is_empty() {
                    self.write(&format!("{{{}}}", f.join(",")));
                }
                self.visitArgumentsNode(arguments);
                self.writeBraced(functionType);
            }
            E::InstanceGetterInvocation { kind, receiver, arguments, functionType, interfaceTarget, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeSymbol(".");
                self.writeInterfaceTarget(interfaceTarget);
                self.writeInstanceAccessKind(*kind);
                self.visitArgumentsNode(arguments);
                if !matches!(**functionType, DartType::Dynamic) {
                    self.writeBraced(functionType);
                }
            }
            E::EqualsCall { left, right, functionType, interfaceTarget, .. } => {
                let precedence = Precedence::EQUALITY;
                self.writeExpression(left, Some(precedence));
                self.writeSpace();
                self.writeSymbol("==");
                self.writeInterfaceTarget(interfaceTarget);
                self.writeBraced(functionType);
                self.writeSpace();
                self.writeExpression(right, Some(precedence + 1));
            }
            E::EqualsNull { expression, .. } => {
                self.writeExpression(expression, Some(Precedence::EQUALITY));
                self.writeSpace();
                self.writeSymbol("==");
                self.writeSpace();
                self.writeSymbol("null");
            }
            E::SuperMethodInvocation { isAbstract: false, receiver, arguments, interfaceTarget, .. } => {
                self.writeSuperReceiver(receiver);
                self.writeInterfaceTarget(interfaceTarget);
                self.visitArgumentsNode(arguments);
            }
            E::SuperMethodInvocation { isAbstract: true, .. } => self.writeWord("AbstractSuperMethodInvocation"),
            E::StaticInvocation { isConst, targetReference, arguments, .. } => {
                self.writeModifier(*isConst, "const");
                self.writeMemberReferenceFromReference(Some(*targetReference));
                self.visitArgumentsNode(arguments);
            }
            E::ConstructorInvocation { isConst, targetReference, arguments, .. } => {
                self.writeWord(if *isConst { "const" } else { "new" });
                self.writeMemberReferenceFromReference(Some(*targetReference));
                self.visitArgumentsNode(arguments);
            }
            E::RedirectingFactoryInvocation { redirectingFactoryTargetReference, expression, .. } => {
                self.write("/*original=");
                self.writeMemberReferenceFromReference(Some(*redirectingFactoryTargetReference));
                self.write("*/");
                self.writeExpressionNode(expression);
            }
            E::Not { operand, .. } => {
                self.writeSymbol("!");
                self.writeExpression(operand, Some(Precedence::PREFIX));
            }
            E::NullCheck { operand, .. } => {
                self.writeExpression(operand, Some(Precedence::POSTFIX));
                self.writeSymbol("!");
            }
            E::LogicalExpression { left, operator, right, .. } => {
                let precedence = if *operator == 0 { Precedence::LOGICAL_AND } else { Precedence::LOGICAL_OR };
                self.writeExpression(left, Some(precedence));
                self.writeSpaced(logicalOperator(*operator));
                self.writeExpression(right, Some(precedence + 1));
            }
            E::ConditionalExpression { condition, then, otherwise, staticType, .. } => {
                self.writeExpression(condition, Some(Precedence::LOGICAL_OR));
                self.ensureSpace();
                self.write("?");
                self.writeBraced(staticType.as_deref().unwrap_or(&DartType::Dynamic));
                self.writeSpace();
                self.writeExpression(then, None);
                self.writeSpaced(":");
                self.writeExpression(otherwise, None);
            }
            E::StringConcatenation { expressions, .. } => {
                if self.st.state == WORD {
                    self.writeSpace();
                }
                self.write("\"");
                for part in expressions {
                    if let E::StringLiteral { value, .. } = part {
                        let s = escapeString(&self.str(*value));
                        self.writeSymbol(&s);
                    } else {
                        self.writeSymbol("${");
                        self.writeExpression(part, None);
                        self.writeSymbol("}");
                    }
                }
                self.write("\"");
                self.st.state = WORD;
            }
            E::ListConcatenation { lists: parts, .. } | E::SetConcatenation { sets: parts, .. } | E::MapConcatenation { maps: parts, .. } => {
                let mut first = true;
                for part in parts {
                    if !first {
                        self.writeSpaced("+");
                    }
                    self.writeExpression(part, None);
                    first = false;
                }
            }
            E::InstanceCreation { classReference, typeArguments, fieldValues, asserts, unusedArguments, .. } => {
                self.writeClassReferenceFromReference(*classReference);
                if !typeArguments.is_empty() {
                    self.writeSymbol("<");
                    self.writeTypeList(typeArguments);
                    self.writeSymbol(">");
                }
                self.writeSymbol("{");
                let mut first = true;
                for (field, value) in fieldValues {
                    if !first {
                        self.writeComma();
                    }
                    let name = self.str(self.index().member(*field).unwrap().name().text);
                    self.writeWord(&name);
                    self.writeSymbol(":");
                    self.writeExpression(value, None);
                    first = false;
                }
                for a in asserts {
                    if !first {
                        self.writeComma();
                    }
                    if let Statement::Assert { condition, message, .. } = a {
                        self.write("assert(");
                        self.writeExpression(condition, None);
                        if let Some(m) = message {
                            self.writeComma();
                            self.writeExpression(m, None);
                        }
                        self.write(")");
                    }
                    first = false;
                }
                for u in unusedArguments {
                    if !first {
                        self.writeComma();
                    }
                    self.writeExpression(u, None);
                    first = false;
                }
                self.writeSymbol("}");
            }
            E::FileUriExpression { fileUri, expression, .. } => {
                let s = format!("/* from {} */", self.ctx.uri(*fileUri));
                self.writeWord(&s);
                self.writeExpression(expression, None);
            }
            E::IsExpression { operand, r#type, .. } => {
                self.writeExpression(operand, Some(Precedence::BITWISE_OR));
                self.writeSpaced("is");
                self.writeType(r#type);
            }
            E::AsExpression { flags, operand, r#type, .. } => {
                self.writeExpression(operand, Some(Precedence::BITWISE_OR));
                let mut f = Vec::new();
                if flags & 1 != 0 {
                    f.push("TypeError");
                }
                if flags & 2 != 0 {
                    f.push("CovarianceCheck");
                }
                if flags & 4 != 0 {
                    f.push("ForDynamic");
                }
                if flags & 8 != 0 {
                    f.push("Unchecked");
                }
                let s = if f.is_empty() { "as".to_string() } else { format!("as{{{}}}", f.join(",")) };
                self.writeSpaced(&s);
                self.writeType(r#type);
            }
            E::SymbolLiteral { value, .. } => {
                self.writeSymbol("#");
                let s = self.str(*value);
                self.writeWord(&s);
            }
            E::TypeLiteral { r#type, .. } => self.writeType(r#type),
            E::ThisExpression { .. } => self.writeWord("this"),
            E::Rethrow { .. } => self.writeWord("rethrow"),
            E::Throw { flags, expression, .. } => {
                if flags & 1 != 0 {
                    self.writeWord("throw{for-error-handling}");
                } else {
                    self.writeWord("throw");
                }
                self.writeSpace();
                self.writeExpression(expression, None);
            }
            E::ListLiteral { isConst, typeArgument, expressions, .. } | E::SetLiteral { isConst, typeArgument, expressions, .. } => {
                let (open, close) = if matches!(node, E::ListLiteral { .. }) { ("[", "]") } else { ("{", "}") };
                if *isConst {
                    self.writeWord("const");
                    self.writeSpace();
                }
                self.writeSymbol("<");
                self.writeType(typeArgument);
                self.writeSymbol(">");
                self.writeSymbol(open);
                self.writeExpressionList(expressions);
                self.writeSymbol(close);
            }
            E::MapLiteral { isConst, keyType, valueType, entries, .. } => {
                if *isConst {
                    self.writeWord("const");
                    self.writeSpace();
                }
                self.writeSymbol("<");
                self.writeType(keyType);
                self.writeComma();
                self.writeType(valueType);
                self.writeSymbol(">");
                self.writeSymbol("{");
                for (i, entry) in entries.iter().enumerate() {
                    if i > 0 {
                        self.writeComma();
                    }
                    self.nodeMetadata(addr(entry), false);
                    self.writeExpression(&entry.key, None);
                    self.writeCommaString(":");
                    self.writeExpression(&entry.value, None);
                }
                self.writeSymbol("}");
            }
            E::RecordLiteral { isConst, positional, named, .. } => {
                if *isConst {
                    self.writeWord("const");
                    self.writeSpace();
                }
                self.writeSymbol("(");
                self.writeExpressionList(positional);
                if !named.is_empty() {
                    if !positional.is_empty() {
                        self.writeComma();
                    }
                    self.writeSymbol("{");
                    for (i, n) in named.iter().enumerate() {
                        if i > 0 {
                            self.writeComma();
                        }
                        self.visitNamedExpression(n);
                    }
                    self.writeSymbol("}");
                }
                self.writeSymbol(")");
            }
            E::AwaitExpression { operand, runtimeCheckType, .. } => {
                self.writeWord("await");
                self.writeExpression(operand, None);
                if let Some(t) = runtimeCheckType {
                    self.writeSpaced("/* runtimeCheckType=");
                    self.writeTypeNode(t);
                    self.writeSpaced("*/");
                }
            }
            E::FunctionExpression { function, .. } => self.writeFunction(function, FunctionName::None, None, false),
            E::StringLiteral { value, .. } => {
                let s = escapeString(&self.str(*value));
                self.writeWord(&format!("\"{s}\""));
            }
            E::IntLiteral { value, .. } => self.writeWord(&value.to_string()),
            E::DoubleLiteral { value, .. } => self.writeWord(&doubleToString(*value)),
            E::BoolLiteral { value, .. } => self.writeWord(&value.to_string()),
            E::NullLiteral { .. } => self.writeWord("null"),
            E::Let { variable, body, .. } => {
                self.writeWord("let");
                self.writeVariable(variable);
                self.writeSpaced("in");
                self.writeExpression(body, None);
            }
            E::BlockExpression { body, value, scope, .. } => {
                self.writeSpaced("block");
                if let Some(scope) = scope {
                    self.writeScope(scope);
                }
                self.writeBlockBody(body, true);
                self.writeSymbol(" =>");
                self.writeExpression(value, None);
            }
            E::Instantiation { expression, typeArguments, .. } => {
                self.writeExpression(expression, Some(Precedence::TYPE_LITERAL));
                self.writeSymbol("<");
                self.writeTypeList(typeArguments);
                self.writeSymbol(">");
            }
            E::LoadLibrary { import, .. } | E::CheckLibraryIsLoaded { import, .. } => {
                let word = if matches!(node, E::LoadLibrary { .. }) { "LoadLibrary" } else { "CheckLibraryIsLoaded" };
                self.writeWord(word);
                self.writeSymbol("(");
                let library = self.index().library(self.st.currentLibrary.expect("enclosing library")).unwrap();
                let name = self.str(library.dependencies[*import as usize].name);
                self.writeWord(&name);
                self.writeSymbol(")");
                self.st.state = WORD;
            }
            E::VariableGet { variable, promotedType, .. } => {
                let v = self.getVariableReference(*variable);
                self.writeWord(&v);
                if let Some(t) = promotedType {
                    self.writeSymbol("{");
                    self.writeTypeNode(t);
                    self.writeSymbol("}");
                    self.st.state = WORD;
                }
            }
            E::VariableSet { variable, value, .. } => {
                let v = self.getVariableReference(*variable);
                self.writeWord(&v);
                self.writeSpaced("=");
                self.writeExpression(value, None);
            }
            E::DynamicGet { kind, receiver, name, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeDynamicAccessKind(*kind);
                self.writeSymbol(".");
                self.writeName(*name, false);
            }
            E::FunctionTearOff { receiver, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeSymbol(".");
                self.writeSymbol("call");
            }
            E::InstanceGet { kind, receiver, resultType, interfaceTarget, .. }
            | E::InstanceTearOff { kind, receiver, resultType, interfaceTarget, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeSymbol(".");
                self.writeInterfaceTarget(interfaceTarget);
                self.writeInstanceAccessKind(*kind);
                self.writeBraced(resultType);
            }
            E::DynamicSet { kind, receiver, name, value, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeSymbol(".");
                self.writeDynamicAccessKind(*kind);
                self.writeName(*name, false);
                self.writeSpaced("=");
                self.writeExpression(value, None);
            }
            E::InstanceSet { kind, receiver, value, interfaceTarget, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeSymbol(".");
                self.writeInterfaceTarget(interfaceTarget);
                self.writeInstanceAccessKind(*kind);
                self.writeSpaced("=");
                self.writeExpression(value, None);
            }
            E::SuperPropertyGet { isAbstract: false, receiver, interfaceTarget, .. } => {
                self.writeSuperReceiver(receiver);
                self.writeInterfaceTarget(interfaceTarget);
            }
            E::SuperPropertyGet { isAbstract: true, .. } => self.writeWord("AbstractSuperPropertyGet"),
            E::SuperPropertySet { isAbstract: false, receiver, value, interfaceTarget, .. } => {
                self.writeSuperReceiver(receiver);
                self.writeInterfaceTarget(interfaceTarget);
                self.writeSpaced("=");
                self.writeExpression(value, None);
            }
            E::SuperPropertySet { isAbstract: true, .. } => self.writeWord("AbstractSuperPropertySet"),
            E::StaticTearOff { targetReference, .. }
            | E::StaticGet { targetReference, .. }
            | E::ConstructorTearOff { targetReference, .. }
            | E::RedirectingFactoryTearOff { targetReference, .. } => {
                self.writeMemberReferenceFromReference(Some(*targetReference));
            }
            E::StaticSet { targetReference, value, .. } => {
                self.writeMemberReferenceFromReference(Some(*targetReference));
                self.writeSpaced("=");
                self.writeExpression(value, None);
            }
            E::TypedefTearOff { structuralParameters, expression, typeArguments, .. } => {
                self.writeTypeParameterList(structuralParameters, true);
                self.st.state = SYMBOL;
                self.writeSymbol(".(");
                self.writeExpressionNode(expression);
                if !typeArguments.is_empty() {
                    self.writeSymbol("<");
                    self.writeTypeList(typeArguments);
                    self.writeSymbol(">");
                }
                self.writeSymbol(")");
                self.st.state = WORD;
            }
            E::RecordIndexGet { receiver, receiverType, index, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                self.writeSymbol(&format!(".${}", index + 1));
                let DartType::Record(r) = &**receiverType else { panic!("record type") };
                self.writeBraced(&r.positional[*index as usize]);
            }
            E::RecordNameGet { receiver, receiverType, name, .. } => {
                self.writeExpression(receiver, Some(Precedence::PRIMARY));
                let n = self.str(*name);
                self.writeSymbol(&format!(".{n}"));
                let DartType::Record(r) = &**receiverType else { panic!("record type") };
                let field = r.named.iter().find(|f| f.name == *name).expect("named field");
                self.writeBraced(&field.r#type);
            }
            E::ConstantExpression { constant, .. } => {
                let name = self.nameConstant(*constant);
                self.writeWord(&name);
            }
            E::FileUriConstantExpression { fileUri, constant, .. } => {
                let s = format!("/* from {} */", self.ctx.uri(*fileUri));
                self.writeWord(&s);
                let name = self.nameConstant(*constant);
                self.writeWord(&name);
            }
            E::SwitchExpression { .. } => self.writeWord("SwitchExpression"),
            E::PatternAssignment { .. } => self.writeWord("PatternAssignment"),
        }
    }

    fn visitArgumentsNode(&mut self, node: &'a Arguments) {
        self.nodeMetadata(addr(node), false);
        self.visitArguments(node);
    }

    /// `visitArguments`.
    fn visitArguments(&mut self, node: &'a Arguments) {
        if !node.types.is_empty() {
            self.writeSymbol("<");
            self.writeTypeList(&node.types);
            self.writeSymbol(">");
        }
        self.writeSymbol("(");
        let mut first = true;
        for e in &node.positional {
            if !first {
                self.writeComma();
            }
            self.writeExpressionNode(e);
            first = false;
        }
        for n in &node.named {
            if !first {
                self.writeComma();
            }
            self.nodeMetadata(addr(n), false);
            self.visitNamedExpression(n);
            first = false;
        }
        self.writeSymbol(")");
    }

    fn visitNamedExpression(&mut self, node: &'a NamedExpression) {
        let name = self.str(node.name);
        self.writeWord(&name);
        self.writeCommaString(":");
        self.writeExpression(&node.value, None);
    }

    fn writeInitializer(&mut self, node: &'a Initializer) {
        self.nodeMetadata(addr(node), false);
        match node {
            Initializer::Invalid { message, .. } => {
                self.writeWord("invalid-initializer");
                let m = escapeString(&self.str(*message));
                self.writeWord(&format!("\"{m}\""));
            }
            Initializer::Field { fieldReference, value, .. } => {
                self.writeMemberReferenceFromReference(Some(*fieldReference));
                self.writeSpaced("=");
                self.writeExpression(value, None);
            }
            Initializer::Super { targetReference, arguments, .. } => {
                self.writeWord("super");
                self.writeMemberReferenceFromReference(Some(*targetReference));
                self.visitArgumentsNode(arguments);
            }
            Initializer::Redirecting { targetReference, arguments, .. } => {
                self.writeWord("this");
                self.writeMemberReferenceFromReference(Some(*targetReference));
                self.visitArgumentsNode(arguments);
            }
            Initializer::Local { variable, .. } => self.writeVariable(variable),
            Initializer::Assert { statement, .. } => self.visitAssertStatement(statement, true),
        }
    }

    // ---- statements ------------------------------------------------------

    /// `writeNode` of a statement.
    fn writeStatement(&mut self, node: &'a Statement) {
        self.nodeMetadata(addr(node), matches!(node, Statement::FunctionDeclaration { .. }));
        self.visitStatement(node);
    }

    fn writeBlockBody(&mut self, statements: &'a [Statement], asExpression: bool) {
        if statements.is_empty() {
            if asExpression {
                self.writeSymbol("{}");
            } else {
                self.endLine("{}");
            }
            return;
        }
        self.endLine("{");
        self.st.indentation += 1;
        for s in statements {
            self.writeStatement(s);
        }
        self.st.indentation -= 1;
        self.writeIndentation();
        if asExpression {
            self.writeSymbol("}");
        } else {
            self.endLine("}");
        }
    }

    fn visitAssertStatement(&mut self, node: &'a Statement, asExpression: bool) {
        let Statement::Assert { condition, message, .. } = node else { panic!("assert statement") };
        if !asExpression {
            self.writeIndentation();
        }
        self.writeWord("assert");
        self.writeSymbol("(");
        self.writeExpression(condition, None);
        if let Some(m) = message {
            self.writeComma();
            self.writeExpression(m, None);
        }
        if !asExpression {
            self.endLine(");");
        } else {
            self.writeSymbol(")");
        }
    }

    fn visitStatement(&mut self, node: &'a Statement) {
        use Statement as S;
        match node {
            S::Expression(e) => {
                self.writeIndentation();
                self.writeExpression(e, None);
                self.endLine(";");
            }
            S::Block { statements, scope, .. } => {
                self.writeIndentation();
                if let Some(scope) = scope {
                    self.writeScope(scope);
                }
                self.writeBlockBody(statements, false);
            }
            S::AssertBlock { statements } => {
                self.writeIndentation();
                self.writeSpaced("assert");
                self.writeBlockBody(statements, false);
            }
            S::Empty => {
                self.writeIndentation();
                self.endLine(";");
            }
            S::Assert { .. } => self.visitAssertStatement(node, false),
            S::Labeled { id, body, .. } => {
                self.writeIndentation();
                let name = self.out.names.labels.getName(LabelKey::Label(*id));
                self.writeWord(&name);
                self.endLine(":");
                self.writeStatement(body);
            }
            S::Break { target, .. } => {
                self.writeIndentation();
                self.writeWord("break");
                let name = self.out.names.labels.getName(LabelKey::Label(*target));
                self.writeWord(&name);
                self.endLine(";");
            }
            S::While { condition, body, .. } => {
                self.writeIndentation();
                self.writeSpaced("while");
                self.writeSymbol("(");
                self.writeExpression(condition, None);
                self.writeSymbol(")");
                self.writeBody(body);
            }
            S::Do { body, condition, .. } => {
                self.writeIndentation();
                self.writeWord("do");
                self.writeBody(body);
                self.writeIndentation();
                self.writeSpaced("while");
                self.writeSymbol("(");
                self.writeExpression(condition, None);
                self.endLine(")");
            }
            S::For { variables, condition, updates, body, scope, .. } => {
                self.writeIndentation();
                self.writeSpaced("for");
                if let Some(scope) = scope {
                    self.writeScope(scope);
                    self.ensureSpace();
                }
                self.writeSymbol("(");
                for (i, v) in variables.iter().enumerate() {
                    if i > 0 {
                        self.writeComma();
                    }
                    self.writeVariable(&v.variable);
                }
                self.writeCommaString(";");
                if let Some(c) = condition {
                    self.writeExpression(c, None);
                }
                self.writeCommaString(";");
                for (i, u) in updates.iter().enumerate() {
                    if i > 0 {
                        self.writeComma();
                    }
                    self.writeExpression(u, None);
                }
                self.writeSymbol(")");
                self.writeBody(body);
            }
            S::ForIn { isAsync, variable, iterable, body, scope, .. } => {
                self.writeIndentation();
                if *isAsync {
                    self.writeSpaced("await");
                }
                self.writeSpaced("for");
                if let Some(scope) = scope {
                    self.writeScope(scope);
                    self.ensureSpace();
                }
                self.writeSymbol("(");
                self.writeVariable(variable);
                self.writeSpaced("in");
                self.writeExpression(iterable, None);
                self.writeSymbol(")");
                self.writeBody(body);
            }
            S::Switch { isExplicitlyExhaustive, expression, expressionType, cases, .. } => {
                self.writeIndentation();
                self.writeWord("switch");
                self.writeSymbol("(");
                self.writeExpression(expression, None);
                self.writeSymbol(")");
                self.writeWord(" /*");
                if *isExplicitlyExhaustive {
                    self.writeWord("isExplicitlyExhaustive,");
                }
                match expressionType {
                    Some(t) => self.writeTypeNode(t),
                    None => self.writeSymbol("<Null>"),
                }
                self.writeWord("*/");
                self.endLine(" {");
                self.st.indentation += 1;
                for c in cases {
                    self.nodeMetadata(addr(c), false);
                    let label = self.out.names.labels.getName(LabelKey::SwitchCase(c.id));
                    self.writeIndentation();
                    self.writeWord(&label);
                    self.endLine(":");
                    for e in &c.expressions {
                        self.writeIndentation();
                        self.writeWord("case");
                        self.writeExpression(e, None);
                        self.endLine(":");
                    }
                    if c.isDefault {
                        self.writeIndentation();
                        self.writeWord("default");
                        self.endLine(":");
                    }
                    self.st.indentation += 1;
                    self.writeStatement(&c.body);
                    self.st.indentation -= 1;
                }
                self.st.indentation -= 1;
                self.writeIndentation();
                self.endLine("}");
            }
            S::ContinueSwitch { target, .. } => {
                self.writeIndentation();
                self.writeWord("continue");
                let name = self.out.names.labels.getName(LabelKey::SwitchCase(*target));
                self.writeWord(&name);
                self.endLine(";");
            }
            S::If { condition, then, otherwise, .. } => {
                self.writeIndentation();
                self.writeWord("if");
                self.writeSymbol("(");
                self.writeExpression(condition, None);
                self.writeSymbol(")");
                self.writeBody(then);
                if let Some(o) = otherwise {
                    self.writeIndentation();
                    self.writeWord("else");
                    self.writeBody(o);
                }
            }
            S::Return { expression, .. } => {
                self.writeIndentation();
                self.writeWord("return");
                if let Some(e) = expression {
                    self.writeSpace();
                    self.writeExpression(e, None);
                }
                self.endLine(";");
            }
            S::TryCatch { body, catches, .. } => {
                self.writeIndentation();
                self.writeWord("try");
                self.writeBody(body);
                for c in catches {
                    self.nodeMetadata(addr(c), false);
                    self.writeIndentation();
                    self.writeWord("on");
                    self.writeType(&c.guard);
                    self.writeSpace();
                    self.writeWord("catch");
                    self.writeSymbol("(");
                    match &c.exception {
                        Some(e) => self.writeVariable(e),
                        None => self.writeWord("no-exception-var"),
                    }
                    if let Some(s) = &c.stackTrace {
                        self.writeComma();
                        self.writeVariable(s);
                    }
                    self.writeSymbol(")");
                    if let Some(scope) = &c.scope {
                        self.writeScope(scope);
                    }
                    self.writeBody(&c.body);
                }
            }
            S::TryFinally { body, finalizer, .. } => {
                self.writeIndentation();
                self.writeWord("try");
                self.writeBody(body);
                self.writeIndentation();
                self.writeWord("finally");
                self.writeBody(finalizer);
            }
            S::Yield { flags, expression, .. } => {
                self.writeIndentation();
                self.writeWord(if flags & 1 != 0 { "yield*" } else { "yield" });
                self.writeExpression(expression, None);
                self.endLine(";");
            }
            S::VariableStatement { declaration, .. } => {
                self.writeIndentation();
                self.writeVariable(&declaration.variable);
                self.endLine(";");
            }
            S::FunctionDeclaration { variable, function, .. } => {
                self.writeAnnotationList(&variable.annotations, true);
                self.writeIndentation();
                self.writeWord("function");
                self.writeModifier(variableFlags(variable) & VariableFlag::Wildcard != 0, "wildcard");
                let name = self.getVariableName(variable.id);
                self.writeFunction(function, FunctionName::Text(name), None, true);
            }
            S::IfCase { .. } => {
                self.writeIndentation();
                self.endLine("IfCaseStatement");
            }
            S::PatternVariableDeclaration { .. } => {
                self.writeIndentation();
                self.endLine("PatternVariableDeclaration");
            }
            S::PatternSwitch { .. } => {
                self.writeIndentation();
                self.endLine("PatternSwitchStatement");
            }
        }
    }

    // ---- types ---------------------------------------------------------

    /// `writeType`.
    pub fn writeType(&mut self, t: &'a DartType) {
        self.visitType(t);
    }

    /// `writeNode` of a type (no metadata: types are not tree nodes).
    fn writeTypeNode(&mut self, t: &'a DartType) {
        self.visitType(t);
    }

    fn writeNullability(&mut self, n: u8, inComment: bool) {
        match n {
            Nullability::nullable => {
                self.writeSymbol("?");
                if !inComment {
                    self.st.state = WORD;
                }
            }
            Nullability::undetermined => {
                self.writeSymbol("%");
                if !inComment {
                    self.st.state = WORD;
                }
            }
            _ => {
                if inComment {
                    self.writeSymbol("!");
                }
            }
        }
    }

    fn writeDartTypeNullability(&mut self, t: &DartType, inComment: bool) {
        if matches!(t, DartType::Invalid) {
            self.writeNullability(Nullability::undetermined, false);
        } else {
            let n = crate::type_algebra::nullability(t, self.index());
            self.writeNullability(n, inComment);
        }
    }

    fn visitType(&mut self, t: &'a DartType) {
        match t {
            DartType::Invalid => self.writeWord("invalid-type"),
            DartType::Dynamic => self.writeWord("dynamic"),
            DartType::Void => self.writeWord("void"),
            DartType::Never { nullability } => {
                self.writeWord("Never");
                self.writeNullability(*nullability, false);
            }
            DartType::Null => self.writeWord("Null"),
            DartType::Interface { nullability, classReference, typeArguments } => {
                self.writeClassReferenceFromReference(*classReference);
                if !typeArguments.is_empty() {
                    self.writeSymbol("<");
                    self.writeTypeList(typeArguments);
                    self.writeSymbol(">");
                    self.st.state = WORD;
                }
                self.writeNullability(*nullability, false);
            }
            DartType::Extension { declaredNullability, extensionTypeDeclarationReference, typeArguments, extensionTypeErasure } => {
                let s = if self.index().extensionType(*extensionTypeDeclarationReference).is_some() {
                    self.getExtensionTypeDeclarationReference(*extensionTypeDeclarationReference)
                } else {
                    self.getCanonicalNameString(*extensionTypeDeclarationReference)
                };
                self.writeWord(&s);
                if !typeArguments.is_empty() {
                    self.writeSymbol("<");
                    self.writeTypeList(typeArguments);
                    self.writeSymbol(">");
                    self.st.state = WORD;
                }
                let n = crate::type_algebra::nullability(t, self.index());
                self.writeNullability(n, false);
                self.writeSpace();
                self.write("/* erasure=");
                self.writeType(extensionTypeErasure);
                if n != *declaredNullability {
                    self.write(", declared=");
                    self.writeNullability(*declaredNullability, true);
                    self.writeSpace();
                }
                self.writeWord("*/");
            }
            DartType::FutureOr { declaredNullability, typeArgument } => {
                self.writeWord("FutureOr");
                self.writeSymbol("<");
                self.writeTypeNode(typeArgument);
                self.writeSymbol(">");
                self.writeNullability(*declaredNullability, false);
            }
            DartType::Function(f) => self.writeFunctionType(f),
            DartType::Record(r) => {
                self.writeSymbol("(");
                self.writeTypeList(&r.positional);
                if !r.positional.is_empty() && !r.named.is_empty() {
                    self.writeCommaString(",");
                }
                if !r.named.is_empty() {
                    self.writeSymbol("{");
                    for (i, n) in r.named.iter().enumerate() {
                        if i > 0 {
                            self.writeComma();
                        }
                        self.visitNamedType(n);
                    }
                    self.writeSymbol("}");
                }
                self.writeSymbol(")");
                self.writeNullability(r.nullability, false);
                self.st.state = WORD;
            }
            DartType::TypeParameter { declaredNullability, parameter } => {
                let s = self.typeParameterReference(*parameter);
                self.writeWord(&s);
                self.writeNullability(*declaredNullability, false);
            }
            DartType::Intersection { left, right } => {
                self.writeType(left);
                self.writeSpaced("&");
                self.writeType(right);
                self.writeWord("/* '");
                self.writeDartTypeNullability(left, true);
                self.writeWord("' & '");
                self.writeDartTypeNullability(right, true);
                self.writeWord("' = '");
                let n = crate::type_algebra::nullability(t, self.index());
                self.writeNullability(n, true);
                self.writeWord("' */");
            }
            DartType::Typedef { typedefReference, typeArguments, .. } => {
                let s = self.getTypedefReference(typedefReference.expect("typedef reference"));
                self.writeWord(&s);
                if !typeArguments.is_empty() {
                    self.writeSymbol("<");
                    self.writeTypeList(typeArguments);
                    self.writeSymbol(">");
                }
            }
        }
    }

    fn visitNamedType(&mut self, n: &'a NamedType) {
        self.writeModifier(n.isRequired, "required");
        let name = self.str(n.name);
        self.writeWord(&name);
        self.writeSymbol(":");
        self.writeSpace();
        self.writeType(&n.r#type);
    }

    /// `visitTypeParameter` / `visitStructuralParameter`.
    fn visitTypeParameter(&mut self, p: &'a TypeParameter, structural: bool) {
        if !structural {
            self.nodeMetadata(addr(p), false);
            self.writeModifier(p.flags & 1 != 0, "covariant-by-class");
            self.writeAnnotationList(&p.annotations, false);
        }
        match p.variance {
            0 => self.writeWord("unrelated"),
            2 => self.writeWord("contravariant"),
            3 => self.writeWord("invariant"),
            _ => {}
        }
        let name = self.typeParameterName(p, structural);
        self.writeWord(&name);
        self.writeSpaced("extends");
        self.writeType(&p.bound);
        if p.defaultType != p.bound {
            self.writeSpaced("=");
            self.writeType(&p.defaultType);
        }
    }

    // ---- constants -------------------------------------------------------

    fn writeConstantReference(&mut self, id: ConstId) {
        let name = self.nameConstant(id);
        self.writeWord(&name);
    }

    fn writeConstantReferenceList(&mut self, ids: &[ConstId]) {
        for (i, id) in ids.iter().enumerate() {
            if i > 0 {
                self.writeComma();
            }
            self.writeConstantReference(*id);
        }
    }

    /// `writeNode` of a constant (the constant table's entry).
    fn writeConstant(&mut self, id: ConstId) {
        let constant = &self.index().component.constants[id as usize];
        self.writeIndentation();
        self.writeConstantReference(id);
        self.writeSpaced("=");
        match constant {
            Constant::Null => self.endLine("null"),
            Constant::Bool(b) => self.endLine(&b.to_string()),
            Constant::Int(i) => self.endLine(&i.to_string()),
            Constant::Double(d) => self.endLine(&doubleToString(*d)),
            Constant::String(s) => {
                let s = escapeString(&self.str(*s));
                self.endLine(&format!("\"{s}\""));
            }
            Constant::Symbol { libraryReference, name } => {
                let name = self.str(*name);
                let text = match libraryReference {
                    Some(l) => {
                        let library = self.index().library(*l).expect("library");
                        format!("#{}::{name}", self.index().importUri(library))
                    }
                    None => format!("#{name}"),
                };
                self.endLine(&text);
            }
            Constant::List { typeArgument, entries } | Constant::Set { typeArgument, entries } => {
                let (open, close) = if matches!(constant, Constant::List { .. }) { (">[", "]") } else { (">{", "}") };
                self.writeSymbol("<");
                self.writeType(typeArgument);
                self.writeSymbol(open);
                self.writeConstantReferenceList(entries);
                self.endLine(close);
            }
            Constant::Map { keyType, valueType, entries } => {
                self.writeSymbol("<");
                self.writeType(keyType);
                self.writeComma();
                self.writeType(valueType);
                self.writeSymbol(">{");
                for (i, (k, v)) in entries.iter().enumerate() {
                    if i > 0 {
                        self.writeComma();
                    }
                    self.writeConstantReference(*k);
                    self.writeSymbol(":");
                    self.writeConstantReference(*v);
                }
                self.endLine("}");
            }
            Constant::TypeLiteral { r#type } => {
                self.writeWord("TypeLiteralConstant");
                self.writeSymbol("(");
                self.writeTypeNode(r#type);
                self.endLine(")");
            }
            Constant::Instance { classReference, typeArguments, fieldValues } => {
                self.writeClassReferenceFromReference(*classReference);
                if !typeArguments.is_empty() {
                    self.writeSymbol("<");
                    self.writeTypeList(typeArguments);
                    self.writeSymbol(">");
                }
                self.writeSymbol(" {");
                for (i, (field, value)) in fieldValues.iter().enumerate() {
                    if i > 0 {
                        self.writeComma();
                    }
                    let name = match self.index().member(*field) {
                        Some(m) => self.str(m.name().text),
                        None => self.index().canonicalNameText(*field),
                    };
                    self.writeWord(&name);
                    self.writeSymbol(":");
                    self.writeConstantReference(*value);
                }
                self.endLine("}");
            }
            Constant::Record { positional, named, .. } => {
                self.writeSymbol("(");
                self.writeConstantReferenceList(positional);
                if !named.is_empty() {
                    if !positional.is_empty() {
                        self.writeComma();
                    }
                    self.writeSymbol("{");
                    for (i, (n, v)) in named.iter().enumerate() {
                        if i > 0 {
                            self.writeComma();
                        }
                        let n = self.str(*n);
                        self.writeWord(&n);
                        self.writeSymbol(":");
                        self.writeConstantReference(*v);
                    }
                    self.writeSymbol("}");
                }
                self.writeSymbol(")");
                self.endLine("");
            }
            Constant::Instantiation { tearOffConstant, types } => {
                self.writeWord("instantiation");
                self.writeSpace();
                self.writeConstantReference(*tearOffConstant);
                self.writeSpace();
                self.writeSymbol("<");
                self.writeTypeList(types);
                self.writeSymbol(">");
                self.endLine("");
            }
            Constant::StaticTearOff { targetReference } => {
                self.writeWord("static-tearoff");
                self.writeSpace();
                self.writeMemberReferenceFromReference(Some(*targetReference));
                self.endLine("");
            }
            Constant::ConstructorTearOff { targetReference } => {
                self.writeWord("constructor-tearoff");
                self.writeSpace();
                self.writeMemberReferenceFromReference(Some(*targetReference));
                self.endLine("");
            }
            Constant::RedirectingFactoryTearOff { targetReference } => {
                self.writeWord("redirecting-factory-tearoff");
                self.writeSpace();
                self.writeMemberReferenceFromReference(Some(*targetReference));
                self.endLine("");
            }
            Constant::TypedefTearOff { parameters, tearOffConstant, types } => {
                self.writeWord("typedef-tearoff");
                self.writeSpace();
                self.writeTypeParameterList(parameters, true);
                self.st.state = SYMBOL;
                self.writeSymbol(".(");
                self.writeConstantReference(*tearOffConstant);
                if !types.is_empty() {
                    self.writeSymbol("<");
                    self.writeTypeList(types);
                    self.writeSymbol(">");
                }
                self.writeSymbol(")");
                self.st.state = WORD;
                self.endLine("");
            }
            Constant::Unevaluated { expression } => {
                self.writeSymbol("eval");
                self.writeSpace();
                self.writeExpression(expression, None);
                self.endLine("");
            }
        }
    }
}

/// `NameSystem._nameFromLibraryCanonicalName`.
fn nameFromLibraryCanonicalName(index: &NodeIndex, name: CnId) -> String {
    let mut path = index.canonicalNameText(name);
    if let Some(slash) = path.rfind(['/', '\\']) {
        path = path[slash + 1..].to_string();
    }
    if path.ends_with(".dart") {
        path.truncate(path.len() - 5);
    }
    abbreviateName(&path)
}

/// `CanonicalName.toString()`.
fn canonicalNameToString(index: &NodeIndex, name: CnId) -> String {
    let names = &index.component.names;
    let mut parts = Vec::new();
    let mut n = name;
    while !names.isRoot(n) {
        parts.push(index.canonicalNameText(n));
        n = names.parent(n).unwrap();
    }
    parts.reverse();
    parts.join("::")
}

/// `componentToString`-like entry point: the text of `Printer(buffer,
/// showMetadata: [showMetadata]).writeComponentFile(component)`.
pub fn writeComponentFile(index: &NodeIndex, showMetadata: bool) -> String {
    let ctx = Ctx::new(index, showMetadata);
    let mut out = Out { sink: String::new(), names: NameSystem::new() };
    let mut printer = Printer::new(&ctx, &mut out, PState::new(ImportTable::None, false));
    printer.writeComponentFile();
    out.sink
}

/// The text pkg/vm's `kernelLibraryToString` starts from: a fresh
/// `Printer(buffer, showMetadata: [showMetadata])`, `writeLibraryFile(library)`
/// then `writeConstantTable(component)`.
pub fn writeLibraryFile(index: &NodeIndex, library: &Library, showMetadata: bool) -> String {
    let ctx = Ctx::new(index, showMetadata);
    writeLibraryFileWith(&ctx, library)
}

/// [writeLibraryFile] with a printing context the caller made (and may
/// have given metadata).
pub fn writeLibraryFileWith<'a>(ctx: &'a Ctx<'a>, library: &'a Library) -> String {
    let mut out = Out { sink: String::new(), names: NameSystem::new() };
    let mut printer = Printer::new(ctx, &mut out, PState::new(ImportTable::None, false));
    printer.writeLibraryFile(library);
    printer.writeConstantTable();
    out.sink
}

/// The little of `json.decode` the printer needs: the strings of the
/// `plainTextFormatted` list of a problem.
mod json {
    pub fn plainTextFormatted(text: &str) -> Vec<String> {
        let mut parser = Parser { chars: text.chars().collect(), pos: 0 };
        match parser.value() {
            Some(Value::Object(fields)) => match fields.into_iter().find(|(k, _)| k == "plainTextFormatted") {
                Some((_, Value::Array(items))) => items
                    .into_iter()
                    .map(|v| match v {
                        Value::String(s) => s,
                        _ => String::new(),
                    })
                    .collect(),
                _ => Vec::new(),
            },
            _ => Vec::new(),
        }
    }

    enum Value {
        String(String),
        Array(Vec<Value>),
        Object(Vec<(String, Value)>),
        Other,
    }

    struct Parser {
        chars: Vec<char>,
        pos: usize,
    }

    impl Parser {
        fn ws(&mut self) {
            while self.pos < self.chars.len() && self.chars[self.pos].is_whitespace() {
                self.pos += 1;
            }
        }

        fn value(&mut self) -> Option<Value> {
            self.ws();
            let c = *self.chars.get(self.pos)?;
            match c {
                '"' => self.string().map(Value::String),
                '[' => {
                    self.pos += 1;
                    let mut items = Vec::new();
                    loop {
                        self.ws();
                        if self.chars.get(self.pos) == Some(&']') {
                            self.pos += 1;
                            break;
                        }
                        items.push(self.value()?);
                        self.ws();
                        if self.chars.get(self.pos) == Some(&',') {
                            self.pos += 1;
                        }
                    }
                    Some(Value::Array(items))
                }
                '{' => {
                    self.pos += 1;
                    let mut fields = Vec::new();
                    loop {
                        self.ws();
                        if self.chars.get(self.pos) == Some(&'}') {
                            self.pos += 1;
                            break;
                        }
                        let key = self.string()?;
                        self.ws();
                        self.pos += 1; // ':'
                        let v = self.value()?;
                        fields.push((key, v));
                        self.ws();
                        if self.chars.get(self.pos) == Some(&',') {
                            self.pos += 1;
                        }
                    }
                    Some(Value::Object(fields))
                }
                _ => {
                    while self.pos < self.chars.len() && !",]}".contains(self.chars[self.pos]) {
                        self.pos += 1;
                    }
                    Some(Value::Other)
                }
            }
        }

        fn string(&mut self) -> Option<String> {
            self.pos += 1;
            let mut units: Vec<u16> = Vec::new();
            while let Some(&c) = self.chars.get(self.pos) {
                self.pos += 1;
                match c {
                    '"' => return Some(String::from_utf16_lossy(&units)),
                    '\\' => {
                        let e = *self.chars.get(self.pos)?;
                        self.pos += 1;
                        match e {
                            'n' => units.push(10),
                            't' => units.push(9),
                            'r' => units.push(13),
                            'b' => units.push(8),
                            'f' => units.push(12),
                            'u' => {
                                let hex: String = self.chars[self.pos..self.pos + 4].iter().collect();
                                self.pos += 4;
                                units.push(u16::from_str_radix(&hex, 16).ok()?);
                            }
                            other => {
                                let mut buf = [0u16; 2];
                                units.extend_from_slice(other.encode_utf16(&mut buf));
                            }
                        }
                    }
                    other => {
                        let mut buf = [0u16; 2];
                        units.extend_from_slice(other.encode_utf16(&mut buf));
                    }
                }
            }
            None
        }
    }
}

/// The types a constant holds directly.
fn constantTypes<'a>(constant: &'a Constant, f: &mut dyn FnMut(&'a DartType)) {
    match constant {
        Constant::Map { keyType, valueType, .. } => {
            f(keyType);
            f(valueType);
        }
        Constant::List { typeArgument, .. } | Constant::Set { typeArgument, .. } => f(typeArgument),
        Constant::Record { recordType, .. } => f(recordType),
        Constant::Instance { typeArguments, .. } => typeArguments.iter().for_each(f),
        Constant::Instantiation { types, .. } => types.iter().for_each(f),
        Constant::TypeLiteral { r#type } => f(r#type),
        Constant::TypedefTearOff { parameters, types, .. } => {
            for p in parameters {
                f(&p.bound);
                f(&p.defaultType);
            }
            types.iter().for_each(f);
        }
        _ => {}
    }
}

/// Records the structural parameters of the function types in [t].
fn scanStructural<'a>(t: &'a DartType, out: &mut HashMap<TypeParamId, &'a TypeParameter>) {
    match t {
        DartType::Interface { typeArguments, .. }
        | DartType::Typedef { typeArguments, .. } => typeArguments.iter().for_each(|a| scanStructural(a, out)),
        DartType::Extension { typeArguments, extensionTypeErasure, .. } => {
            typeArguments.iter().for_each(|a| scanStructural(a, out));
            scanStructural(extensionTypeErasure, out);
        }
        DartType::Function(f) => {
            for p in &f.typeParameters {
                out.insert(p.id, p);
                scanStructural(&p.bound, out);
                scanStructural(&p.defaultType, out);
            }
            f.positionalParameters.iter().for_each(|a| scanStructural(a, out));
            f.namedParameters.iter().for_each(|n| scanStructural(&n.r#type, out));
            scanStructural(&f.returnType, out);
        }
        DartType::Record(r) => {
            r.positional.iter().for_each(|a| scanStructural(a, out));
            r.named.iter().for_each(|n| scanStructural(&n.r#type, out));
        }
        DartType::Intersection { left, right } => {
            scanStructural(left, out);
            scanStructural(right, out);
        }
        DartType::FutureOr { typeArgument, .. } => scanStructural(typeArgument, out),
        _ => {}
    }
}
