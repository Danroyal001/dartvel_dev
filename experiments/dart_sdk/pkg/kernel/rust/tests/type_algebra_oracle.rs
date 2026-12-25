// Differential test of the type algebra (src/src/types.rs,
// src/src/standard_bounds.rs, src/src/norm.rs, src/src/non_null.rs, the
// substitutors and eliminators of src/type_algebra.rs) against upstream's
// lib/src/types.dart, lib/src/standard_bounds.dart, lib/src/norm.dart,
// lib/src/non_null.dart and lib/type_algebra.dart (not a mirrored file; see
// ../README.md).
//
// oracle/type_algebra.dart writes questions with upstream's answers:
// `corpus/<component>.types` for random and signature-derived type pairs
// over each corpus component's own classes, and `tests/<test>.types` (with
// the environment `tests/<test>.dill`) for the vectors of upstream's own
// tests (norm_test.dart, non_null_test.dart, shared_type_tests.dart). The
// port answers every question against one hierarchy per file, in file
// order, and must give the same text.
//
// Environment:
//   DART          the Dart executable for oracle/type_algebra.dart (default
//                 `dart` on PATH; it has to run this checkout's pkg/kernel).
//   KERNEL_CORPUS the corpus directories, `:`-separated (default
//                 target/kernel_oracle/corpus under the SDK root).
//   TYPE_ORACLE   where the questions go (default target/type_algebra_oracle).
//   TYPE_PAIRS    pairs per component (default 2000); TYPE_SEED the seed (1).
//   TYPE_CORPUS   the component names to use, `,`-separated (default:
//                 every `.dill` that is not concatenated).
#![allow(non_snake_case)]
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

use kernel::ast::*;
use kernel::binary::ast_from_binary::{loadComponentFromBytes, withDeepStack};
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::{CoreTypes, Nullability};
use kernel::reference_index::{NodeIndex, TypeParameterDeclaration};
use kernel::src::ast::types::Scope;
use kernel::src::non_null::computeNonNull;
use kernel::src::norm::norm;
use kernel::src::types::Types;
use kernel::type_algebra::TypeParameterEliminator;
use kernel::src::bounds_checks::{
    TypeArgumentIssue, calculateBounds, computeVariance, convertSuperBoundedToRegularBounded, findTypeArgumentIssues,
    findTypeArgumentIssuesForInvocation, hasGenericFunctionTypeAsTypeArgument, instantiateToBounds,
};

fn sdk_root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("../../..").canonicalize().unwrap()
}

fn under_root(path: &str) -> PathBuf {
    let path = PathBuf::from(path);
    if path.is_absolute() { path } else { sdk_root().join(path) }
}

fn oracle_dir() -> PathBuf {
    under_root(&std::env::var("TYPE_ORACLE").unwrap_or_else(|_| "target/type_algebra_oracle".into()))
}

fn corpus() -> Vec<PathBuf> {
    let dirs = std::env::var("KERNEL_CORPUS").unwrap_or_else(|_| "target/kernel_oracle/corpus".into());
    let only: Option<Vec<String>> = std::env::var("TYPE_CORPUS").ok().map(|s| s.split(',').map(String::from).collect());
    let mut files = Vec::new();
    for dir in dirs.split(':') {
        let dir = under_root(dir);
        for entry in fs::read_dir(&dir).unwrap_or_else(|e| panic!("{}: {e}", dir.display())) {
            let path = entry.unwrap().path();
            let name = path.file_name().unwrap().to_str().unwrap().to_string();
            if !name.ends_with(".dill") || name.starts_with("concat-") {
                continue;
            }
            if let Some(only) = &only {
                if !only.contains(&name) {
                    continue;
                }
            }
            files.push(path);
        }
    }
    files.sort();
    files
}

