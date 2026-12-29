// Port of lib/metadata/unboxing_info.dart (the binary form).
use kernel::ast::{BinarySink, BinarySource, StrId};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

/// `UnboxingKind`, by index.
#[allow(non_camel_case_types)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UnboxingKind {
    boxed = 0,
    int = 1,
    double = 2,
    record = 3,
    unknown = 4,
}

/// `RecordShape`'s binary form (types.dart): positional count and names.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RecordShapeData {
    pub numPositionalFields: u32,
    pub namedFields: Vec<StrId>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct UnboxingType {
    pub kind: UnboxingKind,
    pub recordShape: Option<RecordShapeData>,
}

impl UnboxingType {
    pub const kBoxed: UnboxingType = UnboxingType {
        kind: UnboxingKind::boxed,
        recordShape: None,
    };

    fn writeToBinary(&self, sink: &mut dyn BinarySink) {
        sink.writeUInt30(self.kind as u32);
        if self.kind == UnboxingKind::record {
            let shape = self.recordShape.as_ref().expect("a record without its shape");
            sink.writeUInt30(shape.numPositionalFields);
            sink.writeUInt30(shape.namedFields.len() as u32);
            for &name in &shape.namedFields {
                sink.writeStringReference(name);
            }
        }
    }

    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        let index = source.readUInt30()?;
        let kind = match index {
            0 => UnboxingKind::boxed,
            1 => UnboxingKind::int,
            2 => UnboxingKind::double,
            3 => UnboxingKind::record,
            4 => UnboxingKind::unknown,
            _ => {
                return Err(ParseError {
                    message: format!("RangeError (index): Index out of range: index should be less than 5: {index}"),
                    byteIndex: 0,
                });
            }
        };
        let recordShape = if kind == UnboxingKind::record {
            let numPositionalFields = source.readUInt30()?;
            let count = source.readUInt30()?;
            let mut namedFields = Vec::new();
            for _ in 0..count {
                namedFields.push(source.readStringReference()?);
            }
            Some(RecordShapeData {
                numPositionalFields,
                namedFields,
            })
        } else {
            None
        };
        Ok(UnboxingType { kind, recordShape })
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct UnboxingInfoMetadata {
    pub argsInfo: Vec<UnboxingType>,
    pub returnInfo: UnboxingType,
    pub mustUseStackCallingConvention: bool,
    pub hasOverridesWithLessDirectParameters: bool,
}

impl UnboxingInfoMetadata {
    const mustUseStackCallingConventionFlag: u32 = 1 << 0;
    const hasUnboxedParameterOrReturnValueFlag: u32 = 1 << 1;
    const hasOverridesWithLessDirectParametersFlag: u32 = 1 << 2;

    pub fn hasUnboxedParameterOrReturnValue(&self) -> bool {
        self.returnInfo != UnboxingType::kBoxed || self.argsInfo.iter().any(|a| *a != UnboxingType::kBoxed)
    }
}

impl Payload for UnboxingInfoMetadata {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        sink.writeUInt30(self.argsInfo.len() as u32);
        let flags = (if self.mustUseStackCallingConvention { Self::mustUseStackCallingConventionFlag } else { 0 })
            | (if self.hasUnboxedParameterOrReturnValue() { Self::hasUnboxedParameterOrReturnValueFlag } else { 0 })
            | (if self.hasOverridesWithLessDirectParameters {
                Self::hasOverridesWithLessDirectParametersFlag
            } else {
                0
            });
        sink.writeByte(flags);
        if flags & Self::hasUnboxedParameterOrReturnValueFlag != 0 {
            for arg in &self.argsInfo {
                arg.writeToBinary(sink);
            }
            self.returnInfo.writeToBinary(sink);
        }
        Ok(())
    }
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        let argsLen = source.readUInt30()?;
        let mut result = UnboxingInfoMetadata {
            argsInfo: vec![UnboxingType::kBoxed; argsLen as usize],
            returnInfo: UnboxingType::kBoxed,
            mustUseStackCallingConvention: false,
            hasOverridesWithLessDirectParameters: false,
        };
        let flags = source.readByte()?;
        result.mustUseStackCallingConvention = flags & Self::mustUseStackCallingConventionFlag != 0;
        result.hasOverridesWithLessDirectParameters = flags & Self::hasOverridesWithLessDirectParametersFlag != 0;
        if flags & Self::hasUnboxedParameterOrReturnValueFlag != 0 {
            for i in 0..result.argsInfo.len() {
                result.argsInfo[i] = UnboxingType::readFromBinary(source)?;
            }
            result.returnInfo = UnboxingType::readFromBinary(source)?;
        }
        Ok(result)
    }
}

pub const repositoryTag: &str = "vm.unboxing-info.metadata";

pub fn UnboxingInfoMetadataRepository() -> Repository<UnboxingInfoMetadata> {
    Repository::new(repositoryTag)
}
