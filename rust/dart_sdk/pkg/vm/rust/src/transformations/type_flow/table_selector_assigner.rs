// Port of lib/transformations/type_flow/table_selector_assigner.dart: one
// dispatch table selector id per family of instance members that share a
// name through the class hierarchy.
use kernel::fx::HashMap;

use kernel::ast::*;
use kernel::reference_index::{MemberNode, NodeIndex};

use super::utils::UnionFind;
use crate::metadata::table_selector::{TableSelectorInfo, TableSelectorMetadata};

/// `ProcedureAttributesMetadata.kInvalidSelectorId` (selector 0 is never
/// assigned: `TableSelectorMetadata()` starts with it).
pub const kInvalidSelectorId: i64 = 0;

const procFlagStatic: u32 = 1 << 0;
const fieldFlagStatic: u32 = 1 << 2;

/// `TableSelectorInfo` as upstream holds it before it is written.
#[derive(Debug, Clone, Copy, Default)]
struct SelectorInfo {
    callCount: u32,
    calledOnNull: bool,
    tornOff: bool,
}

/// A class's instance members, in `cls.members` order (constructors are
/// never instance members).
fn instanceMembers(cls: &Class) -> Vec<MemberNode<'_>> {
    let mut out = Vec::new();
    out.extend(cls.fields.iter().filter(|f| f.flags & fieldFlagStatic == 0).map(MemberNode::Field));
    out.extend(cls.procedures.iter().filter(|p| p.flags & procFlagStatic == 0).map(MemberNode::Procedure));
    out
}

/// `TableSelectorAssigner`.
pub struct TableSelectorAssigner {
    selectors: Vec<SelectorInfo>,
    getterMemberIds: HashMap<CnId, HashMap<Name, usize>>,
    methodOrSetterMemberIds: HashMap<CnId, HashMap<Name, usize>>,
    unionFind: UnionFind,
    selectorIdForMemberId: Vec<Option<usize>>,
    /// Members the tree shaker removed that calls still name (interface
    /// targets): upstream still holds the nodes, with their class, name
    /// and kind.
    detached: HashMap<CnId, (CnId, Name, bool)>,
}

impl TableSelectorAssigner {
    pub fn new(index: &NodeIndex) -> Self {
        let mut a = TableSelectorAssigner {
            selectors: vec![SelectorInfo::default()],
            getterMemberIds: HashMap::default(),
            methodOrSetterMemberIds: HashMap::default(),
            unionFind: UnionFind::default(),
            selectorIdForMemberId: Vec::new(),
            detached: HashMap::default(),
        };
        for library in &index.component.libraries {
            for cls in &library.classes {
                a.memberIdsForClass(index, Some(cls.reference), false);
                a.memberIdsForClass(index, Some(cls.reference), true);
            }
        }
        a.selectorIdForMemberId = vec![None; a.unionFind.size()];
        for library in &index.component.libraries {
            for cls in &library.classes {
                for m in instanceMembers(cls) {
                    a.selectorIdForMember(index, m.reference(), false);
                    a.selectorIdForMember(index, m.reference(), true);
                }
            }
        }
        a
    }

    /// `_memberIdsForClass`.
    fn memberIdsForClass(&mut self, index: &NodeIndex, cls: Option<CnId>, getter: bool) -> HashMap<Name, usize> {
        let Some(c) = cls else { return HashMap::default() };
        let cached = if getter { self.getterMemberIds.get(&c) } else { self.methodOrSetterMemberIds.get(&c) };
        if let Some(ids) = cached {
            return ids.clone();
        }
        let class = index.class(c).expect("class");
        let mut memberIds = self.memberIdsForClass(index, class.supertype.as_ref().map(|s| s.className), getter);
        for imp in &class.implementedTypes {
            // Upstream's map iterates in insertion order; which id a name
            // keeps does not matter, the two are unioned.
            let implIds = self.memberIdsForClass(index, Some(imp.className), getter);
            let mut entries: Vec<(Name, usize)> = implIds.into_iter().collect();
            entries.sort_by_key(|(_, id)| *id);
            for (name, id) in entries {
                match memberIds.get(&name) {
                    None => {
                        memberIds.insert(name, id);
                    }
                    Some(&first) if first != id => self.unionFind.union(first, id),
                    _ => {}
                }
            }
        }
        for m in instanceMembers(class) {
            let addToMap = match m {
                MemberNode::Procedure(p) => match p.kind {
                    ProcedureKind::Method => true,
                    ProcedureKind::Operator | ProcedureKind::Setter => !getter,
                    ProcedureKind::Getter => getter,
                    k => panic!("Unexpected procedure kind '{k}'"),
                },
                MemberNode::Field(f) => getter || f.setterReference.is_some(),
                MemberNode::Constructor(_) => unreachable!(),
            };
            if addToMap && !memberIds.contains_key(&m.name()) {
                let id = self.unionFind.add();
                memberIds.insert(m.name(), id);
            }
        }
        if getter {
            self.getterMemberIds.insert(c, memberIds.clone());
        } else {
            self.methodOrSetterMemberIds.insert(c, memberIds.clone());
        }
        memberIds
    }

