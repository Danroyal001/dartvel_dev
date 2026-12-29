// Port of lib/metadata/obfuscation_prohibitions.dart.
use kernel::ast::{BinarySink, BinarySource, StrId};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

#[derive(Debug, Clone, PartialEq)]
pub struct ObfuscationProhibitionsMetadata {
    /// `protectedNames` (a set upstream; read and written in its order).
    pub protectedNames: Vec<StrId>,
}

impl Payload for ObfuscationProhibitionsMetadata {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        sink.writeUInt32(self.protectedNames.len() as u32);
        for &name in &self.protectedNames {
            sink.writeStringReference(name);
        }
        Ok(())
    }
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        let length = source.readUint32()?;
        let mut protectedNames: Vec<StrId> = Vec::new();
        for _ in 0..length {
            let name = source.readStringReference()?;
            // A `Set<String>`: a name read again keeps its first place.
            if !protectedNames.contains(&name) {
                protectedNames.push(name);
            }
        }
        Ok(ObfuscationProhibitionsMetadata { protectedNames })
    }
}

pub const repositoryTag: &str = "vm.obfuscation-prohibitions.metadata";

pub fn ObfuscationProhibitionsMetadataRepository() -> Repository<ObfuscationProhibitionsMetadata> {
    Repository::new(repositoryTag)
}
