// Port of lib/transformations/type_flow/unboxing_info.dart.
//
// The type questions `_updateUnboxingInfoOfMember` asks the analysis (is
// the inferred type an int or a double compatible with the static type, a
// record of two fields) are answered while the analysis is alive, by
// `analysis_export`, as one `UnboxingFacts` per member (`unboxingFacts`
// below is that half); this file is the rest: the infos shared by the
// members of a selector partition, in upstream's order.
//
// Upstream shares one `UnboxingInfoMetadata` between the members of a
// partition and mutates it in place, and `toGetterInfo` makes a fresh one
// each time it is asked; the arena here keeps both identities, so what is
// written at the end is each info's final state, as upstream's writer sees
// it.
use kernel::fx::HashMap;

use kernel::ast::*;
use kernel::reference_index::{MemberNode, NodeIndex};

use super::table_selector_assigner::{TableSelectorAssigner, kInvalidSelectorId};
use super::utils::UnionFind;
use crate::metadata::unboxing_info::{UnboxingInfoMetadata, UnboxingKind, UnboxingType};

/// What the analysis says about one member (see the top of the file).
#[derive(Debug, Clone, PartialEq)]
pub enum UnboxingFacts {
    /// `isDynamicallyOverriddenMember` or `_cannotUnbox`: `setFullyBoxed`.
    FullyBoxed,
    /// Not `isMemberUsed`: the info is left as it is.
    Unused,
    /// [args] by argument position (`_applyToArg`'s `argPos`), [ret] for
    /// `_applyToReturn`; [clearArgs] for a covariant field's setter.
    Typed { args: Vec<UnboxingType>, ret: UnboxingType, clearArgs: bool },
}

pub const kUnknown: UnboxingType = UnboxingType { kind: UnboxingKind::unknown, recordShape: None };
pub const kInt: UnboxingType = UnboxingType { kind: UnboxingKind::int, recordShape: None };
pub const kDouble: UnboxingType = UnboxingType { kind: UnboxingKind::double, recordShape: None };

/// `UnboxingType.intersect`.
pub fn intersect(a: &UnboxingType, b: &UnboxingType) -> UnboxingType {
    if a.kind == UnboxingKind::unknown {
        return b.clone();
    }
    if b.kind == UnboxingKind::unknown {
        return a.clone();
    }
    if a == b {
        return a.clone();
    }
    UnboxingType::kBoxed
}

/// `UnboxingInfoMetadata(argsLen)`.
pub fn newInfo(argsLen: usize) -> UnboxingInfoMetadata {
    UnboxingInfoMetadata {
        argsInfo: vec![kUnknown; argsLen],
        returnInfo: kUnknown,
        mustUseStackCallingConvention: false,
        hasOverridesWithLessDirectParameters: false,
    }
}

/// `isTrivial`.
pub fn isTrivial(info: &UnboxingInfoMetadata) -> bool {
    !info.mustUseStackCallingConvention && !info.hasOverridesWithLessDirectParameters && !info.hasUnboxedParameterOrReturnValue()
}

fn setFullyBoxed(info: &mut UnboxingInfoMetadata) {
    info.argsInfo.clear();
    info.returnInfo = UnboxingType::kBoxed;
    info.mustUseStackCallingConvention = true;
}

fn adjustParameterCount(info: &mut UnboxingInfoMetadata, argsLen: usize) {
    if argsLen != info.argsInfo.len() {
        info.hasOverridesWithLessDirectParameters = true;
    }
    if argsLen < info.argsInfo.len() {
        info.argsInfo.truncate(argsLen);
    }
}

/// `UnboxingInfoManager`.
pub struct UnboxingInfoManager {
    /// The infos (shared ones once, each `toGetterInfo` copy on its own).
    pub arena: Vec<UnboxingInfoMetadata>,
    memberInfo: HashMap<CnId, usize>,
}

const procFlagStatic: u32 = 1 << 0;
const fieldFlagStatic: u32 = 1 << 2;

fn isInstanceMember(m: MemberNode) -> bool {
    match m {
        MemberNode::Field(f) => f.flags & fieldFlagStatic == 0,
        MemberNode::Procedure(p) => p.flags & procFlagStatic == 0,
        MemberNode::Constructor(_) => false,
    }
}

