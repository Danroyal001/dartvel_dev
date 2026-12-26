// Port of lib/metadata/loading_units.dart.
use kernel::ast::{BinarySink, BinarySource, StrId};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

#[derive(Debug, Clone, PartialEq)]
pub struct LoadingUnit {
    pub id: u32,
    pub parentId: u32,
    pub libraryUris: Vec<StrId>,
}

#[derive(Debug, Clone, PartialEq)]
pub struct LoadingUnitsMetadata {
    pub loadingUnits: Vec<LoadingUnit>,
}

impl Payload for LoadingUnitsMetadata {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        sink.writeUInt30(self.loadingUnits.len() as u32);
        for unit in &self.loadingUnits {
            sink.writeUInt30(unit.id);
            sink.writeUInt30(unit.parentId);
            sink.writeUInt30(unit.libraryUris.len() as u32);
            for &uri in &unit.libraryUris {
                sink.writeStringReference(uri);
            }
        }
        Ok(())
    }
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        let length = source.readUInt30()?;
        let mut loadingUnits = Vec::new();
        for _ in 0..length {
            let id = source.readUInt30()?;
            let parentId = source.readUInt30()?;
            let count = source.readUInt30()?;
            let mut libraryUris = Vec::new();
            for _ in 0..count {
                libraryUris.push(source.readStringReference()?);
            }
            loadingUnits.push(LoadingUnit {
                id,
                parentId,
                libraryUris,
            });
        }
        Ok(LoadingUnitsMetadata { loadingUnits })
    }
}

pub const repositoryTag: &str = "vm.loading-units.metadata";

pub fn LoadingUnitsMetadataRepository() -> Repository<LoadingUnitsMetadata> {
    Repository::new(repositoryTag)
}
