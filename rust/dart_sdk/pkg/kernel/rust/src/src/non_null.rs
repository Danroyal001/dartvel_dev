// Port of lib/src/non_null.dart: `computeNonNull`, the type `NonNull(T)`.
use crate::ast::*;
use crate::core_types::Nullability;
use crate::src::ast::types::Scope;
use crate::type_algebra::computeTypeWithoutNullabilityMarker;

/// `computeNonNull`.
pub fn computeNonNull(scope: &Scope, ty: &DartType) -> DartType {
    if scope.nullability(ty) == Nullability::nonNullable {
        return ty.clone();
    }
    nonNullVisit(scope, ty).unwrap_or_else(|| ty.clone())
}

/// `_NonNullVisitor`: `None` where the type is its own `NonNull`.
fn nonNullVisit(scope: &Scope, node: &DartType) -> Option<DartType> {
    match node {
        DartType::Dynamic | DartType::Invalid | DartType::Void => None,
        DartType::Function(_) | DartType::Record(_) | DartType::Interface { .. } | DartType::Extension { .. } | DartType::Typedef { .. } => {
            if scope.declaredNullability(node) == Nullability::nonNullable {
                return None;
            }
            Some(scope.withDeclaredNullability(node, Nullability::nonNullable))
        }
        DartType::FutureOr { declaredNullability, typeArgument } => {
            if *declaredNullability == Nullability::nonNullable {
                return None;
            }
            Some(DartType::FutureOr { declaredNullability: Nullability::nonNullable, typeArgument: typeArgument.clone() })
        }
        DartType::Never { nullability } => {
            if *nullability == Nullability::nonNullable {
                return None;
            }
            Some(DartType::Never { nullability: Nullability::nonNullable })
        }
        DartType::Null => Some(DartType::Never { nullability: Nullability::nonNullable }),
        DartType::TypeParameter { parameter, declaredNullability } => {
            if scope.isStructural(*parameter) {
                return None;
            }
            if scope.nullability(node) == Nullability::nonNullable {
                return None;
            }
            let bound = scope.bound(*parameter);
            if scope.nullability(&bound) == Nullability::nonNullable {
                return Some(scope.withDeclaredNullability(node, Nullability::nonNullable));
            }
            match nonNullVisit(scope, &bound) {
                None => {
                    if *declaredNullability == Nullability::undetermined {
                        return None;
                    }
                    Some(scope.withDeclaredNullability(node, Nullability::undetermined))
                }
                Some(bound) => Some(DartType::Intersection { left: Box::new(scope.withDefaultNullability(*parameter)), right: Box::new(bound) }),
            }
        }
        DartType::Intersection { left, right } => {
            if scope.nullability(node) == Nullability::nonNullable {
                return None;
            }
            if scope.nullability(right) == Nullability::nonNullable {
                return Some(scope.withDeclaredNullability(node, Nullability::nonNullable));
            }
            let DartType::TypeParameter { parameter, declaredNullability: leftDeclared } = **left else { unreachable!() };
            match nonNullVisit(scope, right) {
                None => {
                    if leftDeclared == Nullability::undetermined {
                        return None;
                    }
                    Some(DartType::Intersection {
                        left: Box::new(DartType::TypeParameter { declaredNullability: Nullability::undetermined, parameter }),
                        right: right.clone(),
                    })
                }
                Some(newRight) => {
                    if scope.nullability(&newRight) == Nullability::nonNullable {
                        Some(DartType::Intersection { left: Box::new(computeTypeWithoutNullabilityMarker(scope, left)), right: Box::new(newRight) })
                    } else {
                        Some(DartType::Intersection {
                            left: Box::new(DartType::TypeParameter { declaredNullability: Nullability::undetermined, parameter }),
                            right: Box::new(newRight),
                        })
                    }
                }
            }
        }
    }
}
