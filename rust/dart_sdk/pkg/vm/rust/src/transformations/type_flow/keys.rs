// Not a mirrored file: the node keys of analysis_results.rs carried in file
// offsets, and the walks over a whole component the transformer port needs
// (upstream reaches every node through `Component.visitChildren`).
use kernel::ast::*;
use kernel::visitor::{self, Node};
use kernel::visitor_mut::{self, NodeMut};

use super::analysis_results::{NodeKey, nodeKeyBase};

macro_rules! expressionOffset {
    ($e:expr, $($variant:ident),*) => {
        match $e {
            $(Expression::$variant { fileOffset, .. } => fileOffset,)*
        }
    };
}

macro_rules! allExpressions {
    ($m:ident, $e:expr) => {
        $m!(
            $e, Invalid, VariableGet, VariableSet, SuperPropertyGet, SuperPropertySet, InstanceGet, RecordIndexGet,
            RecordNameGet, InstanceSet, InstanceTearOff, DynamicGet, DynamicSet, StaticGet, StaticTearOff,
            ConstructorTearOff, RedirectingFactoryTearOff, TypedefTearOff, StaticSet, InstanceInvocation,
            InstanceGetterInvocation, DynamicInvocation, FunctionInvocation, FunctionTearOff,
            LocalFunctionInvocation, EqualsNull, EqualsCall, SuperMethodInvocation, StaticInvocation,
            ConstructorInvocation, RedirectingFactoryInvocation, Not, NullCheck, LogicalExpression,
            ConditionalExpression, StringConcatenation, ListConcatenation, SetConcatenation, MapConcatenation,
            InstanceCreation, FileUriExpression, IsExpression, AsExpression, StringLiteral, IntLiteral,
            DoubleLiteral, BoolLiteral, NullLiteral, SymbolLiteral, TypeLiteral, ThisExpression, Rethrow, Throw,
            ListLiteral, SetLiteral, MapLiteral, RecordLiteral, AwaitExpression, FunctionExpression, Let,
            BlockExpression, Instantiation, LoadLibrary, CheckLibraryIsLoaded, ConstantExpression,
            FileUriConstantExpression, SwitchExpression, PatternAssignment
        )
    };
}

/// `expression.fileOffset`.
pub fn expressionFileOffset(e: &Expression) -> Offset {
    *allExpressions!(expressionOffset, e)
}

/// `expression.fileOffset = ...`.
pub fn expressionFileOffsetMut(e: &mut Expression) -> &mut Offset {
    allExpressions!(expressionOffset, e)
}

pub fn statementFileOffsetMut(s: &mut Statement) -> Option<&mut Offset> {
    use Statement::*;
    match s {
        Block { fileOffset, .. }
        | Labeled { fileOffset, .. }
        | Break { fileOffset, .. }
        | While { fileOffset, .. }
        | Do { fileOffset, .. }
        | For { fileOffset, .. }
        | ForIn { fileOffset, .. }
        | Switch { fileOffset, .. }
        | ContinueSwitch { fileOffset, .. }
        | If { fileOffset, .. }
        | Return { fileOffset, .. }
        | TryCatch { fileOffset, .. }
        | TryFinally { fileOffset, .. }
        | Yield { fileOffset, .. }
        | VariableStatement { fileOffset, .. }
        | FunctionDeclaration { fileOffset, .. }
        | IfCase { fileOffset, .. }
        | PatternVariableDeclaration { fileOffset, .. }
        | PatternSwitch { fileOffset, .. } => Some(fileOffset),
        Statement::Expression(_) | AssertBlock { .. } | Empty | Assert { .. } => None,
    }
}

pub fn initializerFileOffsetMut(i: &mut Initializer) -> &mut Offset {
    match i {
        Initializer::Invalid { fileOffset, .. }
        | Initializer::Field { fileOffset, .. }
        | Initializer::Super { fileOffset, .. }
        | Initializer::Redirecting { fileOffset, .. }
        | Initializer::Local { fileOffset, .. }
        | Initializer::Assert { fileOffset, .. } => fileOffset,
    }
}

