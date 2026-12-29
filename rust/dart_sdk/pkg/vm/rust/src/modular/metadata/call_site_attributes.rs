// Port of lib/modular/metadata/call_site_attributes.dart.
use kernel::ast::{BinarySink, BinarySource, DartType};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

#[derive(Debug, Clone, PartialEq)]
pub struct CallSiteAttributesMetadata {
    pub receiverType: DartType,
}

impl Payload for CallSiteAttributesMetadata {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        sink.writeDartType(&self.receiverType)
    }
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        Ok(CallSiteAttributesMetadata {
            receiverType: source.readDartType()?,
        })
    }
}

pub const repositoryTag: &str = "vm.call-site-attributes.metadata";

pub fn CallSiteAttributesMetadataRepository() -> Repository<CallSiteAttributesMetadata> {
    Repository::new(repositoryTag)
}