impl UnboxingInfoManager {
    /// `UnboxingInfoManager(...)..analyzeComponent(...)`; [facts] answers
    /// for each member the analysis knows (a member it does not know, such
    /// as an accessor the tree shaker made, is unused).
    pub fn analyzeComponent(
        index: &NodeIndex,
        tableSelectorAssigner: &mut TableSelectorAssigner,
        facts: &dyn Fn(CnId) -> UnboxingFacts,
    ) -> Self {
        let component = index.component;
        let mut manager = UnboxingInfoManager { arena: Vec::new(), memberInfo: HashMap::default() };
        let mut selectorUnionFind = UnionFind::new(tableSelectorAssigner.selectorIdRange());
        for library in &component.libraries {
            for cls in &library.classes {
                for field in &cls.fields {
                    if field.flags & fieldFlagStatic == 0 && field.setterReference.is_some() {
                        let getterId = tableSelectorAssigner.getterSelectorId(index, field.fieldReference);
                        let setterId = tableSelectorAssigner.methodOrSetterSelectorId(index, field.fieldReference);
                        assert!(getterId != kInvalidSelectorId && setterId != kInvalidSelectorId);
                        selectorUnionFind.union(getterId as usize, setterId as usize);
                    }
                }
            }
        }
        let mut selectorIdToInfo: HashMap<usize, usize> = HashMap::default();
        let mut addMember = |manager: &mut UnboxingInfoManager, m: MemberNode| {
            let isGetter = matches!(m, MemberNode::Procedure(p) if p.kind == ProcedureKind::Getter);
            let paramCount = match m {
                MemberNode::Field(f) => f.setterReference.is_some() as usize,
                _ if isGetter => 1,
                MemberNode::Procedure(p) => p.function.requiredParameterCount as usize,
                MemberNode::Constructor(c) => c.function.requiredParameterCount as usize,
            };
            let reference = m.reference();
            let info = if isInstanceMember(m) {
                let selectorId = if matches!(m, MemberNode::Field(_)) || isGetter {
                    tableSelectorAssigner.getterSelectorId(index, reference)
                } else {
                    tableSelectorAssigner.methodOrSetterSelectorId(index, reference)
                };
                assert!(selectorId != kInvalidSelectorId);
                let root = selectorUnionFind.find(selectorId as usize);
                *selectorIdToInfo.entry(root).or_insert_with(|| {
                    manager.arena.push(newInfo(paramCount));
                    manager.arena.len() - 1
                })
            } else {
                manager.arena.push(newInfo(paramCount));
                manager.arena.len() - 1
            };
            manager.memberInfo.insert(reference, info);
            manager.update(m, info, &facts(reference));
        };
        for library in &component.libraries {
            for cls in &library.classes {
                for f in &cls.fields {
                    addMember(&mut manager, MemberNode::Field(f));
                }
                for c in &cls.constructors {
                    addMember(&mut manager, MemberNode::Constructor(c));
                }
                for p in &cls.procedures {
                    addMember(&mut manager, MemberNode::Procedure(p));
                }
            }
            for x in &library.extensionTypeDeclarations {
                for p in &x.procedures {
                    if p.stubKind != ProcedureStubKind::RepresentationField {
                        addMember(&mut manager, MemberNode::Procedure(p));
                    }
                }
            }
            for f in &library.fields {
                addMember(&mut manager, MemberNode::Field(f));
            }
            for p in &library.procedures {
                addMember(&mut manager, MemberNode::Procedure(p));
            }
        }
        manager
    }

    /// `_updateUnboxingInfoOfMember`.
    fn update(&mut self, m: MemberNode, info: usize, facts: &UnboxingFacts) {
        let info = &mut self.arena[info];
        let (args, ret, clearArgs) = match facts {
            UnboxingFacts::FullyBoxed => {
                setFullyBoxed(info);
                return;
            }
            UnboxingFacts::Unused => return,
            UnboxingFacts::Typed { args, ret, clearArgs } => (args, ret, *clearArgs),
        };
        if let MemberNode::Procedure(p) = m {
            if isInstanceMember(m) && p.kind != ProcedureKind::Getter && p.kind != ProcedureKind::Setter {
                adjustParameterCount(info, p.function.requiredParameterCount as usize);
            }
        }
        if clearArgs {
            info.argsInfo.clear();
        }
        for (argPos, t) in args.iter().enumerate() {
            if argPos < info.argsInfo.len() {
                info.argsInfo[argPos] = intersect(&info.argsInfo[argPos], t);
            }
        }
        info.returnInfo = intersect(&info.returnInfo, ret);
    }

    /// `getUnboxingInfoOfMember`: the info's slot in [arena] (a getter's
    /// and some fields' are fresh copies, as upstream's are).
    pub fn getUnboxingInfoOfMember(&mut self, m: MemberNode) -> Option<usize> {
        let info = *self.memberInfo.get(&m.reference())?;
        let toGetterInfo = |arena: &mut Vec<UnboxingInfoMetadata>| {
            let source = &arena[info];
            let copy = UnboxingInfoMetadata {
                argsInfo: Vec::new(),
                returnInfo: source.returnInfo.clone(),
                mustUseStackCallingConvention: source.mustUseStackCallingConvention,
                hasOverridesWithLessDirectParameters: false,
            };
            arena.push(copy);
            arena.len() - 1
        };
        match m {
            MemberNode::Procedure(p) if p.kind == ProcedureKind::Getter => Some(toGetterInfo(&mut self.arena)),
            MemberNode::Field(_) => {
                let i = &self.arena[info];
                if i.argsInfo.len() == 1 && i.argsInfo[0] == kUnknown {
                    Some(toGetterInfo(&mut self.arena))
                } else {
                    Some(info)
                }
            }
            _ => Some(info),
        }
    }
}
