// Port of the traversal of lib/visitor.dart's transformers (`Transformer`,
// `RemovingTransformer`): the children of each node, by mutable reference, in
// the order upstream's `transformChildren` visits them (the same order as
// `visitChildren`, visitor.rs).
use crate::ast::*;

#[derive(Debug)]
pub enum NodeMut<'a> {
    Expression(&'a mut Expression),
    Statement(&'a mut Statement),
    Initializer(&'a mut Initializer),
    /// A `Variable` declaration (parameter, local, catch variable...).
    Variable(&'a mut Variable),
    FunctionNode(&'a mut FunctionNode),
    DartType(&'a mut DartType),
    TypeParameter(&'a mut TypeParameter),
    Pattern(&'a mut Pattern),
    NamedPattern(&'a mut NamedPattern),
    MapPatternEntry(&'a mut MapPatternEntry),
    Catch(&'a mut Catch),
    SwitchCase(&'a mut SwitchCase),
    PatternSwitchCase(&'a mut PatternSwitchCase),
    PatternGuard(&'a mut PatternGuard),
    SwitchExpressionCase(&'a mut SwitchExpressionCase),
}

fn ty<'a>(out: &mut Vec<NodeMut<'a>>, t: &'a mut DartType) {
    out.push(NodeMut::DartType(t));
}

fn expr<'a>(out: &mut Vec<NodeMut<'a>>, e: &'a mut Expression) {
    out.push(NodeMut::Expression(e));
}

fn args<'a>(out: &mut Vec<NodeMut<'a>>, a: &'a mut Arguments) {
    for t in &mut a.types {
        ty(out, t);
    }
    for e in &mut a.positional {
        expr(out, e);
    }
    for n in &mut a.named {
        expr(out, &mut n.value);
    }
}

fn exprs<'a>(out: &mut Vec<NodeMut<'a>>, list: &'a mut [Expression]) {
    for e in list {
        expr(out, e);
    }
}

/// The children of [node], in upstream's `visitChildren` order.
pub fn children(node: NodeMut<'_>) -> Vec<NodeMut<'_>> {
    let mut out = Vec::new();
    childrenInto(node, &mut out);
    out
}

/// [children], appended to [out].
#[allow(unused_mut)]
pub fn childrenInto<'a>(node: NodeMut<'a>, mut out: &mut Vec<NodeMut<'a>>) {
    match node {
        NodeMut::Expression(e) => expressionChildren(e, &mut out),
        NodeMut::Statement(s) => statementChildren(s, &mut out),
        NodeMut::Initializer(i) => match i {
            Initializer::Invalid { .. } => {}
            Initializer::Field { value, .. } => expr(&mut out, value),
            Initializer::Super { arguments, .. } | Initializer::Redirecting { arguments, .. } => {
                args(&mut out, arguments)
            }
            Initializer::Local { variable, .. } => out.push(NodeMut::Variable(variable)),
            Initializer::Assert { statement, .. } => out.push(NodeMut::Statement(statement)),
        },
        NodeMut::Variable(v) => {
            exprs(&mut out, &mut v.annotations);
            ty(&mut out, &mut v.r#type);
            if let Some(i) = &mut v.initializer {
                expr(&mut out, i);
            }
        }
        NodeMut::FunctionNode(f) => {
            for p in &mut f.typeParameters {
                out.push(NodeMut::TypeParameter(p));
            }
            for p in &mut f.positionalParameters {
                out.push(NodeMut::Variable(p));
            }
            for p in &mut f.namedParameters {
                out.push(NodeMut::Variable(p));
            }
            ty(&mut out, &mut f.returnType);
            if let Some(t) = &mut f.emittedValueType {
                ty(&mut out, t);
            }
            if let Some(target) = &mut f.redirectingFactoryTarget {
                if let Some(types) = &mut target.typeArguments {
                    for t in types {
                        ty(&mut out, t);
                    }
                }
            }
            if let Some(b) = &mut f.body {
                out.push(NodeMut::Statement(b));
            }
        }
        NodeMut::DartType(t) => match t {
            DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } => {
                for a in typeArguments {
                    ty(&mut out, a);
                }
            }
            DartType::Function(f) => {
                for p in &mut f.typeParameters {
                    out.push(NodeMut::TypeParameter(p));
                }
                for p in &mut f.positionalParameters {
                    ty(&mut out, p);
                }
                for n in &mut f.namedParameters {
                    ty(&mut out, &mut n.r#type);
                }
                ty(&mut out, &mut f.returnType);
            }
            DartType::Record(r) => {
                for p in &mut r.positional {
                    ty(&mut out, p);
                }
                for n in &mut r.named {
                    ty(&mut out, &mut n.r#type);
                }
            }
            DartType::Intersection { left, right } => {
                ty(&mut out, left);
                ty(&mut out, right);
            }
            DartType::Extension { typeArguments, .. } => {
                for a in typeArguments {
                    ty(&mut out, a);
                }
            }
            DartType::FutureOr { typeArgument, .. } => ty(&mut out, typeArgument),
            _ => {}
        },
        NodeMut::TypeParameter(p) => {
            exprs(&mut out, &mut p.annotations);
            ty(&mut out, &mut p.bound);
            ty(&mut out, &mut p.defaultType);
        }
        NodeMut::Pattern(p) => patternChildren(p, &mut out),
        NodeMut::NamedPattern(n) => out.push(NodeMut::Pattern(&mut n.pattern)),
        NodeMut::MapPatternEntry(e) => {
            if let MapPatternEntry::Entry { key, value, .. } = e {
                expr(&mut out, key);
                out.push(NodeMut::Pattern(value));
            }
        }
        NodeMut::Catch(c) => {
            ty(&mut out, &mut c.guard);
            if let Some(v) = &mut c.exception {
                out.push(NodeMut::Variable(v));
            }
            if let Some(v) = &mut c.stackTrace {
                out.push(NodeMut::Variable(v));
            }
            out.push(NodeMut::Statement(&mut c.body));
        }
        NodeMut::SwitchCase(c) => {
            exprs(&mut out, &mut c.expressions);
            out.push(NodeMut::Statement(&mut c.body));
        }
        NodeMut::PatternSwitchCase(c) => {
            for g in &mut c.patternGuards {
                out.push(NodeMut::PatternGuard(g));
            }
            out.push(NodeMut::Statement(&mut c.body));
        }
        NodeMut::PatternGuard(g) => {
            out.push(NodeMut::Pattern(&mut g.pattern));
            if let Some(e) = &mut g.guard {
                expr(&mut out, e);
            }
        }
        NodeMut::SwitchExpressionCase(c) => {
            out.push(NodeMut::PatternGuard(&mut c.patternGuard));
            expr(&mut out, &mut c.expression);
        }
    }
}

fn expressionChildren<'a>(e: &'a mut Expression, out: &mut Vec<NodeMut<'a>>) {
    use Expression::*;
    match e {
        Invalid { expression, .. } => {
            if let Some(x) = expression {
                expr(out, x);
            }
        }
        VariableGet { promotedType, .. } => {
            if let Some(t) = promotedType {
                ty(out, t);
            }
        }
        VariableSet { value, .. } => expr(out, value),
        SuperPropertyGet { receiver, .. } => expr(out, receiver),
        SuperPropertySet { receiver, value, .. } => {
            expr(out, receiver);
            expr(out, value);
        }
        InstanceGet { receiver, resultType, .. } | InstanceTearOff { receiver, resultType, .. } => {
            expr(out, receiver);
            ty(out, resultType);
        }
        RecordIndexGet { receiver, receiverType, .. } | RecordNameGet { receiver, receiverType, .. } => {
            expr(out, receiver);
            ty(out, receiverType);
        }
        InstanceSet { receiver, value, .. } | DynamicSet { receiver, value, .. } => {
            expr(out, receiver);
            expr(out, value);
        }
        DynamicGet { receiver, .. } | FunctionTearOff { receiver, .. } => expr(out, receiver),
        StaticGet { .. }
        | StaticTearOff { .. }
        | ConstructorTearOff { .. }
        | RedirectingFactoryTearOff { .. }
        | StringLiteral { .. }
        | IntLiteral { .. }
        | DoubleLiteral { .. }
        | BoolLiteral { .. }
        | NullLiteral { .. }
        | SymbolLiteral { .. }
        | ThisExpression { .. }
        | Rethrow { .. }
        | LoadLibrary { .. }
        | CheckLibraryIsLoaded { .. } => {}
        TypedefTearOff { structuralParameters, expression, typeArguments, .. } => {
            for p in structuralParameters {
                out.push(NodeMut::TypeParameter(p));
            }
            expr(out, expression);
            for t in typeArguments {
                ty(out, t);
            }
        }
        StaticSet { value, .. } => expr(out, value),
        InstanceInvocation { receiver, arguments, functionType, .. } => {
            expr(out, receiver);
            args(out, arguments);
            ty(out, functionType);
        }
        InstanceGetterInvocation { receiver, arguments, functionType, .. } => {
            expr(out, receiver);
            args(out, arguments);
            ty(out, functionType);
        }
        DynamicInvocation { receiver, arguments, .. } => {
            expr(out, receiver);
            args(out, arguments);
        }
        FunctionInvocation { receiver, arguments, functionType, .. } => {
            expr(out, receiver);
            args(out, arguments);
            ty(out, functionType);
        }
        LocalFunctionInvocation { arguments, functionType, .. } => {
            args(out, arguments);
            ty(out, functionType);
        }
        EqualsNull { expression, .. } => expr(out, expression),
        EqualsCall { left, right, functionType, .. } => {
            expr(out, left);
            expr(out, right);
            ty(out, functionType);
        }
        SuperMethodInvocation { receiver, arguments, .. } => {
            expr(out, receiver);
            args(out, arguments);
        }
        StaticInvocation { arguments, .. } | ConstructorInvocation { arguments, .. } => args(out, arguments),
        RedirectingFactoryInvocation { expression, .. } => expr(out, expression),
        Not { operand, .. } | NullCheck { operand, .. } => expr(out, operand),
        LogicalExpression { left, right, .. } => {
            expr(out, left);
            expr(out, right);
        }
        ConditionalExpression { condition, then, otherwise, staticType, .. } => {
            expr(out, condition);
            expr(out, then);
            expr(out, otherwise);
            if let Some(t) = staticType {
                ty(out, t);
            }
        }
        StringConcatenation { expressions, .. } => exprs(out, expressions),
        ListConcatenation { typeArgument, lists, .. } => {
            ty(out, typeArgument);
            exprs(out, lists);
        }
        SetConcatenation { typeArgument, sets, .. } => {
            ty(out, typeArgument);
            exprs(out, sets);
        }
        MapConcatenation { keyType, valueType, maps, .. } => {
            ty(out, keyType);
            ty(out, valueType);
            exprs(out, maps);
        }
        InstanceCreation { typeArguments, fieldValues, asserts, unusedArguments, .. } => {
            for t in typeArguments {
                ty(out, t);
            }
            for (_, v) in fieldValues {
                expr(out, v);
            }
            for s in asserts {
                out.push(NodeMut::Statement(s));
            }
            exprs(out, unusedArguments);
        }
        FileUriExpression { expression, .. } => expr(out, expression),
        IsExpression { operand, r#type, .. } | AsExpression { operand, r#type, .. } => {
            expr(out, operand);
            ty(out, r#type);
        }
        TypeLiteral { r#type, .. } => ty(out, r#type),
        Throw { expression, .. } => expr(out, expression),
        ListLiteral { typeArgument, expressions, .. } | SetLiteral { typeArgument, expressions, .. } => {
            ty(out, typeArgument);
            exprs(out, expressions);
        }
        MapLiteral { keyType, valueType, entries, .. } => {
            ty(out, keyType);
            ty(out, valueType);
            for entry in entries {
                expr(out, &mut entry.key);
                expr(out, &mut entry.value);
            }
        }
        RecordLiteral { positional, named, recordType, .. } => {
            exprs(out, positional);
            for n in named {
                expr(out, &mut n.value);
            }
            ty(out, recordType);
        }
        AwaitExpression { operand, runtimeCheckType, .. } => {
            expr(out, operand);
            if let Some(t) = runtimeCheckType {
                ty(out, t);
            }
        }
        FunctionExpression { function, .. } => out.push(NodeMut::FunctionNode(function)),
        Let { variable, body, .. } => {
            out.push(NodeMut::Variable(variable));
            expr(out, body);
        }
        BlockExpression { body, value, .. } => {
            for s in body {
                out.push(NodeMut::Statement(s));
            }
            expr(out, value);
        }
        Instantiation { expression, typeArguments, .. } => {
            expr(out, expression);
            for t in typeArguments {
                ty(out, t);
            }
        }
        ConstantExpression { r#type, .. } | FileUriConstantExpression { r#type, .. } => ty(out, r#type),
        SwitchExpression { expression, cases, .. } => {
            expr(out, expression);
            for c in cases {
                out.push(NodeMut::SwitchExpressionCase(c));
            }
        }
        PatternAssignment { pattern, expression, .. } => {
            out.push(NodeMut::Pattern(pattern));
            expr(out, expression);
        }
    }
}

fn statementChildren<'a>(s: &'a mut Statement, out: &mut Vec<NodeMut<'a>>) {
    use Statement::*;
    match s {
        Expression(e) => expr(out, e),
        Block { statements, .. } | AssertBlock { statements } => {
            for s in statements {
                out.push(NodeMut::Statement(s));
            }
        }
        Empty | Break { .. } | ContinueSwitch { .. } => {}
        Assert { condition, message, .. } => {
            expr(out, condition);
            if let Some(m) = message {
                expr(out, m);
            }
        }
        Labeled { body, .. } => out.push(NodeMut::Statement(body)),
        While { condition, body, .. } => {
            expr(out, condition);
            out.push(NodeMut::Statement(body));
        }
        Do { body, condition, .. } => {
            out.push(NodeMut::Statement(body));
            expr(out, condition);
        }
        For { variables, condition, updates, body, .. } => {
            for v in variables {
                out.push(NodeMut::Variable(&mut v.variable));
            }
            if let Some(c) = condition {
                expr(out, c);
            }
            exprs(out, updates);
            out.push(NodeMut::Statement(body));
        }
        ForIn { variable, iterable, body, .. } => {
            out.push(NodeMut::Variable(variable));
            expr(out, iterable);
            out.push(NodeMut::Statement(body));
        }
        Switch { expression, cases, .. } => {
            expr(out, expression);
            for c in cases {
                out.push(NodeMut::SwitchCase(c));
            }
        }
        If { condition, then, otherwise, .. } => {
            expr(out, condition);
            out.push(NodeMut::Statement(then));
            if let Some(o) = otherwise {
                out.push(NodeMut::Statement(o));
            }
        }
        Return { expression, .. } => {
            if let Some(e) = expression {
                expr(out, e);
            }
        }
        TryCatch { body, catches, .. } => {
            out.push(NodeMut::Statement(body));
            for c in catches {
                out.push(NodeMut::Catch(c));
            }
        }
        TryFinally { body, finalizer, .. } => {
            out.push(NodeMut::Statement(body));
            out.push(NodeMut::Statement(finalizer));
        }
        Yield { expression, .. } => expr(out, expression),
        VariableStatement { declaration, .. } => out.push(NodeMut::Variable(&mut declaration.variable)),
        FunctionDeclaration { variable, function, .. } => {
            out.push(NodeMut::Variable(variable));
            out.push(NodeMut::FunctionNode(function));
        }
        IfCase { expression, patternGuard, then, otherwise, .. } => {
            expr(out, expression);
            out.push(NodeMut::PatternGuard(patternGuard));
            out.push(NodeMut::Statement(then));
            if let Some(o) = otherwise {
                out.push(NodeMut::Statement(o));
            }
        }
        PatternVariableDeclaration { pattern, initializer, .. } => {
            out.push(NodeMut::Pattern(pattern));
            expr(out, initializer);
        }
        PatternSwitch { expression, cases, .. } => {
            expr(out, expression);
            for c in cases {
                out.push(NodeMut::PatternSwitchCase(c));
            }
        }
    }
}

fn patternChildren<'a>(p: &'a mut Pattern, out: &mut Vec<NodeMut<'a>>) {
    use Pattern::*;
    match p {
        And { left, right, .. } | Or { left, right, .. } => {
            out.push(NodeMut::Pattern(left));
            out.push(NodeMut::Pattern(right));
        }
        AssignedVariable { .. } | Wildcard { .. } => {}
        Cast { pattern, r#type, .. } => {
            out.push(NodeMut::Pattern(pattern));
            ty(out, r#type);
        }
        Constant { expression, .. } => expr(out, expression),
        Invalid { invalidExpression, declaredVariables, .. } => {
            expr(out, invalidExpression);
            for v in declaredVariables {
                out.push(NodeMut::Variable(v));
            }
        }
        List { typeArgument, patterns, .. } => {
            if let Some(t) = typeArgument {
                ty(out, t);
            }
            for p in patterns {
                out.push(NodeMut::Pattern(p));
            }
        }
        Map { keyType, valueType, entries, .. } => {
            if let Some(t) = keyType {
                ty(out, t);
            }
            if let Some(t) = valueType {
                ty(out, t);
            }
            for e in entries {
                out.push(NodeMut::MapPatternEntry(e));
            }
        }
        Named(n) => out.push(NodeMut::Pattern(&mut n.pattern)),
        NullAssert { pattern, .. } | NullCheck { pattern, .. } => out.push(NodeMut::Pattern(pattern)),
        Object { requiredType, fields, .. } => {
            ty(out, requiredType);
            for f in fields {
                out.push(NodeMut::NamedPattern(f));
            }
        }
        Record { patterns, .. } => {
            for p in patterns {
                out.push(NodeMut::Pattern(p));
            }
        }
        Relational { expression, .. } => expr(out, expression),
        Rest { subPattern, .. } => {
            if let Some(p) = subPattern {
                out.push(NodeMut::Pattern(p));
            }
        }
        Variable { r#type, variable, .. } => {
            if let Some(t) = r#type {
                ty(out, t);
            }
            out.push(NodeMut::Variable(variable));
        }
    }
}

/// Calls [f] on every child of [node], in order.
pub fn forEachChild<'a>(node: NodeMut<'a>, f: &mut dyn FnMut(NodeMut<'a>)) {
    for child in children(node) {
        f(child);
    }
}

/// Calls [f] on every descendant of [node], each before its own children.
pub fn visitDescendants(node: NodeMut<'_>, f: &mut dyn FnMut(&mut NodeMut<'_>)) {
    // Depth first with one stack of pending nodes (children pushed in
    // reverse so they pop in order), instead of a list per node.
    let mut pending = Vec::with_capacity(64);
    let mut scratch = Vec::with_capacity(16);
    childrenInto(node, &mut scratch);
    pending.extend(scratch.drain(..).rev());
    while let Some(mut child) = pending.pop() {
        f(&mut child);
        childrenInto(child, &mut scratch);
        pending.extend(scratch.drain(..).rev());
    }
}

impl<'a> NodeMut<'a> {
    /// The same node, borrowed for a shorter time.
    pub fn reborrow(&mut self) -> NodeMut<'_> {
        match self {
            NodeMut::Expression(x) => NodeMut::Expression(x),
            NodeMut::Statement(x) => NodeMut::Statement(x),
            NodeMut::Initializer(x) => NodeMut::Initializer(x),
            NodeMut::Variable(x) => NodeMut::Variable(x),
            NodeMut::FunctionNode(x) => NodeMut::FunctionNode(x),
            NodeMut::DartType(x) => NodeMut::DartType(x),
            NodeMut::TypeParameter(x) => NodeMut::TypeParameter(x),
            NodeMut::Pattern(x) => NodeMut::Pattern(x),
            NodeMut::NamedPattern(x) => NodeMut::NamedPattern(x),
            NodeMut::MapPatternEntry(x) => NodeMut::MapPatternEntry(x),
            NodeMut::Catch(x) => NodeMut::Catch(x),
            NodeMut::SwitchCase(x) => NodeMut::SwitchCase(x),
            NodeMut::PatternSwitchCase(x) => NodeMut::PatternSwitchCase(x),
            NodeMut::PatternGuard(x) => NodeMut::PatternGuard(x),
            NodeMut::SwitchExpressionCase(x) => NodeMut::SwitchExpressionCase(x),
        }
    }
}

/// Calls [f] on every descendant of [node], each after its own children
/// (a `RecursiveVisitor` that acts once it has visited a node's children).
pub fn visitDescendantsPostOrder(node: NodeMut<'_>, f: &mut dyn FnMut(&mut NodeMut<'_>)) {
    for mut child in children(node) {
        visitDescendantsPostOrder(child.reborrow(), f);
        f(&mut child);
    }
}
