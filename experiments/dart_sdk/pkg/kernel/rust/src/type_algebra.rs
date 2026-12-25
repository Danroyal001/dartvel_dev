// Port of lib/type_algebra.dart, as far as the type-flow summary collector
// needs it: `Substitution.fromPairs` and `substituteType`, with the
// nullability rules of lib/src/ast/types.dart it relies on (`nullability`,
// `withDeclaredNullability`, `combineNullabilitiesForSubstitution`).
//
// Upstream gives a substituted function type fresh structural parameters;
// here they keep their ids (no type here is compared by parameter identity
// across a substitution).
use std::collections::HashMap;

use crate::ast::*;
use crate::core_types::Nullability;
use crate::reference_index::NodeIndex;

/// `combineNullabilitiesForSubstitution`.
pub fn combineNullabilitiesForSubstitution(inner: u8, outer: u8) -> u8 {
    if inner == Nullability::nullable || outer == Nullability::nullable {
        return Nullability::nullable;
    }
    inner
}

/// `uniteNullabilities`.
pub fn uniteNullabilities(a: u8, b: u8) -> u8 {
    if a == Nullability::nullable || b == Nullability::nullable {
        return Nullability::nullable;
    }
    if a == Nullability::undetermined || b == Nullability::undetermined {
        return Nullability::undetermined;
    }
    Nullability::nonNullable
}

/// `DartType.declaredNullability`.
pub fn declaredNullability(ty: &DartType) -> u8 {
    match ty {
        DartType::Never { nullability } => *nullability,
        DartType::Invalid | DartType::Dynamic | DartType::Void | DartType::Null => Nullability::nullable,
        DartType::Interface { nullability, .. } | DartType::Typedef { nullability, .. } => *nullability,
        DartType::Function(f) => f.nullability,
        DartType::Record(r) => r.nullability,
        DartType::TypeParameter { declaredNullability, .. }
        | DartType::Extension { declaredNullability, .. }
        | DartType::FutureOr { declaredNullability, .. } => *declaredNullability,
        DartType::Intersection { left, .. } => declaredNullability(left),
    }
}

/// `DartType.nullability`.
pub fn nullability(ty: &DartType, index: &NodeIndex) -> u8 {
    match ty {
        DartType::FutureOr { declaredNullability, typeArgument } => {
            uniteNullabilities(nullability(typeArgument, index), *declaredNullability)
        }
        DartType::Intersection { left, right } => {
            // IntersectionType.nullability: the combination of the left
            // side's declared nullability and the bound's.
            let l = declaredNullability(left);
            let r = nullability(right, index);
            if l == Nullability::nullable || r == Nullability::nonNullable {
                if l == Nullability::nullable { Nullability::nullable } else { Nullability::nonNullable }
            } else {
                l
            }
        }
        DartType::Extension { declaredNullability, extensionTypeDeclarationReference, .. } => {
            let inherent = match index.extensionType(*extensionTypeDeclarationReference) {
                Some(declaration) => {
                    if declaration.implements.is_empty() {
                        Nullability::undetermined
                    } else {
                        Nullability::nonNullable
                    }
                }
                None => Nullability::undetermined,
            };
            combineNullabilitiesForSubstitution(inherent, *declaredNullability)
        }
        other => declaredNullability(other),
    }
}

/// `DartType.withDeclaredNullability`.
pub fn withDeclaredNullability(ty: &DartType, n: u8) -> DartType {
    match ty {
        DartType::Invalid | DartType::Dynamic | DartType::Void | DartType::Null => ty.clone(),
        DartType::Never { .. } => DartType::Never { nullability: n },
        DartType::Interface { classReference, typeArguments, .. } => DartType::Interface {
            nullability: n,
            classReference: *classReference,
            typeArguments: typeArguments.clone(),
        },
        DartType::Typedef { typedefReference, typeArguments, .. } => DartType::Typedef {
            nullability: n,
            typedefReference: *typedefReference,
            typeArguments: typeArguments.clone(),
        },
        DartType::Function(f) => {
            let mut f = (**f).clone();
            f.nullability = n;
            DartType::Function(Box::new(f))
        }
        DartType::Record(r) => {
            let mut r = (**r).clone();
            r.nullability = n;
            DartType::Record(Box::new(r))
        }
        DartType::TypeParameter { parameter, .. } => {
            DartType::TypeParameter { declaredNullability: n, parameter: *parameter }
        }
        DartType::Extension { extensionTypeDeclarationReference, typeArguments, extensionTypeErasure, .. } => {
            DartType::Extension {
                declaredNullability: n,
                extensionTypeDeclarationReference: *extensionTypeDeclarationReference,
                typeArguments: typeArguments.clone(),
                extensionTypeErasure: extensionTypeErasure.clone(),
            }
        }
        DartType::FutureOr { typeArgument, .. } => {
            DartType::FutureOr { declaredNullability: n, typeArgument: typeArgument.clone() }
        }
        DartType::Intersection { left, .. } => withDeclaredNullability(left, n),
    }
}

/// `Substitution`.
#[derive(Debug, Clone, Default)]
pub struct Substitution {
    pub map: HashMap<TypeParamId, DartType>,
}

impl Substitution {
    /// `Substitution.fromPairs`.
    pub fn fromPairs(parameters: &[TypeParameter], types: &[DartType]) -> Self {
        assert_eq!(parameters.len(), types.len(), "Substitution.fromPairs");
        Substitution {
            map: parameters.iter().map(|p| p.id).zip(types.iter().cloned()).collect(),
        }
    }

