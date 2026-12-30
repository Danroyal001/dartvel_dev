// Port of lib/transformations/type_flow/signature_shaking.dart: `_Collect`,
// `_resolveUseDependencies` and `_Transform`. The decisions are made on
// the borrowed component (`transformComponent` returns them as a [Plan]);
// [applyPlan] then rewrites signatures and calls. Where upstream would
// hoist a call's arguments into lets or local initializers (an argument
// with side effects dropped or reordered), the rewrite declines (`Err`)
// and the stage falls back to Dart.
use kernel::fx::{HashMap, HashSet};

use kernel::ast::*;
use kernel::reference_index::{MemberNode, NodeIndex};
use kernel::src::printer::VariableFlags;
use kernel::visitor::Node;
use kernel::visitor_mut::NodeMut;

use super::analysis_results::AnalysisResults;
use super::annotate_kernel::{forEachNodeOfMember, membersInVisitOrder};
use super::table_selector_assigner::TableSelectorAssigner;
use super::keys::expressionFileOffset;
use super::types::{ConcreteKind, Type};

const procFlagStatic: u32 = 1 << 0;
const procFlagAbstract: u32 = 1 << 1;
const procFlagExternal: u32 = 1 << 2;
const procFlagExtensionTypeMember: u32 = 1 << 7;
const ctorFlagExternal: u8 = 1 << 1;
const variableFlagLowered: u32 = 1 << 8;

#[derive(Debug, Default)]
struct ParameterInfo {
    procedure: usize,
    index: Option<usize>,
    passCount: u32,
    isRead: bool,
    isWritten: bool,
    isChecked: bool,
    isConstant: bool,
    useDependencies: Option<Vec<usize>>,
}

#[derive(Debug)]
struct ProcedureInfo {
    positional: Vec<usize>,
    named: HashMap<StrId, usize>,
    namedOrder: Vec<StrId>,
    callCount: u32,
    eligible: bool,
}

/// `SignatureShaker`.
pub struct SignatureShaker<'a> {
    index: &'a NodeIndex<'a>,
    results: &'a dyn AnalysisResults,
    params: Vec<ParameterInfo>,
    procedures: Vec<ProcedureInfo>,
    memberInfo: HashMap<CnId, usize>,
    selectorInfo: HashMap<i64, usize>,
    /// The procedure infos in creation order (upstream iterates its maps
    /// in insertion order).
    memberOrder: Vec<usize>,
    selectorOrder: Vec<usize>,
    /// `_Collect.localParameters` and `useDependencies`.
    lastLocals: HashMap<VarId, usize>,
    lastUseDependencies: HashSet<usize>,
    /// The info of every member `_infoForMember` was asked about.
    infoOf: HashMap<CnId, usize>,
}

fn isAbstract(m: MemberNode) -> bool {
    matches!(m, MemberNode::Procedure(p) if p.flags & procFlagAbstract != 0)
}

fn isExternal(m: MemberNode) -> bool {
    match m {
        MemberNode::Procedure(p) => p.flags & procFlagExternal != 0,
        MemberNode::Constructor(c) => c.flags & ctorFlagExternal != 0,
        MemberNode::Field(_) => false,
    }
}

impl<'a> SignatureShaker<'a> {
    pub fn new(index: &'a NodeIndex<'a>, results: &'a dyn AnalysisResults) -> Self {
        SignatureShaker {
            index,
            results,
            params: Vec::new(),
            procedures: Vec::new(),
            memberInfo: HashMap::default(),
            selectorInfo: HashMap::default(),
            memberOrder: Vec::new(),
            selectorOrder: Vec::new(),
            lastLocals: HashMap::default(),
            lastUseDependencies: HashSet::default(),
            infoOf: HashMap::default(),
        }
    }

    fn newProcedure(&mut self) -> usize {
        self.procedures.push(ProcedureInfo { positional: Vec::new(), named: HashMap::default(), namedOrder: Vec::new(), callCount: 0, eligible: true });
        self.procedures.len() - 1
    }

    /// `_infoForMember`.
    fn infoForMember(&mut self, tsa: &mut TableSelectorAssigner, member: MemberNode) -> Option<usize> {
        let info = self.infoForMemberUncached(tsa, member);
        if let Some(i) = info {
            self.infoOf.insert(member.reference(), i);
        }
        info
    }

    fn infoForMemberUncached(&mut self, tsa: &mut TableSelectorAssigner, member: MemberNode) -> Option<usize> {
        let eligibleKind = match member {
            MemberNode::Procedure(p) => p.kind == ProcedureKind::Method || p.kind == ProcedureKind::Factory,
            MemberNode::Constructor(_) => true,
            MemberNode::Field(_) => false,
        };
        if !eligibleKind {
            return None;
        }
        let isInstance = matches!(member, MemberNode::Procedure(p) if p.flags & procFlagStatic == 0);
        if isInstance {
            let selectorId = tsa.methodOrSetterSelectorId(self.index, member.reference());
            if let Some(&i) = self.selectorInfo.get(&selectorId) {
                return Some(i);
            }
            let i = self.newProcedure();
            self.selectorInfo.insert(selectorId, i);
            self.selectorOrder.push(i);
            Some(i)
        } else {
            if let Some(&i) = self.memberInfo.get(&member.reference()) {
                return Some(i);
            }
            let i = self.newProcedure();
            self.memberInfo.insert(member.reference(), i);
            self.memberOrder.push(i);
            Some(i)
        }
    }

    fn newParam(&mut self, procedure: usize, index: Option<usize>) -> usize {
        self.params.push(ParameterInfo { procedure, index, isConstant: true, ..Default::default() });
        self.params.len() - 1
    }

