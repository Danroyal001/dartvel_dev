// Port of lib/transformations/type_flow/utils.dart, so far
// `mayHaveSideEffects`, with what it reads of the component gathered first
// (the tree is being changed while it is asked).
use std::collections::{HashMap, HashSet};

use kernel::ast::*;
use kernel::src::printer::VariableFlags;

use super::keys::forEachVariable;

/// What `mayHaveSideEffects` looks up: late variables, and the fields a
/// `StaticGet` may name (by getter reference) whose value is fixed.
#[derive(Default)]
pub struct SideEffectFacts {
    pub lateVariables: HashSet<VarId>,
    /// Fields that are not late and have no initializer, or a basic
    /// literal or constant one.
    pub quietStaticFields: HashSet<CnId>,
}

pub const fieldFlagFinal: u32 = 1 << 0;
pub const fieldFlagConst: u32 = 1 << 1;
pub const fieldFlagStatic: u32 = 1 << 2;
pub const fieldFlagLate: u32 = 1 << 5;

/// `node is BasicLiteral`.
pub fn isBasicLiteral(e: &Expression) -> bool {
    matches!(
        e,
        Expression::StringLiteral { .. }
            | Expression::IntLiteral { .. }
            | Expression::DoubleLiteral { .. }
            | Expression::BoolLiteral { .. }
            | Expression::NullLiteral { .. }
    )
}

/// `node is ConstantExpression` (a `FileUriConstantExpression` is one).
pub fn isConstantExpression(e: &Expression) -> bool {
    matches!(e, Expression::ConstantExpression { .. } | Expression::FileUriConstantExpression { .. })
}

impl SideEffectFacts {
    pub fn of(component: &Component) -> Self {
        let mut facts = SideEffectFacts::default();
        forEachVariable(component, &mut |v| {
            if VariableFlags::of(v).isLate {
                facts.lateVariables.insert(v.id);
            }
        });
        let mut field = |f: &Field| facts.noteField(f);
        for library in &component.libraries {
            for f in &library.fields {
                field(f);
            }
            for c in &library.classes {
                for f in &c.fields {
                    field(f);
                }
            }
        }
        facts
    }

    /// Records [f] as it stands now (call again when its initializer
    /// changes).
    pub fn noteField(&mut self, f: &Field) {
        let quiet = f.flags & fieldFlagLate == 0
            && match &f.initializer {
                None => true,
                Some(i) => isBasicLiteral(i) || isConstantExpression(i),
            };
        if quiet {
            self.quietStaticFields.insert(f.getterReference);
        } else {
            self.quietStaticFields.remove(&f.getterReference);
        }
    }

    /// `mayHaveSideEffects(node)`.
    pub fn mayHaveSideEffects(&self, node: &Expression) -> bool {
        if isBasicLiteral(node) || isConstantExpression(node) || matches!(node, Expression::ThisExpression { .. }) {
            return false;
        }
        if let Expression::VariableGet { variable, .. } = node {
            if !self.lateVariables.contains(variable) {
                return false;
            }
        }
        if let Expression::StaticGet { targetReference, .. } = node {
            if self.quietStaticFields.contains(targetReference) {
                return false;
            }
        }
        true
    }
}

/// A map from the variables declared under a node to fresh ids, for the
/// clones `CloneVisitorNotMembers` makes (new variables for the ones
/// declared inside what it clones).
pub fn freshVariables(e: &mut Expression, nextVar: &mut VarId) {
    use kernel::visitor_mut::{self, NodeMut};
    let mut map: HashMap<VarId, VarId> = HashMap::new();
    visitor_mut::visitDescendants(NodeMut::Expression(e), &mut |n| {
        if let NodeMut::Variable(v) = n {
            map.insert(v.id, *nextVar);
            *nextVar += 1;
        }
    });
    if map.is_empty() {
        return;
    }
    let remap = |id: &mut VarId| {
        if let Some(new) = map.get(id) {
            *id = *new;
        }
    };
    fn scope(s: &mut Option<Scope>, remap: &dyn Fn(&mut VarId)) {
        if let Some(s) = s {
            for c in s.contexts.iter_mut() {
                c.variables.iter_mut().for_each(remap);
            }
        }
    }
    let mut visit = |n: &mut NodeMut<'_>| match n {
        NodeMut::Variable(v) => remap(&mut v.id),
        NodeMut::Expression(e) => match e {
            Expression::VariableGet { variable, .. }
            | Expression::VariableSet { variable, .. }
            | Expression::LocalFunctionInvocation { variable, .. } => remap(variable),
            Expression::BlockExpression { scope: s, .. } => scope(s, &remap),
            _ => {}
        },
        NodeMut::Statement(st) => match st {
            Statement::Block { scope: s, .. }
            | Statement::While { scope: s, .. }
            | Statement::For { scope: s, .. }
            | Statement::ForIn { scope: s, .. } => scope(s, &remap),
            _ => {}
        },
        NodeMut::FunctionNode(f) => scope(&mut f.scope, &remap),
        NodeMut::Catch(c) => scope(&mut c.scope, &remap),
        NodeMut::Pattern(p) => match p {
            Pattern::AssignedVariable { writeVariable, .. } => remap(writeVariable),
            Pattern::Or { orPatternJointVariables, .. } => orPatternJointVariables.iter_mut().for_each(&remap),
            _ => {}
        },
        _ => {}
    };
    let mut root = NodeMut::Expression(e);
    visit(&mut root);
    visitor_mut::visitDescendants(root, &mut visit);
}

