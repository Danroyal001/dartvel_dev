// Port of lib/metadata/unreachable.dart.
use kernel::ast::{BinarySink, BinarySource};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

/// `UnreachableNode`: no payload.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct UnreachableNode;

impl Payload for UnreachableNode {
    fn writeToBinary(&self, _sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        Ok(())
    }
    fn readFromBinary(_source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        Ok(UnreachableNode)
    }
}

pub const repositoryTag: &str = "vm.unreachable.metadata";

pub fn UnreachableNodeMetadataRepository() -> Repository<UnreachableNode> {
    Repository::new(repositoryTag)
}