    fn ensurePositional(&mut self, info: usize, i: usize) -> usize {
        if self.procedures[info].positional.len() <= i {
            let p = self.newParam(info, Some(i));
            self.procedures[info].positional.push(p);
        }
        self.procedures[info].positional[i]
    }

    fn ensureNamed(&mut self, info: usize, name: StrId) -> usize {
        if let Some(&p) = self.procedures[info].named.get(&name) {
            return p;
        }
        let p = self.newParam(info, None);
        self.procedures[info].named.insert(name, p);
        self.procedures[info].namedOrder.push(name);
        p
    }

    fn isUsed(&self, p: usize) -> bool {
        let p = &self.params[p];
        p.isRead || p.isWritten || p.isChecked
    }

    fn isAlwaysPassed(&self, p: usize) -> bool {
        self.params[p].passCount == self.procedures[self.params[p].procedure].callCount
    }

    /// `canBeEliminated`.
    fn canBeEliminated(&self, p: usize) -> bool {
        let x = &self.params[p];
        !self.isUsed(p) || (x.passCount == 0 || x.isConstant && !x.isChecked) && !x.isWritten
    }

    /// `Summary.argumentType` through `argumentTypes`.
    fn argumentType(&self, member: MemberNode, param: &Variable) -> Option<Type> {
        let args = self.results.argumentTypes(member.reference())?;
        let first = super::summary_collector::numTypeParams(member) + self.hasReceiverArg(member) as usize;
        let function = member.function()?;
        if let Some(i) = function.positionalParameters.iter().position(|p| p.id == param.id) {
            return args.values.get(first + i).cloned();
        }
        let name = self.index.string(param.name);
        let positionalCount = args.positionalCount();
        args.names.iter().position(|n| *n == name).map(|i| args.values[positionalCount + i].clone())
    }

    fn hasReceiverArg(&self, member: MemberNode) -> bool {
        match member {
            MemberNode::Field(f) => f.flags & (1 << 2) == 0 && self.index.enclosingClass(f.fieldReference).is_some(),
            MemberNode::Procedure(p) => p.flags & procFlagStatic == 0 && p.kind != ProcedureKind::Factory && self.index.enclosingClass(p.reference).is_some(),
            MemberNode::Constructor(_) => true,
        }
    }

    /// `_ParameterInfo.observeParameter`.
    fn observeParameter(&mut self, p: usize, member: MemberNode, param: &Variable) {
        if isAbstract(member) {
            return;
        }
        let t = self.argumentType(member, param);
        let constant = match &t {
            Some(Type::Concrete(c)) => matches!(&c.kind, ConcreteKind::Class { attributes: Some(a), .. } if a.constant.is_some()),
            Some(Type::Nullable(b)) => matches!(**b, Type::Empty),
            _ => false,
        };
        if !constant {
            self.params[p].isConstant = false;
        }
        let flags = VariableFlags::of(param);
        if flags.isCovariantByDeclaration || flags.isCovariantByClass {
            self.params[p].isChecked = true;
        }
        let extensionTypeMember = matches!(member, MemberNode::Procedure(x) if x.flags & procFlagExtensionTypeMember != 0);
        if extensionTypeMember && param.flags & variableFlagLowered != 0 && self.index.string(param.name) == "#this" {
            self.params[p].isChecked = true;
        }
    }

    /// `SignatureShaker.transformComponent`: `Err` where upstream would
    /// rewrite (see the top of the file).
    pub fn transformComponent(&mut self, tsa: &mut TableSelectorAssigner) -> Result<Plan, String> {
        let component = self.index.component;
        // `_Collect`.
        for member in membersInVisitOrder(component) {
            let mut localParameters: HashMap<VarId, usize> = HashMap::default();
            let info = match member {
                MemberNode::Procedure(_) | MemberNode::Constructor(_) => self.infoForMember(tsa, member),
                MemberNode::Field(_) => None,
            };
            if let Some(info) = info {
                let fun = member.function().unwrap();
                for (i, param) in fun.positionalParameters.iter().enumerate() {
                    let p = self.ensurePositional(info, i);
                    self.observeParameter(p, member, param);
                    localParameters.insert(param.id, p);
                }
                for param in &fun.namedParameters {
                    let p = self.ensureNamed(info, param.name);
                    self.observeParameter(p, member, param);
                    localParameters.insert(param.id, p);
                }
                let r = member.reference();
                let oracle = self.results.nativeCodeOracle();
                if self.results.isCalledDynamically(r)
                    || self.results.isTearOffTaken(r)
                    || oracle.isMemberReferencedFromNativeCode(r)
                    || oracle.isRecognized(r)
                    || isExternal(member)
                    || self.index.string(member.name().text) == "=="
                {
                    self.procedures[info].eligible = false;
                }
            }
            // Fields keep the previous member's parameters (upstream clears
            // them only when it enters a procedure or constructor).
            self.collectBody(tsa, member, if info.is_some() { Some(localParameters) } else { None })?;
        }
        self.resolveUseDependencies();
        self.plan(tsa)
    }

