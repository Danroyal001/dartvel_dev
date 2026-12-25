// Port of lib/src/type_inference/type_schema_environment.dart, as far as it
// is type algebra: `TypeSchemaEnvironment`'s subtype test of schemas
// (`performSubtypeCheck`), `isTop`, its standard bounds (the
// `TypeSchemaStandardBounds` mixin) and the context types of the
// special-cased `int`/`double` operators. Type inference itself
// (`setupGenericTypeInference`, `chooseFinalTypes`, the constraint
// gatherer) is not ported.
use kernel::ast::DartType;
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::{CoreTypes, Nullability};
use kernel::src::types::{Types, TypesHooks};

use super::standard_bounds;
use super::type_schema::isUnknownType;

/// The overrides `TypeSchemaEnvironment` (with `TypeSchemaStandardBounds`)
/// makes to kernel's `Types`.
pub struct TypeSchemaHooks;

impl TypesHooks for TypeSchemaHooks {
    fn performSubtypeCheck(&self, _types: &Types, subtype: &DartType, supertype: &DartType) -> Option<bool> {
        if isUnknownType(subtype) {
            return Some(true);
        }
        let mut unwrappedSupertype = supertype;
        while let DartType::FutureOr { typeArgument, .. } = unwrappedSupertype {
            unwrappedSupertype = typeArgument;
        }
        if isUnknownType(unwrappedSupertype) {
            return Some(true);
        }
        None
    }

    fn getStandardLowerBoundInternal(&self, _types: &Types, type1: &DartType, type2: &DartType) -> Option<DartType> {
        standard_bounds::getStandardLowerBoundInternal(type1, type2)
    }

    fn getStandardUpperBoundInternal(&self, _types: &Types, type1: &DartType, type2: &DartType) -> Option<DartType> {
        standard_bounds::getStandardUpperBoundInternal(type1, type2)
    }

    fn greatestClosureForLowerBound(&self, types: &Types, typeSchema: &DartType) -> DartType {
        standard_bounds::greatestClosureForLowerBound(types, typeSchema)
    }

    fn leastClosureForUpperBound(&self, types: &Types, typeSchema: &DartType) -> DartType {
        standard_bounds::leastClosureForUpperBound(types, typeSchema)
    }
}

/// `new TypeSchemaEnvironment(coreTypes, hierarchy)`: kernel's `Types` with
/// the schema overrides. Its other methods are [TypeSchemaEnvironment]'s.
pub fn newTypeSchemaTypes<'a>(coreTypes: &'a CoreTypes<'a>, hierarchy: &'a ClassHierarchy<'a>) -> Types<'a> {
    let mut types = Types::new(coreTypes, hierarchy);
    types.hooks = Some(Box::new(TypeSchemaHooks));
    types
}

/// `TypeSchemaEnvironment`, over a `Types` made by [newTypeSchemaTypes].
pub struct TypeSchemaEnvironment<'t, 'a> {
    pub types: &'t Types<'a>,
}

impl<'t, 'a> TypeSchemaEnvironment<'t, 'a> {

    /// `isSubtypeOf`.
    pub fn isSubtypeOf(&self, subtype: &DartType, supertype: &DartType) -> bool {
        self.types.isSubtypeOf(subtype, supertype)
    }

    /// `getStandardUpperBound`.
    pub fn getStandardUpperBound(&self, type1: &DartType, type2: &DartType) -> DartType {
        self.types.getStandardUpperBound(type1, type2)
    }

    /// `getStandardLowerBound`.
    pub fn getStandardLowerBound(&self, type1: &DartType, type2: &DartType) -> DartType {
        self.types.getStandardLowerBound(type1, type2)
    }

    /// `TypeSchemaEnvironment.isTop` (over `Types.isTop`: `dynamic`, `void`
    /// or `Object?`).
    pub fn isTop(&self, t: &DartType) -> bool {
        if isUnknownType(t) {
            return true;
        }
        let objectNullable = self.types.rawType(self.types.coreTypes.objectClass, Nullability::nullable);
        matches!(t, DartType::Dynamic | DartType::Void) || self.types.scope.equal(t, &objectNullable)
    }

    fn nonNullable(&self, class: kernel::ast::CnId) -> DartType {
        self.types.rawType(class, Nullability::nonNullable)
    }

    /// `getContextTypeOfSpecialCasedBinaryOperator`.
    pub fn getContextTypeOfSpecialCasedBinaryOperator(&self, contextType: &DartType, type1: &DartType, type2: &DartType) -> DartType {
        let num = self.nonNullable(self.types.coreTypes.numClass);
        let int = self.nonNullable(self.types.coreTypes.intClass);
        let double = self.nonNullable(self.types.coreTypes.doubleClass);
        if !matches!(contextType, DartType::Never { .. }) && !matches!(type1, DartType::Never { .. }) && self.isSubtypeOf(type1, &num) {
            if self.isSubtypeOf(&int, contextType) && !self.isSubtypeOf(&num, contextType) && self.isSubtypeOf(type1, &int) {
                return int;
            } else if self.isSubtypeOf(&double, contextType) && !self.isSubtypeOf(&num, contextType) && !self.isSubtypeOf(type1, &double) {
                return double;
            } else {
                return num;
            }
        }
        type2.clone()
    }

    /// `getContextTypeOfSpecialCasedTernaryOperator`.
    pub fn getContextTypeOfSpecialCasedTernaryOperator(&self, contextType: &DartType, receiverType: &DartType, operandType: &DartType) -> DartType {
        let num = self.nonNullable(self.types.coreTypes.numClass);
        let int = self.nonNullable(self.types.coreTypes.intClass);
        let double = self.nonNullable(self.types.coreTypes.doubleClass);
        if !matches!(receiverType, DartType::Never { .. }) && self.isSubtypeOf(receiverType, &num) {
            if self.isSubtypeOf(&int, contextType) && !self.isSubtypeOf(&num, contextType) && self.isSubtypeOf(receiverType, &int) {
                return int;
            } else if self.isSubtypeOf(&double, contextType) && !self.isSubtypeOf(&num, contextType) && self.isSubtypeOf(receiverType, &double) {
                return double;
            } else {
                return num;
            }
        }
        operandType.clone()
    }
}
