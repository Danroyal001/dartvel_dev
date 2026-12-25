// Port of lib/src/standard_bounds.dart: the `StandardBounds` mixin of
// `Types` (`getStandardUpperBound`, `getStandardLowerBound`, `moretop`,
// `morebottom`), with the legacy least upper bound of lib/class_hierarchy.dart
// it falls back to (`getLegacyLeastUpperBound`,
// `getLegacyLeastUpperBoundFromSupertypeLists`, the ranked superclass
// lists and class depths of `ClosedWorldClassHierarchy`).
//
// Upstream's closure functions (`greatestClosureForLowerBound`,
// `leastClosureForUpperBound`) are the identity here, as in `Types`; the
// front end's type-schema environment overrides them and is not ported.
use std::collections::HashMap;

use crate::ast::*;
use crate::core_types::Nullability;
use crate::src::ast::types::{Variance, neverFromNullability, parameterVariance};
use crate::src::non_null::computeNonNull;
use crate::src::types::Types;
use crate::type_algebra::{
    FunctionTypeInstantiator, TypeParameterEliminator, TypeSubstitution, combineNullabilitiesForSubstitution,
    computeTypeWithoutNullabilityMarker, intersectNullabilities, isNullableTypeConstructorApplication,
    isTypeWithoutNullabilityMarker, uniteNullabilities,
};

impl<'a> Types<'a> {
    fn declared(&self, ty: &DartType) -> u8 {
        self.scope.declaredNullability(ty)
    }

    fn nullabilityOf(&self, ty: &DartType) -> u8 {
        self.scope.nullability(ty)
    }

    fn withNullability(&self, ty: &DartType, n: u8) -> DartType {
        self.scope.withDeclaredNullability(ty, n)
    }

    fn objectNonNullable(&self) -> DartType {
        self.rawType(self.coreTypes.objectClass, Nullability::nonNullable)
    }

    fn isNominal(&self, ty: &DartType) -> bool {
        matches!(ty, DartType::TypeParameter { parameter, .. } if !self.scope.isStructural(*parameter))
    }