fn run_oracle(args: &[String]) {
    let dir = oracle_dir();
    fs::create_dir_all(&dir).unwrap();
    let packages: Vec<String> = ["kernel", "_fe_analyzer_shared", "meta"]
        .iter()
        .map(|name| {
            format!(
                "    {{\"name\": \"{name}\", \"rootUri\": \"file://{}/\", \"packageUri\": \"lib/\"}}",
                sdk_root().join("pkg").join(name).display()
            )
        })
        .collect();
    let config = dir.join("package_config.json");
    fs::write(&config, format!("{{\n  \"configVersion\": 2,\n  \"packages\": [\n{}\n  ]\n}}\n", packages.join(",\n"))).unwrap();
    let status = Command::new(std::env::var("DART").unwrap_or_else(|_| "dart".into()))
        .arg(format!("--packages={}", config.display()))
        .arg(sdk_root().join("pkg/kernel/rust/oracle/type_algebra.dart"))
        .args(args)
        .status()
        .expect("run oracle/type_algebra.dart");
    assert!(status.success(), "oracle/type_algebra.dart failed");
}

// ---------------------------------------------------------------------------
// The oracle's type grammar (oracle/type_algebra.dart's `TypeWriter`).

fn nullabilityChar(n: u8) -> char {
    match n {
        Nullability::nonNullable => '!',
        Nullability::nullable => '?',
        _ => '%',
    }
}

struct Names<'a> {
    index: &'a NodeIndex<'a>,
    classes: HashMap<String, CnId>,
    typedefs: HashMap<String, CnId>,
    extensionTypes: HashMap<String, CnId>,
}

impl<'a> Names<'a> {
    fn new(index: &'a NodeIndex<'a>) -> Self {
        let mut names = Names { index, classes: HashMap::new(), typedefs: HashMap::new(), extensionTypes: HashMap::new() };
        for library in &index.component.libraries {
            let uri = index.importUri(library);
            for c in &library.classes {
                names.classes.insert(format!("{uri}::{}", index.string(c.name)), c.reference);
            }
            for t in &library.typedefs {
                names.typedefs.insert(format!("{uri}::{}", index.string(t.name)), t.reference);
            }
            for e in &library.extensionTypeDeclarations {
                names.extensionTypes.insert(format!("{uri}::{}", index.string(e.name)), e.reference);
            }
        }
        names
    }

    fn classText(&self, class: CnId) -> String {
        let node = self.index.class(class).unwrap();
        format!("\"{}::{}\"", self.index.importUri(self.index.classLibrary(class).unwrap()), self.index.string(node.name))
    }
}

/// `TypeWriter`.
struct Writer<'s, 'a> {
    names: &'s Names<'a>,
    scope: &'s Scope<'a>,
    declared: &'s HashMap<TypeParamId, String>,
    bound: HashMap<TypeParamId, usize>,
}

impl Writer<'_, '_> {
    fn write(&mut self, ty: &DartType) -> String {
        let mut out = String::new();
        self.go(ty, &mut out);
        out
    }

