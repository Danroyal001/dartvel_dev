// Port of lib/src/norm.dart: `norm`, the type normalization of the
// language specification (NORM).
use crate::ast::*;
use crate::core_types::Nullability;
use crate::src::ast::types::{Scope, Variance, neverFromNullability};
use crate::src::replacement_visitor::{ReplacementVisitor, defaultVisitInterfaceType};
use crate::src::types::Types;

/// `norm`.
pub fn norm(types: &Types, ty: &DartType) -> DartType {
    Norm { types }.visit(&types.scope, ty, Variance::covariant).unwrap_or_else(|| ty.clone())
}

/// `normSupertype`.
pub fn normSupertype(types: &Types, supertype: &Supertype) -> Supertype {
    if supertype.typeArguments.is_empty() {
        return supertype.clone();
    }
    let mut visitor = Norm { types };
    let mut typeArguments: Option<Vec<DartType>> = None;
    for (i, t) in supertype.typeArguments.iter().enumerate() {
        if let Some(a) = visitor.visit(&types.scope, t, Variance::covariant) {
            typeArguments.get_or_insert_with(|| supertype.typeArguments.clone())[i] = a;
        }
    }
    match typeArguments {
        None => supertype.clone(),
        // `new Supertype(classNode, typeArguments)`.
        Some(args) => Supertype { nullability: Nullability::nonNullable, className: supertype.className, typeArguments: args },
    }
}

/// `_Norm`.
struct Norm<'t, 'a> {
    types: &'t Types<'a>,
}

impl Norm<'_, '_> {
    /// `normalizesToNever`.
    fn normalizesToNever(&self, ty: &DartType) -> bool {
        let scope = &self.types.scope;
        match ty {
            DartType::Never { nullability } => *nullability == Nullability::nonNullable,
            DartType::TypeParameter { parameter, .. } if !scope.isStructural(*parameter) => self.normalizesToNever(&scope.bound(*parameter)),
            DartType::Intersection { right, .. } => self.normalizesToNever(right),
            _ => false,
        }
    }

    fn parameterType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let DartType::TypeParameter { parameter, .. } = node else { unreachable!() };
        if self.normalizesToNever(&scope.bound(*parameter)) {
            let result = neverFromNullability(scope.nullability(node));
            return Some(self.visit(scope, &result, variance).unwrap_or(result));
        }
        None
    }
}

impl ReplacementVisitor for Norm<'_, '_> {
    fn visitInterfaceType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        defaultVisitInterfaceType(self, scope, node, variance).map(|t| scope.withDeclaredNullability(&t, scope.nullability(node)))
    }

    fn visitFutureOrType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let types = self.types;
        let DartType::FutureOr { typeArgument, .. } = node else { unreachable!() };
        let typeArgument = self.visit(scope, typeArgument, variance).unwrap_or_else(|| (**typeArgument).clone());
        let nodeNullability = scope.nullability(node);
        if types.isTop(&typeArgument) {
            return Some(typeArgument);
        }
        if let DartType::Interface { classReference, .. } = &typeArgument {
            if *classReference == types.coreTypes.objectClass && scope.nullability(&typeArgument) == Nullability::nonNullable {
                return Some(scope.withDeclaredNullability(&typeArgument, nodeNullability));
            }
        }
        if matches!(typeArgument, DartType::Never { nullability } if nullability == Nullability::nonNullable) {
            return Some(DartType::Interface {
                nullability: nodeNullability,
                classReference: types.coreTypes.futureClass,
                typeArguments: vec![DartType::Never { nullability: Nullability::nonNullable }],
            });
        }
        if types.isNull(&typeArgument) {
            return Some(DartType::Interface {
                nullability: crate::type_algebra::uniteNullabilities(scope.nullability(&typeArgument), nodeNullability),
                classReference: types.coreTypes.futureClass,
                typeArguments: vec![typeArgument],
            });
        }
        Some(DartType::FutureOr { declaredNullability: nodeNullability, typeArgument: Box::new(typeArgument) })
    }

    fn visitTypeParameterType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        self.parameterType(scope, node, variance)
    }

    fn visitStructuralParameterType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        self.parameterType(scope, node, variance)
    }

    fn visitIntersectionType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let types = self.types;
        let DartType::Intersection { left, right } = node else { unreachable!() };
        let visited = self.visit(scope, right, variance);
        let unchanged = visited.is_none();
        let right = visited.unwrap_or_else(|| (**right).clone());
        if matches!(right, DartType::Never { nullability } if nullability == Nullability::nonNullable) {
            return Some(right);
        }
        if types.isTop(&right) {
            return Some((**left).clone());
        }
        let DartType::TypeParameter { parameter: leftParameter, declaredNullability: leftDeclared } = **left else { unreachable!() };
        if let DartType::TypeParameter { parameter, declaredNullability } = right {
            if !scope.isStructural(parameter) && parameter == leftParameter && declaredNullability == leftDeclared {
                return Some((**left).clone());
            }
        }
        let objectNonNullable = types.coreTypes.nonNullableRawType(types.coreTypes.objectClass);
        if scope.equal(&right, &objectNonNullable) && scope.equal(&norm(types, &scope.bound(leftParameter)), &objectNonNullable) {
            return Some((**left).clone());
        }
        if unchanged {
            return None;
        }
        Some(DartType::Intersection { left: left.clone(), right: Box::new(right) })
    }

    fn visitNeverType(&mut self, _scope: &Scope, node: &DartType, _variance: u8) -> Option<DartType> {
        match node {
            DartType::Never { nullability } if *nullability == Nullability::nullable => Some(DartType::Null),
            _ => None,
        }
    }
}