    fn collectBody(&mut self, tsa: &mut TableSelectorAssigner, member: MemberNode, locals: Option<HashMap<VarId, usize>>) -> Result<(), String> {
        if let Some(l) = locals {
            self.lastLocals = l;
            self.lastUseDependencies.clear();
        }
        let mut events: Vec<Event> = Vec::new();
        forEachNodeOfMember(member, &mut |n| collectEvents(n, &mut events));
        for e in events {
            match e {
                Event::Get(id, at) => {
                    if let Some(&p) = self.lastLocals.get(&id) {
                        let dep = self.lastUseDependencies.contains(&at);
                        self.params[p].isRead |= !dep;
                    }
                }
                Event::Set(id) => {
                    if let Some(&p) = self.lastLocals.get(&id) {
                        self.params[p].isWritten = true;
                    }
                }
                Event::Call(target, positional, named) => {
                    let Some(m) = self.index.member(target) else { continue };
                    let Some(info) = self.infoForMember(tsa, m) else { continue };
                    for (i, arg) in positional.iter().enumerate() {
                        let p = self.ensurePositional(info, i);
                        self.params[p].passCount += 1;
                        self.addUseDependency(*arg, p);
                    }
                    for (name, arg) in &named {
                        let p = self.ensureNamed(info, *name);
                        self.params[p].passCount += 1;
                        self.addUseDependency(*arg, p);
                    }
                    self.procedures[info].callCount += 1;
                }
            }
        }
        Ok(())
    }

    /// `addUseDependency`: [arg] is the variable read the argument is, if
    /// it is one.
    fn addUseDependency(&mut self, arg: Option<(VarId, usize)>, param: usize) {
        let Some((id, at)) = arg else { return };
        let Some(&local) = self.lastLocals.get(&id) else { return };
        if self.isUsed(local) {
            return;
        }
        self.params[param].useDependencies.get_or_insert_with(Vec::new).push(local);
        self.lastUseDependencies.insert(at);
    }

    /// `_resolveUseDependencies`.
    fn resolveUseDependencies(&mut self) {
        let mut worklist: Vec<usize> = Vec::new();
        let infos: Vec<usize> = self.memberOrder.iter().chain(self.selectorOrder.iter()).copied().collect();
        for info in infos {
            let params: Vec<usize> = {
                let p = &self.procedures[info];
                p.positional.iter().copied().chain(p.namedOrder.iter().map(|n| p.named[n])).collect()
            };
            for param in params {
                let eligible = self.procedures[self.params[param].procedure].eligible;
                if (self.isUsed(param) || !eligible) && self.params[param].useDependencies.is_some() {
                    worklist.push(param);
                }
            }
        }
        while let Some(param) = worklist.pop() {
            for dep in self.params[param].useDependencies.clone().unwrap() {
                if !self.params[dep].isRead {
                    self.params[dep].isRead = true;
                    if self.params[dep].useDependencies.is_some() {
                        worklist.push(dep);
                    }
                }
            }
        }
    }

    fn decision(&self, p: usize) -> ParamDecision {
        ParamDecision {
            used: self.isUsed(p),
            alwaysPassed: self.isAlwaysPassed(p),
            canBeEliminated: self.canBeEliminated(p),
            isNamed: self.params[p].index.is_none(),
            isConstant: self.params[p].isConstant,
        }
    }