    pub fn isEmpty(&self) -> bool {
        self.map.is_empty()
    }

    /// `substituteType`.
    pub fn substituteType(&self, ty: &DartType, index: &NodeIndex) -> DartType {
        if self.map.is_empty() {
            return ty.clone();
        }
        self.visit(ty, index)
    }

    /// `substituteSupertype`.
    pub fn substituteSupertype(&self, s: &Supertype, index: &NodeIndex) -> Supertype {
        Supertype {
            nullability: s.nullability,
            className: s.className,
            typeArguments: s.typeArguments.iter().map(|t| self.substituteType(t, index)).collect(),
        }
    }

    fn visit(&self, ty: &DartType, index: &NodeIndex) -> DartType {
        let list = |types: &[DartType]| -> Vec<DartType> { types.iter().map(|t| self.visit(t, index)).collect() };
        match ty {
            DartType::TypeParameter { parameter, declaredNullability } => match self.map.get(parameter) {
                Some(DartType::Invalid) => DartType::Invalid,
                Some(replacement) => withDeclaredNullability(
                    replacement,
                    combineNullabilitiesForSubstitution(nullability(replacement, index), *declaredNullability),
                ),
                None => ty.clone(),
            },
            DartType::Interface { nullability, classReference, typeArguments } => DartType::Interface {
                nullability: *nullability,
                classReference: *classReference,
                typeArguments: list(typeArguments),
            },
            DartType::Typedef { nullability, typedefReference, typeArguments } => DartType::Typedef {
                nullability: *nullability,
                typedefReference: *typedefReference,
                typeArguments: list(typeArguments),
            },
            DartType::Function(f) => DartType::Function(Box::new(FunctionType {
                nullability: f.nullability,
                typeParameters: f
                    .typeParameters
                    .iter()
                    .map(|p| TypeParameter {
                        bound: self.visit(&p.bound, index),
                        defaultType: self.visit(&p.defaultType, index),
                        ..p.clone()
                    })
                    .collect(),
                requiredParameterCount: f.requiredParameterCount,
                positionalParameters: list(&f.positionalParameters),
                namedParameters: f
                    .namedParameters
                    .iter()
                    .map(|n| NamedType { name: n.name, r#type: self.visit(&n.r#type, index), isRequired: n.isRequired })
                    .collect(),
                returnType: Box::new(self.visit(&f.returnType, index)),
            })),
            DartType::Record(r) => DartType::Record(Box::new(RecordType {
                nullability: r.nullability,
                positional: list(&r.positional),
                named: r
                    .named
                    .iter()
                    .map(|n| NamedType { name: n.name, r#type: self.visit(&n.r#type, index), isRequired: n.isRequired })
                    .collect(),
            })),
            DartType::FutureOr { declaredNullability, typeArgument } => DartType::FutureOr {
                declaredNullability: *declaredNullability,
                typeArgument: Box::new(self.visit(typeArgument, index)),
            },
            DartType::Extension { declaredNullability, extensionTypeDeclarationReference, typeArguments, extensionTypeErasure } => {
                DartType::Extension {
                    declaredNullability: *declaredNullability,
                    extensionTypeDeclarationReference: *extensionTypeDeclarationReference,
                    typeArguments: list(typeArguments),
                    extensionTypeErasure: Box::new(self.visit(extensionTypeErasure, index)),
                }
            }
            // `visitIntersectionType` substitutes the left side only.
            DartType::Intersection { left, .. } => self.visit(left, index),
            _ => ty.clone(),
        }
    }
}

// ---------------------------------------------------------------------------
// The rest of lib/type_algebra.dart that the subtype test, the standard
// bounds and `norm` use (lib/src/types.dart, lib/src/standard_bounds.dart,
// lib/src/norm.dart): the substitutors with upstream's fresh structural
// parameters (`Substitution`'s `_TopSubstitutor`/`_InnerTypeSubstitutor`,
// `FunctionTypeInstantiator`), the occurrence checks, the eliminators and
// the nullability-marker helpers. They read parameters through a
// `src::ast::types::Scope` (see that file), so a function type rebuilt here
// gets new parameters as upstream's does; the `Substitution` above keeps
// the summary collector's id-preserving behaviour and is left as it is.

use crate::src::ast::types::{Scope, neverFromNullability};
use crate::src::replacement_visitor::{ReplacementVisitor, defaultVisitFunctionType};

/// `intersectNullabilities`.
pub fn intersectNullabilities(a: u8, b: u8) -> u8 {
    if a == Nullability::nonNullable || b == Nullability::nonNullable {
        return Nullability::nonNullable;
    }
    if a == Nullability::undetermined || b == Nullability::undetermined {
        return Nullability::undetermined;
    }
    Nullability::nullable
}

/// `FunctionTypeInstantiator`: substitutes structural parameters. The
/// `outer` chain is the slice of maps a nested function type's own fresh
/// parameters are pushed onto.
#[derive(Debug, Clone, Default)]
pub struct FunctionTypeInstantiator {
    pub substitutionMap: HashMap<TypeParamId, DartType>,
}

impl FunctionTypeInstantiator {
    /// `FunctionTypeInstantiator.fromIterables`.
    pub fn fromIterables(from: &[TypeParamId], to: Vec<DartType>) -> Self {
        FunctionTypeInstantiator { substitutionMap: from.iter().copied().zip(to).collect() }
    }

    /// `FunctionTypeInstantiator.fromInstantiation`.
    pub fn fromInstantiation(functionType: &FunctionType, arguments: Vec<DartType>) -> Self {
        let ids: Vec<TypeParamId> = functionType.typeParameters.iter().map(|p| p.id).collect();
        Self::fromIterables(&ids, arguments)
    }

    /// `substitute`.
    pub fn substitute(&self, scope: &Scope, node: &DartType) -> DartType {
        self.visit(scope, node).unwrap_or_else(|| node.clone())
    }

    /// `visit`.
    pub fn visit(&self, scope: &Scope, node: &DartType) -> Option<DartType> {
        instantiatorVisit(scope, &[&self.substitutionMap], node)
    }
}

/// `FunctionTypeInstantiator.visit*` with its `outer` chain ([maps],
/// outermost first).
fn instantiatorVisit(scope: &Scope, maps: &[&HashMap<TypeParamId, DartType>], node: &DartType) -> Option<DartType> {
    let list = |types: &[DartType]| -> Option<Vec<DartType>> {
        let mut result: Option<Vec<DartType>> = None;
        for (i, t) in types.iter().enumerate() {
            if let Some(visited) = instantiatorVisit(scope, maps, t) {
                result.get_or_insert_with(|| types.to_vec())[i] = visited;
            }
        }
        result
    };
    let named = |types: &[NamedType]| -> Option<Vec<NamedType>> {
        let mut result: Option<Vec<NamedType>> = None;
        for (i, n) in types.iter().enumerate() {
            if let Some(visited) = instantiatorVisit(scope, maps, &n.r#type) {
                result.get_or_insert_with(|| types.to_vec())[i] = NamedType { name: n.name, r#type: visited, isRequired: n.isRequired };
            }
        }
        result
    };
    match node {
        DartType::Invalid | DartType::Dynamic | DartType::Void | DartType::Never { .. } | DartType::Null => None,
        DartType::Intersection { .. } => None,
        DartType::Interface { nullability, classReference, typeArguments } => {
            if typeArguments.is_empty() {
                return None;
            }
            list(typeArguments).map(|args| DartType::Interface { nullability: *nullability, classReference: *classReference, typeArguments: args })
        }
        DartType::Extension { declaredNullability, extensionTypeDeclarationReference, typeArguments, .. } => {
            if typeArguments.is_empty() {
                return None;
            }
            list(typeArguments).map(|args| scope.newExtensionType(*extensionTypeDeclarationReference, *declaredNullability, args))
        }
        DartType::Record(r) => {
            let positional = list(&r.positional);
            let namedTypes = named(&r.named);
            if positional.is_none() && namedTypes.is_none() {
                return None;
            }
            Some(DartType::Record(Box::new(RecordType {
                nullability: r.nullability,
                positional: positional.unwrap_or_else(|| r.positional.clone()),
                named: namedTypes.unwrap_or_else(|| r.named.clone()),
            })))
        }
        DartType::FutureOr { declaredNullability, typeArgument } => {
            let typeArgument = instantiatorVisit(scope, maps, typeArgument)?;
            let nullability = if *declaredNullability == Nullability::undetermined {
                if scope.nullability(&typeArgument) == Nullability::undetermined {
                    Nullability::undetermined
                } else {
                    Nullability::nonNullable
                }
            } else {
                *declaredNullability
            };
            Some(DartType::FutureOr { declaredNullability: nullability, typeArgument: Box::new(typeArgument) })
        }
        DartType::Typedef { nullability, typedefReference, typeArguments } => {
            if typeArguments.is_empty() {
                return None;
            }
            list(typeArguments).map(|args| DartType::Typedef { nullability: *nullability, typedefReference: *typedefReference, typeArguments: args })
        }
        DartType::Function(f) => {
            let ids: Vec<TypeParamId> = f.typeParameters.iter().map(|p| p.id).collect();
            let (fresh, changedBounds) = if ids.is_empty() {
                (None, false)
            } else {
                match getFreshStructuralParametersSubstitutingBounds(scope, &ids, Some(maps)) {
                    Some(fresh) => (Some(fresh), true),
                    None => (Some(getFreshStructuralParametersReusingBounds(scope, &ids)), false),
                }
            };
            let mut chain: Vec<&HashMap<TypeParamId, DartType>> = maps.to_vec();
            if let Some(fresh) = &fresh {
                chain.push(&fresh.instantiator.substitutionMap);
            }
            let inner = |t: &DartType| instantiatorVisit(scope, &chain, t);
            let mut positional: Option<Vec<DartType>> = None;
            for (i, t) in f.positionalParameters.iter().enumerate() {
                if let Some(v) = inner(t) {
                    positional.get_or_insert_with(|| f.positionalParameters.clone())[i] = v;
                }
            }
            let mut namedTypes: Option<Vec<NamedType>> = None;
            for (i, n) in f.namedParameters.iter().enumerate() {
                if let Some(v) = inner(&n.r#type) {
                    namedTypes.get_or_insert_with(|| f.namedParameters.clone())[i] = NamedType { name: n.name, r#type: v, isRequired: n.isRequired };
                }
            }
            let returnType = inner(&f.returnType);
            if !changedBounds && positional.is_none() && namedTypes.is_none() && returnType.is_none() {
                return None;
            }
            Some(DartType::Function(Box::new(FunctionType {
                nullability: f.nullability,
                typeParameters: match &fresh {
                    Some(fresh) => scope.parameters(&fresh.freshTypeParameters),
                    None => vec![],
                },
                requiredParameterCount: f.requiredParameterCount,
                positionalParameters: positional.unwrap_or_else(|| f.positionalParameters.clone()),
                namedParameters: namedTypes.unwrap_or_else(|| f.namedParameters.clone()),
                returnType: Box::new(returnType.unwrap_or_else(|| (*f.returnType).clone())),
            })))
        }
        DartType::TypeParameter { parameter, .. } => {
            if !scope.isStructural(*parameter) {
                return None;
            }
            let replacement = maps.iter().rev().find_map(|m| m.get(parameter))?;
            if matches!(replacement, DartType::Invalid) {
                return Some(DartType::Invalid);
            }
            let n = combineNullabilitiesForSubstitution(scope.declaredNullability(replacement), scope.nullability(node));
            Some(scope.withDeclaredNullability(replacement, n))
        }
    }
}

/// `FreshStructuralParameters`.
pub struct FreshStructuralParameters {
    pub freshTypeParameters: Vec<TypeParamId>,
    pub freshTypeArguments: Vec<DartType>,
    pub instantiator: FunctionTypeInstantiator,
}

/// `getFreshStructuralParametersSubstitutingBounds`.
pub fn getFreshStructuralParametersSubstitutingBounds(
    scope: &Scope,
    typeParameters: &[TypeParamId],
    outer: Option<&[&HashMap<TypeParamId, DartType>]>,
) -> Option<FreshStructuralParameters> {
    let freshParameters: Vec<TypeParamId> = typeParameters
        .iter()
        .map(|id| {
            let old = scope.parameter(*id);
            // `new StructuralParameter(name)..flags`; the variance is set
            // below, as upstream does.
            scope.newParameter(&old, DartType::Dynamic, DartType::Dynamic, true)
        })
        .collect();
    let freshTypeArguments: Vec<DartType> = freshParameters
        .iter()
        .zip(typeParameters)
        .map(|(fresh, old)| DartType::TypeParameter { declaredNullability: scope.computeNullabilityFromBound(*old), parameter: *fresh })
        .collect();
    let mut instantiator = FunctionTypeInstantiator::fromIterables(typeParameters, freshTypeArguments);
    let mut parameterBoundsHaveChanged = false;
    for (old, fresh) in typeParameters.iter().zip(&freshParameters) {
        let bound = scope.bound(*old);
        let boundVisitedByOuter = outer.and_then(|maps| instantiatorVisit(scope, maps, &bound));
        let boundVisitedByThis = instantiator.visit(scope, boundVisitedByOuter.as_ref().unwrap_or(&bound));
        if boundVisitedByThis.is_some() || boundVisitedByOuter.is_some() {
            parameterBoundsHaveChanged = true;
        }
        scope.setBound(*fresh, boundVisitedByThis.or(boundVisitedByOuter).unwrap_or(bound));
    }
    let mut freshTypeArguments: Vec<DartType> = typeParameters.iter().map(|p| instantiator.substitutionMap[p].clone()).collect();
    if parameterBoundsHaveChanged {
        freshTypeArguments = freshParameters.iter().map(|p| scope.withDefaultNullability(*p)).collect();
        instantiator = FunctionTypeInstantiator::fromIterables(typeParameters, freshTypeArguments.clone());
    }
    for (old, fresh) in typeParameters.iter().zip(&freshParameters) {
        let defaultType = scope.parameter(*old).defaultType.clone();
        let defaultTypeVisitedByOuter = outer.and_then(|maps| instantiatorVisit(scope, maps, &defaultType));
        let defaultTypeVisitedByThis = instantiator.visit(scope, defaultTypeVisitedByOuter.as_ref().unwrap_or(&defaultType));
        // Upstream tests `defaultTypeVisitedByThis` twice, so a default type
        // only the outer instantiator changes does not count.
        if defaultTypeVisitedByThis.is_some() {
            parameterBoundsHaveChanged = true;
        }
        scope.setDefaultType(*fresh, defaultTypeVisitedByThis.or(defaultTypeVisitedByOuter).unwrap_or(defaultType));
    }
    if !parameterBoundsHaveChanged {
        return None;
    }
    Some(FreshStructuralParameters { freshTypeParameters: freshParameters, freshTypeArguments, instantiator })
}

/// `getFreshStructuralParametersReusingBounds`.
pub fn getFreshStructuralParametersReusingBounds(scope: &Scope, typeParameters: &[TypeParamId]) -> FreshStructuralParameters {
    let freshParameters: Vec<TypeParamId> = typeParameters
        .iter()
        .map(|id| {
            let old = scope.parameter(*id);
            scope.newParameter(&old, old.bound.clone(), old.defaultType.clone(), true)
        })
        .collect();
    let freshTypeArguments: Vec<DartType> = freshParameters.iter().map(|p| scope.withDefaultNullability(*p)).collect();
    let instantiator = FunctionTypeInstantiator::fromIterables(typeParameters, freshTypeArguments.clone());
    FreshStructuralParameters { freshTypeParameters: freshParameters, freshTypeArguments, instantiator }
}

/// `Substitution` over nominal type parameters (`_MapSubstitution` and
/// friends), applied by `_TopSubstitutor` and `_InnerTypeSubstitutor`.
#[derive(Debug, Clone, Default)]
pub struct TypeSubstitution {
    /// The upper bounds (`_MapSubstitution.upper`; all of `fromMap`).
    pub map: HashMap<TypeParamId, DartType>,
    /// `_MapSubstitution.lower`, used in contravariant positions; `None`
    /// when it is the same map as [map].
    pub lower: Option<HashMap<TypeParamId, DartType>>,
}

impl TypeSubstitution {
    /// `Substitution.fromPairs` / `fromMap`.
    pub fn fromPairs(parameters: &[TypeParamId], types: &[DartType]) -> Self {
        assert_eq!(parameters.len(), types.len(), "Substitution.fromPairs");
        TypeSubstitution { map: parameters.iter().copied().zip(types.iter().cloned()).collect(), lower: None }
    }

    /// `Substitution.fromInterfaceType` and the other `from<Kind>Type`s.
    pub fn fromDeclaration(declarationParameters: &[TypeParameter], typeArguments: &[DartType]) -> Self {
        let ids: Vec<TypeParamId> = declarationParameters.iter().map(|p| p.id).collect();
        Self::fromPairs(&ids, typeArguments)
    }

    /// `Substitution.fromUpperAndLowerBounds`.
    pub fn fromUpperAndLowerBounds(upper: HashMap<TypeParamId, DartType>, lower: HashMap<TypeParamId, DartType>) -> Self {
        TypeSubstitution { map: upper, lower: Some(lower) }
    }

    /// `substituteType`.
    pub fn substituteType(&self, scope: &Scope, node: &DartType) -> DartType {
        self.substituteTypeWith(scope, node, false)
    }

    /// `substituteType(node, contravariant: contravariant)`.
    pub fn substituteTypeWith(&self, scope: &Scope, node: &DartType, contravariant: bool) -> DartType {
        if self.map.is_empty() && self.lower.as_ref().is_none_or(|l| l.is_empty()) {
            return node.clone();
        }
        let mut substitutor = Substitutor { scope, top: self, inner: vec![], counters: vec![0], covariant: vec![!contravariant] };
        substitutor.visit(0, node)
    }

    /// `substituteSupertype`.
    pub fn substituteSupertype(&self, scope: &Scope, node: &Supertype) -> Supertype {
        if self.map.is_empty() || node.typeArguments.is_empty() {
            return node.clone();
        }
        let mut substitutor = Substitutor { scope, top: self, inner: vec![], counters: vec![0], covariant: vec![true] };
        Supertype {
            nullability: node.nullability,
            className: node.className,
            typeArguments: node.typeArguments.iter().map(|t| substitutor.visit(0, t)).collect(),
        }
    }
}

/// `_TopSubstitutor` (level 0) and the `_InnerTypeSubstitutor`s of the
/// generic function types inside it (levels 1..). `counters[level]` is that
/// environment's `useCounter`; `inner[level - 1]` its `substitution`.
struct Substitutor<'s, 'a> {
    scope: &'s Scope<'a>,
    top: &'s TypeSubstitution,
    inner: Vec<HashMap<TypeParamId, DartType>>,
    counters: Vec<u64>,
    /// Each environment's `covariantContext`.
    covariant: Vec<bool>,
}

impl Substitutor<'_, '_> {
    /// `bumpCountersUntil(target)` from the environment at [level].
    fn bump(&mut self, level: usize, target: usize) {
        for counter in &mut self.counters[target..=level] {
            *counter += 1;
        }
    }

    fn visit(&mut self, level: usize, node: &DartType) -> DartType {
        let scope = self.scope;
        let isTop = level == 0;
        match node {
            DartType::Invalid | DartType::Dynamic | DartType::Void | DartType::Never { .. } | DartType::Null => node.clone(),
            DartType::Interface { nullability, classReference, typeArguments } => {
                if typeArguments.is_empty() {
                    return node.clone();
                }
                let before = self.counters[level];
                let args: Vec<DartType> = typeArguments.iter().map(|t| self.visit(level, t)).collect();
                if self.counters[level] == before {
                    return node.clone();
                }
                DartType::Interface { nullability: *nullability, classReference: *classReference, typeArguments: args }
            }
            DartType::Extension { declaredNullability, extensionTypeDeclarationReference, typeArguments, .. } => {
                if typeArguments.is_empty() {
                    return node.clone();
                }
                let before = self.counters[level];
                let args: Vec<DartType> = typeArguments.iter().map(|t| self.visit(level, t)).collect();
                if self.counters[level] == before {
                    return node.clone();
                }
                // The inner substitutor passes `node.nullability`.
                let n = if isTop { *declaredNullability } else { scope.nullability(node) };
                scope.newExtensionType(*extensionTypeDeclarationReference, n, args)
            }
            DartType::Record(r) => {
                let before = self.counters[level];
                let positional: Vec<DartType> = r.positional.iter().map(|t| self.visit(level, t)).collect();
                let named: Vec<NamedType> = r.named.iter().map(|n| self.visitNamedType(level, n)).collect();
                if self.counters[level] == before {
                    return node.clone();
                }
                DartType::Record(Box::new(RecordType { nullability: r.nullability, positional, named }))
            }
            DartType::FutureOr { declaredNullability, typeArgument } => {
                let before = self.counters[level];
                let typeArgument = self.visit(level, typeArgument);
                if self.counters[level] == before {
                    return node.clone();
                }
                let nullability = if *declaredNullability == Nullability::undetermined {
                    if scope.nullability(&typeArgument) == Nullability::undetermined {
                        Nullability::undetermined
                    } else {
                        Nullability::nonNullable
                    }
                } else {
                    *declaredNullability
                };
                DartType::FutureOr { declaredNullability: nullability, typeArgument: Box::new(typeArgument) }
            }
            DartType::Typedef { nullability, typedefReference, typeArguments } => {
                if typeArguments.is_empty() {
                    return node.clone();
                }
                let before = self.counters[level];
                let args: Vec<DartType> = typeArguments.iter().map(|t| self.visit(level, t)).collect();
                if self.counters[level] == before {
                    return node.clone();
                }
                DartType::Typedef { nullability: *nullability, typedefReference: *typedefReference, typeArguments: args }
            }
            DartType::Function(f) => {
                let sub = if f.typeParameters.is_empty() {
                    level
                } else {
                    self.inner.push(HashMap::new());
                    self.counters.push(0);
                    // `newInnerEnvironment` copies the context.
                    self.covariant.push(self.covariant[level]);
                    level + 1
                };
                // `inner.invertVariance()` before the parameters (and the
                // fresh parameters' bounds), back before the return type.
                self.covariant[sub] = !self.covariant[sub];
                let before = self.counters[level];
                let typeParameters: Vec<TypeParamId> = f.typeParameters.iter().map(|p| self.freshStructuralParameter(sub, p.id)).collect();
                let positional: Vec<DartType> = f.positionalParameters.iter().map(|t| self.visit(sub, t)).collect();
                let named: Vec<NamedType> = f.namedParameters.iter().map(|n| self.visitNamedType(sub, n)).collect();
                self.covariant[sub] = !self.covariant[sub];
                let returnType = self.visit(sub, &f.returnType);
                if sub != level {
                    self.inner.pop();
                    self.counters.pop();
                    self.covariant.pop();
                }
                if self.counters[level] == before {
                    return node.clone();
                }
                DartType::Function(Box::new(FunctionType {
                    nullability: f.nullability,
                    typeParameters: scope.parameters(&typeParameters),
                    requiredParameterCount: f.requiredParameterCount,
                    positionalParameters: positional,
                    namedParameters: named,
                    returnType: Box::new(returnType),
                }))
            }
            DartType::TypeParameter { parameter, .. } => {
                if scope.isStructural(*parameter) {
                    let mut found: Option<(usize, DartType)> = None;
                    for l in (1..=level).rev() {
                        if let Some(r) = self.inner[l - 1].get(parameter) {
                            found = Some((l, r.clone()));
                            break;
                        }
                    }
                    let Some((target, replacement)) = found else { return node.clone() };
                    self.bump(level, target);
                    let n = if isTop {
                        combineNullabilitiesForSubstitution(scope.declaredNullability(node), scope.nullability(&replacement))
                    } else {
                        combineNullabilitiesForSubstitution(scope.nullability(&replacement), scope.nullability(node))
                    };
                    scope.withDeclaredNullability(&replacement, n)
                } else {
                    // `getSubstitute`: only the top environment maps
                    // nominal parameters.
                    let map = if self.covariant[level] { &self.top.map } else { self.top.lower.as_ref().unwrap_or(&self.top.map) };
                    let Some(replacement) = map.get(parameter).cloned() else { return node.clone() };
                    self.bump(level, 0);
                    if matches!(replacement, DartType::Invalid) {
                        return replacement;
                    }
                    let inner = if isTop { scope.declaredNullability(&replacement) } else { scope.nullability(&replacement) };
                    let n = combineNullabilitiesForSubstitution(inner, scope.nullability(node));
                    scope.withDeclaredNullability(&replacement, n)
                }
            }
            DartType::Intersection { left, .. } => self.visit(level, left),
        }
    }

    fn visitNamedType(&mut self, level: usize, node: &NamedType) -> NamedType {
        let before = self.counters[level];
        let ty = self.visit(level, &node.r#type);
        if self.counters[level] == before {
            return node.clone();
        }
        NamedType { name: node.name, r#type: ty, isRequired: node.isRequired }
    }

    /// `_InnerTypeSubstitutor.freshStructuralParameter`.
    fn freshStructuralParameter(&mut self, level: usize, old: TypeParamId) -> TypeParamId {
        let scope = self.scope;
        let original = scope.parameter(old);
        // `new StructuralParameter(node.name)..flags = node.flags`: the
        // variance is not copied (legacy covariant).
        let template = TypeParameter {
            variance: crate::src::ast::types::legacyCovariantSerializationMarker,
            ..(*original).clone()
        };
        let fresh = scope.newParameter(&template, DartType::Dynamic, DartType::Dynamic, true);
        let initial = scope.computeNullabilityFromBound(old);
        self.inner[level - 1].insert(old, DartType::TypeParameter { declaredNullability: initial, parameter: fresh });
        let bound = self.visit(level, &original.bound);
        let defaultType = self.visit(level, &original.defaultType);
        scope.setBound(fresh, bound);
        scope.setDefaultType(fresh, defaultType);
        let finalNullability = scope.computeNullabilityFromBound(fresh);
        if finalNullability != initial {
            // Upstream sets `declaredNullability` on the one
            // `StructuralParameterType` object it handed out, so every
            // occurrence that is that object (one `withDeclaredNullability`
            // returned unchanged) changes with it.
            let fix = |t: &DartType| retagOccurrences(scope, t, fresh, initial, finalNullability);
            let bound = fix(&scope.bound(fresh));
            let defaultType = fix(&scope.parameter(fresh).defaultType);
            scope.setBound(fresh, bound);
            scope.setDefaultType(fresh, defaultType);
            self.inner[level - 1].insert(old, DartType::TypeParameter { declaredNullability: finalNullability, parameter: fresh });
        }
        fresh
    }
}

/// Every `parameter` type of [ty] declared [from] becomes declared [to],
/// nested function types' parameter bounds included (see
/// `freshStructuralParameter`).
fn retagOccurrences(scope: &Scope, ty: &DartType, parameter: TypeParamId, from: u8, to: u8) -> DartType {
    let go = |t: &DartType| retagOccurrences(scope, t, parameter, from, to);
    match ty {
        DartType::TypeParameter { declaredNullability, parameter: p } if *p == parameter && *declaredNullability == from => {
            DartType::TypeParameter { declaredNullability: to, parameter }
        }
        DartType::Interface { nullability, classReference, typeArguments } => {
            DartType::Interface { nullability: *nullability, classReference: *classReference, typeArguments: typeArguments.iter().map(go).collect() }
        }
        DartType::Typedef { nullability, typedefReference, typeArguments } => {
            DartType::Typedef { nullability: *nullability, typedefReference: *typedefReference, typeArguments: typeArguments.iter().map(go).collect() }
        }
        DartType::Extension { declaredNullability, extensionTypeDeclarationReference, typeArguments, extensionTypeErasure } => DartType::Extension {
            declaredNullability: *declaredNullability,
            extensionTypeDeclarationReference: *extensionTypeDeclarationReference,
            typeArguments: typeArguments.iter().map(go).collect(),
            extensionTypeErasure: extensionTypeErasure.clone(),
        },
        DartType::FutureOr { declaredNullability, typeArgument } => {
            DartType::FutureOr { declaredNullability: *declaredNullability, typeArgument: Box::new(go(typeArgument)) }
        }
        DartType::Intersection { left, right } => DartType::Intersection { left: Box::new(go(left)), right: Box::new(go(right)) },
        DartType::Record(r) => DartType::Record(Box::new(RecordType {
            nullability: r.nullability,
            positional: r.positional.iter().map(go).collect(),
            named: r.named.iter().map(|n| NamedType { name: n.name, r#type: go(&n.r#type), isRequired: n.isRequired }).collect(),
        })),
        DartType::Function(f) => {
            for p in &f.typeParameters {
                let bound = go(&scope.bound(p.id));
                if scope.isFresh(p.id) {
                    scope.setBound(p.id, bound);
                }
            }
            let ids: Vec<TypeParamId> = f.typeParameters.iter().map(|p| p.id).collect();
            DartType::Function(Box::new(FunctionType {
                nullability: f.nullability,
                typeParameters: scope.parameters(&ids),
                requiredParameterCount: f.requiredParameterCount,
                positionalParameters: f.positionalParameters.iter().map(go).collect(),
                namedParameters: f
                    .namedParameters
                    .iter()
                    .map(|n| NamedType { name: n.name, r#type: go(&n.r#type), isRequired: n.isRequired })
                    .collect(),
                returnType: Box::new(go(&f.returnType)),
            }))
        }
        _ => ty.clone(),
    }
}

/// `FindTypeVisitor`-style occurrence check: whether [ty] mentions a
/// parameter [matches] accepts. [nominal]/[structural] say which kinds of
/// parameter type are tested; function types' parameter bounds and default
/// types are searched too (`handleStructuralParameter`).
fn occurs(scope: &Scope, ty: &DartType, nominal: &dyn Fn(TypeParamId) -> bool, structural: &dyn Fn(TypeParamId) -> bool) -> bool {
    let go = |t: &DartType| occurs(scope, t, nominal, structural);
    match ty {
        DartType::TypeParameter { parameter, .. } => {
            if scope.isStructural(*parameter) { structural(*parameter) } else { nominal(*parameter) }
        }
        DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } | DartType::Extension { typeArguments, .. } => {
            typeArguments.iter().any(go)
        }
        DartType::FutureOr { typeArgument, .. } => go(typeArgument),
        DartType::Intersection { left, right } => go(left) || go(right),
        DartType::Record(r) => r.positional.iter().any(go) || r.named.iter().any(|n| go(&n.r#type)),
        DartType::Function(f) => {
            f.typeParameters.iter().any(|p| {
                let parameter = scope.parameter(p.id);
                go(&parameter.bound) || go(&parameter.defaultType)
            }) || f.positionalParameters.iter().any(go)
                || f.namedParameters.iter().any(|n| go(&n.r#type))
                || go(&f.returnType)
        }
        _ => false,
    }
}

/// `containsTypeParameter`.
pub fn containsTypeParameter(scope: &Scope, ty: &DartType, variables: &[TypeParamId]) -> bool {
    if variables.is_empty() {
        return false;
    }
    occurs(scope, ty, &|p| variables.contains(&p), &|_| false)
}

/// `containsStructuralParameter`.
pub fn containsStructuralParameter(scope: &Scope, ty: &DartType, parameters: &[TypeParamId]) -> bool {
    if parameters.is_empty() {
        return false;
    }
    occurs(scope, ty, &|_| false, &|p| parameters.contains(&p))
}

/// `TypeParameterEliminator` (with `TypeVariableEliminatorBase`).
pub struct TypeParameterEliminator {
    pub structuralEliminationTargets: Vec<TypeParamId>,
    pub nominalEliminationTargets: Vec<TypeParamId>,
    pub objectClass: CnId,
    pub functionClass: CnId,
    isLeastClosure: bool,
}

impl TypeParameterEliminator {
    pub fn new(structural: Vec<TypeParamId>, nominal: Vec<TypeParamId>, objectClass: CnId, functionClass: CnId) -> Self {
        TypeParameterEliminator {
            structuralEliminationTargets: structural,
            nominalEliminationTargets: nominal,
            objectClass,
            functionClass,
            isLeastClosure: false,
        }
    }

    /// `eliminateToLeast`.
    pub fn eliminateToLeast(&mut self, scope: &Scope, ty: &DartType) -> DartType {
        self.isLeastClosure = true;
        self.visit(scope, ty, crate::src::ast::types::Variance::covariant).unwrap_or_else(|| ty.clone())
    }

    /// `eliminateToGreatest`.
    pub fn eliminateToGreatest(&mut self, scope: &Scope, ty: &DartType) -> DartType {
        self.isLeastClosure = false;
        self.visit(scope, ty, crate::src::ast::types::Variance::covariant).unwrap_or_else(|| ty.clone())
    }

    fn toNever(&self, variance: u8) -> bool {
        let isCovariant = variance == crate::src::ast::types::Variance::covariant;
        self.isLeastClosure && isCovariant || (!self.isLeastClosure && !isCovariant)
    }

    /// `getTypeParameterReplacement`.
    fn getTypeParameterReplacement(&self, variance: u8) -> DartType {
        if self.toNever(variance) {
            DartType::Never { nullability: Nullability::nonNullable }
        } else {
            DartType::Interface { nullability: Nullability::nullable, classReference: self.objectClass, typeArguments: vec![] }
        }
    }

    /// `getFunctionReplacement`.
    fn getFunctionReplacement(&self, variance: u8) -> DartType {
        if self.toNever(variance) {
            DartType::Never { nullability: Nullability::nonNullable }
        } else {
            DartType::Interface { nullability: Nullability::nonNullable, classReference: self.functionClass, typeArguments: vec![] }
        }
    }

    /// `containsTypeVariablesToEliminate`.
    fn containsTypeVariablesToEliminate(&self, scope: &Scope, ty: &DartType) -> bool {
        containsStructuralParameter(scope, ty, &self.structuralEliminationTargets)
            || containsTypeParameter(scope, ty, &self.nominalEliminationTargets)
    }
}

impl ReplacementVisitor for TypeParameterEliminator {
    fn visitFunctionType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let DartType::Function(f) = node else { unreachable!() };
        for p in &f.typeParameters {
            if self.containsTypeVariablesToEliminate(scope, &scope.bound(p.id)) {
                return Some(self.getFunctionReplacement(variance));
            }
        }
        defaultVisitFunctionType(self, scope, node, variance)
    }

    fn visitTypeParameterType(&mut self, _scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let DartType::TypeParameter { parameter, .. } = node else { unreachable!() };
        if self.nominalEliminationTargets.contains(parameter) {
            return Some(self.getTypeParameterReplacement(variance));
        }
        None
    }

    fn visitIntersectionType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let DartType::Intersection { left, .. } = node else { unreachable!() };
        self.visitTypeParameterType(scope, left, variance)
    }

    fn visitStructuralParameterType(&mut self, _scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        let DartType::TypeParameter { parameter, .. } = node else { unreachable!() };
        if self.structuralEliminationTargets.contains(parameter) {
            return Some(self.getTypeParameterReplacement(variance));
        }
        None
    }
}

/// `unwrapNullabilityConstructor`.
pub fn unwrapNullabilityConstructor(scope: &Scope, ty: &DartType) -> DartType {
    match ty {
        DartType::Dynamic | DartType::Invalid | DartType::Null | DartType::Void | DartType::Intersection { .. } => ty.clone(),
        DartType::TypeParameter { parameter, .. } => scope.withDeclaredNullability(ty, scope.computeNullabilityFromBound(*parameter)),
        _ => scope.withDeclaredNullability(ty, Nullability::nonNullable),
    }
}

/// `computeTypeWithoutNullabilityMarker`.
pub fn computeTypeWithoutNullabilityMarker(scope: &Scope, ty: &DartType) -> DartType {
    match ty {
        DartType::TypeParameter { parameter, .. } => {
            DartType::TypeParameter { declaredNullability: scope.computeNullabilityFromBound(*parameter), parameter: *parameter }
        }
        DartType::Intersection { .. } | DartType::Null => ty.clone(),
        _ => scope.withDeclaredNullability(ty, Nullability::nonNullable),
    }
}

/// `isTypeWithoutNullabilityMarker`.
pub fn isTypeWithoutNullabilityMarker(scope: &Scope, ty: &DartType) -> bool {
    let hasMarker = match ty {
        DartType::Dynamic | DartType::Invalid | DartType::Null | DartType::Void | DartType::Intersection { .. } => false,
        DartType::TypeParameter { parameter, declaredNullability } => *declaredNullability != scope.computeNullabilityFromBound(*parameter),
        _ => scope.declaredNullability(ty) == Nullability::nullable,
    };
    !hasMarker
}

/// `isNullableTypeConstructorApplication`.
pub fn isNullableTypeConstructorApplication(scope: &Scope, ty: &DartType) -> bool {
    match ty {
        DartType::Intersection { .. } | DartType::Dynamic | DartType::Void | DartType::Null | DartType::Invalid => false,
        _ => scope.declaredNullability(ty) == Nullability::nullable,
    }
}

/// `isBottom`.
pub fn isBottom(scope: &Scope, ty: &DartType) -> bool {
    match ty {
        DartType::Interface { .. } | DartType::Invalid => false,
        DartType::Never { .. } => scope.nullability(ty) == Nullability::nonNullable,
        DartType::Intersection { right, .. } => scope.isPotentiallyNonNullable(ty) && isBottom(scope, right),
        DartType::TypeParameter { parameter, .. } => {
            !scope.isStructural(*parameter) && scope.isPotentiallyNonNullable(ty) && isBottom(scope, &scope.bound(*parameter))
        }
        _ => false,
    }
}

/// `NeverType.fromNullability`, re-exported where upstream's callers find it.
pub fn neverType(n: u8) -> DartType {
    neverFromNullability(n)
}
