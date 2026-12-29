// Not a mirrored file: the interface between the port of analysis.dart
// (`TypeFlowAnalysis`) and the port of transformer.dart, so the two can be
// built and proven apart.
//
// Upstream's transformer asks the live `TypeFlowAnalysis` object about tree
// nodes by identity (`callSite(node)`, `isTest(node)`, `nullTest(node)`,
// `capturedVariableType(variable)`, `isLocalFunctionUsed(member, function)`)
// and about members and classes. This trait is that set of questions, the
// ones transformer.dart, signature_shaking.dart, unboxing_info.dart and
// table_selector_assigner.dart ask, with upstream's names. Two things
// answer it:
//
// - the analysis port, once it runs (it implements this trait);
// - `DumpedAnalysisResults` (analysis_dump.rs), which reads what UPSTREAM's
//   analysis answered on a component, dumped by tool/ci/tfa_analysis_dump.dart,
//   so the transformer is proven against upstream's own answers first.
//
// How nodes are named. Rust nodes own their children and have no identity
// of their own, so the analysis names the nodes it has answers for with a
// `NodeKey`, unique in the component, assigned on the tree as it stands
// when the analysis runs (after `CleanupAnnotations` and
// `MoveFieldInitializers`). The key travels with the node through the
// transformation in its `fileOffset`, as `nodeKeyBase + key` (keys.rs), and
// the original offsets are put back before the component is written; a node
// the transformer makes copies the offset, and so the key, of the node it
// replaces, which is how a key can reach a node of another kind (every
// lookup checks the kind, as upstream's maps would miss). Variables are
// named the same way (their `VarId` is resolved from the key once the
// component is read). Members and classes are named by their reference
// (`CnId`; a field by its field reference).
use std::rc::Rc;

use kernel::ast::{CnId, VarId};

use super::types::{Closure, TFClass, Type};

/// The analysis's name for a tree node (see the top of this file).
pub type NodeKey = u32;

/// File offsets at or above this carry a [NodeKey] while TFA runs. Upstream
/// writes an offset as `UInt30(offset + 1)`, so the carrier fits the format
/// and stays far above any real offset (files under 512 MB).
pub const nodeKeyBase: i64 = 1 << 29;

/// The kind of node a key was given to, checked on every lookup.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum KeyedNodeKind {
    InstanceInvocation,
    DynamicInvocation,
    LocalFunctionInvocation,
    FunctionInvocation,
    EqualsCall,
    EqualsNull,
    InstanceGet,
    InstanceTearOff,
    DynamicGet,
    RecordIndexGet,
    RecordNameGet,
    InstanceSet,
    DynamicSet,
    SuperMethodInvocation,
    SuperPropertyGet,
    SuperPropertySet,
    StaticInvocation,
    StaticGet,
    StaticSet,
    StaticTearOff,
    ConstructorInvocation,
    RedirectingInitializer,
    SuperInitializer,
    FieldInitializer,
    IsExpression,
    AsExpression,
    NullCheck,
    FunctionExpression,
    FunctionDeclaration,
    Variable,
    /// Any other node the analysis keyed (so its key is never reused).
    Other,
}

/// The `Selector` of a call site, as far as the transformer reads it.
#[derive(Debug, Clone, PartialEq)]
pub enum CallSiteSelector {
    Direct(CnId),
    /// `InterfaceSelector` (a `VirtualSelector` too).
    Interface(CnId),
    Dynamic,
    Function,
}

/// `Call` (summary.dart): what the analysis found at one call site.
#[derive(Debug, Clone)]
pub struct CallSite {
    pub isReachable: bool,
    pub useCheckedEntry: bool,
    pub receiverMayBeInt: bool,
    pub isResultUsed: bool,
    pub isNullableReceiver: bool,
    pub isPolymorphic: bool,
    pub resultType: Type,
    pub selector: CallSiteSelector,
    /// `monomorphicTarget`: a member, or a closure's call method
    /// (`MemberId::ClosureCall`, named here by the closure).
    pub monomorphicTarget: Option<CallTarget>,
}

#[derive(Debug, Clone, PartialEq)]
pub enum CallTarget {
    Member(CnId),
    ClosureCall(Closure),
}