    /// `_Transform.transformMemberSignature`'s decisions for every member,
    /// and what `transformCall` needs of every target, read while the
    /// component is still borrowed.
    fn plan(&mut self, tsa: &mut TableSelectorAssigner) -> Result<Plan, String> {
        let component = self.index.component;
        let mut plan = Plan::default();
        for (i, p) in self.procedures.iter().enumerate() {
            if p.eligible {
                let positional = p.positional.iter().map(|&x| self.decision(x)).collect();
                let named = p.named.iter().map(|(n, &x)| (*n, self.decision(x))).collect();
                plan.callees.insert(i, CalleePlan { positional, named });
            }
        }
        plan.infoOf = self.infoOf.clone();
        let mut names: Vec<StrId> = self.procedures.iter().flat_map(|p| p.named.keys().copied()).collect::<HashSet<_>>().into_iter().collect();
        names.sort_by(|a, b| self.index.string(*a).cmp(&self.index.string(*b)).then(a.cmp(b)));
        plan.nameRank = names.into_iter().enumerate().map(|(i, n)| (n, i)).collect();
        for member in membersInVisitOrder(component) {
            if !matches!(member, MemberNode::Procedure(_) | MemberNode::Constructor(_)) {
                continue;
            }
            let Some(info) = self.infoForMember(tsa, member) else { continue };
            if !self.procedures[info].eligible || self.procedures[info].callCount == 0 {
                continue;
            }
            let function = member.function().unwrap();
            let p = &self.procedures[info];
            let positionalInfo = p.positional.clone();
            let namedInfo = p.named.clone();
            // `_ProcedureInfo.transformNeeded`: over every parameter the
            // info has, which for a selector shared by several members
            // includes parameters this member does not declare (upstream
            // then transforms the member with nothing to change, and
            // `adjustFunctionParameters` still empties its summary).
            let transformNeeded = positionalInfo.iter().enumerate().any(|(i, &x)| {
                self.canBeEliminated(x) || (self.isAlwaysPassed(x) && i >= function.requiredParameterCount as usize)
            }) || namedInfo.values().any(|&x| self.canBeEliminated(x) || self.isAlwaysPassed(x));
            if !transformNeeded {
                continue;
            }
            let mut m = MemberPlan::default();
            let abstract_ = isAbstract(member);
            let mut eliminate = |this: &Self, m: &mut MemberPlan, x: usize, v: &Variable| -> Result<(), String> {
                if abstract_ {
                    return Ok(());
                }
                let value = if this.params[x].isConstant {
                    match this.argumentType(member, v) {
                        Some(Type::Concrete(c)) => match c.attributes().and_then(|a| a.constant.as_ref()) {
                            Some(super::types::TFConstant::Table(id)) => Some(*id),
                            other => return Err(format!("a constant parameter value that is not in the table: {other:?}")),
                        },
                        Some(Type::Nullable(b)) if matches!(*b, Type::Empty) => None,
                        other => return Err(format!("a constant parameter of type {other:?}")),
                    }
                } else {
                    match v.initializer.as_deref() {
                        Some(Expression::ConstantExpression { constant, .. }) => Some(*constant),
                        _ => None,
                    }
                };
                m.eliminated.push((v.id, value));
                Ok(())
            };
            // 1. Positional parameters always passed, up to the first one
            //    that is not.
            let mut firstNotAlwaysPassed = function.positionalParameters.len();
            for (i, v) in function.positionalParameters.iter().enumerate() {
                let x = positionalInfo[i];
                if !self.isAlwaysPassed(x) {
                    firstNotAlwaysPassed = i;
                    break;
                }
                if self.isUsed(x) {
                    if self.canBeEliminated(x) {
                        eliminate(self, &mut m, x, v)?;
                    } else {
                        m.positional.push(NewParam::Keep(v.id));
                        m.clearDefault.push(v.id);
                    }
                } else {
                    m.unused.insert(v.id);
                }
            }
            // 2. Named parameters always passed, by name, as positional.
            let mut sortedNamed: Vec<&Variable> = function.namedParameters.iter().collect();
            sortedNamed.sort_by(|a, b| self.index.string(a.name).cmp(&self.index.string(b.name)));
            for v in &sortedNamed {
                let x = namedInfo[&v.name];
                if self.isAlwaysPassed(x) {
                    if self.isUsed(x) {
                        if self.canBeEliminated(x) {
                            eliminate(self, &mut m, x, v)?;
                        } else {
                            m.positional.push(NewParam::FromNamed(v.id));
                        }
                    } else {
                        m.unused.insert(v.id);
                    }
                }
            }
            let mut required = m.positional.len() as u32;
            // 3. The other positional parameters.
            for i in firstNotAlwaysPassed..function.positionalParameters.len() {
                let x = positionalInfo[i];
                let v = &function.positionalParameters[i];
                if self.isUsed(x) {
                    if self.canBeEliminated(x) {
                        eliminate(self, &mut m, x, v)?;
                    } else if !self.isAlwaysPassed(x) {
                        m.positional.push(NewParam::Keep(v.id));
                        if i < function.requiredParameterCount as usize {
                            required += 1;
                        }
                    }
                } else {
                    m.unused.insert(v.id);
                }
            }
            // 4. The other named parameters, by name.
            for v in &sortedNamed {
                let x = namedInfo[&v.name];
                if !self.isAlwaysPassed(x) {
                    if self.isUsed(x) {
                        if self.canBeEliminated(x) {
                            eliminate(self, &mut m, x, v)?;
                        } else {
                            m.named.push(v.id);
                        }
                    } else {
                        m.unused.insert(v.id);
                    }
                }
            }
            m.required = required;
            // `adjustFunctionParameters`: the summary's parameters by name.
            m.implicit = super::summary_collector::numTypeParams(member) + self.hasReceiverArg(member) as usize;
            let name = |id: VarId| -> String {
                let v = function.positionalParameters.iter().chain(function.namedParameters.iter()).find(|v| v.id == id).unwrap();
                self.index.string(v.name)
            };
            m.oldPositional = function.positionalParameters.iter().map(|v| self.index.string(v.name)).collect();
            m.newPositional = m.positional.iter().map(|p| match p {
                NewParam::Keep(id) | NewParam::FromNamed(id) => name(*id),
            }).collect();
            m.newNamed = m.named.iter().map(|id| name(*id)).collect();
            plan.members.insert(member.reference(), m);
        }
        Ok(plan)
    }
}

/// What `transformCall` asks of one parameter.
#[derive(Debug, Clone, Copy)]
pub struct ParamDecision {
    used: bool,
    alwaysPassed: bool,
    canBeEliminated: bool,
    isNamed: bool,
    isConstant: bool,
}

#[derive(Debug, Clone)]
pub struct CalleePlan {
    positional: Vec<ParamDecision>,
    named: HashMap<StrId, ParamDecision>,
}

#[derive(Debug, Clone, Copy)]
enum NewParam {
    Keep(VarId),
    /// A named parameter that becomes positional (a new variable).
    FromNamed(VarId),
}

/// `transformMemberSignature` for one member.
#[derive(Debug, Default)]
pub struct MemberPlan {
    positional: Vec<NewParam>,
    named: Vec<VarId>,
    required: u32,
    /// In upstream's order; `None` is `NullConstant()`.
    eliminated: Vec<(VarId, Option<ConstId>)>,
    unused: HashSet<VarId>,
    clearDefault: Vec<VarId>,
    pub implicit: usize,
    pub oldPositional: Vec<String>,
    pub newPositional: Vec<String>,
    pub newNamed: Vec<String>,
}

/// The signature shaker's decisions.
#[derive(Debug, Default)]
pub struct Plan {
    pub members: HashMap<CnId, MemberPlan>,
    callees: HashMap<usize, CalleePlan>,
    infoOf: HashMap<CnId, usize>,
    nameRank: HashMap<StrId, usize>,
}

const variableFlagLate: u32 = 1 << 5;
const variableFlagFinal: u32 = 1 << 0;
const variableFlagSynthesized: u32 = 1 << 9;
const fieldFlagFinal: u32 = 1 << 0;
const variableFlagHasDeclaredInitializer: u32 = 1 << 2;
const fieldFlagLate: u32 = 1 << 5;
/// The flags `PositionalParameter(...)` copies from a named parameter.
const replacementFlags: u32 = (1 << 0) | (1 << 3) | (1 << 4) | (1 << 7) | (1 << 8) | (1 << 9) | (1 << 11) | (1 << 12);

