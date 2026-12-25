// Port of lib/src/type_inference/type_schema_elimination.dart:
// `greatestClosure` and `leastClosure` of a type schema
// (`_TypeSchemaEliminationVisitor`).
use kernel::ast::DartType;
use kernel::core_types::Nullability;
use kernel::src::ast::types::{Scope, Variance};
use kernel::src::replacement_visitor::ReplacementVisitor;

use super::type_schema::isUnknownType;

/// `greatestClosure`.
pub fn greatestClosure(scope: &Scope, schema: &DartType, topType: &DartType) -> DartType {
    run(scope, schema, false, topType)
}

/// `leastClosure` (its top type is `Object?`).
pub fn leastClosure(scope: &Scope, schema: &DartType, objectNullableRawType: &DartType) -> DartType {
    run(scope, schema, true, objectNullableRawType)
}

/// `_TypeSchemaEliminationVisitor`.
struct TypeSchemaEliminationVisitor<'t> {
    topType: &'t DartType,
}

impl ReplacementVisitor for TypeSchemaEliminationVisitor<'_> {
    fn visitAuxiliaryType(&mut self, _scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let computeLeastClosure = variance == Variance::covariant;
        if isUnknownType(node) {
            return Some(if computeLeastClosure { DartType::Never { nullability: Nullability::nonNullable } } else { self.topType.clone() });
        }
        panic!("Unsupported auxiliary type");
    }
}

/// `_TypeSchemaEliminationVisitor.run`.
fn run(scope: &Scope, schema: &DartType, computeLeastClosure: bool, topType: &DartType) -> DartType {
    let mut visitor = TypeSchemaEliminationVisitor { topType };
    let variance = if computeLeastClosure { Variance::covariant } else { Variance::contravariant };
    visitor.visit(scope, schema, variance).unwrap_or_else(|| schema.clone())
}
