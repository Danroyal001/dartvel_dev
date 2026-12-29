// Module of lib/transformations/type_flow (not a mirrored file).
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::CoreTypes;
use kernel::reference_index::NodeIndex;
use kernel::type_environment::TypeEnvironment;

pub mod analysis;
pub mod analysis_dump;
pub mod analysis_export;
pub mod annotate_kernel;
pub mod analysis_results;
pub mod calls;
pub mod keys;
pub mod native_code;
pub mod rta;
pub mod summary;
pub mod signature_shaking;
pub mod stage;
pub mod summary_collector;
pub mod table_selector_assigner;
pub mod transformer;
pub mod tree_shaker;
pub mod types;
pub mod unboxing_info;
pub mod utils;

/// What upstream reaches through its nodes and its `TypeEnvironment`: the
/// component's index, core types, class hierarchy and type environment.
pub struct Env<'a> {
    pub index: &'a NodeIndex<'a>,
    pub coreTypes: &'a CoreTypes<'a>,
    pub hierarchy: &'a ClassHierarchy<'a>,
    pub typeEnvironment: &'a TypeEnvironment<'a>,
    /// Which upstream the analysis side (summaries, their collector, the
    /// analysis) answers as.
    pub upstream: Upstream,
}

/// The upstream `pkg/vm` whose type-flow analysis the port answers as. The
/// files mirror [Upstream::Dart3_15Dev], the checkout beside them; Dart
/// 3.14.2 (what Dartvel ships) differs in how it treats records (no field
/// types), recursive invocations (approximated by a known result or the
/// static type), local functions (a closure value per declaration), and in
/// the simplifications its summaries make. Where the two differ the code
/// asks [Env::is3_14].
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Upstream {
    Dart3_14_2,
    Dart3_15Dev,
}

impl Upstream {
    /// The upstream a Dart version names (`3.14.2`, `3.15.0-145.0.dev`).
    pub fn fromText(text: &str) -> Option<Upstream> {
        match text.trim() {
            t if t.starts_with("3.14") => Some(Upstream::Dart3_14_2),
            t if t.starts_with("3.15") => Some(Upstream::Dart3_15Dev),
            _ => None,
        }
    }
}

impl<'a> Env<'a> {
    /// Whether the analysis answers as Dart 3.14.2.
    pub fn is3_14(&self) -> bool {
        self.upstream == Upstream::Dart3_14_2
    }
}
