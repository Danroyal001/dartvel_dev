// Port of lib/metadata/procedure_attributes.dart (the binary form).
use kernel::ast::{BinarySink, BinarySource};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ProcedureAttributesMetadata {
    pub flags: u32,
    pub methodOrSetterSelectorId: u32,
    pub getterSelectorId: u32,
}

impl ProcedureAttributesMetadata {
    pub const kInvalidSelectorId: u32 = 0;
    pub const methodOrSetterCalledDynamicallyBit: u32 = 1 << 0;
    pub const nonThisUsesBit: u32 = 1 << 1;
    pub const tearOffUsesBit: u32 = 1 << 2;
    pub const thisUsesBit: u32 = 1 << 3;
    pub const getterCalledDynamicallyBit: u32 = 1 << 4;
}

impl Payload for ProcedureAttributesMetadata {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        sink.writeByte(self.flags);
        sink.writeUInt30(self.methodOrSetterSelectorId);
        sink.writeUInt30(self.getterSelectorId);
        Ok(())
    }
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        // Upstream keeps the flags and both ids in one 64-bit field; the
        // byte is masked to its five flags when it is read back.
        let flags = source.readByte()? & ((1 << 5) - 1);
        let methodOrSetterSelectorId = source.readUInt30()?;
        let getterSelectorId = source.readUInt30()?;
        Ok(ProcedureAttributesMetadata {
            flags,
            methodOrSetterSelectorId,
            getterSelectorId,
        })
    }
}

pub const repositoryTag: &str = "vm.procedure-attributes.metadata";

pub fn ProcedureAttributesMetadataRepository() -> Repository<ProcedureAttributesMetadata> {
    Repository::new(repositoryTag)
}
