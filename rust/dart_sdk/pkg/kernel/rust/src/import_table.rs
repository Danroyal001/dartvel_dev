// Port of lib/import_table.dart: `LibraryImportTable`, built by
// `_ImportTableBuilder` (a `RecursiveVisitor` over the library that adds
// the library of every class and member it references and of every
// private name, in visiting order), and `relativeUriPath`.
//
// The walk below is upstream's `visitChildren` order with the references
// each node visits (`acceptReference`, `Name.accept`); references upstream
// visits but this builder does not override (typedefs, extension type
// declarations, constants) are left out. Library dependencies visit only
// their annotations (and combinators, which reference nothing), as
// upstream's do.
use std::collections::HashMap;

use crate::ast::*;
use crate::reference_index::NodeIndex;

/// `LibraryImportTable`.
#[derive(Debug, Clone, Default)]
pub struct LibraryImportTable {
    /// `importedLibraries`, in order.
    pub importedLibraries: Vec<CnId>,
    /// `getImportPath`, by library.
    pub importPaths: HashMap<CnId, String>,
}

impl LibraryImportTable {
    /// `LibraryImportTable(lib)`.
    pub fn new(library: &Library, index: &NodeIndex) -> Self {
        let mut builder = ImportTableBuilder { table: LibraryImportTable::default(), referenceLibrary: library.reference, index };
        builder.table.addImport(library.reference, String::new());
        builder.visitLibrary(library);
        builder.table
    }

    /// `addImport`.
    pub fn addImport(&mut self, target: CnId, importPath: String) {
        if self.importPaths.contains_key(&target) {
            return;
        }
        self.importedLibraries.push(target);
        self.importPaths.insert(target, importPath);
    }
}

/// A URI string's scheme, if it has one.
fn scheme(uri: &str) -> Option<&str> {
    let colon = uri.find(':')?;
    let s = &uri[..colon];
    let mut chars = s.chars();
    let first = chars.next()?;
    if first.is_ascii_alphabetic() && chars.all(|c| c.is_ascii_alphanumeric() || "+-.".contains(c)) { Some(s) } else { None }
}

/// `Uri.pathSegments`.
pub fn pathSegments(uri: &str) -> Vec<String> {
    let mut rest = match scheme(uri) {
        Some(s) => &uri[s.len() + 1..],
        None => uri,
    };
    if let Some(r) = rest.strip_prefix("//") {
        rest = match r.find(['/', '?', '#']) {
            Some(i) => &r[i..],
            None => "",
        };
    }
    if let Some(i) = rest.find(['?', '#']) {
        rest = &rest[..i];
    }
    if rest.is_empty() {
        return Vec::new();
    }
    let rest = rest.strip_prefix('/').unwrap_or(rest);
    rest.split('/').map(percentDecode).collect()
}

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

/// `relativeUriPath`.
pub fn relativeUriPath(target: &str, reference: &str) -> String {
    let targetSegments = pathSegments(target);
    let refSegments = pathSegments(reference);
    let mut to = refSegments.len() as i64;
    if (targetSegments.len() as i64) < to {
        to = targetSegments.len() as i64;
    }
    to -= 1;
    let mut same: i64 = -1;
    for i in 0..to.max(0) as usize {
        if targetSegments[i] == refSegments[i] {
            same = i as i64;
        } else {
            break;
        }
    }
    if same == targetSegments.len() as i64 - 2 && targetSegments.len() == refSegments.len() {
        let last = targetSegments.last().unwrap();
        return if last.is_empty() { ".".into() } else { last.clone() };
    }
    let mut path: Vec<String> = Vec::new();
    let mut oked = same + 1;
    while oked < refSegments.len() as i64 - 1 {
        path.push("..".into());
        oked += 1;
    }
    path.extend(targetSegments.into_iter().skip((same + 1) as usize));
    if path.is_empty() {
        path.push(".".into());
    }
    path.join("/")
}

struct ImportTableBuilder<'a> {
    table: LibraryImportTable,
    referenceLibrary: CnId,
    index: &'a NodeIndex<'a>,
}