/// What the rewrite needs to know of the component as it was.
pub struct Facts {
    lateVariables: HashSet<VarId>,
    finalVariables: HashSet<VarId>,
    /// Static fields that are final (`mayHaveOrSeeSideEffects`).
    finalStaticFields: HashSet<CnId>,
    /// Static fields `mayHaveSideEffects` says reading has none.
    quietStaticFields: HashSet<CnId>,
}

impl Facts {
    pub fn new(index: &NodeIndex) -> Self {
        let mut lateVariables = HashSet::default();
        let mut finalVariables = HashSet::default();
        super::keys::forEachVariable(index.component, &mut |v| {
            if v.flags & variableFlagLate != 0 {
                lateVariables.insert(v.id);
            }
            if v.flags & variableFlagFinal != 0 {
                finalVariables.insert(v.id);
            }
        });
        let mut quietStaticFields = HashSet::default();
        let mut finalStaticFields = HashSet::default();
        let mut field = |f: &Field| {
            if f.flags & fieldFlagFinal != 0 {
                finalStaticFields.insert(f.getterReference);
                finalStaticFields.insert(f.fieldReference);
            }
            if f.flags & fieldFlagLate == 0
                && matches!(
                    f.initializer.as_deref(),
                    None | Some(
                        Expression::StringLiteral { .. }
                            | Expression::IntLiteral { .. }
                            | Expression::DoubleLiteral { .. }
                            | Expression::BoolLiteral { .. }
                            | Expression::NullLiteral { .. }
                            | Expression::ConstantExpression { .. }
                    )
                )
            {
                quietStaticFields.insert(f.getterReference);
                quietStaticFields.insert(f.fieldReference);
            }
        };
        for l in &index.component.libraries {
            for c in &l.classes {
                c.fields.iter().for_each(&mut field);
            }
            l.fields.iter().for_each(&mut field);
        }
        Facts { lateVariables, finalVariables, finalStaticFields, quietStaticFields }
    }

    /// `mayHaveOrSeeSideEffects`.
    fn mayHaveOrSeeSideEffects(&self, e: &Expression) -> bool {
        if self.mayHaveSideEffects(e) {
            return true;
        }
        match e {
            Expression::VariableGet { variable, .. } => !self.finalVariables.contains(variable),
            Expression::StaticGet { targetReference, .. } => !self.finalStaticFields.contains(targetReference),
            _ => false,
        }
    }

    /// `mayHaveSideEffects`.
    fn mayHaveSideEffects(&self, e: &Expression) -> bool {
        match e {
            Expression::StringLiteral { .. }
            | Expression::IntLiteral { .. }
            | Expression::DoubleLiteral { .. }
            | Expression::BoolLiteral { .. }
            | Expression::NullLiteral { .. }
            | Expression::ConstantExpression { .. }
            | Expression::ThisExpression { .. } => false,
            Expression::VariableGet { variable, .. } => self.lateVariables.contains(variable),
            Expression::StaticGet { targetReference, .. } => !self.quietStaticFields.contains(targetReference),
            _ => true,
        }
    }
}

