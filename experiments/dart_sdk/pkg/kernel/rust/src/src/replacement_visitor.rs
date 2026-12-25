// Port of lib/src/replacement_visitor.dart: `ReplacementVisitor`, a type
// visitor that returns `null` (here `None`) when a type is unchanged and a
// new type where something in it was replaced.
//
// Upstream's subclasses override `visit<Kind>Type`; here they implement the
// trait's methods of the same names. `visitTypeParameterType` and
// `visitStructuralParameterType` are upstream's two classes of parameter
// type, told apart by [Scope::isStructural].
use crate::ast::*;
use crate::core_types::Nullability;
use crate::src::ast::types::{Scope, Variance, neverFromNullability, parameterVariance};
use crate::type_algebra::FunctionTypeInstantiator;

pub trait ReplacementVisitor {
    /// `type.accept1(this, variance)`.
    fn visit(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        match node {
            DartType::Function(_) => self.visitFunctionType(scope, node, variance),
            DartType::Record(_) => self.visitRecordType(scope, node, variance),
            DartType::Interface { .. } => self.visitInterfaceType(scope, node, variance),
            DartType::FutureOr { .. } => self.visitFutureOrType(scope, node, variance),
            DartType::Dynamic => self.visitDynamicType(scope, node, variance),
            DartType::Never { .. } => self.visitNeverType(scope, node, variance),
            DartType::Null => self.visitNullType(scope, node, variance),
            DartType::Invalid => None,
            DartType::Void => self.visitVoidType(scope, node, variance),
            DartType::TypeParameter { parameter, .. } => {
                if scope.isStructural(*parameter) {
                    self.visitStructuralParameterType(scope, node, variance)
                } else {
                    self.visitTypeParameterType(scope, node, variance)
                }
            }
            DartType::Intersection { .. } => self.visitIntersectionType(scope, node, variance),
            _ if crate::src::ast::types::isAuxiliaryType(node) => self.visitAuxiliaryType(scope, node, variance),
            DartType::Typedef { .. } => self.visitTypedefType(scope, node, variance),
            DartType::Extension { .. } => self.visitExtensionType(scope, node, variance),
        }
    }

    fn visitNullability(&mut self, _scope: &Scope, _node: &DartType) -> Option<u8> {
        None
    }

    /// `visitAuxiliaryType` (front_end's `UnknownType`; see
    /// `src::ast::types::auxiliaryType`).
    fn visitAuxiliaryType(&mut self, _scope: &Scope, _node: &DartType, _variance: u8) -> Option<DartType> {
        None
    }

    fn visitDynamicType(&mut self, _scope: &Scope, _node: &DartType, _variance: u8) -> Option<DartType> {
        None
    }

    fn visitVoidType(&mut self, _scope: &Scope, _node: &DartType, _variance: u8) -> Option<DartType> {
        None
    }

    fn visitNullType(&mut self, _scope: &Scope, _node: &DartType, _variance: u8) -> Option<DartType> {
        None
    }