/// The key an offset carries, if it carries one.
pub fn keyOf(offset: Offset) -> Option<NodeKey> {
    (offset >= nodeKeyBase).then(|| (offset - nodeKeyBase) as NodeKey)
}

/// The roots of the tree under a member (the nodes its `visitChildren`
/// reaches first), by mutable reference.
pub fn memberRootsMut<'a>(out: &mut Vec<NodeMut<'a>>, annotations: &'a mut Vec<Expression>) {
    for e in annotations.iter_mut() {
        out.push(NodeMut::Expression(e));
    }
}

fn functionRootMut<'a>(out: &mut Vec<NodeMut<'a>>, f: &'a mut FunctionNode) {
    out.push(NodeMut::FunctionNode(f));
}

fn typeParametersMut<'a>(out: &mut Vec<NodeMut<'a>>, ps: &'a mut [TypeParameter]) {
    for p in ps.iter_mut() {
        out.push(NodeMut::TypeParameter(p));
    }
}

fn procedureRootsMut<'a>(out: &mut Vec<NodeMut<'a>>, p: &'a mut Procedure) {
    memberRootsMut(out, &mut p.annotations);
    functionRootMut(out, &mut p.function);
}

fn fieldRootsMut<'a>(out: &mut Vec<NodeMut<'a>>, f: &'a mut Field) {
    memberRootsMut(out, &mut f.annotations);
    out.push(NodeMut::DartType(&mut f.r#type));
    if let Some(v) = &mut f.thisVariable {
        out.push(NodeMut::Variable(v));
    }
    if let Some(i) = &mut f.initializer {
        out.push(NodeMut::Expression(i));
    }
}

fn constructorRootsMut<'a>(out: &mut Vec<NodeMut<'a>>, c: &'a mut Constructor) {
    memberRootsMut(out, &mut c.annotations);
    for i in c.initializers.iter_mut() {
        out.push(NodeMut::Initializer(i));
    }
    functionRootMut(out, &mut c.function);
}

/// Every root under the libraries of [component] (annotations, type
/// parameters, members' function nodes, initializers and fields).
pub fn componentRootsMut(component: &mut Component) -> Vec<NodeMut<'_>> {
    let mut out = Vec::new();
    for library in component.libraries.iter_mut() {
        for e in library.annotations.iter_mut() {
            out.push(NodeMut::Expression(e));
        }
        for d in library.dependencies.iter_mut() {
            for e in d.annotations.iter_mut() {
                out.push(NodeMut::Expression(e));
            }
        }
        for p in library.parts.iter_mut() {
            for e in p.annotations.iter_mut() {
                out.push(NodeMut::Expression(e));
            }
        }
        for t in library.typedefs.iter_mut() {
            for e in t.annotations.iter_mut() {
                out.push(NodeMut::Expression(e));
            }
            typeParametersMut(&mut out, &mut t.typeParameters);
        }
        for c in library.classes.iter_mut() {
            for e in c.annotations.iter_mut() {
                out.push(NodeMut::Expression(e));
            }
            typeParametersMut(&mut out, &mut c.typeParameters);
            for f in c.fields.iter_mut() {
                fieldRootsMut(&mut out, f);
            }
            for k in c.constructors.iter_mut() {
                constructorRootsMut(&mut out, k);
            }
            for p in c.procedures.iter_mut() {
                procedureRootsMut(&mut out, p);
            }
        }
        for x in library.extensions.iter_mut() {
            for e in x.annotations.iter_mut() {
                out.push(NodeMut::Expression(e));
            }
            typeParametersMut(&mut out, &mut x.typeParameters);
        }
        for x in library.extensionTypeDeclarations.iter_mut() {
            for e in x.annotations.iter_mut() {
                out.push(NodeMut::Expression(e));
            }
            typeParametersMut(&mut out, &mut x.typeParameters);
            for p in x.procedures.iter_mut() {
                procedureRootsMut(&mut out, p);
            }
        }
        for f in library.fields.iter_mut() {
            fieldRootsMut(&mut out, f);
        }
        for p in library.procedures.iter_mut() {
            procedureRootsMut(&mut out, p);
        }
    }
    out
}

