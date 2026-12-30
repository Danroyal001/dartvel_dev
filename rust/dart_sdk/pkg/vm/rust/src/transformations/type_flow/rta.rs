// Port of lib/transformations/type_flow/rta.dart: rapid type analysis, which
// gives the type-flow analysis the classes a program allocates.
//
// Upstream's sets and maps keep insertion order, and the order of the
// classes RTA returns (the order `_ClassHierarchyCache.classes` first saw
// them) is the order the analysis is given them, so every set here is an
// insertion-ordered set and the work list is popped from the end, as
// upstream's is. Members are named by their canonical reference (a field
// by its field reference, whatever reference the use names).
//
// The protobuf handler is not ported: gen_kernel runs RTA without it
// (`--protobuf-tree-shaker-v2` off). An entry point the pragmas declare
// wrongly, a typedef tear-off constant or an unevaluated constant is an
// `Err` (upstream throws), and the stage declines.
use kernel::fx::{HashMap, HashSet};
use std::hash::Hash;

use kernel::ast::*;
use kernel::core_types::CoreTypes;
use kernel::reference_index::{MemberNode, NodeIndex};
use kernel::visitor::{Node, children};

use super::calls::CallKind;
use super::native_code::{EntryPointEvent, NativeCodeOracle, RawCall, memberIsAbstract, visitEntryPoints};

const procFlagStatic: u32 = 1 << 0;
const fieldFlagStatic: u32 = 1 << 2;

/// An insertion-ordered set (Dart's default `Set`).
#[derive(Clone)]
struct OrderedSet<T: Eq + Hash + Clone> {
    items: Vec<T>,
    seen: HashSet<T>,
}

impl<T: Eq + Hash + Clone> Default for OrderedSet<T> {
    fn default() -> Self {
        OrderedSet { items: Vec::new(), seen: HashSet::default() }
    }
}

impl<T: Eq + Hash + Clone> OrderedSet<T> {
    fn add(&mut self, item: T) -> bool {
        if self.seen.insert(item.clone()) {
            self.items.push(item);
            true
        } else {
            false
        }
    }
    fn addAll(&mut self, other: &OrderedSet<T>) {
        for i in &other.items {
            self.add(i.clone());
        }
    }
    fn contains(&self, item: &T) -> bool {
        self.seen.contains(item)
    }
}

/// `Selector` (rta.dart's own: a name and whether it is a setter).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
struct Selector {
    name: Name,
    setter: bool,
}

/// `ClassInfo`.
struct ClassInfo {
    classNode: CnId,
    superclass: Option<usize>,
    subclasses: OrderedSet<usize>,
    subtypes: OrderedSet<usize>,
    /// `TFClass.supertypes`: the supertypes, the class itself last.
    supertypes: OrderedSet<usize>,
    calledDynamicSelectors: OrderedSet<Selector>,
    calledVirtualSelectors: OrderedSet<Selector>,
    isAllocated: bool,
    dispatchTargetsSetters: Option<HashMap<Name, CnId>>,
    dispatchTargetsNonSetters: Option<HashMap<Name, CnId>>,
}

/// `RapidTypeAnalysis`.
pub struct RapidTypeAnalysis<'a> {
    index: &'a NodeIndex<'a>,
    objectClass: CnId,
    infos: Vec<ClassInfo>,
    /// `_ClassHierarchyCache.classes`, in insertion order.
    classes: HashMap<CnId, usize>,
    classOrder: Vec<CnId>,
    visited: HashSet<CnId>,
    workList: Vec<CnId>,
    visitedConstants: HashSet<ConstId>,
}