/// `_Transform`: rewrites the component as [plan] says. Declines where
/// upstream would hoist arguments into lets or local initializers (not
/// ported yet).
pub fn applyPlan(
    component: &mut Component,
    plan: &Plan,
    facts: &mut Facts,
    constantOf: &mut dyn FnMut(&mut Component, Option<ConstId>) -> ConstId,
    typeOf: &dyn Fn(&Component, ConstId, CnId) -> DartType,
    staticTypeOf: &dyn Fn(&Expression, CnId, &HashMap<VarId, Variable>) -> DartType,
) -> Result<(), String> {
    let mut nextVar = component.nextVar;
    let mut error: Option<String> = None;
    // The members in upstream's visit order, by place.
    let mut places: Vec<(usize, u8, usize, usize)> = Vec::new();
    for (li, l) in component.libraries.iter().enumerate() {
        for (ci, c) in l.classes.iter().enumerate() {
            places.extend((0..c.constructors.len()).map(|i| (li, 0, ci, i)));
            places.extend((0..c.procedures.len()).map(|i| (li, 1, ci, i)));
            places.extend((0..c.fields.len()).map(|i| (li, 2, ci, i)));
        }
        for (xi, x) in l.extensionTypeDeclarations.iter().enumerate() {
            places.extend((0..x.procedures.len()).map(|i| (li, 3, xi, i)));
        }
        places.extend((0..l.procedures.len()).map(|i| (li, 4, 0, i)));
        places.extend((0..l.fields.len()).map(|i| (li, 5, 0, i)));
    }
    for (li, kind, ci, i) in places {
        // Signature first (it shakes the eliminated values' constants).
        let (reference, eliminated, replacements, newParams) = {
            let l = &mut component.libraries[li];
            let (reference, function): (CnId, Option<&mut FunctionNode>) = match kind {
                0 => {
                    let k = &mut l.classes[ci].constructors[i];
                    (k.reference, Some(&mut k.function))
                }
                1 => {
                    let p = &mut l.classes[ci].procedures[i];
                    (p.reference, Some(&mut p.function))
                }
                3 => {
                    let p = &mut l.extensionTypeDeclarations[ci].procedures[i];
                    (p.reference, Some(&mut p.function))
                }
                4 => {
                    let p = &mut l.procedures[i];
                    (p.reference, Some(&mut p.function))
                }
                2 => (l.classes[ci].fields[i].fieldReference, None),
                _ => (l.fields[i].fieldReference, None),
            };
            let mut replacements: HashMap<VarId, VarId> = HashMap::default();
            let mut newParams: Vec<Variable> = Vec::new();
            let mut eliminatedRaw: Vec<(VarId, Option<ConstId>)> = Vec::new();
            if let (Some(function), Some(m)) = (function, plan.members.get(&reference)) {
                let mut byId: HashMap<VarId, Variable> = HashMap::default();
                for v in function.positionalParameters.drain(..).chain(function.namedParameters.drain(..)) {
                    byId.insert(v.id, v);
                }
                let mut positional = Vec::new();
                for p in &m.positional {
                    match p {
                        NewParam::Keep(id) => {
                            let mut v = byId.remove(id).unwrap();
                            if m.clearDefault.contains(id) {
                                v.initializer = None;
                                v.flags &= !variableFlagHasDeclaredInitializer;
                            }
                            positional.push(v);
                        }
                        NewParam::FromNamed(id) => {
                            let old = byId.remove(id).unwrap();
                            let new = Variable {
                                id: nextVar,
                                kind: kernel::binary::tag::Tag::PositionalParameter,
                                fileOffset: old.fileOffset,
                                fileEqualsOffset: -1,
                                annotations: Vec::new(),
                                flags: old.flags & replacementFlags,
                                name: old.name,
                                r#type: old.r#type.clone(),
                                initializer: None,
                            };
                            nextVar += 1;
                            replacements.insert(old.id, new.id);
                            newParams.push(Variable { initializer: None, ..new.clone() });
                            positional.push(new);
                        }
                    }
                }
                let named: Vec<Variable> = m.named.iter().map(|id| byId.remove(id).unwrap()).collect();
                function.requiredParameterCount = m.required;
                function.positionalParameters = positional;
                function.namedParameters = named;
                eliminatedRaw = m.eliminated.clone();
            }
            (reference, eliminatedRaw, replacements, newParams)
        };
        let eliminated: HashMap<VarId, ConstId> = eliminated.into_iter().map(|(v, c)| (v, constantOf(component, c))).collect();
        let types: HashMap<ConstId, DartType> = eliminated.values().map(|c| (*c, typeOf(component, *c, reference))).collect();
        let unused: HashSet<VarId> = plan.members.get(&reference).map(|m| m.unused.clone()).unwrap_or_default();
        for (old, new) in &replacements {
            if facts.finalVariables.contains(old) {
                facts.finalVariables.insert(*new);
            }
        }
        // Then the body, each node after its children: reads of eliminated
        // parameters become their constants, the replaced ones are
        // renamed, and calls change.
        let l = &mut component.libraries[li];
        let mut roots: Vec<NodeMut> = Vec::new();
        match kind {
            0 => {
                let k = &mut l.classes[ci].constructors[i];
                roots.extend(k.annotations.iter_mut().map(NodeMut::Expression));
                roots.push(NodeMut::FunctionNode(&mut k.function));
                roots.extend(k.initializers.iter_mut().map(NodeMut::Initializer));
            }
            1 | 3 | 4 => {
                let p = match kind {
                    1 => &mut l.classes[ci].procedures[i],
                    3 => &mut l.extensionTypeDeclarations[ci].procedures[i],
                    _ => &mut l.procedures[i],
                };
                roots.extend(p.annotations.iter_mut().map(NodeMut::Expression));
                roots.push(NodeMut::FunctionNode(&mut p.function));
            }
            _ => {
                let f = if kind == 2 { &mut l.classes[ci].fields[i] } else { &mut l.fields[i] };
                roots.extend(f.annotations.iter_mut().map(NodeMut::Expression));
                if let Some(e) = f.initializer.as_deref_mut() {
                    roots.push(NodeMut::Expression(e));
                }
            }
        }
        let staticType = |e: &Expression, extra: &HashMap<VarId, Variable>| staticTypeOf(e, reference, extra);
        let mut walk = Walk {
            plan,
            facts: &*facts,
            unused: &unused,
            staticType: &staticType,
            nextVar,
            addedInitializers: Vec::new(),
            extra: newParams.into_iter().map(|v| (v.id, v)).collect(),
        };
        let mut visit = |n: &mut NodeMut<'_>| {
            if error.is_some() {
                return;
            }
            match n {
                NodeMut::Expression(e) => {
                    match &mut **e {
                        Expression::VariableGet { variable, .. } => {
                            if let Some(c) = eliminated.get(variable) {
                                **e = Expression::ConstantExpression { fileOffset: -1, r#type: types[c].clone(), constant: *c };
                                return;
                            }
                            if let Some(r) = replacements.get(variable) {
                                *variable = *r;
                            }
                        }
                        Expression::VariableSet { variable, .. } => {
                            if let Some(r) = replacements.get(variable) {
                                *variable = *r;
                            }
                        }
                        _ => {}
                    }
                    if let Err(x) = walk.expressionCall(e) {
                        error = Some(x);
                    }
                }
                NodeMut::Initializer(i) => {
                    if let Err(x) = walk.initializerCall(i) {
                        error = Some(x);
                    }
                }
                _ => {}
            }
        };
        for mut root in roots {
            kernel::visitor_mut::visitDescendantsPostOrder(root.reborrow(), &mut visit);
            visit(&mut root);
        }
        drop(visit);
        nextVar = walk.nextVar;
        let added = std::mem::take(&mut walk.addedInitializers);
        if let Some(e) = error {
            return Err(e);
        }
        if !added.is_empty() {
            // Before the super or redirecting initializer, in reverse.
            let inits = &mut component.libraries[li].classes[ci].constructors[i].initializers;
            let at = inits.len() - 1;
            inits.splice(at..at, added.into_iter().rev());
        }
    }
    component.nextVar = nextVar;
    Ok(())
}