/// Calls [f] on every node of the tree under [component]'s libraries.
pub fn forEachNodeMut(component: &mut Component, f: &mut dyn FnMut(&mut NodeMut<'_>)) {
    for mut root in componentRootsMut(component) {
        f(&mut root);
        visitor_mut::visitDescendants(root, f);
    }
}

/// The nodes [forEachNodeMut] reaches, read only.
pub fn forEachNode(component: &Component, f: &mut dyn FnMut(Node<'_>)) {
    fn member<'a>(annotations: &'a [Expression], f: &mut dyn FnMut(Node<'a>)) {
        for e in annotations {
            let n = Node::Expression(e);
            f(n);
            visitor::visitDescendants(n, f);
        }
    }
    fn root<'a>(n: Node<'a>, f: &mut dyn FnMut(Node<'a>)) {
        f(n);
        visitor::visitDescendants(n, f);
    }
    fn function<'a>(p: &'a FunctionNode, f: &mut dyn FnMut(Node<'a>)) {
        root(Node::FunctionNode(p), f);
    }
    fn field<'a>(x: &'a Field, f: &mut dyn FnMut(Node<'a>)) {
        member(&x.annotations, f);
        root(Node::DartType(&x.r#type), f);
        if let Some(v) = &x.thisVariable {
            root(Node::Variable(v), f);
        }
        if let Some(i) = &x.initializer {
            root(Node::Expression(i), f);
        }
    }
    for library in &component.libraries {
        member(&library.annotations, f);
        for c in &library.classes {
            member(&c.annotations, f);
            for p in &c.typeParameters {
                root(Node::TypeParameter(p), f);
            }
            for x in &c.fields {
                field(x, f);
            }
            for k in &c.constructors {
                member(&k.annotations, f);
                for i in &k.initializers {
                    root(Node::Initializer(i), f);
                }
                function(&k.function, f);
            }
            for p in &c.procedures {
                member(&p.annotations, f);
                function(&p.function, f);
            }
        }
        for x in &library.extensionTypeDeclarations {
            for p in &x.procedures {
                member(&p.annotations, f);
                function(&p.function, f);
            }
        }
        for x in &library.fields {
            field(x, f);
        }
        for p in &library.procedures {
            member(&p.annotations, f);
            function(&p.function, f);
        }
    }
}

/// Calls [f] on every variable declared under [component]'s members.
pub fn forEachVariable(component: &Component, f: &mut dyn FnMut(&Variable)) {
    forEachNode(component, &mut |n| {
        if let Node::Variable(v) = n {
            f(v)
        }
    });
}

/// Puts back the offsets keys took ([original] is indexed by key).
/// Returns how many offsets were put back.
pub fn restoreOffsets(component: &mut Component, original: &[Offset]) -> usize {
    let mut count = 0;
    let mut restore = |offset: &mut Offset| {
        if let Some(k) = keyOf(*offset) {
            *offset = original[k as usize];
            count += 1;
        }
    };
    forEachNodeMut(component, &mut |n| match n {
        NodeMut::Expression(e) => restore(expressionFileOffsetMut(e)),
        NodeMut::Statement(s) => {
            if let Some(o) = statementFileOffsetMut(s) {
                restore(o)
            }
        }
        NodeMut::Initializer(i) => restore(initializerFileOffsetMut(i)),
        NodeMut::Variable(v) => restore(&mut v.fileOffset),
        _ => {}
    });
    count
}