    fn list(&mut self, types: &[DartType], out: &mut String) {
        for (i, t) in types.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            self.go(t, out);
        }
    }

    fn named(&mut self, types: &[NamedType], out: &mut String) {
        for (i, n) in types.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            if n.isRequired {
                out.push('*');
            }
            out.push('#');
            out.push_str(&String::from_utf8_lossy(self.scope.string(n.name)));
            out.push('=');
            self.go(&n.r#type, out);
        }
    }

    fn go(&mut self, ty: &DartType, out: &mut String) {
        let index = self.names.index;
        match ty {
            DartType::Dynamic => out.push_str("dyn"),
            DartType::Void => out.push_str("void"),
            DartType::Invalid => out.push_str("inv"),
            DartType::Null => out.push_str("null"),
            DartType::Never { nullability } => {
                out.push_str("never");
                out.push(nullabilityChar(*nullability));
            }
            DartType::Interface { nullability, classReference, typeArguments } => {
                out.push('C');
                out.push_str(&self.names.classText(*classReference));
                out.push(nullabilityChar(*nullability));
                out.push('[');
                self.list(typeArguments, out);
                out.push(']');
            }
            DartType::Typedef { nullability, typedefReference, typeArguments } => {
                let r = typedefReference.unwrap();
                let node = index.typedef(r).unwrap();
                out.push_str(&format!("D\"{}::{}\"", index.importUri(index.typedefLibrary(r).unwrap()), index.string(node.name)));
                out.push(nullabilityChar(*nullability));
                out.push('[');
                self.list(typeArguments, out);
                out.push(']');
            }
            DartType::Extension { declaredNullability, extensionTypeDeclarationReference: r, typeArguments, .. } => {
                let node = index.extensionType(*r).unwrap();
                out.push_str(&format!("E\"{}::{}\"", index.importUri(index.extensionTypeLibrary(*r).unwrap()), index.string(node.name)));
                out.push(nullabilityChar(*declaredNullability));
                out.push('[');
                self.list(typeArguments, out);
                out.push(']');
            }
            DartType::FutureOr { declaredNullability, typeArgument } => {
                out.push('O');
                out.push(nullabilityChar(*declaredNullability));
                out.push('[');
                self.go(typeArgument, out);
                out.push(']');
            }
            DartType::Record(r) => {
                out.push('R');
                out.push(nullabilityChar(r.nullability));
                out.push('(');
                self.list(&r.positional, out);
                out.push('|');
                self.named(&r.named, out);
                out.push(')');
            }
            DartType::Function(f) => {
                out.push('L');
                out.push(nullabilityChar(f.nullability));
                out.push('{');
                for p in &f.typeParameters {
                    let k = self.bound.len();
                    self.bound.insert(p.id, k);
                }
                for (i, p) in f.typeParameters.iter().enumerate() {
                    if i > 0 {
                        out.push(';');
                    }
                    let bound = self.scope.bound(p.id);
                    self.go(&bound, out);
                }
                out.push_str("}{");
                let required = f.requiredParameterCount as usize;
                self.list(&f.positionalParameters[..required], out);
                out.push_str("}{");
                self.list(&f.positionalParameters[required..], out);
                out.push_str("}{");
                self.named(&f.namedParameters, out);
                out.push_str("}{");
                self.go(&f.returnType, out);
                out.push('}');
            }
            DartType::TypeParameter { declaredNullability, parameter } => {
                if let Some(name) = self.declared.get(parameter) {
                    out.push('V');
                    out.push_str(name);
                } else if self.scope.isStructural(*parameter) {
                    match self.bound.get(parameter) {
                        Some(k) => out.push_str(&format!("P{k}")),
                        None => out.push_str("P?"),
                    }
                } else {
                    match index.typeParameterDeclaration(*parameter) {
                        Some(TypeParameterDeclaration::Class(c)) => {
                            out.push('T');
                            out.push_str(&self.names.classText(c));
                            out.push_str(&format!("#{}", index.typeParameterIndex(*parameter).unwrap()));
                        }
                        _ => out.push_str("T?"),
                    }
                }
                out.push(nullabilityChar(*declaredNullability));
            }
            DartType::Intersection { left, right } => {
                out.push_str("X(");
                self.go(left, out);
                out.push('&');
                self.go(right, out);
                out.push(')');
            }
        }
    }
}

/// Reads the grammar back into the port's types.
struct Parser<'s, 'a> {
    names: &'s Names<'a>,
    scope: &'s Scope<'a>,
    declared: &'s HashMap<String, TypeParamId>,
    strings: &'s HashMap<String, StrId>,
    text: &'s [u8],
    at: usize,
    bound: Vec<TypeParamId>,
}

impl Parser<'_, '_> {
    fn peek(&self) -> u8 {
        self.text.get(self.at).copied().unwrap_or(0)
    }

    fn eat(&mut self, c: u8) {
        assert_eq!(self.peek() as char, c as char, "at {} of {}", self.at, String::from_utf8_lossy(self.text));
        self.at += 1;
    }

    fn startsWith(&self, s: &str) -> bool {
        self.text[self.at..].starts_with(s.as_bytes())
    }

