// Port of lib/src/types.dart: `Types`, the subtype test of the language
// specification over kernel types (`performSubtypeCheck`, `isSubtypeOf`,
// `areMutualSubtypes`), with `IsSubtypeOf` of lib/type_environment.dart (a
// success or a failure; upstream's object carries nothing else this test
// reads) and the `CoreTypes.isTop`/`isObject`/`isBottom`/`isNull`
// predicates of lib/core_types.dart. The standard bounds, upstream's
// `StandardBounds` mixin on this class, are in standard_bounds.rs.
use crate::ast::*;
use crate::class_hierarchy::ClassHierarchy;
use crate::core_types::{CoreTypes, Nullability};
use crate::reference_index::NodeIndex;
use crate::src::ast::types::{Scope, Variance, parameterVariance};
use crate::type_algebra::{FunctionTypeInstantiator, TypeSubstitution, combineNullabilitiesForSubstitution, unwrapNullabilityConstructor};

/// The methods of `Types` (with its `StandardBounds`) that a subclass
/// overrides upstream, as front_end's `TypeSchemaEnvironment` does for the
/// unknown type. Each `None` (or the identity) is upstream's base method.
pub trait TypesHooks {
    /// An answer that replaces `performSubtypeCheck`'s.
    fn performSubtypeCheck(&self, _types: &Types, _subtype: &DartType, _supertype: &DartType) -> Option<bool> {
        None
    }
    fn getStandardLowerBoundInternal(&self, _types: &Types, _type1: &DartType, _type2: &DartType) -> Option<DartType> {
        None
    }
    fn getStandardUpperBoundInternal(&self, _types: &Types, _type1: &DartType, _type2: &DartType) -> Option<DartType> {
        None
    }
    fn greatestClosureForLowerBound(&self, _types: &Types, typeSchema: &DartType) -> DartType {
        typeSchema.clone()
    }
    fn leastClosureForUpperBound(&self, _types: &Types, typeSchema: &DartType) -> DartType {
        typeSchema.clone()
    }
}

pub struct Types<'a> {
    pub scope: Scope<'a>,
    pub coreTypes: &'a CoreTypes<'a>,
    pub hierarchy: &'a ClassHierarchy<'a>,
    /// `_ClassInfo.depth`, by class (standard_bounds.rs).
    pub(crate) depths: std::cell::RefCell<std::collections::HashMap<CnId, i64>>,
    /// The classes whose `_rankedSuperclassInfos` upstream has cached.
    pub(crate) rankedComputed: std::cell::RefCell<std::collections::HashSet<CnId>>,
    /// A subclass's overrides (see [TypesHooks]).
    pub hooks: Option<Box<dyn TypesHooks + 'a>>,
}

impl<'a> Types<'a> {
    pub fn new(coreTypes: &'a CoreTypes<'a>, hierarchy: &'a ClassHierarchy<'a>) -> Self {
        Types { scope: Scope::new(coreTypes.index), coreTypes, hierarchy, depths: Default::default(), rankedComputed: Default::default(), hooks: None }
    }

    pub fn index(&self) -> &'a NodeIndex<'a> {
        self.scope.index
    }

    /// `isSubtypeOf`.
    pub fn isSubtypeOf(&self, s: &DartType, t: &DartType) -> bool {
        self.performSubtypeCheck(s, t)
    }

    /// `areMutualSubtypes`.
    pub fn areMutualSubtypes(&self, s: &DartType, t: &DartType) -> bool {
        self.performMutualSubtypesCheck(s, t)
    }

    /// `performMutualSubtypesCheck`.
    pub fn performMutualSubtypesCheck(&self, a: &DartType, b: &DartType) -> bool {
        self.performSubtypeCheck(a, b) && self.performSubtypeCheck(b, a)
    }

    /// `IsSubtypeOf.basedSolelyOnNullabilities`.
    fn basedSolelyOnNullabilities(&self, subtype: &DartType, supertype: &DartType) -> bool {
        if matches!(subtype, DartType::Invalid) {
            return matches!(supertype, DartType::Invalid);
        }
        if matches!(supertype, DartType::Invalid) {
            return false;
        }
        self.basedSolelyOnNullabilitiesNotInvalidType(subtype, supertype)
    }