impl<'a> RapidTypeAnalysis<'a> {
    /// `RapidTypeAnalysis(...)`: `main`, the entry points the pragmas
    /// declare, then `run`.
    pub fn new(index: &'a NodeIndex<'a>, coreTypes: &CoreTypes) -> Result<Self, String> {
        let mut rta = RapidTypeAnalysis {
            index,
            objectClass: coreTypes.objectClass,
            infos: Vec::new(),
            classes: HashMap::default(),
            classOrder: Vec::new(),
            visited: HashSet::default(),
            workList: Vec::new(),
            visitedConstants: HashSet::default(),
        };
        if let Some(main) = index.component.mainMethod {
            rta.addMember(main);
        }
        let mut oracle = NativeCodeOracle::new(index);
        for event in visitEntryPoints(index, &mut oracle)? {
            rta.entryPoint(event);
        }
        rta.run()?;
        Ok(rta)
    }

    /// `_EntryPointsListenerImpl`.
    fn entryPoint(&mut self, event: EntryPointEvent) {
        match event {
            EntryPointEvent::AddRawCall(RawCall::Direct { member, callKind }) => {
                if callKind != CallKind::SetFieldInConstructor {
                    self.addMember(member);
                }
            }
            EntryPointEvent::AddRawCall(RawCall::Interface { member, callKind }) => {
                let cls = self.index.enclosingClass(member).expect("interface selector of a class member");
                let name = self.index.member(member).expect("member").name();
                // `InterfaceSelector` (never a `VirtualSelector` here).
                self.addCall(Some(cls), Some(member), name, false, callKind == CallKind::PropertySet);
            }
            EntryPointEvent::AddAllocatedClass(c) => {
                self.addAllocatedClass(c);
            }
            EntryPointEvent::AddDynamicallyExtendableClass(_) | EntryPointEvent::RecordMemberCalledDynamically { .. } => {}
        }
    }

    /// The classes found allocated, in the order upstream's `run` returns
    /// them.
    pub fn allocatedClasses(&self) -> Vec<CnId> {
        self.classOrder.iter().copied().filter(|c| self.infos[self.classes[c]].isAllocated).collect()
    }

    pub fn isAllocatedClass(&self, c: CnId) -> bool {
        self.classes.get(&c).is_some_and(|&i| self.infos[i].isAllocated)
    }

    fn canonical(&self, member: CnId) -> CnId {
        self.index.member(member).map(|m| m.reference()).unwrap_or(member)
    }

    /// `addMember`.
    fn addMember(&mut self, member: CnId) {
        let m = self.canonical(member);
        if self.visited.insert(m) {
            self.workList.push(m);
        }
    }

    // ---- `_ClassHierarchyCache` -------------------------------------------

    /// `getClassInfo`.
    fn getClassInfo(&mut self, c: CnId) -> usize {
        if let Some(&i) = self.classes.get(&c) {
            return i;
        }
        let class = self.index.class(c).expect("class");
        let mut supertypes = OrderedSet::default();
        let mut dynSel = OrderedSet::default();
        let supers: Vec<CnId> =
            class.supertype.iter().chain(class.mixedInType.iter()).chain(class.implementedTypes.iter()).map(|s| s.className).collect();
        for sup in supers {
            let si = self.getClassInfo(sup);
            supertypes.addAll(&self.infos[si].supertypes);
            dynSel.addAll(&self.infos[si].calledDynamicSelectors);
        }
        let mut superclass = None;
        let mut virtSel = OrderedSet::default();
        if let Some(s) = &class.supertype {
            let si = self.getClassInfo(s.className);
            superclass = Some(si);
            virtSel.addAll(&self.infos[si].calledVirtualSelectors);
        }
        let me = self.infos.len();
        supertypes.add(me);
        self.infos.push(ClassInfo {
            classNode: c,
            superclass,
            subclasses: OrderedSet::default(),
            subtypes: OrderedSet::default(),
            supertypes: supertypes.clone(),
            calledDynamicSelectors: dynSel,
            calledVirtualSelectors: virtSel,
            isAllocated: false,
            dispatchTargetsSetters: None,
            dispatchTargetsNonSetters: None,
        });
        for sup in supertypes.items {
            self.infos[sup].subtypes.add(me);
        }
        let mut sup = Some(me);
        while let Some(s) = sup {
            self.infos[s].subclasses.add(me);
            sup = self.infos[s].superclass;
        }
        self.classes.insert(c, me);
        self.classOrder.push(c);
        me
    }

