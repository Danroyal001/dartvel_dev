// Port of lib/metadata/inferred_type.dart.
use kernel::ast::{BinarySink, BinarySource, ConstId, DartType, Ref};
use kernel::binary::ast_from_binary::ParseError;
use kernel::binary::ast_to_binary::WriteError;

use crate::metadata::{Payload, Repository};

#[derive(Debug, Clone, PartialEq)]
pub struct InferredType {
    pub flags: u32,
    /// The inferred `InterfaceType` (`flagHasType`).
    pub dartType: Option<DartType>,
    pub constantValue: Option<ConstId>,
    /// `closureMember.reference` and `closureId` (`flagClosure`).
    pub closureMember: Ref,
    pub closureId: u32,
}

impl InferredType {
    pub const flagNullable: u32 = 1 << 0;
    pub const flagInt: u32 = 1 << 1;
    pub const flagSkipCheck: u32 = 1 << 2;
    pub const flagConstant: u32 = 1 << 3;
    pub const flagReceiverNotInt: u32 = 1 << 4;
    pub const flagClosure: u32 = 1 << 5;
    pub const flagHasType: u32 = 1 << 6;
    pub const flagExactClass: u32 = 1 << 7;
    pub const flagExactType: u32 = 1 << 8;
}

impl Payload for InferredType {
    fn writeToBinary(&self, sink: &mut dyn BinarySink) -> Result<(), WriteError> {
        let flags = self.flags;
        sink.writeUInt30(flags);
        if flags & Self::flagHasType != 0 {
            sink.writeDartType(self.dartType.as_ref().expect("flagHasType without a type"))?;
        }
        if flags & Self::flagConstant != 0 {
            sink.writeConstantReference(self.constantValue.expect("flagConstant without a constant"));
        }
        if flags & Self::flagClosure != 0 {
            sink.writeNullAllowedCanonicalNameReference(self.closureMember);
            sink.writeUInt30(self.closureId);
        }
        Ok(())
    }
    fn readFromBinary(source: &mut dyn BinarySource) -> Result<Self, ParseError> {
        let flags = source.readUInt30()?;
        let dartType = if flags & Self::flagHasType != 0 {
            Some(source.readDartType()?)
        } else {
            None
        };
        let constantValue = if flags & Self::flagConstant != 0 {
            Some(source.readConstantReference()?)
        } else {
            None
        };
        let (closureMember, closureId) = if flags & Self::flagClosure != 0 {
            let member = source.readNullableCanonicalNameReference()?;
            (member, source.readUInt30()?)
        } else {
            (None, 0)
        };
        Ok(InferredType {
            flags,
            dartType,
            constantValue,
            closureMember,
            closureId,
        })
    }
}

pub const repositoryTag: &str = "vm.inferred-type.metadata";
pub const argTypeRepositoryTag: &str = "vm.inferred-arg-type.metadata";
pub const returnTypeRepositoryTag: &str = "vm.inferred-return-type.metadata";

pub fn InferredTypeMetadataRepository() -> Repository<InferredType> {
    Repository::new(repositoryTag)
}

pub fn InferredArgTypeMetadataRepository() -> Repository<InferredType> {
    Repository::new(argTypeRepositoryTag)
}

pub fn InferredReturnTypeMetadataRepository() -> Repository<InferredType> {
    Repository::new(returnTypeRepositoryTag)
}