    /// `IsSubtypeOf.basedSolelyOnNullabilitiesNotInvalidType`.
    fn basedSolelyOnNullabilitiesNotInvalidType(&self, subtype: &DartType, supertype: &DartType) -> bool {
        let scope = &self.scope;
        if scope.isPotentiallyNullable(subtype) && scope.isPotentiallyNonNullable(supertype) {
            if scope.nullability(subtype) == Nullability::undetermined && scope.nullability(supertype) == Nullability::undetermined {
                let mut unwrappedSubtype = subtype;
                let mut unwrappedSupertype = supertype;
                while let DartType::FutureOr { typeArgument, .. } = unwrappedSubtype {
                    unwrappedSubtype = typeArgument;
                }
                while let DartType::FutureOr { typeArgument, .. } = unwrappedSupertype {
                    unwrappedSupertype = typeArgument;
                }
                if scope.nullability(unwrappedSubtype) == scope.nullability(unwrappedSupertype) {
                    return true;
                }
            }
            return false;
        }
        true
    }

    fn future(&self, nullability: u8, argument: &DartType) -> DartType {
        DartType::Interface { nullability, classReference: self.coreTypes.futureClass, typeArguments: vec![argument.clone()] }
    }

    fn isStructural(&self, id: TypeParamId) -> bool {
        self.scope.isStructural(id)
    }