    /// `_initDispatchTargets`.
    fn dispatchTargets(&mut self, info: usize, setters: bool) -> &HashMap<Name, CnId> {
        let cached = if setters { self.infos[info].dispatchTargetsSetters.is_some() } else { self.infos[info].dispatchTargetsNonSetters.is_some() };
        if !cached {
            let mut targets = match self.infos[info].superclass {
                Some(s) => self.dispatchTargets(s, setters).clone(),
                None => HashMap::default(),
            };
            let class = self.index.class(self.infos[info].classNode).expect("class");
            for f in &class.fields {
                if f.flags & fieldFlagStatic == 0 && (!setters || f.setterReference.is_some()) {
                    targets.insert(f.name, f.fieldReference);
                }
            }
            for p in &class.procedures {
                if p.flags & procFlagStatic == 0 && !memberIsAbstract(MemberNode::Procedure(p)) && (p.kind == ProcedureKind::Setter) == setters {
                    targets.insert(p.name, p.reference);
                }
            }
            if setters {
                self.infos[info].dispatchTargetsSetters = Some(targets);
            } else {
                self.infos[info].dispatchTargetsNonSetters = Some(targets);
            }
        }
        if setters { self.infos[info].dispatchTargetsSetters.as_ref().unwrap() } else { self.infos[info].dispatchTargetsNonSetters.as_ref().unwrap() }
    }

    /// `getDispatchTarget`.
    fn getDispatchTarget(&mut self, info: usize, selector: Selector) -> Option<CnId> {
        self.dispatchTargets(info, selector.setter).get(&selector.name).copied()
    }

    /// `addAllocatedClass`.
    fn addAllocatedClass(&mut self, cl: CnId) {
        let info = self.getClassInfo(cl);
        if !self.infos[info].isAllocated {
            self.infos[info].isAllocated = true;
            for sel in self.infos[info].calledDynamicSelectors.items.clone() {
                if let Some(m) = self.getDispatchTarget(info, sel) {
                    self.addMember(m);
                }
            }
            for sel in self.infos[info].calledVirtualSelectors.items.clone() {
                if let Some(m) = self.getDispatchTarget(info, sel) {
                    self.addMember(m);
                }
            }
        }
    }

    /// `addDynamicCall`.
    fn addDynamicCall(&mut self, selector: Selector, cl: CnId) {
        let info = self.getClassInfo(cl);
        if !self.infos[info].calledDynamicSelectors.contains(&selector) {
            for sub in self.infos[info].subtypes.items.clone() {
                if self.infos[sub].calledDynamicSelectors.add(selector) && self.infos[sub].isAllocated {
                    if let Some(m) = self.getDispatchTarget(sub, selector) {
                        self.addMember(m);
                    }
                }
            }
        }
    }

    /// `addVirtualCall`.
    fn addVirtualCall(&mut self, selector: Selector, cl: CnId) {
        let info = self.getClassInfo(cl);
        if !self.infos[info].calledVirtualSelectors.contains(&selector) {
            for sub in self.infos[info].subclasses.items.clone() {
                if self.infos[sub].calledVirtualSelectors.add(selector) && self.infos[sub].isAllocated {
                    if let Some(m) = self.getDispatchTarget(sub, selector) {
                        self.addMember(m);
                    }
                }
            }
        }
    }

    /// `addCall`.
    fn addCall(&mut self, currentClass: Option<CnId>, interfaceTarget: Option<CnId>, name: Name, isVirtual: bool, isSetter: bool) {
        let cl = if isVirtual {
            currentClass.expect("virtual call outside a class")
        } else {
            match interfaceTarget {
                Some(t) => self.index.enclosingClass(t).expect("interface target of a class"),
                None => self.objectClass,
            }
        };
        let selector = Selector { name, setter: isSetter };
        if isVirtual {
            self.addVirtualCall(selector, cl);
        } else {
            self.addDynamicCall(selector, cl);
        }
    }