/// What `transformCall` needs of the member being walked.
struct Walk<'x> {
    plan: &'x Plan,
    facts: &'x Facts,
    unused: &'x HashSet<VarId>,
    staticType: &'x dyn Fn(&Expression, &HashMap<VarId, Variable>) -> DartType,
    nextVar: VarId,
    /// Variables made here, for static types.
    extra: HashMap<VarId, Variable>,
    /// `addedInitializers`, in the order upstream adds them.
    addedInitializers: Vec<Initializer>,
}

impl Walk<'_> {
    /// `CachedExpression.fromValue(value: arg, type: ..., isFinal: true)`,
    /// leaving its `createRead()` where the value was.
    fn cache(&mut self, slot: &mut Expression) -> Variable {
        let ty = (self.staticType)(slot, &self.extra);
        let fileOffset = expressionFileOffset(slot);
        let id = self.nextVar;
        self.nextVar += 1;
        let value = std::mem::replace(slot, Expression::VariableGet { fileOffset, variable: id, promotedType: None });
        let v = Variable {
            id,
            kind: kernel::binary::tag::Tag::SyntheticVariable,
            fileOffset,
            fileEqualsOffset: -1,
            annotations: Vec::new(),
            // `SyntheticVariable(isFinal: true)` is synthesized by default.
            flags: variableFlagFinal | variableFlagSynthesized,
            name: 0,
            r#type: ty,
            initializer: None,
        };
        self.extra.insert(id, v.clone());
        Variable { initializer: Some(Box::new(value)), ..v }
    }

    fn isUnusedParam(&self, e: &Expression) -> bool {
        matches!(e, Expression::VariableGet { variable, .. } if self.unused.contains(variable))
    }

    /// `_Transform.transformCall` on an expression call.
    fn expressionCall(&mut self, e: &mut Expression) -> Result<(), String> {
        let (target, mut receiver, args) = match e {
            Expression::InstanceInvocation { interfaceTarget, receiver, arguments, .. } => (interfaceTarget.target, Some(&mut **receiver), &mut **arguments),
            Expression::SuperMethodInvocation { interfaceTarget, arguments, .. } => (interfaceTarget.target, None, &mut **arguments),
            Expression::StaticInvocation { targetReference, arguments, .. } => (*targetReference, None, &mut **arguments),
            Expression::ConstructorInvocation { targetReference, arguments, .. } => (*targetReference, None, &mut **arguments),
            _ => return Ok(()),
        };
        let Some(callee) = self.callee(target) else { return Ok(()) };
        let (transformNeeded, hoistingNeeded) = self.needs(&callee, args);
        if !transformNeeded {
            return Ok(());
        }
        let mut lets: Vec<Variable> = Vec::new();
        let mut receiverLet = None;
        if hoistingNeeded {
            for (slot, _) in argumentsRev(args, &callee) {
                if self.facts.mayHaveOrSeeSideEffects(slot) && !self.isUnusedParam(slot) {
                    lets.push(self.cache(slot));
                }
            }
            if let Some(r) = receiver.as_deref_mut() {
                if self.facts.mayHaveOrSeeSideEffects(r) {
                    receiverLet = Some(self.cache(r));
                }
            }
        }
        reshape(&callee, args, self.plan);
        if hoistingNeeded {
            let mut current = std::mem::replace(e, Expression::NullLiteral { fileOffset: -1 });
            for v in lets.into_iter().chain(receiverLet) {
                current = Expression::Let { fileOffset: v.fileOffset, variable: Box::new(v), body: Box::new(current) };
            }
            *e = current;
        }
        Ok(())
    }

    /// `_Transform.transformCall` on a super or redirecting initializer.
    fn initializerCall(&mut self, i: &mut Initializer) -> Result<(), String> {
        let (target, args) = match i {
            Initializer::Redirecting { targetReference, arguments, .. } => (*targetReference, arguments),
            Initializer::Super { targetReference, arguments, .. } => (*targetReference, arguments),
            _ => return Ok(()),
        };
        let Some(callee) = self.callee(target) else { return Ok(()) };
        let (transformNeeded, hoistingNeeded) = self.needs(&callee, args);
        if !transformNeeded {
            return Ok(());
        }
        if hoistingNeeded {
            let mut added = Vec::new();
            for (slot, _) in argumentsRev(args, &callee) {
                if self.facts.mayHaveOrSeeSideEffects(slot) && !self.isUnusedParam(slot) {
                    let v = self.cache(slot);
                    added.push(Initializer::Local { fileOffset: v.fileOffset, variable: Box::new(v) });
                }
            }
            self.addedInitializers.extend(added);
        }
        reshape(&callee, args, self.plan);
        Ok(())
    }

    fn callee(&self, target: CnId) -> Option<CalleePlan> {
        let info = self.plan.infoOf.get(&target)?;
        self.plan.callees.get(info).cloned()
    }

    /// Whether the call changes, and whether arguments must be hoisted.
    fn needs(&self, callee: &CalleePlan, args: &Arguments) -> (bool, bool) {
        let mut transformNeeded = false;
        let mut hoistingNeeded = false;
        for a in args.named.iter().rev() {
            let p = &callee.named[&a.name];
            if p.canBeEliminated || p.isNamed && p.alwaysPassed {
                transformNeeded = true;
                hoistingNeeded |= self.facts.mayHaveSideEffects(&a.value);
            }
        }
        for (i, a) in args.positional.iter().enumerate().rev() {
            let p = &callee.positional[i];
            if p.canBeEliminated || p.isNamed && p.alwaysPassed {
                transformNeeded = true;
                hoistingNeeded |= self.facts.mayHaveSideEffects(a);
            }
        }
        (transformNeeded, hoistingNeeded)
    }
}