    fn visitFunctionType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        defaultVisitFunctionType(self, scope, node, variance)
    }

    fn visitRecordType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let DartType::Record(r) = node else { unreachable!() };
        let newNullability = self.visitNullability(scope, node);
        let mut newPositional: Option<Vec<DartType>> = None;
        for (i, t) in r.positional.iter().enumerate() {
            if let Some(newType) = self.visit(scope, t, variance) {
                newPositional.get_or_insert_with(|| r.positional.clone())[i] = newType;
            }
        }
        let mut newNamed: Option<Vec<NamedType>> = None;
        for (i, n) in r.named.iter().enumerate() {
            if let Some(newType) = self.visit(scope, &n.r#type, variance) {
                newNamed.get_or_insert_with(|| r.named.clone())[i] = NamedType { name: n.name, r#type: newType, isRequired: n.isRequired };
            }
        }
        if newNullability.is_none() && newPositional.is_none() && newNamed.is_none() {
            return None;
        }
        Some(DartType::Record(Box::new(RecordType {
            positional: newPositional.unwrap_or_else(|| r.positional.clone()),
            named: newNamed.unwrap_or_else(|| r.named.clone()),
            // `newNullability ?? node.nullability`.
            nullability: newNullability.unwrap_or(r.nullability),
        })))
    }

    fn visitInterfaceType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        defaultVisitInterfaceType(self, scope, node, variance)
    }

    fn visitFutureOrType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        defaultVisitFutureOrType(self, scope, node, variance)
    }

    fn visitNeverType(&mut self, scope: &Scope, node: &DartType, _variance: u8) -> Option<DartType> {
        self.visitNullability(scope, node).map(neverFromNullability)
    }

    fn visitTypeParameterType(&mut self, scope: &Scope, node: &DartType, _variance: u8) -> Option<DartType> {
        let DartType::TypeParameter { parameter, .. } = node else { unreachable!() };
        self.visitNullability(scope, node).map(|n| DartType::TypeParameter { declaredNullability: n, parameter: *parameter })
    }

    fn visitStructuralParameterType(&mut self, scope: &Scope, node: &DartType, _variance: u8) -> Option<DartType> {
        let DartType::TypeParameter { parameter, .. } = node else { unreachable!() };
        self.visitNullability(scope, node).map(|n| DartType::TypeParameter { declaredNullability: n, parameter: *parameter })
    }

    fn visitIntersectionType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let DartType::Intersection { left, right } = node else { unreachable!() };
        let newLeft = self.visit(scope, left, variance);
        let newRight = self.visit(scope, right, variance);
        if newLeft.is_none() && newRight.is_none() {
            return None;
        }
        Some(DartType::Intersection {
            left: Box::new(newLeft.unwrap_or_else(|| (**left).clone())),
            right: Box::new(newRight.unwrap_or_else(|| (**right).clone())),
        })
    }

    fn visitTypedefType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let DartType::Typedef { nullability, typedefReference, typeArguments } = node else { unreachable!() };
        let newNullability = self.visitNullability(scope, node);
        let typedef = scope.index.typedef(typedefReference.expect("typedef reference")).expect("typedef");
        let mut newTypeArguments: Option<Vec<DartType>> = None;
        for (i, t) in typeArguments.iter().enumerate() {
            let v = Variance::combine(variance, parameterVariance(&typedef.typeParameters[i]));
            if let Some(s) = self.visit(scope, t, v) {
                newTypeArguments.get_or_insert_with(|| typeArguments.clone())[i] = s;
            }
        }
        if newNullability.is_none() && newTypeArguments.is_none() {
            return None;
        }
        Some(DartType::Typedef {
            nullability: newNullability.unwrap_or(*nullability),
            typedefReference: *typedefReference,
            typeArguments: newTypeArguments.unwrap_or_else(|| typeArguments.clone()),
        })
    }

    fn visitExtensionType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let DartType::Extension { declaredNullability, extensionTypeDeclarationReference, typeArguments, .. } = node else {
            unreachable!()
        };
        let newNullability = self.visitNullability(scope, node);
        let declaration = scope.index.extensionType(*extensionTypeDeclarationReference).expect("extension type declaration");
        let mut newTypeArguments: Option<Vec<DartType>> = None;
        for (i, t) in typeArguments.iter().enumerate() {
            let v = Variance::combine(variance, parameterVariance(&declaration.typeParameters[i]));
            if let Some(s) = self.visit(scope, t, v) {
                newTypeArguments.get_or_insert_with(|| typeArguments.clone())[i] = s;
            }
        }
        if newNullability.is_none() && newTypeArguments.is_none() {
            return None;
        }
        Some(scope.newExtensionType(
            *extensionTypeDeclarationReference,
            newNullability.unwrap_or(*declaredNullability),
            newTypeArguments.unwrap_or_else(|| typeArguments.clone()),
        ))
    }
}

/// `ReplacementVisitor.visitInterfaceType` (for overrides that call
/// `super`).
pub fn defaultVisitInterfaceType<V: ReplacementVisitor + ?Sized>(
    visitor: &mut V,
    scope: &Scope,
    node: &DartType,
    variance: u8,
) -> Option<DartType> {
    let DartType::Interface { nullability, classReference, typeArguments } = node else { unreachable!() };
    let newNullability = visitor.visitNullability(scope, node);
    let mut newTypeArguments: Option<Vec<DartType>> = None;
    for (i, t) in typeArguments.iter().enumerate() {
        if let Some(s) = visitor.visit(scope, t, variance) {
            newTypeArguments.get_or_insert_with(|| typeArguments.clone())[i] = s;
        }
    }
    if newNullability.is_none() && newTypeArguments.is_none() {
        return None;
    }
    Some(DartType::Interface {
        nullability: newNullability.unwrap_or(*nullability),
        classReference: *classReference,
        typeArguments: newTypeArguments.unwrap_or_else(|| typeArguments.clone()),
    })
}

