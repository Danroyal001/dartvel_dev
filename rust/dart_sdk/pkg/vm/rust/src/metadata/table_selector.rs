// Port of lib/metadata/table_selector.dart.
use kernel::ast::{BinarySink, BinarySource};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

/// `TableSelectorInfo`: its flags and call count, as one UInt30.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct TableSelectorInfo {
    pub flagsAndCallCount: u32,
}

impl TableSelectorInfo {
    pub const calledOnNullBit: u32 = 1 << 0;
    pub const tornOffBit: u32 = 1 << 1;
    pub const callCountShift: u32 = 2;
}

#[derive(Debug, Clone, PartialEq, Default)]
pub struct TableSelectorMetadata {
    pub selectors: Vec<TableSelectorInfo>,
}

impl Payload for TableSelectorMetadata {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        sink.writeUInt30(self.selectors.len() as u32);
        for selector in &self.selectors {
            sink.writeUInt30(selector.flagsAndCallCount);
        }
        Ok(())
    }
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        let length = source.readUInt30()?;
        let mut selectors = Vec::new();
        for _ in 0..length {
            selectors.push(TableSelectorInfo {
                flagsAndCallCount: source.readUInt30()?,
            });
        }
        Ok(TableSelectorMetadata { selectors })
    }
}

pub const repositoryTag: &str = "vm.table-selector.metadata";

pub fn TableSelectorMetadataRepository() -> Repository<TableSelectorMetadata> {
    Repository::new(repositoryTag)
}
