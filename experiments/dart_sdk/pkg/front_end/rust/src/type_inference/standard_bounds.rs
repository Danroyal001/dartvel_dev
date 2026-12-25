// Port of lib/src/type_inference/standard_bounds.dart:
// `TypeSchemaStandardBounds`, the standard bounds of type schemas (the
// unknown type is the identity of both bounds, and the subtype tests in
// them run on closures of the schemas). It overrides kernel's
// `StandardBounds` through `kernel::src::types::TypesHooks`.
use kernel::ast::DartType;
use kernel::core_types::Nullability;
use kernel::src::types::Types;

use super::type_schema::isUnknownType;
use super::type_schema_elimination::{greatestClosure, leastClosure};

/// `TypeSchemaStandardBounds.greatestClosureForLowerBound`.
pub fn greatestClosureForLowerBound(types: &Types, typeSchema: &DartType) -> DartType {
    let top = types.rawType(types.coreTypes.objectClass, Nullability::nullable);
    greatestClosure(&types.scope, typeSchema, &top)
}

/// `TypeSchemaStandardBounds.leastClosureForUpperBound`.
pub fn leastClosureForUpperBound(types: &Types, typeSchema: &DartType) -> DartType {
    let top = types.rawType(types.coreTypes.objectClass, Nullability::nullable);
    leastClosure(&types.scope, typeSchema, &top)
}

/// `TypeSchemaStandardBounds.getStandardLowerBoundInternal`'s own cases.
pub fn getStandardLowerBoundInternal(type1: &DartType, type2: &DartType) -> Option<DartType> {
    if isUnknownType(type1) {
        return Some(type2.clone());
    }
    if isUnknownType(type2) {
        return Some(type1.clone());
    }
    None
}

/// `TypeSchemaStandardBounds.getStandardUpperBoundInternal`'s own cases.
pub fn getStandardUpperBoundInternal(type1: &DartType, type2: &DartType) -> Option<DartType> {
    getStandardLowerBoundInternal(type1, type2)
}