    /// `_selectorIdForMember`.
    fn selectorIdForMember(&mut self, index: &NodeIndex, member: CnId, getter: bool) -> i64 {
        let (cls, name) = match index.member(member) {
            Some(m) => (index.enclosingClass(member).expect("instance member of a class"), m.name()),
            None => {
                let (cls, name, _) = self.detached.get(&member).expect("a member that is neither in the component nor removed from it");
                (*cls, *name)
            }
        };
        let map = if getter { &self.getterMemberIds } else { &self.methodOrSetterMemberIds };
        let Some(&memberId) = map.get(&cls).and_then(|m| m.get(&name)) else { return kInvalidSelectorId };
        let root = self.unionFind.find(memberId);
        let selectorId = match self.selectorIdForMemberId[root] {
            Some(s) => s,
            None => {
                let s = self.selectors.len();
                self.selectors.push(SelectorInfo::default());
                self.selectorIdForMemberId[root] = Some(s);
                s
            }
        };
        selectorId as i64
    }

    pub fn methodOrSetterSelectorId(&mut self, index: &NodeIndex, member: CnId) -> i64 {
        self.selectorIdForMember(index, member, false)
    }

    pub fn getterSelectorId(&mut self, index: &NodeIndex, member: CnId) -> i64 {
        self.selectorIdForMember(index, member, true)
    }

    pub fn registerMethodOrSetterCall(&mut self, index: &NodeIndex, member: CnId, calledOnNull: bool) {
        let id = self.methodOrSetterSelectorId(index, member);
        let s = &mut self.selectors[id as usize];
        s.callCount += 1;
        s.calledOnNull |= calledOnNull;
    }

    pub fn registerGetterCall(&mut self, index: &NodeIndex, member: CnId, calledOnNull: bool) {
        let id = self.getterSelectorId(index, member);
        let s = &mut self.selectors[id as usize];
        s.callCount += 1;
        s.calledOnNull |= calledOnNull;
        let isMethod = match index.member(member) {
            Some(MemberNode::Procedure(p)) => p.kind == ProcedureKind::Method,
            Some(_) => false,
            None => self.detached.get(&member).is_some_and(|d| d.2),
        };
        {
            if isMethod {
                let m = self.methodOrSetterSelectorId(index, member);
                self.selectors[m as usize].tornOff = true;
            }
        }
    }

    pub fn selectorIdRange(&self) -> usize {
        self.selectors.len()
    }

    /// The metadata as `TableSelectorMetadata` writes it.
    pub fn metadata(&self) -> TableSelectorMetadata {
        TableSelectorMetadata {
            selectors: self
                .selectors
                .iter()
                .map(|s| TableSelectorInfo {
                    flagsAndCallCount: (if s.calledOnNull { TableSelectorInfo::calledOnNullBit } else { 0 })
                        | (if s.tornOff { TableSelectorInfo::tornOffBit } else { 0 })
                        | (s.callCount << TableSelectorInfo::callCountShift),
                })
                .collect(),
        }
    }
}

impl TableSelectorAssigner {
    /// Remembers the instance members of [before] (the component before
    /// the tree shaker) that [after] no longer has.
    pub fn rememberDetached(&mut self, before: &NodeIndex, after: &NodeIndex) {
        for library in &before.component.libraries {
            for cls in &library.classes {
                for m in instanceMembers(cls) {
                    let r = m.reference();
                    if after.member(r).is_none() {
                        let isMethod = matches!(m, MemberNode::Procedure(p) if p.kind == ProcedureKind::Method);
                        self.detached.insert(r, (cls.reference, m.name(), isMethod));
                        if let MemberNode::Field(f) = m {
                            self.detached.insert(f.getterReference, (cls.reference, m.name(), false));
                            if let Some(s) = f.setterReference {
                                self.detached.insert(s, (cls.reference, m.name(), false));
                            }
                        }
                    }
                }
            }
        }
    }
}