    /// `run`.
    fn run(&mut self) -> Result<(), String> {
        while let Some(member) = self.workList.pop() {
            self.visitMember(member)?;
        }
        Ok(())
    }

    // ---- `_MemberVisitor` -------------------------------------------------

    /// `defaultMember`.
    fn visitMember(&mut self, member: CnId) -> Result<(), String> {
        let index = self.index;
        let node = index.member(member).expect("member");
        let mut v = MemberVisit { currentClass: index.enclosingClass(member), superclassInfo: None };
        for a in node.annotations() {
            self.visitNode(&mut v, Node::Expression(a))?;
        }
        match node {
            MemberNode::Field(f) => {
                if let Some(i) = &f.initializer {
                    self.visitNode(&mut v, Node::Expression(i))?;
                }
            }
            MemberNode::Procedure(p) => self.visitNode(&mut v, Node::FunctionNode(&p.function))?,
            MemberNode::Constructor(c) => {
                for i in &c.initializers {
                    self.visitNode(&mut v, Node::Initializer(i))?;
                }
                self.visitNode(&mut v, Node::FunctionNode(&c.function))?;
                // Make sure instance field initializers are visited.
                let cls = index.class(v.currentClass.expect("constructor of a class")).unwrap();
                for f in &cls.fields {
                    if f.flags & fieldFlagStatic == 0 {
                        if let Some(i) = &f.initializer {
                            self.visitNode(&mut v, Node::Expression(i))?;
                        }
                    }
                }
            }
        }
        Ok(())
    }

    /// `superclassInfo` (made on first use, which is when upstream's lazy
    /// getter adds it to the cache).
    fn superclassInfo(&mut self, v: &mut MemberVisit) -> usize {
        if let Some(i) = v.superclassInfo {
            return i;
        }
        let cls = self.index.class(v.currentClass.expect("super call outside a class")).unwrap();
        let i = self.getClassInfo(cls.supertype.as_ref().expect("superclass").className);
        v.superclassInfo = Some(i);
        i
    }

    fn superTarget(&mut self, v: &mut MemberVisit, name: Name, setter: bool) {
        let info = self.superclassInfo(v);
        if let Some(t) = self.getDispatchTarget(info, Selector { name, setter }) {
            self.addMember(t);
        }
    }