    /// `performSubtypeCheck`.
    pub fn performSubtypeCheck(&self, s: &DartType, t: &DartType) -> bool {
        use DartType as D;
        let scope = &self.scope;
        if let Some(hooks) = &self.hooks {
            if let Some(result) = hooks.performSubtypeCheck(self, s, t) {
                return result;
            }
        }
        if scope.equal(s, t) {
            return true;
        }
        let objectClass = self.coreTypes.objectClass;
        match (s, t) {
            (D::Invalid, _) | (_, D::Invalid) => return true,
            (_, D::Dynamic) => return true,
            (_, D::Void) => return true,
            (D::Never { .. }, _) => return self.basedSolelyOnNullabilities(s, t),
            (D::Null, _) => return self.basedSolelyOnNullabilities(s, t),
            _ => {}
        }
        if let D::Interface { classReference, .. } = t {
            if *classReference == objectClass {
                if let D::Extension { .. } = s {
                    let erasure = scope.computeExtensionTypeErasure(s);
                    if scope.isPotentiallyNullable(&erasure) && !scope.isPotentiallyNullable(t) {
                        return false;
                    }
                }
                if !matches!(s, D::FutureOr { .. }) {
                    return self.basedSolelyOnNullabilities(s, t);
                }
            }
        }
        match t {
            D::Interface { classReference: tClass, typeArguments: tArguments, .. } => match s {
                D::Dynamic | D::Void => false,
                D::Interface { classReference: sClass, typeArguments: sArguments, .. } => {
                    let asSupertypeArguments = if sClass == tClass {
                        Some(sArguments.clone())
                    } else {
                        self.getInterfaceTypeArgumentsAsInstanceOfClass(*sClass, sArguments, *tClass)
                    };
                    let Some(asSupertypeArguments) = asSupertypeArguments else { return false };
                    if asSupertypeArguments.is_empty() {
                        return self.basedSolelyOnNullabilitiesNotInvalidType(s, t);
                    }
                    let parameters = &self.index().class(*tClass).expect("class").typeParameters;
                    self.areTypeArgumentsOfSubtypeKernel(&asSupertypeArguments, tArguments, parameters)
                        && self.basedSolelyOnNullabilitiesNotInvalidType(s, t)
                }
                D::Function(_) => *tClass == self.coreTypes.functionClass && self.basedSolelyOnNullabilities(s, t),
                D::TypeParameter { parameter, .. } => {
                    self.performSubtypeCheck(&scope.bound(*parameter), t) && self.basedSolelyOnNullabilities(s, t)
                }
                D::Intersection { right, .. } => self.performSubtypeCheck(right, t),
                D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t) && self.basedSolelyOnNullabilities(s, t),
                D::FutureOr { typeArgument, .. } => {
                    self.performSubtypeCheck(&self.future(Nullability::nonNullable, typeArgument), t)
                        && self.performSubtypeCheck(typeArgument, t)
                        && self.basedSolelyOnNullabilities(s, t)
                }
                D::Record(_) => *tClass == self.coreTypes.recordClass && self.basedSolelyOnNullabilities(s, t),
                D::Extension { .. } => {
                    let Some(asSupertypeArguments) = self.getExtensionTypeArgumentsAsInstanceOfClass(s, *tClass) else { return false };
                    if asSupertypeArguments.is_empty() {
                        return self.basedSolelyOnNullabilitiesNotInvalidType(s, t);
                    }
                    let parameters = &self.index().class(*tClass).expect("class").typeParameters;
                    self.areTypeArgumentsOfSubtypeKernel(&asSupertypeArguments, tArguments, parameters)
                        && self.basedSolelyOnNullabilitiesNotInvalidType(s, t)
                }
                D::Invalid | D::Never { .. } | D::Null => unreachable!(),
            },
            D::Function(tFunction) => match s {
                D::Dynamic | D::Void | D::Interface { .. } => false,
                D::Function(sFunction) => self.functionSubtype(sFunction, tFunction, s, t),
                D::TypeParameter { parameter, .. } => {
                    self.performSubtypeCheck(&scope.bound(*parameter), t) && self.basedSolelyOnNullabilities(s, t)
                }
                D::Intersection { right, .. } => self.performSubtypeCheck(right, t),
                D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t),
                D::FutureOr { .. } | D::Record(_) | D::Extension { .. } => false,
                D::Invalid | D::Never { .. } | D::Null => unreachable!(),
            },
            D::TypeParameter { parameter: tParameter, .. } if !self.isStructural(*tParameter) => match s {
                D::Dynamic | D::Void | D::Interface { .. } | D::Function(_) => false,
                D::TypeParameter { parameter: sParameter, .. } if !self.isStructural(*sParameter) => {
                    let mut result = true;
                    if sParameter != tParameter {
                        result = self.performSubtypeCheck(&scope.bound(*sParameter), t);
                    }
                    if scope.nullability(s) == Nullability::undetermined && scope.nullability(t) == Nullability::undetermined {
                        return result;
                    }
                    result && self.basedSolelyOnNullabilities(s, t)
                }
                D::TypeParameter { parameter: sParameter, .. } => {
                    let result = self.performSubtypeCheck(&scope.bound(*sParameter), t);
                    if scope.nullability(s) == Nullability::undetermined && scope.nullability(t) == Nullability::undetermined {
                        return result;
                    }
                    result && self.basedSolelyOnNullabilities(s, t)
                }
                D::Intersection { left, right } => {
                    let D::TypeParameter { parameter: leftParameter, .. } = **left else { unreachable!() };
                    if leftParameter == *tParameter {
                        if scope.nullability(s) == Nullability::undetermined && scope.nullability(t) == Nullability::undetermined {
                            return true;
                        }
                        return self.basedSolelyOnNullabilities(s, t);
                    }
                    self.performSubtypeCheck(&scope.withDeclaredNullability(right, scope.nullability(s)), t)
                }
                D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t),
                D::FutureOr { .. } | D::Record(_) | D::Extension { .. } => false,
                D::Invalid | D::Never { .. } | D::Null => unreachable!(),
            },
            D::TypeParameter { parameter: tParameter, .. } => match s {
                D::Dynamic | D::Void | D::Interface { .. } | D::Function(_) => false,
                D::TypeParameter { parameter: sParameter, .. } if self.isStructural(*sParameter) => {
                    let mut result = true;
                    if sParameter != tParameter {
                        result = self.performSubtypeCheck(&scope.bound(*sParameter), t);
                    }
                    if scope.nullability(s) == Nullability::undetermined && scope.nullability(t) == Nullability::undetermined {
                        return result;
                    }
                    result && self.basedSolelyOnNullabilities(s, t)
                }
                D::TypeParameter { .. } => false,
                D::Intersection { .. } => false,
                D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t),
                D::FutureOr { .. } | D::Record(_) | D::Extension { .. } => false,
                D::Invalid | D::Never { .. } | D::Null => unreachable!(),
            },
            D::Intersection { left: tLeft, right: tRight } => match s {
                D::Dynamic | D::Void | D::Interface { .. } | D::Function(_) => false,
                D::TypeParameter { parameter: sParameter, .. } if !self.isStructural(*sParameter) => {
                    let D::TypeParameter { parameter: tLeftParameter, .. } = **tLeft else { unreachable!() };
                    let mut result = true;
                    if *sParameter != tLeftParameter {
                        result = self.performSubtypeCheck(&scope.bound(*sParameter), t);
                    }
                    if scope.nullability(s) == Nullability::undetermined && scope.nullability(tLeft) == Nullability::undetermined {
                        return result && self.performSubtypeCheck(s, tRight);
                    }
                    result && self.basedSolelyOnNullabilities(s, tLeft) && self.performSubtypeCheck(s, tRight)
                }
                D::TypeParameter { .. } => false,
                D::Intersection { left: sLeft, right: sRight } => {
                    let D::TypeParameter { parameter: sLeftParameter, .. } = **sLeft else { unreachable!() };
                    let D::TypeParameter { parameter: tLeftParameter, .. } = **tLeft else { unreachable!() };
                    let tLeftResult = if sLeftParameter == tLeftParameter {
                        if scope.nullability(s) == Nullability::undetermined && scope.nullability(tLeft) == Nullability::undetermined {
                            true
                        } else {
                            self.basedSolelyOnNullabilities(s, tLeft)
                        }
                    } else {
                        self.performSubtypeCheck(&scope.withDeclaredNullability(sRight, scope.nullability(s)), tLeft)
                    };
                    tLeftResult && self.performSubtypeCheck(s, tRight)
                }
                D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t),
                D::FutureOr { .. } | D::Record(_) | D::Extension { .. } => false,
                D::Invalid | D::Never { .. } | D::Null => unreachable!(),
            },
            D::Typedef { .. } => match s {
                D::Record(_) => self.performMutualSubtypesCheck(s, &scope.unalias(t)),
                _ => self.performSubtypeCheck(&if matches!(s, D::Typedef { .. }) { scope.unalias(s) } else { s.clone() }, &scope.unalias(t)),
            },
            D::FutureOr { typeArgument: tArgument, declaredNullability: tDeclared } => {
                let tNullability = scope.nullability(t);
                match s {
                    D::Dynamic | D::Void | D::Function(_) | D::Record(_) => {
                        self.performSubtypeCheck(s, &scope.withDeclaredNullability(tArgument, tNullability))
                    }
                    D::Interface { .. } | D::Extension { .. } => {
                        self.performSubtypeCheck(s, &scope.withDeclaredNullability(tArgument, tNullability))
                            || self.performSubtypeCheck(s, &self.future(tNullability, tArgument))
                    }
                    D::TypeParameter { parameter, declaredNullability } if !self.isStructural(*parameter) => {
                        let bound = scope.bound(*parameter);
                        self.performSubtypeCheck(
                            s,
                            &scope.withDeclaredNullability(
                                tArgument,
                                combineNullabilitiesForSubstitution(scope.declaredNullability(tArgument), *tDeclared),
                            ),
                        ) || self.performSubtypeCheck(
                            &scope.withDeclaredNullability(
                                &bound,
                                combineNullabilitiesForSubstitution(scope.declaredNullability(&bound), *declaredNullability),
                            ),
                            t,
                        ) || self.performSubtypeCheck(s, &self.future(tNullability, tArgument))
                    }
                    D::TypeParameter { parameter, .. } => {
                        let bound = scope.bound(*parameter);
                        self.performSubtypeCheck(s, &scope.withDeclaredNullability(tArgument, tNullability))
                            || self.performSubtypeCheck(
                                &scope.withDeclaredNullability(
                                    &bound,
                                    combineNullabilitiesForSubstitution(scope.nullability(&bound), scope.nullability(s)),
                                ),
                                t,
                            )
                            || self.performSubtypeCheck(s, &self.future(tNullability, tArgument))
                    }
                    D::Intersection { left, right } => {
                        let D::TypeParameter { parameter, declaredNullability: leftDeclared } = **left else { unreachable!() };
                        let bound = scope.bound(parameter);
                        self.performSubtypeCheck(
                            left,
                            &scope.withDeclaredNullability(
                                tArgument,
                                combineNullabilitiesForSubstitution(scope.declaredNullability(tArgument), *tDeclared),
                            ),
                        ) || self.performSubtypeCheck(
                            &scope.withDeclaredNullability(
                                &bound,
                                combineNullabilitiesForSubstitution(scope.declaredNullability(&bound), leftDeclared),
                            ),
                            t,
                        ) || self.performSubtypeCheck(left, &self.future(tNullability, tArgument))
                            || self.performSubtypeCheck(right, t)
                    }
                    D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t),
                    D::FutureOr { typeArgument: sArgument, .. } => {
                        let sFutureOfArgument = self.future(Nullability::nonNullable, sArgument);
                        let tFutureOfArgument = self.future(Nullability::nonNullable, tArgument);
                        (self.performSubtypeCheck(sArgument, tArgument)
                            || (self.performSubtypeCheck(sArgument, &tFutureOfArgument)
                                && self.performSubtypeCheck(&sFutureOfArgument, tArgument)))
                            && self.basedSolelyOnNullabilities(s, t)
                    }
                    D::Invalid | D::Never { .. } | D::Null => unreachable!(),
                }
            }
            D::Null => match s {
                D::Dynamic | D::Void | D::Interface { .. } | D::Function(_) => false,
                D::TypeParameter { parameter, .. } => self.performSubtypeCheck(&scope.bound(*parameter), t),
                D::Intersection { right, .. } => self.performMutualSubtypesCheck(right, t),
                D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t),
                D::FutureOr { .. } | D::Record(_) | D::Extension { .. } => false,
                D::Invalid | D::Never { .. } | D::Null => unreachable!(),
            },
            D::Never { .. } => match s {
                D::Dynamic | D::Void | D::Interface { .. } | D::Function(_) => false,
                D::TypeParameter { parameter, .. } => {
                    self.performSubtypeCheck(&scope.bound(*parameter), t) && self.basedSolelyOnNullabilities(s, t)
                }
                D::Intersection { right, .. } => self.performSubtypeCheck(right, t),
                D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t),
                D::FutureOr { .. } | D::Record(_) | D::Extension { .. } => false,
                D::Invalid | D::Never { .. } | D::Null => unreachable!(),
            },
            D::Record(tRecord) => match s {
                D::Dynamic | D::Void | D::Interface { .. } | D::Function(_) => false,
                D::TypeParameter { parameter, .. } => {
                    self.performSubtypeCheck(&scope.bound(*parameter), t) && self.basedSolelyOnNullabilities(s, t)
                }
                D::Intersection { right, .. } => self.performSubtypeCheck(right, t),
                D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t),
                D::FutureOr { .. } | D::Extension { .. } => false,
                D::Record(sRecord) => {
                    if sRecord.positional.len() != tRecord.positional.len() || sRecord.named.len() != tRecord.named.len() {
                        return false;
                    }
                    for (a, b) in sRecord.named.iter().zip(&tRecord.named) {
                        if scope.string(a.name) != scope.string(b.name) {
                            return false;
                        }
                    }
                    for (a, b) in sRecord.positional.iter().zip(&tRecord.positional) {
                        if !self.performSubtypeCheck(a, b) {
                            return false;
                        }
                    }
                    for (a, b) in sRecord.named.iter().zip(&tRecord.named) {
                        if !self.performSubtypeCheck(&a.r#type, &b.r#type) {
                            return false;
                        }
                    }
                    self.basedSolelyOnNullabilities(s, t)
                }
                D::Invalid | D::Never { .. } | D::Null => unreachable!(),
            },
            D::Extension { extensionTypeDeclarationReference: tDeclaration, typeArguments: tArguments, .. } => match s {
                D::Dynamic | D::Void | D::Interface { .. } | D::Function(_) => false,
                D::TypeParameter { parameter, .. } => self.performSubtypeCheck(&scope.bound(*parameter), t),
                D::Intersection { right, .. } => self.performSubtypeCheck(right, t),
                D::Typedef { .. } => self.performSubtypeCheck(&scope.unalias(s), t),
                D::FutureOr { .. } | D::Record(_) => false,
                D::Extension { .. } => {
                    let Some(typeArguments) = self.getExtensionTypeArgumentsAsInstanceOfExtensionTypeDeclaration(s, *tDeclaration) else {
                        return false;
                    };
                    let parameters = &self.index().extensionType(*tDeclaration).expect("extension type").typeParameters;
                    self.areTypeArgumentsOfSubtypeKernel(&typeArguments, tArguments, parameters) && self.basedSolelyOnNullabilities(s, t)
                }
                D::Invalid | D::Never { .. } | D::Null => unreachable!(),
            },
            D::Dynamic | D::Void | D::Invalid => unreachable!(),
        }
    }

    fn functionSubtype(&self, sFunction: &FunctionType, tFunction: &FunctionType, s: &DartType, t: &DartType) -> bool {
        let scope = &self.scope;
        let sTypeVariables = &sFunction.typeParameters;
        let tTypeVariables = &tFunction.typeParameters;
        if sTypeVariables.len() != tTypeVariables.len() {
            return false;
        }
        let mut result = true;
        let mut sFunctionType: std::borrow::Cow<FunctionType> = std::borrow::Cow::Borrowed(sFunction);
        if !sTypeVariables.is_empty() {
            let mut typeVariableSubstitution = Vec::new();
            for (sv, tv) in sTypeVariables.iter().zip(tTypeVariables) {
                result = result && self.performMutualSubtypesCheck(&scope.bound(sv.id), &scope.bound(tv.id));
                typeVariableSubstitution.push(scope.withDefaultNullability(tv.id));
            }
            let sIds: Vec<TypeParamId> = sTypeVariables.iter().map(|p| p.id).collect();
            let instantiator = FunctionTypeInstantiator::fromIterables(&sIds, typeVariableSubstitution);
            if !result {
                result = true;
                for (sv, tv) in sTypeVariables.iter().zip(tTypeVariables) {
                    result = result && self.performMutualSubtypesCheck(&instantiator.substitute(scope, &scope.bound(sv.id)), &scope.bound(tv.id));
                    if !result {
                        return false;
                    }
                }
            }
            let withoutTypeParameters = DartType::Function(Box::new(FunctionType { typeParameters: vec![], ..sFunction.clone() }));
            let DartType::Function(substituted) = instantiator.substitute(scope, &withoutTypeParameters) else { unreachable!() };
            sFunctionType = std::borrow::Cow::Owned(*substituted);
        }
        let sFunction = &*sFunctionType;
        result = result && self.performSubtypeCheck(&sFunction.returnType, &tFunction.returnType);
        if !result {
            return false;
        }
        let sPositional = &sFunction.positionalParameters;
        let tPositional = &tFunction.positionalParameters;
        if sFunction.requiredParameterCount > tFunction.requiredParameterCount {
            return false;
        }
        if sPositional.len() < tPositional.len() {
            return false;
        }
        for i in 0..tPositional.len() {
            result = result && self.performSubtypeCheck(&tPositional[i], &sPositional[i]);
            if !result {
                return false;
            }
        }
        let sNamedParameters = &sFunction.namedParameters;
        let tNamedParameters = &tFunction.namedParameters;
        if !sNamedParameters.is_empty() || !tNamedParameters.is_empty() {
            if sPositional.len() != tPositional.len() {
                return false;
            }
            if sFunction.requiredParameterCount != tFunction.requiredParameterCount {
                return false;
            }
            let mut sCount = 0;
            for tNamedParameter in tNamedParameters {
                let name = scope.string(tNamedParameter.name);
                let mut sNamedParameter: Option<&NamedType> = None;
                while sCount < sNamedParameters.len() {
                    sNamedParameter = Some(&sNamedParameters[sCount]);
                    if scope.string(sNamedParameters[sCount].name) == name {
                        break;
                    } else if sNamedParameters[sCount].isRequired {
                        result = false;
                    }
                    sCount += 1;
                }
                if sCount == sNamedParameters.len() {
                    return false;
                }
                sCount += 1;
                let sNamedParameter = sNamedParameter.unwrap();
                result = result && self.performSubtypeCheck(&tNamedParameter.r#type, &sNamedParameter.r#type);
                if !result {
                    return false;
                }
                if sNamedParameter.isRequired && !tNamedParameter.isRequired {
                    result = false;
                }
            }
            while sCount < sNamedParameters.len() {
                if sNamedParameters[sCount].isRequired {
                    result = false;
                }
                sCount += 1;
            }
        }
        result && self.basedSolelyOnNullabilities(s, t)
    }

    /// `areTypeArgumentsOfSubtypeKernel`.
    pub fn areTypeArgumentsOfSubtypeKernel(&self, s: &[DartType], t: &[DartType], p: &[TypeParameter]) -> bool {
        if s.len() != t.len() || s.len() != p.len() {
            panic!("Numbers of type arguments don't match.");
        }
        for i in 0..s.len() {
            let variance = parameterVariance(&p[i]);
            let ok = if variance == Variance::contravariant {
                self.performSubtypeCheck(&t[i], &s[i])
            } else if variance == Variance::invariant {
                self.performMutualSubtypesCheck(&s[i], &t[i])
            } else {
                self.performSubtypeCheck(&s[i], &t[i])
            };
            if !ok {
                return false;
            }
        }
        true
    }

    // ---- lib/class_hierarchy.dart: the type-level "as instance of" queries.

    /// `getClassAsInstanceOf`.
    pub fn getClassAsInstanceOf(&self, class: CnId, superclass: CnId) -> Option<Supertype> {
        self.hierarchy.getClassAsInstanceOf(class, superclass)
    }

    /// `getInterfaceTypeArgumentsAsInstanceOfClass`.
    pub fn getInterfaceTypeArgumentsAsInstanceOfClass(&self, class: CnId, typeArguments: &[DartType], superclass: CnId) -> Option<Vec<DartType>> {
        if class == superclass {
            return Some(typeArguments.to_vec());
        }
        let castedType = self.getClassAsInstanceOf(class, superclass)?;
        if self.index().class(superclass)?.typeParameters.is_empty() {
            return Some(vec![]);
        }
        let parameters = &self.index().class(class)?.typeParameters;
        Some(TypeSubstitution::fromDeclaration(parameters, typeArguments).substituteSupertype(&self.scope, &castedType).typeArguments)
    }

    /// `coreTypes.thisExtensionType`.
    fn thisExtensionType(&self, declaration: CnId, nullability: u8) -> DartType {
        let node = self.index().extensionType(declaration).expect("extension type");
        let args = node.typeParameters.iter().map(|p| self.scope.withDefaultNullability(p.id)).collect();
        self.scope.newExtensionType(declaration, nullability, args)
    }

    fn substituteFromType(&self, from: &DartType, ty: &DartType) -> DartType {
        let (parameters, typeArguments) = match from {
            DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } => {
                (&self.index().extensionType(*extensionTypeDeclarationReference).expect("extension type").typeParameters, typeArguments)
            }
            DartType::Interface { classReference, typeArguments, .. } => {
                (&self.index().class(*classReference).expect("class").typeParameters, typeArguments)
            }
            _ => unreachable!(),
        };
        TypeSubstitution::fromDeclaration(parameters, typeArguments).substituteType(&self.scope, ty)
    }

    /// `getExtensionTypeDeclarationAsInstanceOfExtensionTypeDeclaration`.
    pub fn getExtensionTypeDeclarationAsInstanceOfExtensionTypeDeclaration(&self, sub: CnId, sup: CnId) -> Option<DartType> {
        if sub == sup {
            return Some(self.thisExtensionType(sub, Nullability::nonNullable));
        }
        let node = self.index().extensionType(sub).expect("extension type");
        for implement in &node.implements {
            if let DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } = implement {
                if let Some(supertype) = self.getExtensionTypeDeclarationAsInstanceOfExtensionTypeDeclaration(*extensionTypeDeclarationReference, sup) {
                    if !typeArguments.is_empty() {
                        return Some(self.substituteFromType(implement, &supertype));
                    }
                    return Some(supertype);
                }
            }
        }
        None
    }

    /// `getExtensionTypeDeclarationAsInstanceOfClass`.
    pub fn getExtensionTypeDeclarationAsInstanceOfClass(&self, sub: CnId, superclass: CnId) -> Option<DartType> {
        let node = self.index().extensionType(sub).expect("extension type");
        for implement in &node.implements {
            match implement {
                DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } => {
                    if let Some(supertype) = self.getExtensionTypeDeclarationAsInstanceOfClass(*extensionTypeDeclarationReference, superclass) {
                        if !typeArguments.is_empty() {
                            return Some(self.substituteFromType(implement, &supertype));
                        }
                        return Some(supertype);
                    }
                }
                DartType::Interface { classReference, typeArguments, .. } => {
                    if let Some(mut supertype) = self.getClassAsInstanceOf(*classReference, superclass) {
                        if !typeArguments.is_empty() {
                            let parameters = &self.index().class(*classReference).expect("class").typeParameters;
                            supertype = TypeSubstitution::fromDeclaration(parameters, typeArguments).substituteSupertype(&self.scope, &supertype);
                        }
                        return Some(DartType::Interface {
                            nullability: Nullability::nonNullable,
                            classReference: supertype.className,
                            typeArguments: supertype.typeArguments,
                        });
                    }
                }
                _ => {}
            }
        }
        None
    }

    /// `getExtensionTypeAsInstanceOfExtensionTypeDeclaration`.
    pub fn getExtensionTypeAsInstanceOfExtensionTypeDeclaration(&self, ty: &DartType, sup: CnId) -> Option<DartType> {
        let DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } = ty else { unreachable!() };
        let supertype = self.getExtensionTypeDeclarationAsInstanceOfExtensionTypeDeclaration(*extensionTypeDeclarationReference, sup)?;
        if !typeArguments.is_empty() {
            return Some(self.substituteFromType(ty, &supertype));
        }
        Some(supertype)
    }

    /// `getExtensionTypeAsInstanceOfClass`.
    pub fn getExtensionTypeAsInstanceOfClass(&self, ty: &DartType, superclass: CnId) -> Option<DartType> {
        let DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } = ty else { unreachable!() };
        let supertype = self.getExtensionTypeDeclarationAsInstanceOfClass(*extensionTypeDeclarationReference, superclass)?;
        if !typeArguments.is_empty() {
            return Some(self.substituteFromType(ty, &supertype));
        }
        Some(supertype)
    }

    fn typeArgumentsOf(ty: DartType) -> Vec<DartType> {
        match ty {
            DartType::Interface { typeArguments, .. } | DartType::Extension { typeArguments, .. } => typeArguments,
            _ => unreachable!(),
        }
    }

    /// `getExtensionTypeArgumentsAsInstanceOfExtensionTypeDeclaration`.
    pub fn getExtensionTypeArgumentsAsInstanceOfExtensionTypeDeclaration(&self, ty: &DartType, sup: CnId) -> Option<Vec<DartType>> {
        self.getExtensionTypeAsInstanceOfExtensionTypeDeclaration(ty, sup).map(Self::typeArgumentsOf)
    }

    /// `getExtensionTypeArgumentsAsInstanceOfClass`.
    pub fn getExtensionTypeArgumentsAsInstanceOfClass(&self, ty: &DartType, superclass: CnId) -> Option<Vec<DartType>> {
        self.getExtensionTypeAsInstanceOfClass(ty, superclass).map(Self::typeArgumentsOf)
    }

    // ---- lib/core_types.dart.

    /// `CoreTypes.isTop`.
    pub fn isTop(&self, ty: &DartType) -> bool {
        let scope = &self.scope;
        match ty {
            DartType::Invalid => return false,
            DartType::Dynamic | DartType::Void => return true,
            _ => {}
        }
        if scope.declaredNullability(ty) == Nullability::nullable && !matches!(ty, DartType::Null | DartType::Intersection { .. }) {
            // `unwrapNullabilityConstructor` gives a different object for
            // every other nullable type.
            let nonNullableType = unwrapNullabilityConstructor(scope, ty);
            return self.isTop(&nonNullableType) || self.isObject(&nonNullableType);
        }
        if let DartType::FutureOr { typeArgument, .. } = ty {
            return self.isTop(typeArgument);
        }
        false
    }

    /// `CoreTypes.isObject`.
    pub fn isObject(&self, ty: &DartType) -> bool {
        let scope = &self.scope;
        match ty {
            DartType::Invalid => false,
            DartType::Interface { classReference, .. } => {
                *classReference == self.coreTypes.objectClass && scope.nullability(ty) == Nullability::nonNullable
            }
            DartType::FutureOr { typeArgument, .. } => scope.nullability(ty) == Nullability::nonNullable && self.isObject(typeArgument),
            _ => false,
        }
    }

    /// `CoreTypes.isBottom`.
    pub fn isBottom(&self, ty: &DartType) -> bool {
        crate::type_algebra::isBottom(&self.scope, ty)
    }

    /// `CoreTypes.isNull`.
    pub fn isNull(&self, ty: &DartType) -> bool {
        let scope = &self.scope;
        match ty {
            DartType::Invalid => false,
            DartType::Null => true,
            _ => {
                if scope.nullability(ty) == Nullability::nullable {
                    return self.isBottom(&scope.withDeclaredNullability(ty, Nullability::nonNullable));
                }
                false
            }
        }
    }

    /// `coreTypes.objectRawType(nullability)` and friends.
    pub fn rawType(&self, class: CnId, nullability: u8) -> DartType {
        self.coreTypes.rawType(class, nullability)
    }
}