/// The offsets `CloneVisitorNotMembers.clone` gives a clone made outside
/// any file (`_activeFileUri == null`): none (`noOffset`), except under a
/// `FileUriExpression` or `FileUriConstantExpression`, whose file makes the
/// offsets below it valid again.
pub fn cloneOffsets(e: &mut Expression) {
    use super::keys::{expressionFileOffsetMut, initializerFileOffsetMut, statementFileOffsetMut};
    use kernel::visitor_mut::{self, NodeMut};
    fn walk(n: NodeMut<'_>, active: bool) {
        let mut active = active;
        let mut n = n;
        match &mut n {
            NodeMut::Expression(e) => {
                if matches!(e, Expression::FileUriExpression { .. } | Expression::FileUriConstantExpression { .. }) {
                    active = true;
                }
                if !active {
                    *expressionFileOffsetMut(e) = noOffset;
                }
            }
            NodeMut::Statement(s) if !active => {
                if let Some(o) = statementFileOffsetMut(s) {
                    *o = noOffset;
                }
                if let Statement::Block { fileEndOffset, .. } = s {
                    *fileEndOffset = noOffset;
                }
            }
            NodeMut::Initializer(i) if !active => *initializerFileOffsetMut(i) = noOffset,
            NodeMut::Variable(v) if !active => {
                v.fileOffset = noOffset;
                v.fileEqualsOffset = noOffset;
            }
            NodeMut::FunctionNode(f) if !active => {
                f.fileOffset = noOffset;
                f.fileEndOffset = noOffset;
            }
            NodeMut::Catch(c) if !active => c.fileOffset = noOffset,
            NodeMut::SwitchCase(c) if !active => c.fileOffset = noOffset,
            _ => {}
        }
        visitor_mut::forEachChild(n, &mut |child| walk(child, active));
    }
    walk(NodeMut::Expression(e), false);
}

/// `UnionFind`: disjoint sets of ints (a negative weight for a root, the
/// parent's index otherwise).
#[derive(Debug, Clone, Default)]
pub struct UnionFind {
    elements: Vec<i64>,
}

impl UnionFind {
    pub fn new(initialSize: usize) -> Self {
        UnionFind { elements: vec![-1; initialSize] }
    }

    /// `add`: a new singleton set.
    pub fn add(&mut self) -> usize {
        self.elements.push(-1);
        self.elements.len() - 1
    }

    /// `find`, with path compression.
    pub fn find(&mut self, id: usize) -> usize {
        if self.elements[id] < 0 {
            return id;
        }
        let root = self.find(self.elements[id] as usize);
        self.elements[id] = root as i64;
        root
    }

    /// `union`.
    pub fn union(&mut self, id1: usize, id2: usize) {
        let id1 = self.find(id1);
        let id2 = self.find(id2);
        if id1 == id2 {
            return;
        }
        let w1 = self.elements[id1];
        let w2 = self.elements[id2];
        if w1 < w2 {
            self.elements[id1] += w2;
            self.elements[id2] = id1 as i64;
        } else {
            self.elements[id2] += w1;
            self.elements[id1] = id2 as i64;
        }
    }

    pub fn size(&self) -> usize {
        self.elements.len()
    }
}