    fn visitNode(&mut self, v: &mut MemberVisit, node: Node<'a>) -> Result<(), String> {
        let isThis = |e: &Expression| matches!(e, Expression::ThisExpression { .. });
        match node {
            Node::Expression(e) => match e {
                Expression::ConstructorInvocation { targetReference, .. } => {
                    let cls = self.index.enclosingClass(*targetReference).expect("constructor class");
                    self.addAllocatedClass(cls);
                    self.addMember(*targetReference);
                }
                Expression::InstanceInvocation { receiver, name, interfaceTarget, .. } => {
                    self.addCall(v.currentClass, Some(interfaceTarget.target), *name, isThis(receiver), false)
                }
                Expression::DynamicInvocation { name, .. } | Expression::DynamicGet { name, .. } => {
                    self.addCall(None, None, *name, false, false)
                }
                Expression::EqualsCall { left, interfaceTarget, .. } => {
                    let name = self.index.member(interfaceTarget.target).expect("== target").name();
                    self.addCall(v.currentClass, Some(interfaceTarget.target), name, isThis(left), false)
                }
                Expression::InstanceGet { receiver, name, interfaceTarget, .. }
                | Expression::InstanceTearOff { receiver, name, interfaceTarget, .. } => {
                    self.addCall(v.currentClass, Some(interfaceTarget.target), *name, isThis(receiver), false)
                }
                Expression::InstanceSet { receiver, name, interfaceTarget, .. } => {
                    self.addCall(v.currentClass, Some(interfaceTarget.target), *name, isThis(receiver), true)
                }
                Expression::DynamicSet { name, .. } => self.addCall(None, None, *name, false, true),
                Expression::SuperMethodInvocation { name, .. } | Expression::SuperPropertyGet { name, .. } => {
                    self.superTarget(v, *name, false)
                }
                Expression::SuperPropertySet { name, .. } => self.superTarget(v, *name, true),
                Expression::StaticGet { targetReference, .. }
                | Expression::StaticInvocation { targetReference, .. }
                | Expression::StaticSet { targetReference, .. } => self.addMember(*targetReference),
                Expression::ConstantExpression { constant, .. } | Expression::FileUriConstantExpression { constant, .. } => {
                    // `visitConstantExpression` does not visit the children.
                    return self.visitConstant(*constant);
                }
                _ => {}
            },
            Node::Initializer(i) => match i {
                Initializer::Redirecting { targetReference, .. } => self.addMember(*targetReference),
                Initializer::Super { targetReference, .. } => {
                    // Re-resolve target due to partial mixin resolution.
                    let name = self.index.member(*targetReference).expect("super constructor").name();
                    let cls = self.index.class(v.currentClass.expect("super initializer outside a class")).unwrap();
                    let sup = self.index.class(cls.supertype.as_ref().expect("superclass").className).unwrap();
                    if let Some(r) = sup.constructors.iter().find(|c| c.name == name) {
                        self.addMember(r.reference);
                    }
                }
                _ => {}
            },
            _ => {}
        }
        for c in children(node) {
            self.visitNode(v, c)?;
        }
        Ok(())
    }

    // ---- `_ConstantVisitor` -----------------------------------------------

    fn visitConstant(&mut self, constant: ConstId) -> Result<(), String> {
        if !self.visitedConstants.insert(constant) {
            return Ok(());
        }
        let index = self.index;
        match &index.component.constants[constant as usize] {
            Constant::List { entries, .. } | Constant::Set { entries, .. } => {
                for e in entries {
                    self.visitConstant(*e)?;
                }
            }
            Constant::Map { entries, .. } => {
                for (k, val) in entries {
                    self.visitConstant(*k)?;
                    self.visitConstant(*val)?;
                }
            }
            Constant::Record { positional, named, .. } => {
                for val in positional {
                    self.visitConstant(*val)?;
                }
                for (_, val) in named {
                    self.visitConstant(*val)?;
                }
            }
            Constant::Instance { classReference, fieldValues, .. } => {
                self.addAllocatedClass(*classReference);
                for (_, val) in fieldValues {
                    self.visitConstant(*val)?;
                }
            }
            Constant::StaticTearOff { targetReference }
            | Constant::ConstructorTearOff { targetReference }
            | Constant::RedirectingFactoryTearOff { targetReference } => {
                self.addMember(*targetReference);
                if let Some(MemberNode::Constructor(_)) = index.member(*targetReference) {
                    let cls = index.enclosingClass(*targetReference).unwrap();
                    self.addAllocatedClass(cls);
                }
            }
            Constant::Instantiation { tearOffConstant, .. } => self.visitConstant(*tearOffConstant)?,
            Constant::TypedefTearOff { .. } => {
                return Err("TypedefTearOffConstant is not supported (should be constant evaluated).".into());
            }
            Constant::Unevaluated { .. } => {
                return Err("UnevaluatedConstant is not supported (should be constant evaluated).".into());
            }
            Constant::Null | Constant::Bool(_) | Constant::Int(_) | Constant::Double(_) | Constant::String(_) | Constant::Symbol { .. } => {}
            Constant::TypeLiteral { .. } => {}
        }
        Ok(())
    }
}

/// `_MemberVisitor`'s state for one member.
struct MemberVisit {
    currentClass: Option<CnId>,
    superclassInfo: Option<usize>,
}

