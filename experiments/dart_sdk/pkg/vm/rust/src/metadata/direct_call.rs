// Port of lib/metadata/direct_call.dart.
use kernel::ast::{BinarySink, BinarySource, Ref};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct DirectCallMetadata {
    /// `_memberReference`, as `getMemberReferenceGetter` gives it.
    pub memberReference: Ref,
    pub flagsAndClosureId: u32,
}

impl DirectCallMetadata {
    pub const checkReceiverForNullBit: u32 = 1 << 0;
    pub const closureBit: u32 = 1 << 1;
    pub const closureIdShift: u32 = 2;

    pub fn checkReceiverForNull(&self) -> bool {
        self.flagsAndClosureId & Self::checkReceiverForNullBit != 0
    }
    pub fn isClosure(&self) -> bool {
        self.flagsAndClosureId & Self::closureBit != 0
    }
}

impl Payload for DirectCallMetadata {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        sink.writeNullAllowedCanonicalNameReference(self.memberReference);
        sink.writeUInt30(self.flagsAndClosureId);
        Ok(())
    }
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        let memberReference = source.readNullableCanonicalNameReference()?;
        let flagsAndClosureId = source.readUInt30()?;
        Ok(DirectCallMetadata {
            memberReference,
            flagsAndClosureId,
        })
    }
}

pub const repositoryTag: &str = "vm.direct-call.metadata";

pub fn DirectCallMetadataRepository() -> Repository<DirectCallMetadata> {
    Repository::new(repositoryTag)
}