impl ImportTableBuilder<'_> {
    /// `addLibraryImport`.
    fn addLibraryImport(&mut self, target: Option<CnId>) {
        let Some(target) = target else { return };
        if target == self.referenceLibrary {
            return;
        }
        let Some(targetLibrary) = self.index.library(target) else { return };
        let referenceUri = self.index.importUri(self.index.library(self.referenceLibrary).unwrap());
        let targetUri = self.index.importUri(targetLibrary);
        let isFileOrCustom = |uri: &str| matches!(scheme(uri), Some(s) if s != "package" && s != "dart");
        if isFileOrCustom(&targetUri) && isFileOrCustom(&referenceUri) {
            self.table.addImport(target, relativeUriPath(&targetUri, &referenceUri));
        } else {
            self.table.addImport(target, targetUri);
        }
    }

    /// `visitClassReference`.
    fn classRef(&mut self, class: CnId) {
        let library = self.index.classLibrary(class).map(|l| l.reference);
        self.addLibraryImport(library);
    }

    /// `defaultMemberReference`.
    fn memberRef(&mut self, member: CnId) {
        let library = self.index.enclosingLibrary(member).map(|l| l.reference);
        self.addLibraryImport(library);
    }

    /// `visitName`.
    fn name(&mut self, name: &Name) {
        if let Some(library) = name.library {
            self.addLibraryImport(Some(library));
        }
    }

    /// `visitLibrary`.
    fn visitLibrary(&mut self, library: &Library) {
        self.exprs(&library.annotations);
        for d in &library.dependencies {
            self.exprs(&d.annotations);
        }
        for p in &library.parts {
            self.exprs(&p.annotations);
        }
        for t in &library.typedefs {
            self.exprs(&t.annotations);
            self.typeParameters(&t.typeParameters);
            self.ty(&t.r#type);
        }
        for c in &library.classes {
            self.exprs(&c.annotations);
            self.typeParameters(&c.typeParameters);
            for s in c.supertype.iter().chain(c.mixedInType.iter()).chain(c.implementedTypes.iter()) {
                self.supertype(s);
            }
            for k in &c.constructors {
                self.constructor(k);
            }
            for p in &c.procedures {
                self.procedure(p);
            }
            for f in &c.fields {
                self.field(f);
            }
        }
        for e in &library.extensions {
            self.exprs(&e.annotations);
            self.typeParameters(&e.typeParameters);
            self.ty(&e.onType);
        }
        for e in &library.extensionTypeDeclarations {
            self.exprs(&e.annotations);
            self.typeParameters(&e.typeParameters);
            self.ty(&e.declaredRepresentationType);
            for p in &e.procedures {
                self.procedure(p);
            }
        }
        for p in &library.procedures {
            self.procedure(p);
        }
        for f in &library.fields {
            self.field(f);
        }
        for &exported in &library.additionalExports {
            let library = self
                .index
                .class(exported)
                .and(self.index.classLibrary(exported))
                .or_else(|| self.index.extension(exported).and(self.index.extensionLibrary(exported)))
                .or_else(|| self.index.extensionType(exported).and(self.index.extensionTypeLibrary(exported)))
                .or_else(|| self.index.typedef(exported).and(self.index.typedefLibrary(exported)))
                .or_else(|| self.index.enclosingLibrary(exported))
                .map(|l| l.reference);
            self.addLibraryImport(library);
        }
    }

    fn supertype(&mut self, s: &Supertype) {
        self.classRef(s.className);
        self.types(&s.typeArguments);
    }

    fn field(&mut self, f: &Field) {
        self.exprs(&f.annotations);
        self.ty(&f.r#type);
        self.name(&f.name);
        if let Some(i) = &f.initializer {
            self.expr(i);
        }
    }

    fn constructor(&mut self, k: &Constructor) {
        self.exprs(&k.annotations);
        self.name(&k.name);
        for i in &k.initializers {
            self.initializer(i);
        }
        self.function(&k.function);
    }

    fn procedure(&mut self, p: &Procedure) {
        self.exprs(&p.annotations);
        self.name(&p.name);
        self.function(&p.function);
    }

    fn typeParameters(&mut self, list: &[TypeParameter]) {
        for p in list {
            self.exprs(&p.annotations);
            self.ty(&p.bound);
            self.ty(&p.defaultType);
        }
    }

    fn function(&mut self, f: &FunctionNode) {
        self.typeParameters(&f.typeParameters);
        for p in &f.positionalParameters {
            self.variable(p);
        }
        for p in &f.namedParameters {
            self.variable(p);
        }
        self.ty(&f.returnType);
        if let Some(t) = &f.emittedValueType {
            self.ty(t);
        }
        if let Some(target) = &f.redirectingFactoryTarget {
            if let Some(r) = target.targetReference
                && self.index.member(r).is_some()
            {
                self.memberRef(r);
            }
            if let Some(types) = &target.typeArguments {
                self.types(types);
            }
        }
        if let Some(b) = &f.body {
            self.stmt(b);
        }
    }

    fn variable(&mut self, v: &Variable) {
        self.exprs(&v.annotations);
        self.ty(&v.r#type);
        if let Some(i) = &v.initializer {
            self.expr(i);
        }
    }

    fn initializer(&mut self, i: &Initializer) {
        match i {
            Initializer::Invalid { .. } => {}
            Initializer::Field { fieldReference, value, .. } => {
                self.memberRef(*fieldReference);
                self.expr(value);
            }
            Initializer::Super { targetReference, arguments, .. } | Initializer::Redirecting { targetReference, arguments, .. } => {
                self.memberRef(*targetReference);
                self.arguments(arguments);
            }
            Initializer::Local { variable, .. } => self.variable(variable),
            Initializer::Assert { statement, .. } => self.stmt(statement),
        }
    }

    fn types(&mut self, list: &[DartType]) {
        for t in list {
            self.ty(t);
        }
    }

    fn ty(&mut self, t: &DartType) {
        match t {
            DartType::Interface { classReference, typeArguments, .. } => {
                self.classRef(*classReference);
                self.types(typeArguments);
            }
            DartType::Function(f) => {
                for p in &f.typeParameters {
                    self.ty(&p.bound);
                    self.ty(&p.defaultType);
                }
                self.types(&f.positionalParameters);
                for n in &f.namedParameters {
                    self.ty(&n.r#type);
                }
                self.ty(&f.returnType);
            }
            DartType::Typedef { typeArguments, .. } | DartType::Extension { typeArguments, .. } => self.types(typeArguments),
            DartType::FutureOr { typeArgument, .. } => self.ty(typeArgument),
            DartType::Intersection { left, right } => {
                self.ty(left);
                self.ty(right);
            }
            DartType::Record(r) => {
                self.types(&r.positional);
                for n in &r.named {
                    self.ty(&n.r#type);
                }
            }
            _ => {}
        }
    }

    fn arguments(&mut self, a: &Arguments) {
        self.types(&a.types);
        self.exprs(&a.positional);
        for n in &a.named {
            self.expr(&n.value);
        }
    }

    fn exprs(&mut self, list: &[Expression]) {
        for e in list {
            self.expr(e);
        }
    }

    fn expr(&mut self, e: &Expression) {
        use Expression as E;
        match e {
            E::Invalid { expression, .. } => {
                if let Some(x) = expression {
                    self.expr(x);
                }
            }
            E::VariableGet { promotedType, .. } => {
                if let Some(t) = promotedType {
                    self.ty(t);
                }
            }
            E::VariableSet { value, .. } => self.expr(value),
            E::RecordIndexGet { receiver, receiverType, .. } | E::RecordNameGet { receiver, receiverType, .. } => {
                self.expr(receiver);
                self.ty(receiverType);
            }
            E::DynamicGet { receiver, name, .. } => {
                self.expr(receiver);
                self.name(name);
            }
            E::InstanceGet { receiver, interfaceTarget, name, resultType, .. }
            | E::InstanceTearOff { receiver, interfaceTarget, name, resultType, .. } => {
                self.expr(receiver);
                self.memberRef(interfaceTarget.target);
                self.name(name);
                self.ty(resultType);
            }
            E::FunctionTearOff { receiver, .. } => self.expr(receiver),
            E::DynamicSet { receiver, name, value, .. } => {
                self.expr(receiver);
                self.name(name);
                self.expr(value);
            }
            E::InstanceSet { receiver, interfaceTarget, name, value, .. }
            | E::SuperPropertySet { receiver, interfaceTarget, name, value, .. } => {
                self.expr(receiver);
                self.memberRef(interfaceTarget.target);
                self.name(name);
                self.expr(value);
            }
            E::SuperPropertyGet { receiver, interfaceTarget, name, .. } => {
                self.expr(receiver);
                self.memberRef(interfaceTarget.target);
                self.name(name);
            }
            E::StaticGet { targetReference, .. }
            | E::StaticTearOff { targetReference, .. }
            | E::ConstructorTearOff { targetReference, .. }
            | E::RedirectingFactoryTearOff { targetReference, .. } => self.memberRef(*targetReference),
            E::StaticSet { targetReference, value, .. } => {
                self.memberRef(*targetReference);
                self.expr(value);
            }
            E::DynamicInvocation { receiver, name, arguments, .. } => {
                self.expr(receiver);
                self.name(name);
                self.arguments(arguments);
            }
            E::InstanceInvocation { receiver, interfaceTarget, name, arguments, functionType, resultType, .. } => {
                self.expr(receiver);
                self.memberRef(interfaceTarget.target);
                self.name(name);
                self.arguments(arguments);
                self.ty(functionType);
                self.ty(resultType);
            }
            E::InstanceGetterInvocation { receiver, interfaceTarget, name, arguments, functionType, .. } => {
                self.expr(receiver);
                self.memberRef(interfaceTarget.target);
                self.name(name);
                self.arguments(arguments);
                self.ty(functionType);
            }
            E::FunctionInvocation { receiver, arguments, functionType, .. } => {
                self.expr(receiver);
                self.arguments(arguments);
                self.ty(functionType);
            }
            E::LocalFunctionInvocation { arguments, functionType, .. } => {
                self.arguments(arguments);
                self.ty(functionType);
            }
            E::EqualsNull { expression, .. } => self.expr(expression),
            E::EqualsCall { left, right, functionType, interfaceTarget, .. } => {
                self.expr(left);
                self.memberRef(interfaceTarget.target);
                self.expr(right);
                self.ty(functionType);
            }
            E::SuperMethodInvocation { receiver, interfaceTarget, name, arguments, .. } => {
                self.expr(receiver);
                self.memberRef(interfaceTarget.target);
                self.name(name);
                self.arguments(arguments);
            }
            E::StaticInvocation { targetReference, arguments, .. } | E::ConstructorInvocation { targetReference, arguments, .. } => {
                self.memberRef(*targetReference);
                self.arguments(arguments);
            }
            E::RedirectingFactoryInvocation { redirectingFactoryTargetReference, expression, .. } => {
                self.memberRef(*redirectingFactoryTargetReference);
                self.expr(expression);
            }
            E::Instantiation { expression, typeArguments, .. } => {
                self.expr(expression);
                self.types(typeArguments);
            }
            E::Not { operand, .. } | E::NullCheck { operand, .. } | E::AwaitExpression { operand, .. } => self.expr(operand),
            E::LogicalExpression { left, right, .. } => {
                self.expr(left);
                self.expr(right);
            }
            E::ConditionalExpression { condition, then, otherwise, staticType, .. } => {
                self.expr(condition);
                self.expr(then);
                self.expr(otherwise);
                if let Some(t) = staticType {
                    self.ty(t);
                }
            }
            E::StringConcatenation { expressions, .. } => self.exprs(expressions),
            E::ListConcatenation { typeArgument, lists: parts, .. } | E::SetConcatenation { typeArgument, sets: parts, .. } => {
                self.ty(typeArgument);
                self.exprs(parts);
            }
            E::MapConcatenation { keyType, valueType, maps, .. } => {
                self.ty(keyType);
                self.ty(valueType);
                self.exprs(maps);
            }
            E::InstanceCreation { classReference, typeArguments, fieldValues, asserts, unusedArguments, .. } => {
                self.classRef(*classReference);
                self.types(typeArguments);
                for (field, _) in fieldValues {
                    self.memberRef(*field);
                }
                for (_, value) in fieldValues {
                    self.expr(value);
                }
                for a in asserts {
                    self.stmt(a);
                }
                self.exprs(unusedArguments);
            }
            E::FileUriExpression { expression, .. } | E::Throw { expression, .. } => self.expr(expression),
            E::IsExpression { operand, r#type, .. } | E::AsExpression { operand, r#type, .. } => {
                self.expr(operand);
                self.ty(r#type);
            }
            E::TypeLiteral { r#type, .. } => self.ty(r#type),
            E::ListLiteral { typeArgument, expressions, .. } | E::SetLiteral { typeArgument, expressions, .. } => {
                self.ty(typeArgument);
                self.exprs(expressions);
            }
            E::MapLiteral { keyType, valueType, entries, .. } => {
                self.ty(keyType);
                self.ty(valueType);
                for entry in entries {
                    self.expr(&entry.key);
                    self.expr(&entry.value);
                }
            }
            E::RecordLiteral { positional, named, recordType, .. } => {
                self.exprs(positional);
                for n in named {
                    self.expr(&n.value);
                }
                self.ty(recordType);
            }
            E::FunctionExpression { function, .. } => self.function(function),
            E::ConstantExpression { r#type, .. } | E::FileUriConstantExpression { r#type, .. } => self.ty(r#type),
            E::Let { variable, body, .. } => {
                self.variable(variable);
                self.expr(body);
            }
            E::BlockExpression { body, value, .. } => {
                for s in body {
                    self.stmt(s);
                }
                self.expr(value);
            }
            E::TypedefTearOff { expression, structuralParameters, typeArguments, .. } => {
                self.expr(expression);
                for p in structuralParameters {
                    self.ty(&p.bound);
                    self.ty(&p.defaultType);
                }
                self.types(typeArguments);
            }
            E::SwitchExpression { expression, cases, staticType, .. } => {
                self.expr(expression);
                for c in cases {
                    self.patternGuard(&c.patternGuard);
                    self.expr(&c.expression);
                }
                if let Some(t) = staticType {
                    self.ty(t);
                }
            }
            E::PatternAssignment { pattern, expression, .. } => {
                self.pattern(pattern);
                self.expr(expression);
            }
            E::StringLiteral { .. }
            | E::IntLiteral { .. }
            | E::DoubleLiteral { .. }
            | E::BoolLiteral { .. }
            | E::NullLiteral { .. }
            | E::SymbolLiteral { .. }
            | E::ThisExpression { .. }
            | E::Rethrow { .. }
            | E::LoadLibrary { .. }
            | E::CheckLibraryIsLoaded { .. } => {}
        }
    }

    fn patternGuard(&mut self, g: &PatternGuard) {
        self.pattern(&g.pattern);
        if let Some(e) = &g.guard {
            self.expr(e);
        }
    }

    fn pattern(&mut self, p: &Pattern) {
        match p {
            Pattern::Constant { expression, .. } | Pattern::Relational { expression, .. } => self.expr(expression),
            Pattern::And { left, right, .. } | Pattern::Or { left, right, .. } => {
                self.pattern(left);
                self.pattern(right);
            }
            Pattern::Cast { pattern, r#type, .. } => {
                self.pattern(pattern);
                self.ty(r#type);
            }
            Pattern::NullAssert { pattern, .. } | Pattern::NullCheck { pattern, .. } => self.pattern(pattern),
            Pattern::List { typeArgument, patterns, .. } => {
                if let Some(t) = typeArgument {
                    self.ty(t);
                }
                for x in patterns {
                    self.pattern(x);
                }
            }
            Pattern::Object { requiredType, fields, .. } => {
                self.ty(requiredType);
                for f in fields {
                    self.pattern(&f.pattern);
                }
            }
            Pattern::Wildcard { r#type, .. } => {
                if let Some(t) = r#type {
                    self.ty(t);
                }
            }
            Pattern::Map { keyType, valueType, entries, .. } => {
                if let Some(t) = keyType {
                    self.ty(t);
                }
                if let Some(t) = valueType {
                    self.ty(t);
                }
                for e in entries {
                    if let MapPatternEntry::Entry { key, value, keyType, .. } = e {
                        self.expr(key);
                        if let Some(t) = keyType {
                            self.ty(t);
                        }
                        self.pattern(value);
                    }
                }
            }
            Pattern::Named(n) => self.pattern(&n.pattern),
            Pattern::Record { patterns, .. } => {
                for x in patterns {
                    self.pattern(x);
                }
            }
            Pattern::Variable { r#type, variable, .. } => {
                if let Some(t) = r#type {
                    self.ty(t);
                }
                self.variable(variable);
            }
            Pattern::Rest { subPattern, .. } => {
                if let Some(s) = subPattern {
                    self.pattern(s);
                }
            }
            Pattern::Invalid { invalidExpression, declaredVariables, .. } => {
                self.expr(invalidExpression);
                for v in declaredVariables {
                    self.variable(v);
                }
            }
            Pattern::AssignedVariable { .. } => {}
        }
    }

    fn stmt(&mut self, s: &Statement) {
        use Statement as S;
        match s {
            S::Expression(e) => self.expr(e),
            S::Block { statements, .. } | S::AssertBlock { statements } => {
                for x in statements {
                    self.stmt(x);
                }
            }
            S::Empty | S::Break { .. } | S::ContinueSwitch { .. } => {}
            S::Assert { condition, message, .. } => {
                self.expr(condition);
                if let Some(m) = message {
                    self.expr(m);
                }
            }
            S::Labeled { body, .. } => self.stmt(body),
            S::While { condition, body, .. } => {
                self.expr(condition);
                self.stmt(body);
            }
            S::Do { body, condition, .. } => {
                self.stmt(body);
                self.expr(condition);
            }
            S::For { variables, condition, updates, body, .. } => {
                for v in variables {
                    self.variable(&v.variable);
                }
                if let Some(c) = condition {
                    self.expr(c);
                }
                self.exprs(updates);
                self.stmt(body);
            }
            S::ForIn { variable, iterable, body, .. } => {
                self.variable(variable);
                self.expr(iterable);
                self.stmt(body);
            }
            S::Switch { expression, cases, expressionType, .. } => {
                self.expr(expression);
                for c in cases {
                    self.exprs(&c.expressions);
                    self.stmt(&c.body);
                }
                if let Some(t) = expressionType {
                    self.ty(t);
                }
            }
            S::If { condition, then, otherwise, .. } => {
                self.expr(condition);
                self.stmt(then);
                if let Some(o) = otherwise {
                    self.stmt(o);
                }
            }
            S::Return { expression, .. } => {
                if let Some(e) = expression {
                    self.expr(e);
                }
            }
            S::TryCatch { body, catches, .. } => {
                self.stmt(body);
                for c in catches {
                    self.ty(&c.guard);
                    if let Some(v) = &c.exception {
                        self.variable(v);
                    }
                    if let Some(v) = &c.stackTrace {
                        self.variable(v);
                    }
                    self.stmt(&c.body);
                }
            }
            S::TryFinally { body, finalizer, .. } => {
                self.stmt(body);
                self.stmt(finalizer);
            }
            S::Yield { expression, .. } => self.expr(expression),
            S::VariableStatement { declaration, .. } => self.variable(&declaration.variable),
            S::FunctionDeclaration { variable, function, .. } => {
                self.variable(variable);
                self.function(function);
            }
            S::IfCase { expression, patternGuard, then, otherwise, .. } => {
                self.expr(expression);
                self.patternGuard(patternGuard);
                self.stmt(then);
                if let Some(o) = otherwise {
                    self.stmt(o);
                }
            }
            S::PatternVariableDeclaration { pattern, initializer, .. } => {
                self.pattern(pattern);
                self.expr(initializer);
            }
            S::PatternSwitch { expression, cases, .. } => {
                self.expr(expression);
                for c in cases {
                    for g in &c.patternGuards {
                        self.patternGuard(g);
                    }
                    self.stmt(&c.body);
                }
            }
        }
    }
}