/// `ReplacementVisitor.visitFunctionType` (for overrides that call
/// `super`).
pub fn defaultVisitFunctionType<V: ReplacementVisitor + ?Sized>(
    visitor: &mut V,
    scope: &Scope,
    node: &DartType,
    variance: u8,
) -> Option<DartType> {
    let DartType::Function(f) = node else { unreachable!() };
    let newNullability = visitor.visitNullability(scope, node);
    // The new parameters, by index (`newTypeParameters`).
    let mut newTypeParameters: Option<Vec<TypeParamId>> = None;
    for (i, typeParameter) in f.typeParameters.iter().enumerate() {
        let bound = scope.bound(typeParameter.id);
        let defaultType = scope.parameter(typeParameter.id).defaultType.clone();
        let newBound = visitor.visit(scope, &bound, Variance::combine(variance, Variance::invariant));
        let newDefaultType = visitor.visit(scope, &defaultType, Variance::combine(variance, Variance::invariant));
        if newBound.is_some() || newDefaultType.is_some() {
            let list = newTypeParameters.get_or_insert_with(|| f.typeParameters.iter().map(|p| p.id).collect());
            // `new StructuralParameter(name, bound, defaultType)`: flags and
            // variance are not copied.
            let template = TypeParameter { flags: 0, variance: legacyMarker(), ..(*scope.parameter(typeParameter.id)).clone() };
            list[i] = scope.newParameter(&template, newBound.unwrap_or(bound), newDefaultType.unwrap_or(defaultType), true);
        }
    }
    let mut instantiator: Option<FunctionTypeInstantiator> = None;
    if let Some(ids) = &mut newTypeParameters {
        let old: Vec<TypeParamId> = f.typeParameters.iter().map(|p| p.id).collect();
        // Upstream keeps an unchanged parameter's node in the new list and
        // then assigns its `bound` below, which changes the input type's
        // parameter too. Here the unchanged ones are copied (flags and
        // variance kept, as on the shared node) so the input stays as it
        // was; the result is the same type.
        for (i, id) in ids.iter_mut().enumerate() {
            if *id == old[i] {
                let original = scope.parameter(*id);
                *id = scope.newParameter(&original, original.bound.clone(), original.defaultType.clone(), true);
            }
        }
        // `withDefaultNullability` reads each bound before it is
        // substituted, as upstream's list is built before the loop.
        let typeParameterTypes: Vec<DartType> = ids.iter().map(|id| scope.withDefaultNullability(*id)).collect();
        let inst = FunctionTypeInstantiator::fromIterables(&old, typeParameterTypes);
        for id in ids.iter() {
            let bound = scope.bound(*id);
            let substituted = inst.substitute(scope, &bound);
            scope.setBound(*id, substituted);
        }
        instantiator = Some(inst);
    }
    let visitType = |visitor: &mut V, t: &DartType, v: u8| -> Option<DartType> {
        let result = visitor.visit(scope, t, v);
        match &instantiator {
            Some(inst) => Some(inst.substitute(scope, result.as_ref().unwrap_or(t))),
            None => result,
        }
    };
    let newReturnType = visitType(visitor, &f.returnType, variance);
    let mut newPositionalParameters: Option<Vec<DartType>> = None;
    for (i, t) in f.positionalParameters.iter().enumerate() {
        if let Some(newType) = visitType(visitor, t, Variance::combine(variance, Variance::contravariant)) {
            newPositionalParameters.get_or_insert_with(|| f.positionalParameters.clone())[i] = newType;
        }
    }
    let mut newNamedParameters: Option<Vec<NamedType>> = None;
    for (i, n) in f.namedParameters.iter().enumerate() {
        if let Some(newType) = visitType(visitor, &n.r#type, Variance::combine(variance, Variance::contravariant)) {
            newNamedParameters.get_or_insert_with(|| f.namedParameters.clone())[i] =
                NamedType { name: n.name, r#type: newType, isRequired: n.isRequired };
        }
    }
    if newNullability.is_none() && newReturnType.is_none() && newPositionalParameters.is_none() && newNamedParameters.is_none() {
        return None;
    }
    let typeParameters = match newTypeParameters {
        Some(ids) => scope.parameters(&ids),
        None => f.typeParameters.clone(),
    };
    Some(DartType::Function(Box::new(FunctionType {
        nullability: newNullability.unwrap_or(f.nullability),
        typeParameters,
        requiredParameterCount: f.requiredParameterCount,
        positionalParameters: newPositionalParameters.unwrap_or_else(|| f.positionalParameters.clone()),
        namedParameters: newNamedParameters.unwrap_or_else(|| f.namedParameters.clone()),
        returnType: Box::new(newReturnType.unwrap_or_else(|| (*f.returnType).clone())),
    })))
}

/// A new `StructuralParameter`'s variance (`null`: legacy covariant).
fn legacyMarker() -> u8 {
    crate::src::ast::types::legacyCovariantSerializationMarker
}

/// `ReplacementVisitor.visitFutureOrType` (for overrides that call `super`).
pub fn defaultVisitFutureOrType<V: ReplacementVisitor + ?Sized>(
    visitor: &mut V,
    scope: &Scope,
    node: &DartType,
    variance: u8,
) -> Option<DartType> {
    let DartType::FutureOr { declaredNullability, typeArgument } = node else { unreachable!() };
    let newNullability = visitor.visitNullability(scope, node);
    let newTypeArgument = visitor.visit(scope, typeArgument, variance);
    if newNullability.is_none() && newTypeArgument.is_none() {
        return None;
    }
    let newTypeArgument = newTypeArgument.unwrap_or_else(|| (**typeArgument).clone());
    let newNullability = newNullability.unwrap_or(*declaredNullability);
    let adjustedNullability = if newNullability == Nullability::undetermined {
        if scope.nullability(&newTypeArgument) == Nullability::undetermined {
            Nullability::undetermined
        } else {
            Nullability::nonNullable
        }
    } else {
        newNullability
    };
    Some(DartType::FutureOr { declaredNullability: adjustedNullability, typeArgument: Box::new(newTypeArgument) })
}
