// Module of lib/metadata (not a mirrored file): the VM's metadata
// repositories, and the generic repository they share.
//
// Upstream each repository is a `MetadataRepository<T>` subclass with a
// `Map<TreeNode, T> mapping` and its own `writeToBinary`/`readFromBinary`.
// Here the map and the `MetadataRepository` plumbing are [Repository], and
// each file defines its payload type and how it is written and read.

use std::collections::BTreeMap;

use kernel::ast::{BinarySink, BinarySource, MetadataNode, MetadataRepository};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

pub mod closure_id;
pub mod direct_call;
pub mod inferred_type;
pub mod loading_units;
pub mod obfuscation_prohibitions;
pub mod procedure_attributes;
pub mod table_selector;
pub mod unboxing_info;
pub mod unreachable;

/// A repository's payload: `writeToBinary` and `readFromBinary`.
pub trait Payload: std::fmt::Debug + Clone + Send + Sync + 'static {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError>;
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError>;
}

/// A `MetadataRepository<T>` with its tag and `mapping`.
#[derive(Debug, Clone)]
pub struct Repository<T: Payload> {
    pub tag: &'static str,
    pub mapping: BTreeMap<MetadataNode, T>,
}

impl<T: Payload> Repository<T> {
    pub fn new(tag: &'static str) -> Self {
        Repository {
            tag,
            mapping: BTreeMap::new(),
        }
    }
}

impl<T: Payload> MetadataRepository for Repository<T> {
    fn tag(&self) -> &str {
        self.tag
    }
    fn has(&self, node: &MetadataNode) -> bool {
        self.mapping.contains_key(node)
    }
    fn writeToBinary(&self, node: &MetadataNode, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        match self.mapping.get(node) {
            Some(payload) => payload.writeToBinary(sink),
            None => Ok(()),
        }
    }
    fn readFromBinary(&mut self, node: MetadataNode, source: &mut dyn BinarySource) -> Result<(), ParseError> {
        let payload = T::readFromBinary(source)?;
        self.mapping.insert(node, payload);
        Ok(())
    }
    fn asAny(&self) -> &dyn std::any::Any {
        self
    }
    fn asAnyMut(&mut self) -> &mut dyn std::any::Any {
        self
    }
}

/// Every repository `gen_kernel --aot` can leave in a component, empty, in
/// the order the oracle (`oracle/metadata_roundtrip.dart`) adds them.
pub fn vmRepositories() -> Vec<Box<dyn MetadataRepository>> {
    vec![
        Box::new(crate::modular::metadata::call_site_attributes::CallSiteAttributesMetadataRepository()),
        Box::new(direct_call::DirectCallMetadataRepository()),
        Box::new(inferred_type::InferredTypeMetadataRepository()),
        Box::new(inferred_type::InferredArgTypeMetadataRepository()),
        Box::new(inferred_type::InferredReturnTypeMetadataRepository()),
        Box::new(unreachable::UnreachableNodeMetadataRepository()),
        Box::new(procedure_attributes::ProcedureAttributesMetadataRepository()),
        Box::new(table_selector::TableSelectorMetadataRepository()),
        Box::new(closure_id::ClosureIdMetadataRepository()),
        Box::new(unboxing_info::UnboxingInfoMetadataRepository()),
        Box::new(obfuscation_prohibitions::ObfuscationProhibitionsMetadataRepository()),
        Box::new(loading_units::LoadingUnitsMetadataRepository()),
    ]
}