/// `forEachArgumentRev`: named arguments last to first, then positional.
fn argumentsRev<'x>(args: &'x mut Arguments, callee: &CalleePlan) -> Vec<(&'x mut Expression, ParamDecision)> {
    let mut out = Vec::new();
    let positional: Vec<ParamDecision> = (0..args.positional.len()).map(|i| callee.positional[i]).collect();
    let named: Vec<ParamDecision> = args.named.iter().map(|a| callee.named[&a.name]).collect();
    let Arguments { positional: ps, named: ns, .. } = args;
    for (a, d) in ns.iter_mut().zip(named).rev() {
        out.push((&mut a.value, d));
    }
    for (a, d) in ps.iter_mut().zip(positional).rev() {
        out.push((a, d));
    }
    out
}

/// The new argument lists of `transformCall` (hoisted arguments already
/// replaced by their reads).
fn reshape(callee: &CalleePlan, args: &mut Arguments, plan: &Plan) {
    let decisions: Vec<ParamDecision> = (0..args.positional.len()).map(|i| callee.positional[i]).collect();
    let mut positional: Vec<Option<Expression>> = std::mem::take(&mut args.positional).into_iter().map(Some).collect();
    let mut named: Vec<Option<NamedExpression>> = std::mem::take(&mut args.named).into_iter().map(Some).collect();
    let mut newPositional = Vec::new();
    // 1. Positional arguments always passed and kept.
    for (i, d) in decisions.iter().enumerate() {
        if d.alwaysPassed && !d.canBeEliminated {
            newPositional.push(positional[i].take().unwrap());
        }
    }
    // 2. Named arguments always passed and kept, by name, as positional.
    let mut order: Vec<usize> = (0..named.len()).collect();
    order.sort_by_key(|&i| plan.nameOrder(named[i].as_ref().unwrap().name));
    for &i in &order {
        let d = callee.named[&named[i].as_ref().unwrap().name];
        if d.alwaysPassed && !d.canBeEliminated {
            newPositional.push(named[i].take().unwrap().value);
        }
    }
    // 3. The other positional arguments.
    for (i, d) in decisions.iter().enumerate() {
        if !d.alwaysPassed && !d.canBeEliminated {
            newPositional.push(positional[i].take().unwrap());
        }
    }
    // 4. The other named arguments, in their order.
    let mut newNamed = Vec::new();
    for slot in named.iter_mut() {
        let Some(a) = slot.as_ref() else { continue };
        let d = callee.named[&a.name];
        if !d.alwaysPassed && !d.canBeEliminated {
            newNamed.push(slot.take().unwrap());
        }
    }
    args.positional = newPositional;
    args.named = newNamed;
}

impl Plan {
    /// The sort key of a name (`String.compareTo` order).
    fn nameOrder(&self, name: StrId) -> usize {
        self.nameRank.get(&name).copied().unwrap_or(usize::MAX)
    }
}

enum Event {
    /// A `VariableGet` of a variable, with the node's address.
    Get(VarId, usize),
    Set(VarId),
    /// A call `_Collect` counts: its target, and for each argument the
    /// variable it reads, if it is a plain `VariableGet`.
    Call(CnId, Vec<Option<(VarId, usize)>>, Vec<(StrId, Option<(VarId, usize)>)>),
}

fn varGet(e: &Expression) -> Option<(VarId, usize)> {
    match e {
        Expression::VariableGet { variable, .. } => Some((*variable, e as *const Expression as usize)),
        _ => None,
    }
}

/// `_Collect`'s visits of one node. Upstream visits a call's arguments
/// after counting the call (`collectCall` then `super.visit...`), so a
/// call's event comes before its arguments' reads, as here: the walk is
/// pre-order.
fn collectEvents(n: Node, out: &mut Vec<Event>) {
    let call = |target: CnId, args: &Arguments| {
        Event::Call(
            target,
            args.positional.iter().map(varGet).collect(),
            args.named.iter().map(|a| (a.name, varGet(&a.value))).collect(),
        )
    };
    match n {
        Node::Expression(e) => match e {
            Expression::VariableGet { variable, .. } => out.push(Event::Get(*variable, e as *const Expression as usize)),
            Expression::VariableSet { variable, .. } => out.push(Event::Set(*variable)),
            Expression::InstanceInvocation { interfaceTarget, arguments, .. } => out.push(call(interfaceTarget.target, arguments)),
            Expression::SuperMethodInvocation { interfaceTarget, arguments, .. } => out.push(call(interfaceTarget.target, arguments)),
            Expression::StaticInvocation { targetReference, arguments, .. } => out.push(call(*targetReference, arguments)),
            Expression::ConstructorInvocation { targetReference, arguments, .. } => out.push(call(*targetReference, arguments)),
            _ => {}
        },
        Node::Initializer(i) => match i {
            Initializer::Redirecting { targetReference, arguments, .. } => out.push(call(*targetReference, arguments)),
            Initializer::Super { targetReference, arguments, .. } => out.push(call(*targetReference, arguments)),
            _ => {}
        },
        _ => {}
    }
}