    /// The single type argument of `Future<T>`, if [ty] is one.
    fn futureArgument<'t>(&self, ty: &'t DartType) -> Option<&'t DartType> {
        match ty {
            DartType::Interface { classReference, typeArguments, .. } if *classReference == self.coreTypes.futureClass && typeArguments.len() == 1 => {
                Some(&typeArguments[0])
            }
            _ => None,
        }
    }

    /// `greatestClosureForLowerBound` (the identity here; front_end's
    /// `TypeSchemaStandardBounds` overrides it through [TypesHooks]).
    pub fn greatestClosureForLowerBound(&self, typeSchema: &DartType) -> DartType {
        match &self.hooks {
            Some(hooks) => hooks.greatestClosureForLowerBound(self, typeSchema),
            None => typeSchema.clone(),
        }
    }

    /// `leastClosureForUpperBound` (likewise).
    pub fn leastClosureForUpperBound(&self, typeSchema: &DartType) -> DartType {
        match &self.hooks {
            Some(hooks) => hooks.leastClosureForUpperBound(self, typeSchema),
            None => typeSchema.clone(),
        }
    }

    /// `moretop`.
    pub fn moretop(&self, s: &DartType, t: &DartType) -> bool {
        use DartType as D;
        let objectClass = self.coreTypes.objectClass;
        match (s, t) {
            (D::Void, _) => return true,
            (_, D::Void) => return false,
            (D::Dynamic, _) => return true,
            (_, D::Dynamic) => return false,
            _ => {}
        }
        if let D::Interface { classReference, nullability, .. } = s {
            if *classReference == objectClass && *nullability == Nullability::nonNullable {
                return true;
            }
        }
        if let D::Interface { classReference, nullability, .. } = t {
            if *classReference == objectClass && *nullability == Nullability::nonNullable {
                return false;
            }
        }
        let (sd, td) = (self.declared(s), self.declared(t));
        if sd == Nullability::nullable && td == Nullability::nullable {
            return self.moretop(&self.withNullability(s, Nullability::nonNullable), &self.withNullability(t, Nullability::nonNullable));
        }
        if sd == Nullability::nonNullable && td == Nullability::nullable {
            return true;
        }
        if sd == Nullability::nullable && td == Nullability::nonNullable {
            return false;
        }
        if let (D::FutureOr { typeArgument: sa, declaredNullability: sn }, D::FutureOr { typeArgument: ta, declaredNullability: tn }) = (s, t) {
            if *sn == Nullability::nonNullable && *tn == Nullability::nonNullable {
                return self.moretop(sa, ta);
            }
        }
        panic!("moretop: unsupported types");
    }

    /// `morebottom`.
    pub fn morebottom(&self, s: &DartType, t: &DartType) -> bool {
        use DartType as D;
        if matches!(s, D::Never { nullability } if *nullability == Nullability::nonNullable) {
            return true;
        }
        if matches!(t, D::Never { nullability } if *nullability == Nullability::nonNullable) {
            return false;
        }
        if matches!(s, D::Null) {
            return true;
        }
        if matches!(t, D::Null) {
            return false;
        }
        let (sd, td) = (self.declared(s), self.declared(t));
        if sd == Nullability::nullable && td == Nullability::nullable {
            return self.morebottom(&self.withNullability(s, Nullability::nonNullable), &self.withNullability(t, Nullability::nonNullable));
        }
        if sd == Nullability::nonNullable && td == Nullability::nullable {
            return true;
        }
        if sd == Nullability::nullable && td == Nullability::nonNullable {
            return false;
        }
        match (s, t) {
            (D::Intersection { right: sr, .. }, D::Intersection { right: tr, .. }) => return self.morebottom(sr, tr),
            (D::Intersection { .. }, _) => return true,
            (_, D::Intersection { .. }) => return false,
            _ => {}
        }
        if let (D::TypeParameter { parameter: sp, .. }, D::TypeParameter { parameter: tp, .. }) = (s, t) {
            if self.isNominal(s) && self.isNominal(t) {
                return self.morebottom(&self.scope.bound(*sp), &self.scope.bound(*tp));
            }
        }
        panic!("morebottom: unsupported types");
    }

    /// `getStandardLowerBound`.
    pub fn getStandardLowerBound(&self, type1: &DartType, type2: &DartType) -> DartType {
        if matches!(type1, DartType::Invalid) || matches!(type2, DartType::Invalid) {
            return DartType::Invalid;
        }
        self.glb(type1, type2)
    }

    /// `_getStandardLowerBound`.
    fn glb(&self, type1: &DartType, type2: &DartType) -> DartType {
        if self.scope.equal(type1, type2) {
            return type1.clone();
        }
        self.getStandardLowerBoundInternal(type1, type2)
    }

    /// `getStandardLowerBoundInternal`.
    pub fn getStandardLowerBoundInternal(&self, type1: &DartType, type2: &DartType) -> DartType {
        if let Some(hooks) = &self.hooks {
            if let Some(result) = hooks.getStandardLowerBoundInternal(self, type1, type2) {
                return result;
            }
        }
        use DartType as D;
        let scope = &self.scope;
        let type1WithoutNullabilityMarker = computeTypeWithoutNullabilityMarker(scope, type1);
        let type2WithoutNullabilityMarker = computeTypeWithoutNullabilityMarker(scope, type2);
        let isType1WithoutNullabilityMarker = isTypeWithoutNullabilityMarker(scope, type1);
        let isType2WithoutNullabilityMarker = isTypeWithoutNullabilityMarker(scope, type2);

        if matches!(type1, D::Invalid) || matches!(type2, D::Invalid) {
            return D::Invalid;
        }
        if let D::Typedef { .. } = type1 {
            return self.getStandardLowerBoundInternal(&scope.unalias(type1), type2);
        }
        if let D::Typedef { .. } = type2 {
            return self.getStandardLowerBoundInternal(type1, &scope.unalias(type2));
        }

        let (top1, top2) = (self.isTop(type1), self.isTop(type2));
        if top1 && top2 {
            return if self.moretop(type2, type1) { type1.clone() } else { type2.clone() };
        }
        if top1 {
            return type2.clone();
        }
        if top2 {
            return type1.clone();
        }

        let (bottom1, bottom2) = (self.isBottom(type1), self.isBottom(type2));
        if bottom1 && bottom2 {
            return if self.morebottom(type1, type2) { type1.clone() } else { type2.clone() };
        }
        if bottom1 {
            return type1.clone();
        }
        if bottom2 {
            return type2.clone();
        }

        let (null1, null2) = (self.isNull(type1), self.isNull(type2));
        if null1 && null2 {
            return if self.morebottom(type1, type2) { type1.clone() } else { type2.clone() };
        }
        if null1 {
            if self.declared(type2) == Nullability::nullable {
                return type1.clone();
            }
            return D::Never { nullability: Nullability::nonNullable };
        }
        if null2 {
            if self.declared(type1) == Nullability::nullable {
                return type2.clone();
            }
            return D::Never { nullability: Nullability::nonNullable };
        }

        let (object1, object2) = (self.isObject(type1), self.isObject(type2));
        if object1 && object2 {
            return if self.moretop(type2, type1) { type1.clone() } else { type2.clone() };
        }
        if object1 {
            if self.nullabilityOf(type2) == Nullability::nonNullable {
                return type2.clone();
            }
            let nonNullType2 = computeNonNull(scope, type2);
            if self.nullabilityOf(&nonNullType2) == Nullability::nonNullable {
                return nonNullType2;
            }
            return D::Never { nullability: Nullability::nonNullable };
        }
        if object2 {
            if self.nullabilityOf(type1) == Nullability::nonNullable {
                return type1.clone();
            }
            let nonNullType1 = computeNonNull(scope, type1);
            if self.nullabilityOf(&nonNullType1) == Nullability::nonNullable {
                return nonNullType1;
            }
            return D::Never { nullability: Nullability::nonNullable };
        }

        if isType1WithoutNullabilityMarker && !isType2WithoutNullabilityMarker {
            return self.glb(type1, &type2WithoutNullabilityMarker);
        }
        if !isType1WithoutNullabilityMarker && isType2WithoutNullabilityMarker {
            return self.glb(&type1WithoutNullabilityMarker, type2);
        }
        if isNullableTypeConstructorApplication(scope, type1) && isNullableTypeConstructorApplication(scope, type2) {
            let result = self.glb(&type1WithoutNullabilityMarker, &type2WithoutNullabilityMarker);
            return self.withNullability(&result, Nullability::nullable);
        }

        match (type1, type2) {
            (D::Function(f), D::Function(g)) => return self.getFunctionStandardLowerBound(f, g),
            (D::Record(r1), D::Record(r2)) => return self.getRecordStandardLowerBound(r1, r2),
            _ => {}
        }

        if self.isSubtypeOf(&self.greatestClosureForLowerBound(&type1WithoutNullabilityMarker), &self.greatestClosureForLowerBound(&type2WithoutNullabilityMarker)) {
            return self.withNullability(type1, intersectNullabilities(self.nullabilityOf(type1), self.nullabilityOf(type2)));
        }
        if self.isSubtypeOf(&self.greatestClosureForLowerBound(&type2WithoutNullabilityMarker), &self.greatestClosureForLowerBound(&type1WithoutNullabilityMarker)) {
            return self.withNullability(type2, intersectNullabilities(self.nullabilityOf(type2), self.nullabilityOf(type1)));
        }

        match (type1, type2) {
            (D::FutureOr { typeArgument: t1, .. }, D::FutureOr { typeArgument: t2, .. }) => {
                let argument = self.getStandardLowerBound(t1, t2);
                let n = self.declared(&argument);
                return D::FutureOr { declaredNullability: n, typeArgument: Box::new(argument) };
            }
            (D::FutureOr { typeArgument: t1, .. }, _) => {
                if let Some(t2) = self.futureArgument(type2) {
                    return D::Interface {
                        nullability: intersectNullabilities(self.declared(type1), self.declared(type2)),
                        classReference: self.coreTypes.futureClass,
                        typeArguments: vec![self.getStandardLowerBound(t1, t2)],
                    };
                }
                return self.getStandardLowerBound(t1, type2);
            }
            (_, D::FutureOr { typeArgument: t2, .. }) => {
                if let Some(t1) = self.futureArgument(type1) {
                    return D::Interface {
                        nullability: intersectNullabilities(self.declared(type1), self.declared(type2)),
                        classReference: self.coreTypes.futureClass,
                        typeArguments: vec![self.getStandardLowerBound(t2, t1)],
                    };
                }
                return self.getStandardLowerBound(t2, type1);
            }
            _ => {}
        }

        let isDeclarationLike =
            |t: &DartType| matches!(t, D::Interface { .. } | D::Record(_) | D::Extension { .. } | D::TypeParameter { .. } | D::Intersection { .. });
        if isDeclarationLike(type1) || isDeclarationLike(type2) {
            return neverFromNullability(combineNullabilitiesForSubstitution(
                Nullability::nonNullable,
                intersectNullabilities(self.declared(type1), self.declared(type2)),
            ));
        }
        panic!("Unsupported type combination: getStandardLowerBoundInternal");
    }

    /// `getStandardUpperBound`.
    pub fn getStandardUpperBound(&self, type1: &DartType, type2: &DartType) -> DartType {
        if matches!(type1, DartType::Invalid) || matches!(type2, DartType::Invalid) {
            return DartType::Invalid;
        }
        self.lub(type1, type2)
    }

    /// `_getStandardUpperBound`.
    fn lub(&self, type1: &DartType, type2: &DartType) -> DartType {
        if self.scope.equal(type1, type2) {
            return type1.clone();
        }
        self.getStandardUpperBoundInternal(type1, type2)
    }

    /// `getStandardUpperBoundInternal`.
    pub fn getStandardUpperBoundInternal(&self, type1: &DartType, type2: &DartType) -> DartType {
        if let Some(hooks) = &self.hooks {
            if let Some(result) = hooks.getStandardUpperBoundInternal(self, type1, type2) {
                return result;
            }
        }
        use DartType as D;
        let scope = &self.scope;
        let typeWithoutNullabilityMarker1 = computeTypeWithoutNullabilityMarker(scope, type1);
        let typeWithoutNullabilityMarker2 = computeTypeWithoutNullabilityMarker(scope, type2);

        if matches!(type1, D::Invalid) || matches!(type2, D::Invalid) {
            return D::Invalid;
        }
        if let D::Typedef { .. } = type1 {
            return self.getStandardUpperBoundInternal(&scope.unalias(type1), type2);
        }
        if let D::Typedef { .. } = type2 {
            return self.getStandardUpperBoundInternal(type1, &scope.unalias(type2));
        }

        let (top1, top2) = (self.isTop(type1), self.isTop(type2));
        if top1 && top2 {
            return if self.moretop(type1, type2) { type1.clone() } else { type2.clone() };
        }
        if top1 {
            return type1.clone();
        }
        if top2 {
            return type2.clone();
        }

        let (bottom1, bottom2) = (self.isBottom(type1), self.isBottom(type2));
        if bottom1 && bottom2 {
            return if self.morebottom(type1, type2) { type2.clone() } else { type1.clone() };
        }
        if bottom1 {
            return type2.clone();
        }
        if bottom2 {
            return type1.clone();
        }

        if let D::Intersection { .. } = type1 {
            return self.getIntersectionStandardUpperBound(type1, type2);
        }
        if let D::Intersection { .. } = type2 {
            return self.getIntersectionStandardUpperBound(type2, type1);
        }

        let (null1, null2) = (self.isNull(type1), self.isNull(type2));
        if null1 && null2 {
            return if self.morebottom(type1, type2) { type2.clone() } else { type1.clone() };
        }
        if null1 {
            return self.withNullability(type2, Nullability::nullable);
        }
        if null2 {
            return self.withNullability(type1, Nullability::nullable);
        }

        let (object1, object2) = (self.isObject(type1), self.isObject(type2));
        if object1 && object2 {
            return if self.moretop(type1, type2) { type1.clone() } else { type2.clone() };
        }
        if object1 {
            if self.nullabilityOf(type2) == Nullability::nonNullable {
                return type1.clone();
            }
            return self.withNullability(type1, Nullability::nullable);
        }
        if object2 {
            if self.nullabilityOf(type1) == Nullability::nonNullable {
                return type2.clone();
            }
            return self.withNullability(type2, Nullability::nullable);
        }

        if isNullableTypeConstructorApplication(scope, type1) || isNullableTypeConstructorApplication(scope, type2) {
            let result = self.lub(&computeTypeWithoutNullabilityMarker(scope, type1), &computeTypeWithoutNullabilityMarker(scope, type2));
            return self.withNullability(&result, Nullability::nullable);
        }

        if let D::TypeParameter { parameter, .. } = type1 {
            return self.getTypeVariableStandardUpperBound(type1, type2, &scope.bound(*parameter), *parameter);
        }
        if let D::TypeParameter { parameter, .. } = type2 {
            return self.getTypeVariableStandardUpperBound(type2, type1, &scope.bound(*parameter), *parameter);
        }

        let functionClass = self.coreTypes.functionClass;
        let recordClass = self.coreTypes.recordClass;
        let isClass = |t: &DartType, c: CnId| matches!(t, D::Interface { classReference, .. } if *classReference == c);
        match (type1, type2) {
            (D::Function(f), D::Function(g)) => return self.getFunctionStandardUpperBound(f, g),
            (D::Function(_), _) if isClass(type2, functionClass) => {
                return self.rawType(functionClass, uniteNullabilities(self.declared(type1), self.declared(type2)));
            }
            (D::Function(_), _) => return self.lub(&self.objectNonNullable(), type2),
            (_, D::Function(_)) if isClass(type1, functionClass) => {
                return self.rawType(functionClass, uniteNullabilities(self.declared(type1), self.declared(type2)));
            }
            (_, D::Function(_)) => return self.lub(type1, &self.objectNonNullable()),
            _ => {}
        }
        match (type1, type2) {
            (D::Record(r1), D::Record(r2)) => return self.getRecordStandardUpperBound(r1, r2),
            (D::Record(_), _) if isClass(type2, recordClass) => {
                return self.rawType(recordClass, uniteNullabilities(self.declared(type1), self.declared(type2)));
            }
            (D::Record(_), _) => return self.lub(&self.objectNonNullable(), type2),
            (_, D::Record(_)) if isClass(type1, recordClass) => {
                return self.rawType(recordClass, uniteNullabilities(self.declared(type1), self.declared(type2)));
            }
            (_, D::Record(_)) => return self.lub(type1, &self.objectNonNullable()),
            _ => {}
        }

        let futureOrArguments: Option<(&DartType, &DartType)> = match (type1, type2) {
            (D::FutureOr { typeArgument: t1, .. }, D::FutureOr { typeArgument: t2, .. }) => Some((t1, t2)),
            (D::FutureOr { typeArgument: t1, .. }, _) => Some((t1, self.futureArgument(type2).unwrap_or(type2))),
            (_, D::FutureOr { typeArgument: t2, .. }) => Some((self.futureArgument(type1).unwrap_or(type1), t2)),
            _ => None,
        };
        if let Some((t1, t2)) = futureOrArguments {
            return D::FutureOr {
                declaredNullability: uniteNullabilities(self.declared(type1), self.declared(type2)),
                typeArgument: Box::new(self.getStandardUpperBound(t1, t2)),
            };
        }

        if self.isSubtypeOf(&self.leastClosureForUpperBound(&typeWithoutNullabilityMarker1), &self.leastClosureForUpperBound(&typeWithoutNullabilityMarker2)) {
            return self.withNullability(type2, uniteNullabilities(self.nullabilityOf(type1), self.nullabilityOf(type2)));
        }
        if self.isSubtypeOf(&self.leastClosureForUpperBound(&typeWithoutNullabilityMarker2), &self.leastClosureForUpperBound(&typeWithoutNullabilityMarker1)) {
            return self.withNullability(type1, uniteNullabilities(self.declared(type1), self.declared(type2)));
        }

        let declarationOf = |t: &DartType| -> Option<(CnId, bool, Vec<DartType>)> {
            match t {
                D::Interface { classReference, typeArguments, .. } => Some((*classReference, false, typeArguments.clone())),
                D::Extension { extensionTypeDeclarationReference, typeArguments, .. } => {
                    Some((*extensionTypeDeclarationReference, true, typeArguments.clone()))
                }
                _ => None,
            }
        };
        if let (Some((d1, isExtension, leftArguments)), Some((d2, _, rightArguments))) = (declarationOf(type1), declarationOf(type2)) {
            if d1 == d2 {
                let typeParameters: &[TypeParameter] = if isExtension {
                    &self.index().extensionType(d1).expect("extension type").typeParameters
                } else {
                    &self.index().class(d1).expect("class").typeParameters
                };
                let mut typeArguments = leftArguments.clone();
                for i in 0..typeParameters.len() {
                    let variance = parameterVariance(&typeParameters[i]);
                    if variance == Variance::contravariant {
                        typeArguments[i] = self.glb(&leftArguments[i], &rightArguments[i]);
                    } else if variance == Variance::invariant {
                        if !self.areMutualSubtypes(&leftArguments[i], &rightArguments[i]) {
                            return self.getLegacyLeastUpperBound(type1, type2);
                        }
                    } else {
                        typeArguments[i] = self.lub(&leftArguments[i], &rightArguments[i]);
                    }
                }
                let n = uniteNullabilities(self.declared(type1), self.declared(type2));
                if isExtension {
                    return scope.newExtensionType(d1, n, typeArguments);
                }
                return D::Interface { nullability: n, classReference: d1, typeArguments };
            }
            return self.getLegacyLeastUpperBound(type1, type2);
        }
        panic!("Unsupported type combination: getStandardUpperBoundInternal");
    }

    /// `_getFunctionStandardLowerBound`.
    fn getFunctionStandardLowerBound(&self, f: &FunctionType, g: &FunctionType) -> DartType {
        let scope = &self.scope;
        let haveNamed = !f.namedParameters.is_empty() || !g.namedParameters.is_empty();
        let haveOptionalPositional = (f.requiredParameterCount as usize) < f.positionalParameters.len()
            || (g.requiredParameterCount as usize) < g.positionalParameters.len();
        let fallbackResult = || neverFromNullability(intersectNullabilities(f.nullability, g.nullability));
        if haveNamed && haveOptionalPositional {
            return fallbackResult();
        }
        if haveNamed && f.positionalParameters.len() != g.positionalParameters.len() {
            return fallbackResult();
        }
        let m = f.typeParameters.len();
        let mut boundsMatch = false;
        let mut g = std::borrow::Cow::Borrowed(g);
        if g.typeParameters.len() == m {
            boundsMatch = true;
            if m != 0 {
                let fParametersAsArguments: Vec<DartType> = f.typeParameters.iter().map(|p| scope.withDefaultNullability(p.id)).collect();
                let instantiator = FunctionTypeInstantiator::fromInstantiation(&g, fParametersAsArguments);
                for i in 0..m {
                    if !boundsMatch {
                        break;
                    }
                    if !self.areMutualSubtypes(&scope.bound(f.typeParameters[i].id), &instantiator.substitute(scope, &scope.bound(g.typeParameters[i].id))) {
                        boundsMatch = false;
                    }
                }
                let without = DartType::Function(Box::new(FunctionType { typeParameters: vec![], ..(*g).clone() }));
                let DartType::Function(substituted) = instantiator.substitute(scope, &without) else { unreachable!() };
                g = std::borrow::Cow::Owned(*substituted);
            }
        }
        if !boundsMatch {
            return fallbackResult();
        }
        let maxPos = f.positionalParameters.len().max(g.positionalParameters.len());
        let minPos = f.positionalParameters.len().min(g.positionalParameters.len());
        let mut positionalParameters: Vec<DartType> = vec![DartType::Dynamic; maxPos];
        for i in 0..minPos {
            positionalParameters[i] = self.lub(&f.positionalParameters[i], &g.positionalParameters[i]);
        }
        for i in minPos..f.positionalParameters.len() {
            positionalParameters[i] = f.positionalParameters[i].clone();
        }
        for i in minPos..g.positionalParameters.len() {
            positionalParameters[i] = g.positionalParameters[i].clone();
        }
        let mut namedParameters: Vec<NamedType> = Vec::new();
        {
            let (mut i, mut j) = (0, 0);
            while i < f.namedParameters.len() && j < g.namedParameters.len() {
                let named1 = &f.namedParameters[i];
                let named2 = &g.namedParameters[j];
                let order = scope.compareNames(named1.name, named2.name);
                let named = if order.is_lt() {
                    i += 1;
                    NamedType { name: named1.name, r#type: named1.r#type.clone(), isRequired: false }
                } else if order.is_gt() {
                    j += 1;
                    NamedType { name: named2.name, r#type: named2.r#type.clone(), isRequired: false }
                } else {
                    i += 1;
                    j += 1;
                    NamedType {
                        name: named1.name,
                        r#type: self.lub(&named1.r#type, &named2.r#type),
                        isRequired: named1.isRequired && named2.isRequired,
                    }
                };
                namedParameters.push(named);
            }
            while i < f.namedParameters.len() {
                let named1 = &f.namedParameters[i];
                namedParameters.push(NamedType { name: named1.name, r#type: named1.r#type.clone(), isRequired: false });
                i += 1;
            }
            while j < g.namedParameters.len() {
                let named2 = &g.namedParameters[j];
                namedParameters.push(NamedType { name: named2.name, r#type: named2.r#type.clone(), isRequired: false });
                j += 1;
            }
        }
        let returnType = self.glb(&f.returnType, &g.returnType);
        DartType::Function(Box::new(FunctionType {
            nullability: intersectNullabilities(f.nullability, g.nullability),
            typeParameters: f.typeParameters.clone(),
            requiredParameterCount: f.requiredParameterCount.min(g.requiredParameterCount),
            positionalParameters,
            namedParameters,
            returnType: Box::new(returnType),
        }))
    }

    /// `_getRecordStandardLowerBound`.
    fn getRecordStandardLowerBound(&self, r1: &RecordType, r2: &RecordType) -> DartType {
        let fallbackResult = || neverFromNullability(intersectNullabilities(r1.nullability, r2.nullability));
        if r1.positional.len() != r2.positional.len() || r1.named.len() != r2.named.len() {
            return fallbackResult();
        }
        for (a, b) in r1.named.iter().zip(&r2.named) {
            if self.scope.string(a.name) != self.scope.string(b.name) {
                return fallbackResult();
            }
        }
        let positional = r1.positional.iter().zip(&r2.positional).map(|(a, b)| self.glb(a, b)).collect();
        let named = r1
            .named
            .iter()
            .zip(&r2.named)
            .map(|(a, b)| NamedType { name: a.name, r#type: self.glb(&a.r#type, &b.r#type), isRequired: false })
            .collect();
        DartType::Record(Box::new(RecordType { nullability: intersectNullabilities(r1.nullability, r2.nullability), positional, named }))
    }

    /// `_getFunctionStandardUpperBound`.
    fn getFunctionStandardUpperBound(&self, f: &FunctionType, g: &FunctionType) -> DartType {
        let scope = &self.scope;
        let haveNamed = !f.namedParameters.is_empty() || !g.namedParameters.is_empty();
        let haveOptionalPositional = (f.requiredParameterCount as usize) < f.positionalParameters.len()
            || (g.requiredParameterCount as usize) < g.positionalParameters.len();
        let fallbackResult = || self.rawType(self.coreTypes.functionClass, uniteNullabilities(f.nullability, g.nullability));
        if haveNamed && haveOptionalPositional {
            return fallbackResult();
        }
        if !haveNamed && f.requiredParameterCount != g.requiredParameterCount {
            return fallbackResult();
        }
        if haveNamed {
            if f.positionalParameters.len() != g.positionalParameters.len() {
                return fallbackResult();
            }
            let (mut i, mut j) = (0, 0);
            while i < f.namedParameters.len() && j < g.namedParameters.len() {
                let named1 = &f.namedParameters[i];
                let named2 = &g.namedParameters[j];
                let order = scope.compareNames(named1.name, named2.name);
                if order.is_lt() {
                    if named1.isRequired {
                        return fallbackResult();
                    }
                    i += 1;
                } else if order.is_gt() {
                    if named2.isRequired {
                        return fallbackResult();
                    }
                    j += 1;
                } else {
                    i += 1;
                    j += 1;
                }
            }
            while i < f.namedParameters.len() {
                if f.namedParameters[i].isRequired {
                    return fallbackResult();
                }
                i += 1;
            }
            while j < g.namedParameters.len() {
                if g.namedParameters[j].isRequired {
                    return fallbackResult();
                }
                j += 1;
            }
        }
        let m = f.typeParameters.len();
        let mut boundsMatch = false;
        let mut instantiator: Option<FunctionTypeInstantiator> = None;
        if g.typeParameters.len() == m {
            boundsMatch = true;
            if m != 0 {
                let fTypeParametersAsTypes: Vec<DartType> = f.typeParameters.iter().map(|p| scope.withDefaultNullability(p.id)).collect();
                let gIds: Vec<TypeParamId> = g.typeParameters.iter().map(|p| p.id).collect();
                let inst = FunctionTypeInstantiator::fromIterables(&gIds, fTypeParametersAsTypes);
                for i in 0..m {
                    if !boundsMatch {
                        break;
                    }
                    if !self.areMutualSubtypes(&scope.bound(f.typeParameters[i].id), &inst.substitute(scope, &scope.bound(g.typeParameters[i].id))) {
                        boundsMatch = false;
                    }
                }
                instantiator = Some(inst);
            }
        }
        if !boundsMatch {
            return fallbackResult();
        }
        let substituted = |t: &DartType| match &instantiator {
            Some(inst) => inst.substitute(scope, t),
            None => t.clone(),
        };
        let minPos = f.positionalParameters.len().min(g.positionalParameters.len());
        let positionalParameters: Vec<DartType> =
            (0..minPos).map(|i| self.glb(&f.positionalParameters[i], &substituted(&g.positionalParameters[i]))).collect();
        let mut namedParameters: Vec<NamedType> = Vec::new();
        {
            let (mut i, mut j) = (0, 0);
            while i < f.namedParameters.len() && j < g.namedParameters.len() {
                let named1 = &f.namedParameters[i];
                let named2 = &g.namedParameters[j];
                let order = scope.compareNames(named1.name, named2.name);
                if order.is_lt() {
                    i += 1;
                } else if order.is_gt() {
                    j += 1;
                } else {
                    namedParameters.push(NamedType {
                        name: named1.name,
                        r#type: self.glb(&named1.r#type, &substituted(&named2.r#type)),
                        isRequired: named1.isRequired || named2.isRequired,
                    });
                    i += 1;
                    j += 1;
                }
            }
        }
        let returnType = self.lub(&f.returnType, &substituted(&g.returnType));
        DartType::Function(Box::new(FunctionType {
            nullability: uniteNullabilities(f.nullability, g.nullability),
            typeParameters: f.typeParameters.clone(),
            requiredParameterCount: f.requiredParameterCount,
            positionalParameters,
            namedParameters,
            returnType: Box::new(returnType),
        }))
    }

    /// `_getRecordStandardUpperBound`.
    fn getRecordStandardUpperBound(&self, r1: &RecordType, r2: &RecordType) -> DartType {
        let fallbackResult = || self.rawType(self.coreTypes.recordClass, uniteNullabilities(r1.nullability, r2.nullability));
        if r1.positional.len() != r2.positional.len() || r1.named.len() != r2.named.len() {
            return fallbackResult();
        }
        for (a, b) in r1.named.iter().zip(&r2.named) {
            if self.scope.string(a.name) != self.scope.string(b.name) {
                return fallbackResult();
            }
        }
        let positional = r1.positional.iter().zip(&r2.positional).map(|(a, b)| self.lub(a, b)).collect();
        let named = r1
            .named
            .iter()
            .zip(&r2.named)
            .map(|(a, b)| NamedType { name: a.name, r#type: self.lub(&a.r#type, &b.r#type), isRequired: false })
            .collect();
        DartType::Record(Box::new(RecordType { nullability: uniteNullabilities(r1.nullability, r2.nullability), positional, named }))
    }

    /// `_getTypeVariableStandardUpperBound`.
    fn getTypeVariableStandardUpperBound(&self, type1: &DartType, type2: &DartType, bound1: &DartType, target: TypeParamId) -> DartType {
        let scope = &self.scope;
        if self.isSubtypeOf(&self.leastClosureForUpperBound(type1), &self.leastClosureForUpperBound(type2)) {
            let n = combineNullabilitiesForSubstitution(self.nullabilityOf(type2), uniteNullabilities(self.declared(type1), self.nullabilityOf(type2)));
            return self.withNullability(type2, n);
        }
        if self.isSubtypeOf(&self.leastClosureForUpperBound(type2), &self.leastClosureForUpperBound(type1)) {
            let n = combineNullabilitiesForSubstitution(self.declared(type1), uniteNullabilities(self.declared(type1), self.nullabilityOf(type2)));
            return self.withNullability(type1, n);
        }
        let (structural, nominal) = if scope.isStructural(target) { (vec![target], vec![]) } else { (vec![], vec![target]) };
        let mut eliminator = TypeParameterEliminator::new(structural, nominal, self.coreTypes.objectClass, self.coreTypes.functionClass);
        let result = self.lub(&eliminator.eliminateToGreatest(scope, bound1), type2);
        let n = combineNullabilitiesForSubstitution(self.declared(&result), uniteNullabilities(self.declared(bound1), self.nullabilityOf(type2)));
        self.withNullability(&result, n)
    }

    /// `_getIntersectionStandardUpperBound`.
    fn getIntersectionStandardUpperBound(&self, type1: &DartType, type2: &DartType) -> DartType {
        let scope = &self.scope;
        let DartType::Intersection { left: demoted, right } = type1 else { unreachable!() };
        if self.isSubtypeOf(&self.leastClosureForUpperBound(demoted), &self.leastClosureForUpperBound(type2)) {
            return self.withNullability(type2, uniteNullabilities(self.declared(type1), self.declared(type2)));
        }
        if self.isSubtypeOf(&self.leastClosureForUpperBound(type2), &self.leastClosureForUpperBound(demoted)) {
            return self.withNullability(demoted, uniteNullabilities(self.declared(demoted), self.declared(type2)));
        }
        let DartType::TypeParameter { parameter, .. } = **demoted else { unreachable!() };
        let mut eliminator = TypeParameterEliminator::new(vec![], vec![parameter], self.coreTypes.objectClass, self.coreTypes.functionClass);
        let mut resultingNullability = uniteNullabilities(self.declared(right), self.nullabilityOf(type2));
        if resultingNullability == Nullability::undetermined {
            resultingNullability = Nullability::nullable;
        }
        let result = self.lub(&eliminator.eliminateToGreatest(scope, right), type2);
        self.withNullability(&result, resultingNullability)
    }

    // ---- lib/class_hierarchy.dart (`ClosedWorldClassHierarchy`).

    /// `_ClassInfo.depth` (`_topologicalSortVisit`).
    pub fn classDepth(&self, class: CnId) -> i64 {
        if let Some(depth) = self.depths.borrow().get(&class) {
            return *depth;
        }
        let node = self.index().class(class).expect("class");
        let mut superDepth = -1;
        for supertype in node.supertype.iter().chain(node.mixedInType.iter()).chain(node.implementedTypes.iter()) {
            superDepth = superDepth.max(self.classDepth(supertype.className));
        }
        let depth = superDepth + 1;
        self.depths.borrow_mut().insert(class, depth);
        depth
    }

    /// `_LubHeap.sortsBeforeStatic`'s order. Upstream breaks ties within a
    /// depth by topological index; any total order gives the same walk,
    /// since both lists are sorted by it.
    fn rankKey(&self, class: CnId) -> (i64, CnId) {
        (-self.classDepth(class), class)
    }

    /// Every superclass of [class], itself included, each once.
    fn allSuperclasses(&self, class: CnId, into: &mut Vec<CnId>) {
        if into.contains(&class) {
            return;
        }
        into.push(class);
        let node = self.index().class(class).expect("class");
        for supertype in node.supertype.iter().chain(node.mixedInType.iter()).chain(node.implementedTypes.iter()) {
            self.allSuperclasses(supertype.className, into);
        }
    }

    /// `_getRankedSuperclassInfos`.
    fn rankedSuperclasses(&self, class: CnId) -> Vec<CnId> {
        self.rankedComputed.borrow_mut().insert(class);
        let mut list = Vec::new();
        self.allSuperclasses(class, &mut list);
        list.sort_by_key(|c| self.rankKey(*c));
        list
    }

    /// `_getCombinedRankedSuperclassInfosFromList`: upstream's heap keeps
    /// duplicates, so a class reached twice is in the list twice.
    fn combinedRankedSuperclasses(&self, classes: &[CnId]) -> Vec<CnId> {
        if classes.len() == 1 && self.rankedComputed.borrow().contains(&classes[0]) {
            return self.rankedSuperclasses(classes[0]);
        }
        let mut list = Vec::new();
        for class in classes {
            list.push(*class);
            list.extend(self.rankedSuperclasses(*class));
        }
        list.sort_by_key(|c| self.rankKey(*c));
        list
    }

    fn isAnonymousMixin(&self, class: CnId) -> bool {
        self.index().class(class).expect("class").flags & Class::FlagAnonymousMixin != 0
    }

    /// The legacy least upper bound of two interface or extension types
    /// (`_getLegacyLeastUpperBound` of standard_bounds.dart).
    fn getLegacyLeastUpperBound(&self, type1: &DartType, type2: &DartType) -> DartType {
        use DartType as D;
        match (type1, type2) {
            (D::Interface { classReference: c1, .. }, D::Interface { classReference: c2, .. }) => {
                let (classes1, classes2) = if c1 == c2 || self.hierarchy.isSubtypeOf(*c1, *c2) {
                    let l = self.rankedSuperclasses(*c2);
                    (l.clone(), l)
                } else if self.hierarchy.isSubtypeOf(*c2, *c1) {
                    let l = self.rankedSuperclasses(*c1);
                    (l.clone(), l)
                } else {
                    (self.rankedSuperclasses(*c1), self.rankedSuperclasses(*c2))
                };
                self.getLegacyLeastUpperBoundInternal(type1, type2, &classes1, &classes2)
            }
            _ => self.getExtensionLegacyLeastUpperBound(type1, type2),
        }
    }

    fn getExtensionLegacyLeastUpperBound(&self, type1: &DartType, type2: &DartType) -> DartType {
        use DartType as D;
        let mut depths: HashMap<CnId, i64> = HashMap::new();
        // `computeExtensionTypeDeclarationDepth`.
        fn depthOf(types: &Types, declaration: CnId, superInterfaceTypes: &mut Vec<DartType>, depths: &mut HashMap<CnId, i64>) -> i64 {
            if let Some(depth) = depths.get(&declaration) {
                return *depth;
            }
            let node = types.index().extensionType(declaration).expect("extension type");
            let mut maxDepth = 0;
            for implemented in &node.implements {
                match implemented {
                    D::Extension { extensionTypeDeclarationReference, .. } => {
                        let supertypeDepth = depthOf(types, *extensionTypeDeclarationReference, superInterfaceTypes, depths);
                        if supertypeDepth >= maxDepth {
                            maxDepth = supertypeDepth + 1;
                        }
                    }
                    D::Interface { .. } => superInterfaceTypes.push(implemented.clone()),
                    _ => {}
                }
            }
            depths.insert(declaration, maxDepth);
            maxDepth
        }
        // `computeSuperTypes`.
        fn superTypes(types: &Types, ty: &DartType, supertypes: &mut Vec<DartType>, superInterfaceTypes: &mut Vec<DartType>, depths: &mut HashMap<CnId, i64>) {
            let D::Extension { extensionTypeDeclarationReference, .. } = ty else { unreachable!() };
            depthOf(types, *extensionTypeDeclarationReference, superInterfaceTypes, depths);
            supertypes.push(ty.clone());
            let node = types.index().extensionType(*extensionTypeDeclarationReference).expect("extension type");
            for implemented in &node.implements {
                if let D::Extension { extensionTypeDeclarationReference: sup, .. } = implemented {
                    let supertype = types.getExtensionTypeAsInstanceOfExtensionTypeDeclaration(ty, *sup).expect("supertype");
                    superTypes(types, &supertype, supertypes, superInterfaceTypes, depths);
                }
            }
        }
        let mut supertypes1 = Vec::new();
        let mut superInterfaceTypes1 = Vec::new();
        if let D::Extension { .. } = type1 {
            superTypes(self, type1, &mut supertypes1, &mut superInterfaceTypes1, &mut depths);
        } else {
            superInterfaceTypes1 = vec![type1.clone()];
        }
        let mut supertypes2 = Vec::new();
        let mut superInterfaceTypes2 = Vec::new();
        if let D::Extension { .. } = type2 {
            superTypes(self, type2, &mut supertypes2, &mut superInterfaceTypes2, &mut depths);
        } else {
            superInterfaceTypes2 = vec![type2.clone()];
        }
        // `supertypes1.toSet()..retainAll(supertypes2)`, grouped by depth.
        let mut set: Vec<DartType> = Vec::new();
        for t in &supertypes1 {
            if !set.iter().any(|s| self.scope.equal(s, t)) && supertypes2.iter().any(|s| self.scope.equal(s, t)) {
                set.push(t.clone());
            }
        }
        let mut byDepth: Vec<(i64, Vec<DartType>)> = Vec::new();
        for t in set {
            let D::Extension { extensionTypeDeclarationReference, .. } = &t else { unreachable!() };
            let depth = depths[extensionTypeDeclarationReference];
            match byDepth.iter_mut().find(|(d, _)| *d == depth) {
                Some((_, list)) => list.push(t),
                None => byDepth.push((depth, vec![t])),
            }
        }
        let mut maxDepth = -1;
        let mut candidate: Option<DartType> = None;
        for (depth, list) in byDepth {
            if depth > maxDepth && list.len() == 1 {
                maxDepth = depth;
                candidate = list.into_iter().next();
            }
        }
        if let Some(candidate) = candidate {
            return candidate;
        }
        self.getLegacyLeastUpperBoundFromSupertypeLists(type1, type2, &superInterfaceTypes1, &superInterfaceTypes2)
    }

    /// `getLegacyLeastUpperBoundFromSupertypeLists`.
    fn getLegacyLeastUpperBoundFromSupertypeLists(&self, type1: &DartType, type2: &DartType, supertypes1: &[DartType], supertypes2: &[DartType]) -> DartType {
        let scope = &self.scope;
        if supertypes1.is_empty() || supertypes2.is_empty() {
            let potentiallyNullableExtension = |t: &DartType| matches!(t, DartType::Extension { .. }) && scope.isPotentiallyNullable(t);
            if potentiallyNullableExtension(type1) || potentiallyNullableExtension(type2) {
                return self.rawType(self.coreTypes.objectClass, Nullability::nullable);
            }
            return self.rawType(self.coreTypes.objectClass, uniteNullabilities(self.nullabilityOf(type1), self.nullabilityOf(type2)));
        }
        let classOf = |t: &DartType| match t {
            DartType::Interface { classReference, .. } => *classReference,
            _ => unreachable!(),
        };
        let classes1: Vec<CnId> = supertypes1.iter().map(classOf).collect();
        let classes2: Vec<CnId> = supertypes2.iter().map(classOf).collect();
        let combined1 = self.combinedRankedSuperclasses(&classes1);
        let combined2 = self.combinedRankedSuperclasses(&classes2);
        self.getLegacyLeastUpperBoundInternal(type1, type2, &combined1, &combined2)
    }

    /// The class of [ty] as an instance of [class] (`superType1` and
    /// `superType2` of `_getLegacyLeastUpperBoundInternal`).
    fn asInstanceOf(&self, ty: &DartType, class: CnId) -> DartType {
        match ty {
            DartType::Interface { classReference, typeArguments, .. } => {
                if *classReference == class {
                    return ty.clone();
                }
                let supertype = self.hierarchy.getClassAsInstanceOf(*classReference, class).expect("generic supertype");
                let asInterfaceType =
                    DartType::Interface { nullability: Nullability::nonNullable, classReference: supertype.className, typeArguments: supertype.typeArguments };
                let parameters = &self.index().class(*classReference).expect("class").typeParameters;
                TypeSubstitution::fromDeclaration(parameters, typeArguments).substituteType(&self.scope, &asInterfaceType)
            }
            _ => self.getExtensionTypeAsInstanceOfClass(ty, class).expect("supertype"),
        }
    }

    /// `_getLegacyLeastUpperBoundInternal`.
    fn getLegacyLeastUpperBoundInternal(&self, type1: &DartType, type2: &DartType, classes1: &[CnId], classes2: &[CnId]) -> DartType {
        let (mut i1, mut i2) = (0usize, 0usize);
        let mut candidate: Option<DartType> = None;
        let mut currentDepth: i64 = -1;
        let mut numCandidatesAtThisDepth = 0;
        let n = || uniteNullabilities(self.nullabilityOf(type1), self.nullabilityOf(type2));
        loop {
            let next = classes1[i1];
            let next2 = classes2[i2];
            if next != next2 {
                if self.rankKey(next) < self.rankKey(next2) {
                    i1 += 1;
                } else {
                    i2 += 1;
                }
                continue;
            }
            i2 += 1;
            i1 += 1;
            if self.isAnonymousMixin(next) {
                continue;
            }
            let depth = self.classDepth(next);
            if depth != currentDepth {
                if numCandidatesAtThisDepth == 1 {
                    return candidate.unwrap();
                }
                currentDepth = depth;
                numCandidatesAtThisDepth = 0;
                candidate = None;
            } else if numCandidatesAtThisDepth > 1 {
                continue;
            }
            if self.index().class(next).expect("class").typeParameters.is_empty() {
                candidate = Some(self.rawType(next, n()));
                if currentDepth == 0 {
                    return candidate.unwrap();
                }
                numCandidatesAtThisDepth += 1;
            } else {
                let superType1 = self.asInstanceOf(type1, next);
                let superType2 = self.asInstanceOf(type2, next);
                if self.scope.equal(&superType1, &superType2) {
                    candidate = Some(self.withNullability(&superType1, n()));
                    numCandidatesAtThisDepth += 1;
                }
            }
        }
    }
}
