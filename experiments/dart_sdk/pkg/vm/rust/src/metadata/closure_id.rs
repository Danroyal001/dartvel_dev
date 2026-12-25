// Port of lib/metadata/closure_id.dart (the repository; `_ClosureIndexer`
// comes with the transformer).
use kernel::ast::{BinarySink, BinarySource};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

/// The closure's index in its member.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ClosureId(pub u32);

impl Payload for ClosureId {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        sink.writeUInt30(self.0);
        Ok(())
    }
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        Ok(ClosureId(source.readUInt30()?))
    }
}

pub const repositoryTag: &str = "vm.closure-id";

pub fn ClosureIdMetadataRepository() -> Repository<ClosureId> {
    Repository::new(repositoryTag)
}