/// `TypeCheck` (summary.dart), for `explicitCast` and `isTest`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct TypeCheck {
    pub alwaysPass: bool,
    pub alwaysFail: bool,
}

/// `NarrowNotNull` (summary.dart), for `nullTest`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct NullTest {
    pub isAlwaysNull: bool,
    pub isAlwaysNotNull: bool,
}

/// `Args<Type>`: the receiver (when there is one) and type arguments
/// first, then positional and named values; [names] are the named ones,
/// sorted.
#[derive(Debug, Clone)]
pub struct ArgTypes {
    pub values: Vec<Type>,
    pub names: Vec<String>,
}

impl ArgTypes {
    pub fn positionalCount(&self) -> usize {
        self.values.len() - self.names.len()
    }
}

/// `NativeCodeOracle` (native_code.dart): what the pragmas say.
pub trait NativeCodeOracleResults {
    fn isLibraryReferencedFromNativeCode(&self, library: CnId) -> bool;
    fn isClassReferencedFromNativeCode(&self, class: CnId) -> bool;
    fn isClassWithPersistentShape(&self, class: CnId) -> bool;
    fn isMemberReferencedFromNativeCode(&self, member: CnId) -> bool;
    /// `isRecognized(member)` with no list of kinds.
    fn isRecognized(&self, member: CnId) -> bool;
    fn isDynamicallyOverriddenMember(&self, member: CnId) -> bool;
    fn hasDisableUnboxedParameters(&self, member: CnId) -> bool;
}

/// What the transformer asks `TypeFlowAnalysis`, with upstream's names.
pub trait AnalysisResults {
    // Nodes.
    fn callSite(&self, key: NodeKey, kind: KeyedNodeKind) -> Option<&CallSite>;
    fn explicitCast(&self, key: NodeKey) -> Option<TypeCheck>;
    fn isTest(&self, key: NodeKey) -> Option<TypeCheck>;
    fn nullTest(&self, key: NodeKey, kind: KeyedNodeKind) -> Option<NullTest>;
    fn capturedVariableType(&self, variable: VarId) -> Option<&Type>;
    /// [function] is the key of the `FunctionDeclaration` or
    /// `FunctionExpression`.
    fn isLocalFunctionUsed(&self, enclosingMember: CnId, function: NodeKey) -> bool;

    // Classes and members.
    fn isClassAllocated(&self, class: CnId) -> bool;
    fn isMemberUsed(&self, member: CnId) -> bool;
    fn isFieldInitializerUsed(&self, field: CnId) -> bool;
    fn isFieldGetterUsed(&self, field: CnId) -> bool;
    fn isFieldSetterUsed(&self, field: CnId) -> bool;
    fn fieldType(&self, field: CnId) -> Option<&Type>;
    fn argumentTypes(&self, member: CnId) -> Option<&ArgTypes>;
    /// `argumentType(member, memberParam)`.
    fn argumentType(&self, member: CnId, parameter: VarId) -> Option<Type>;
    fn uncheckedParameters(&self, member: CnId) -> Option<&[VarId]>;
    fn resultType(&self, member: CnId) -> Option<&Type>;
    fn isTearOffTaken(&self, member: CnId) -> bool;
    fn isCalledDynamically(&self, member: CnId) -> bool;
    fn isGetterCalledDynamically(&self, member: CnId) -> bool;
    fn isCalledViaThis(&self, member: CnId) -> bool;
    fn isCalledNotViaThis(&self, member: CnId) -> bool;
    fn getClosureByCallMethod(&self, member: &CallTarget) -> Option<Closure>;
    /// `adjustFunctionParameters` (signature shaking moves and removes
    /// parameters; the member's argument types follow).
    fn adjustFunctionParameters(&mut self, member: CnId, parameters: &[VarId]);

    // The hierarchy cache.
    fn getTFClass(&self, class: CnId) -> Rc<TFClass>;
    fn specializeTypeCone(&self, base: &Rc<TFClass>, allowWideCone: bool) -> Type;

    fn nativeCodeOracle(&self) -> &dyn NativeCodeOracleResults;
}