    fn nullability(&mut self) -> u8 {
        let c = self.peek();
        self.at += 1;
        match c {
            b'!' => Nullability::nonNullable,
            b'?' => Nullability::nullable,
            b'%' => Nullability::undetermined,
            _ => panic!("nullability at {}", self.at),
        }
    }

    fn quoted(&mut self) -> String {
        self.eat(b'"');
        let start = self.at;
        while self.peek() != b'"' {
            self.at += 1;
        }
        let s = String::from_utf8(self.text[start..self.at].to_vec()).unwrap();
        self.at += 1;
        s
    }

    fn number(&mut self) -> usize {
        let start = self.at;
        while self.peek().is_ascii_digit() {
            self.at += 1;
        }
        std::str::from_utf8(&self.text[start..self.at]).unwrap().parse().unwrap()
    }

    fn identifier(&mut self) -> String {
        let start = self.at;
        while self.peek().is_ascii_alphanumeric() || self.peek() == b'_' || self.peek() == b'$' {
            self.at += 1;
        }
        String::from_utf8(self.text[start..self.at].to_vec()).unwrap()
    }

    fn list(&mut self, end: u8) -> Vec<DartType> {
        let mut types = Vec::new();
        while self.peek() != end && self.peek() != b'|' {
            types.push(self.ty());
            if self.peek() == b',' {
                self.at += 1;
            }
        }
        types
    }

    fn named(&mut self, end: u8) -> Vec<NamedType> {
        let mut types = Vec::new();
        while self.peek() != end {
            let isRequired = self.peek() == b'*';
            if isRequired {
                self.at += 1;
            }
            self.eat(b'#');
            let name = self.identifier();
            self.eat(b'=');
            let ty = self.ty();
            types.push(NamedType { name: self.strings[&name], r#type: ty, isRequired });
            if self.peek() == b',' {
                self.at += 1;
            }
        }
        types
    }

    fn arguments(&mut self) -> Vec<DartType> {
        self.eat(b'[');
        let args = self.list(b']');
        self.eat(b']');
        args
    }

    fn ty(&mut self) -> DartType {
        for (word, ty) in [("dyn", DartType::Dynamic), ("void", DartType::Void), ("inv", DartType::Invalid), ("null", DartType::Null)] {
            if self.startsWith(word) {
                self.at += word.len();
                return ty;
            }
        }
        if self.startsWith("never") {
            self.at += 5;
            return DartType::Never { nullability: self.nullability() };
        }
        let c = self.peek();
        self.at += 1;
        match c {
            b'C' => {
                let name = self.quoted();
                let nullability = self.nullability();
                let typeArguments = self.arguments();
                DartType::Interface { nullability, classReference: self.names.classes[&name], typeArguments }
            }
            b'D' => {
                let name = self.quoted();
                let nullability = self.nullability();
                let typeArguments = self.arguments();
                DartType::Typedef { nullability, typedefReference: Some(self.names.typedefs[&name]), typeArguments }
            }
            b'E' => {
                let name = self.quoted();
                let nullability = self.nullability();
                let typeArguments = self.arguments();
                self.scope.newExtensionType(self.names.extensionTypes[&name], nullability, typeArguments)
            }
            b'O' => {
                let declaredNullability = self.nullability();
                self.eat(b'[');
                let arg = self.ty();
                self.eat(b']');
                DartType::FutureOr { declaredNullability, typeArgument: Box::new(arg) }
            }
            b'R' => {
                let nullability = self.nullability();
                self.eat(b'(');
                let positional = self.list(b')');
                self.eat(b'|');
                let named = self.named(b')');
                self.eat(b')');
                DartType::Record(Box::new(RecordType { nullability, positional, named }))
            }
            b'L' => {
                let nullability = self.nullability();
                self.eat(b'{');
                // Bounds may name the binder's own parameters: reserve
                // their ids first.
                let mark = self.bound.len();
                let mut boundTexts = Vec::new();
                {
                    // Count the parameters: bounds separated by `;` at
                    // depth 0 inside the braces.
                    let start = self.at;
                    let mut depth = 0i32;
                    let mut count = 0;
                    let mut any = false;
                    let mut i = start;
                    loop {
                        let ch = self.text[i];
                        match ch {
                            b'{' | b'[' | b'(' => depth += 1,
                            b'}' | b']' | b')' if depth == 0 => break,
                            b'}' | b']' | b')' => depth -= 1,
                            b';' if depth == 0 => count += 1,
                            b'"' => {
                                i += 1;
                                while self.text[i] != b'"' {
                                    i += 1;
                                }
                            }
                            _ => {}
                        }
                        any = true;
                        i += 1;
                    }
                    if any {
                        count += 1;
                    }
                    for _ in 0..count {
                        boundTexts.push(self.scope.reserveId());
                    }
                }
                self.bound.extend(boundTexts.iter().copied());
                let mut typeParameters = Vec::new();
                for (i, id) in boundTexts.iter().enumerate() {
                    if i > 0 {
                        self.eat(b';');
                    }
                    let bound = self.ty();
                    let parameter = TypeParameter {
                        id: *id,
                        flags: 0,
                        annotations: vec![],
                        variance: kernel::src::ast::types::legacyCovariantSerializationMarker,
                        name: 0,
                        bound: bound.clone(),
                        defaultType: DartType::Dynamic,
                    };
                    self.scope.declare(parameter.clone(), true);
                    typeParameters.push(parameter);
                }
                self.eat(b'}');
                self.eat(b'{');
                let required = self.list(b'}');
                self.eat(b'}');
                self.eat(b'{');
                let optional = self.list(b'}');
                self.eat(b'}');
                self.eat(b'{');
                let named = self.named(b'}');
                self.eat(b'}');
                self.eat(b'{');
                let returnType = self.ty();
                self.eat(b'}');
                let _ = mark;
                let requiredParameterCount = required.len() as u32;
                let mut positionalParameters = required;
                positionalParameters.extend(optional);
                DartType::Function(Box::new(FunctionType {
                    nullability,
                    typeParameters,
                    requiredParameterCount,
                    positionalParameters,
                    namedParameters: named,
                    returnType: Box::new(returnType),
                }))
            }
            b'P' => {
                let k = self.number();
                let parameter = self.bound[k];
                DartType::TypeParameter { declaredNullability: self.nullability(), parameter }
            }
            b'T' => {
                let name = self.quoted();
                self.eat(b'#');
                let i = self.number();
                let class = self.names.index.class(self.names.classes[&name]).unwrap();
                DartType::TypeParameter { declaredNullability: self.nullability(), parameter: class.typeParameters[i].id }
            }
            b'V' => {
                let name = self.identifier();
                DartType::TypeParameter { declaredNullability: self.nullability(), parameter: self.declared[&name] }
            }
            b'X' => {
                self.eat(b'(');
                let left = self.ty();
                self.eat(b'&');
                let right = self.ty();
                self.eat(b')');
                DartType::Intersection { left: Box::new(left), right: Box::new(right) }
            }
            _ => panic!("type at {} of {}", self.at - 1, String::from_utf8_lossy(self.text)),
        }
    }
}

// ---------------------------------------------------------------------------

struct Outcome {
    questions: usize,
    identical: usize,
    byOp: HashMap<String, (usize, usize)>,
    differences: Vec<String>,
}

/// Answers every question of [types_file] against [dill].
fn check(dill: &Path, types_file: &Path) -> Outcome {
    let text = fs::read_to_string(types_file).unwrap();
    let mut component = loadComponentFromBytes(&fs::read(dill).unwrap()).unwrap_or_else(|e| panic!("{}: {e:?}", dill.display()));
    // The names the questions use (named parameters and fields, declared
    // parameters) as strings of the component, as the reader would have
    // interned them.
    let mut strings: HashMap<String, StrId> = HashMap::new();
    {
        let bytes = text.as_bytes();
        let mut i = 0;
        while i < bytes.len() {
            if bytes[i] == b'#' && i + 1 < bytes.len() && (bytes[i + 1].is_ascii_alphabetic() || bytes[i + 1] == b'_') {
                let start = i + 1;
                let mut end = start;
                while end < bytes.len() && (bytes[end].is_ascii_alphanumeric() || bytes[end] == b'_' || bytes[end] == b'$') {
                    end += 1;
                }
                if end < bytes.len() && bytes[end] == b'=' {
                    let name = &text[start..end];
                    if !strings.contains_key(name) {
                        strings.insert(name.to_string(), component.strings.intern(name.as_bytes()));
                    }
                }
                i = end;
            } else {
                i += 1;
            }
        }
    }
    let index = NodeIndex::new(&component);
    let coreTypes = CoreTypes::newLenient(&index);
    let hierarchy = ClassHierarchy::new(&index, &coreTypes);
    let types = Types::new(&coreTypes, &hierarchy);
    let names = Names::new(&index);
    let mut outcome = Outcome { questions: 0, identical: 0, byOp: HashMap::new(), differences: Vec::new() };
    for line in text.lines() {
        let fields: Vec<&str> = line.split('\t').collect();
        assert_eq!(fields.len(), 5, "{line}");
        let (op, params, sText, tText, expected) = (fields[0], fields[1], fields[2], fields[3], fields[4]);
        let scope = &types.scope;
        // The case's declared parameters: ids first, bounds after (a bound
        // may name another one).
        let mut declared: HashMap<String, TypeParamId> = HashMap::new();
        let mut declaredNames: HashMap<TypeParamId, String> = HashMap::new();
        let mut pending: Vec<(TypeParamId, bool, &str)> = Vec::new();
        if params != "-" {
            for p in params.split(';') {
                let structural = p.starts_with('S');
                let (name, bound) = p[1..].split_once('=').unwrap();
                let id = scope.reserveId();
                declared.insert(name.to_string(), id);
                declaredNames.insert(id, name.to_string());
                pending.push((id, structural, bound));
            }
        }
        let parse = |text: &str| {
            let mut parser =
                Parser { names: &names, scope, declared: &declared, strings: &strings, text: text.as_bytes(), at: 0, bound: Vec::new() };
            let ty = parser.ty();
            assert_eq!(parser.at, text.len(), "trailing text in {text}");
            ty
        };
        for (id, structural, bound) in &pending {
            // Declared before its bound is read, so a bound may name the
            // parameter itself.
            scope.declare(
                TypeParameter {
                    id: *id,
                    flags: 0,
                    annotations: vec![],
                    variance: kernel::src::ast::types::legacyCovariantSerializationMarker,
                    name: 0,
                    bound: DartType::Dynamic,
                    defaultType: DartType::Dynamic,
                },
                *structural,
            );
            let _ = bound;
        }
        for (id, _, bound) in &pending {
            let b = parse(bound);
            scope.setBound(*id, b);
        }
        let s = parse(sText);
        let t = parse(tText);
        let write = |ty: &DartType| Writer { names: &names, scope, declared: &declaredNames, bound: HashMap::new() }.write(ty);
        // Answers that throw are expected; keep their panics quiet.
        let previousHook = std::panic::take_hook();
        std::panic::set_hook(Box::new(|_| {}));
        let answer = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| -> String {
            let b = |v: bool| if v { "true".to_string() } else { "false".to_string() };
            match op {
                "sub" => b(types.isSubtypeOf(&s, &t)),
                "eq" => b(scope.equal(&s, &t)),
                "lub" => write(&types.getStandardUpperBound(&s, &t)),
                "glb" => write(&types.getStandardLowerBound(&s, &t)),
                "norm" => write(&norm(&types, &s)),
                "nonnull" => write(&computeNonNull(scope, &s)),
                "elim" => {
                    let mut nominal = Vec::new();
                    collectNominal(scope, &s, &mut nominal);
                    let mut eliminator = TypeParameterEliminator::new(vec![], nominal, coreTypes.objectClass, coreTypes.functionClass);
                    let greatest = eliminator.eliminateToGreatest(scope, &s);
                    let least = eliminator.eliminateToLeast(scope, &s);
                    let none = HashMap::new();
                    let g = Writer { names: &names, scope, declared: &none, bound: HashMap::new() }.write(&greatest);
                    let l = Writer { names: &names, scope, declared: &none, bound: HashMap::new() }.write(&least);
                    format!("{g}~{l}")
                }
                "pred" => format!(
                    "{}{}{}{}{}",
                    nullabilityChar(scope.nullability(&s)),
                    types.isTop(&s) as u8,
                    types.isBottom(&s) as u8,
                    types.isNull(&s) as u8,
                    types.isObject(&s) as u8
                ),
                "superbounded" => match convertSuperBoundedToRegularBounded(&types, &s, kernel::src::ast::types::Variance::covariant) {
                    Some(t) => write(&t),
                    None => "null".to_string(),
                },
                "issues" => {
                    let a = issuesText(&write, &findTypeArgumentIssues(&types, &s, true, false));
                    let b = issuesText(&write, &findTypeArgumentIssues(&types, &s, false, true));
                    format!("{a}~{b}")
                }
                "variance" => {
                    let mut nominal = Vec::new();
                    collectNominal(scope, &s, &mut nominal);
                    nominal.iter().map(|p| varianceName(computeVariance(&types, *p, &s))).collect::<Vec<_>>().join(",")
                }
                "hasgen" => b(hasGenericFunctionTypeAsTypeArgument(scope, &s)),
                "invissues" => {
                    let DartType::Interface { classReference, typeArguments, .. } = &s else { panic!("invissues") };
                    let parameters = &index.class(*classReference).unwrap().typeParameters;
                    issuesText(&write, &findTypeArgumentIssuesForInvocation(&types, parameters, typeArguments, false))
                }
                "bounds" => write(&instantiateToBounds(&types, &s)),
                "calcbounds" => {
                    let DartType::Extension { extensionTypeDeclarationReference, .. } = &s else { panic!("calcbounds") };
                    let parameters = &index.extensionType(*extensionTypeDeclarationReference).unwrap().typeParameters;
                    calculateBounds(&types, parameters).iter().map(|t| write(t)).collect::<Vec<_>>().join(",")
                }
                _ => panic!("unknown op {op}"),
            }
        }))
        .unwrap_or_else(|_| "throw".to_string());
        std::panic::set_hook(previousHook);
        outcome.questions += 1;
        let entry = outcome.byOp.entry(op.to_string()).or_default();
        entry.0 += 1;
        if answer == expected {
            outcome.identical += 1;
            entry.1 += 1;
        } else if outcome.differences.len() < 20 {
            outcome.differences.push(format!("{op} {params} {sText} {tText}\n    port:     {answer}\n    upstream: {expected}"));
        }
    }
    outcome
}

/// The nominal parameters [ty] names (oracle/type_algebra.dart's
/// `_collectNominal`).
fn collectNominal(scope: &Scope, ty: &DartType, into: &mut Vec<TypeParamId>) {
    let add = |p: TypeParamId, into: &mut Vec<TypeParamId>| {
        if !into.contains(&p) {
            into.push(p);
        }
    };
    match ty {
        DartType::TypeParameter { parameter, .. } if !scope.isStructural(*parameter) => add(*parameter, into),
        DartType::Intersection { left, right } => {
            if let DartType::TypeParameter { parameter, .. } = **left {
                add(parameter, into);
            }
            collectNominal(scope, right, into);
        }
        DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } | DartType::Extension { typeArguments, .. } => {
            typeArguments.iter().for_each(|t| collectNominal(scope, t, into))
        }
        DartType::FutureOr { typeArgument, .. } => collectNominal(scope, typeArgument, into),
        DartType::Record(r) => {
            r.positional.iter().for_each(|t| collectNominal(scope, t, into));
            r.named.iter().for_each(|n| collectNominal(scope, &n.r#type, into));
        }
        DartType::Function(f) => {
            f.typeParameters.iter().for_each(|p| collectNominal(scope, &scope.bound(p.id), into));
            f.positionalParameters.iter().for_each(|t| collectNominal(scope, t, into));
            f.namedParameters.iter().for_each(|n| collectNominal(scope, &n.r#type, into));
            collectNominal(scope, &f.returnType, into);
        }
        _ => {}
    }
}

fn report(what: &str, outcomes: Vec<(String, Outcome)>) {
    let mut total = 0;
    let mut identical = 0;
    let mut byOp: HashMap<String, (usize, usize)> = HashMap::new();
    let mut failures = Vec::new();
    for (name, outcome) in &outcomes {
        total += outcome.questions;
        identical += outcome.identical;
        for (op, (n, ok)) in &outcome.byOp {
            let e = byOp.entry(op.clone()).or_default();
            e.0 += n;
            e.1 += ok;
        }
        if !outcome.differences.is_empty() {
            failures.push(format!("{name}: {} of {} differ\n  {}", outcome.questions - outcome.identical, outcome.questions, outcome.differences.join("\n  ")));
        }
    }
    let mut ops: Vec<_> = byOp.into_iter().collect();
    ops.sort();
    eprintln!("{what}: {identical} of {total} answers identical");
    for (op, (n, ok)) in ops {
        eprintln!("  {op}: {ok} of {n}");
    }
    assert!(failures.is_empty(), "{}", failures.join("\n"));
}

#[test]
fn upstream_test_vectors() {
    let dir = oracle_dir().join("tests");
    if !dir.join("shared_type_tests.types").exists() {
        run_oracle(&["tests".into(), dir.display().to_string()]);
    }
    let mut outcomes = Vec::new();
    for name in ["norm_test", "non_null_test", "shared_type_tests"] {
        let dill = dir.join(format!("{name}.dill"));
        let types = dir.join(format!("{name}.types"));
        outcomes.push((name.to_string(), withDeepStack(move || check(&dill, &types))));
    }
    report("upstream test vectors", outcomes);
}

#[test]
fn corpus_type_pairs() {
    let dir = oracle_dir().join("corpus");
    let files = corpus();
    let missing: Vec<String> =
        files.iter().filter(|f| !dir.join(format!("{}.types", f.file_name().unwrap().to_str().unwrap())).exists()).map(|f| f.display().to_string()).collect();
    if !missing.is_empty() {
        let mut args = vec![
            "corpus".to_string(),
            dir.display().to_string(),
            std::env::var("TYPE_SEED").unwrap_or_else(|_| "1".into()),
            std::env::var("TYPE_PAIRS").unwrap_or_else(|_| "2000".into()),
        ];
        args.extend(missing);
        run_oracle(&args);
    }
    let mut outcomes = Vec::new();
    for file in files {
        let name = file.file_name().unwrap().to_str().unwrap().to_string();
        let types = dir.join(format!("{name}.types"));
        outcomes.push((name, withDeepStack(move || check(&file, &types))));
    }
    report("corpus type pairs", outcomes);
}

/// `Questions.issues` of oracle/type_algebra.dart.
fn issuesText(write: &dyn Fn(&DartType) -> String, issues: &[TypeArgumentIssue]) -> String {
    let items: Vec<String> = issues
        .iter()
        .map(|i| {
            format!(
                "{}:{}|{}|{}|{}",
                i.index,
                write(&i.argument),
                i.enclosingType.as_ref().map(|t| write(t)).unwrap_or_else(|| "-".into()),
                i.invertedType.as_ref().map(|t| write(t)).unwrap_or_else(|| "-".into()),
                i.isGenericTypeAsArgumentIssue as u8
            )
        })
        .collect();
    format!("[{}]", items.join(","))
}

/// `Variance.name`.
fn varianceName(v: u8) -> &'static str {
    match v {
        0 => "unrelated",
        1 => "covariant",
        2 => "contravariant",
        _ => "invariant",
    }
}
