// Port of lib/src/bounds_checks.dart: instantiate to bounds
// (`calculateBounds`, `instantiateToBounds`, `TypeVariableGraph`,
// `OccurrenceCollectorVisitor`), the bound checks
// (`findTypeArgumentIssues`, `findTypeArgumentIssuesForInvocation`,
// `convertSuperBoundedToRegularBounded` with `_SuperBoundedTypeInverter`),
// `computeVariance` (`VarianceCalculator`), `isGenericFunctionTypeOrAlias`
// and `hasGenericFunctionTypeAsTypeArgument`.
use std::collections::{HashMap, HashSet};

use crate::ast::*;
use crate::core_types::Nullability;
use crate::src::ast::types::{Scope, Variance, parameterVariance};
use crate::src::replacement_visitor::{ReplacementVisitor, defaultVisitFutureOrType, defaultVisitInterfaceType};
use crate::src::types::Types;
use crate::type_algebra::TypeSubstitution;
use crate::util::graph::{Graph, computeStrongComponents};

/// `OccurrenceCollectorVisitor`: the nominal parameters of [typeParameters]
/// that occur in [ty], in the order they are first met.
fn collectOccurrences(scope: &Scope, ty: &DartType, typeParameters: &[TypeParamId], occurred: &mut Vec<TypeParamId>) {
    let go = |t: &DartType, occurred: &mut Vec<TypeParamId>| collectOccurrences(scope, t, typeParameters, occurred);
    match ty {
        DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } | DartType::Extension { typeArguments, .. } => {
            for t in typeArguments {
                go(t, occurred);
            }
        }
        DartType::FutureOr { typeArgument, .. } => go(typeArgument, occurred),
        DartType::Intersection { left, right } => {
            go(left, occurred);
            go(right, occurred);
        }
        DartType::Record(r) => {
            for t in &r.positional {
                go(t, occurred);
            }
            for n in &r.named {
                go(&n.r#type, occurred);
            }
        }
        DartType::Function(f) => {
            for p in &f.typeParameters {
                let parameter = scope.parameter(p.id);
                go(&parameter.bound, occurred);
                go(&parameter.defaultType, occurred);
            }
            for t in &f.positionalParameters {
                go(t, occurred);
            }
            for n in &f.namedParameters {
                go(&n.r#type, occurred);
            }
            go(&f.returnType, occurred);
        }
        DartType::TypeParameter { parameter, .. } => {
            if !scope.isStructural(*parameter) && typeParameters.contains(parameter) && !occurred.contains(parameter) {
                occurred.push(*parameter);
            }
        }
        _ => {}
    }
}

/// `TypeVariableGraph`.
struct TypeVariableGraph {
    edges: Vec<Vec<usize>>,
}

impl TypeVariableGraph {
    fn new(scope: &Scope, typeParameters: &[TypeParamId], bounds: &[DartType]) -> Self {
        let mut edges = vec![Vec::new(); typeParameters.len()];
        for (i, bound) in bounds.iter().enumerate() {
            let mut occurred = Vec::new();
            collectOccurrences(scope, bound, typeParameters, &mut occurred);
            for p in occurred {
                let from = typeParameters.iter().position(|q| *q == p).unwrap();
                edges[from].push(i);
            }
        }
        TypeVariableGraph { edges }
    }
}

impl Graph for TypeVariableGraph {
    fn vertices(&self) -> Vec<usize> {
        (0..self.edges.len()).collect()
    }

    fn neighborsOf(&self, vertex: usize) -> Vec<usize> {
        self.edges[vertex].clone()
    }
}

/// `instantiateToBounds`.
pub fn instantiateToBounds(types: &Types, ty: &DartType) -> DartType {
    let index = types.index();
    match ty {
        DartType::Interface { nullability, classReference, typeArguments } => {
            if typeArguments.is_empty() || typeArguments.iter().any(|t| !matches!(t, DartType::Dynamic)) {
                return ty.clone();
            }
            let parameters = &index.class(*classReference).expect("class").typeParameters;
            DartType::Interface { nullability: *nullability, classReference: *classReference, typeArguments: calculateBounds(types, parameters) }
        }
        DartType::Typedef { nullability, typedefReference, typeArguments } => {
            if typeArguments.is_empty() || typeArguments.iter().any(|t| !matches!(t, DartType::Dynamic)) {
                return ty.clone();
            }
            let parameters = &index.typedef(typedefReference.expect("typedef")).expect("typedef").typeParameters;
            DartType::Typedef { nullability: *nullability, typedefReference: *typedefReference, typeArguments: calculateBounds(types, parameters) }
        }
        _ => ty.clone(),
    }
}

/// `calculateBounds`.
pub fn calculateBounds(types: &Types, typeParameters: &[TypeParameter]) -> Vec<DartType> {
    let scope = &types.scope;
    let objectClass = types.coreTypes.objectClass;
    let ids: Vec<TypeParamId> = typeParameters.iter().map(|p| p.id).collect();
    let mut bounds: Vec<DartType> = Vec::with_capacity(typeParameters.len());
    for p in typeParameters {
        let parameter = scope.parameter(p.id);
        let mut bound = parameter.bound.clone();
        let isContravariant = parameterVariance(&parameter) == Variance::contravariant;
        if let DartType::Interface { classReference, .. } = &bound {
            if *classReference == objectClass {
                let isObjectDefault = matches!(&parameter.defaultType, DartType::Interface { classReference, .. } if *classReference == objectClass);
                if !isObjectDefault {
                    bound = if isContravariant { DartType::Never { nullability: Nullability::nonNullable } } else { DartType::Dynamic };
                }
            }
        }
        bounds.push(bound);
    }
    let contravariant: Vec<bool> = typeParameters.iter().map(|p| parameterVariance(&scope.parameter(p.id)) == Variance::contravariant).collect();
    let graph = TypeVariableGraph::new(scope, &ids, &bounds);
    let stronglyConnected = computeStrongComponents(&graph);
    let topType = DartType::Dynamic;
    let bottomType = DartType::Never { nullability: Nullability::nonNullable };
    for component in &stronglyConnected {
        let mut upperBounds = HashMap::new();
        let mut lowerBounds = HashMap::new();
        for &i in component {
            upperBounds.insert(ids[i], topType.clone());
            lowerBounds.insert(ids[i], bottomType.clone());
        }
        let substitution = TypeSubstitution::fromUpperAndLowerBounds(upperBounds, lowerBounds);
        for &i in component {
            bounds[i] = substitution.substituteTypeWith(scope, &bounds[i], contravariant[i]);
        }
    }
    for i in 0..typeParameters.len() {
        let mut upperBounds = HashMap::new();
        let mut lowerBounds = HashMap::new();
        upperBounds.insert(ids[i], bounds[i].clone());
        lowerBounds.insert(ids[i], bottomType.clone());
        let substitution = TypeSubstitution::fromUpperAndLowerBounds(upperBounds, lowerBounds);
        for j in 0..typeParameters.len() {
            bounds[j] = substitution.substituteTypeWith(scope, &bounds[j], contravariant[j]);
        }
    }
    bounds
}

/// `TypeArgumentIssue`.
#[derive(Debug, Clone)]
pub struct TypeArgumentIssue {
    pub index: usize,
    pub argument: DartType,
    pub typeParameter: TypeParamId,
    pub enclosingType: Option<DartType>,
    pub invertedType: Option<DartType>,
    pub isGenericTypeAsArgumentIssue: bool,
}

/// The declaration parameters and arguments a bound check reads from a
/// type (`InterfaceType`, `TypedefType`, `ExtensionType`, `FutureOrType`).
fn variablesAndArguments(types: &Types, ty: &DartType) -> Option<(Vec<TypeParameter>, Vec<DartType>)> {
    let index = types.index();
    match ty {
        DartType::Interface { classReference, typeArguments, .. } => {
            Some((index.class(*classReference).expect("class").typeParameters.clone(), typeArguments.clone()))
        }
        DartType::Typedef { typedefReference, typeArguments, .. } => Some((
            index.typedef(typedefReference.expect("typedef")).expect("typedef").typeParameters.clone(),
            typeArguments.clone(),
        )),
        DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } => Some((
            index.extensionType(*extensionTypeDeclarationReference).expect("extension type").typeParameters.clone(),
            typeArguments.clone(),
        )),
        DartType::FutureOr { typeArgument, .. } => Some((
            index.class(types.coreTypes.futureClass).expect("Future").typeParameters.clone(),
            vec![(**typeArgument).clone()],
        )),
        _ => None,
    }
}

/// `findTypeArgumentIssues`.
pub fn findTypeArgumentIssues(types: &Types, ty: &DartType, allowSuperBounded: bool, areGenericArgumentsAllowed: bool) -> Vec<TypeArgumentIssue> {
    let scope = &types.scope;
    let mut allowSuperBounded = allowSuperBounded;
    let (mut variables, mut arguments) = match ty {
        DartType::Function(f) => {
            let mut result = Vec::new();
            for formal in &f.positionalParameters {
                result.extend(findTypeArgumentIssues(types, formal, true, areGenericArgumentsAllowed));
            }
            for named in &f.namedParameters {
                result.extend(findTypeArgumentIssues(types, &named.r#type, true, areGenericArgumentsAllowed));
            }
            result.extend(findTypeArgumentIssues(types, &f.returnType, true, areGenericArgumentsAllowed));
            return result;
        }
        DartType::Invalid => panic!("findTypeArgumentIssues: InvalidType"),
        _ => match variablesAndArguments(types, ty) {
            Some(pair) => pair,
            None => return vec![],
        },
    };
    if matches!(ty, DartType::Extension { .. }) {
        allowSuperBounded = false;
    }
    if variables.is_empty() {
        return vec![];
    }
    let mut result = Vec::new();
    let mut substitution = TypeSubstitution::fromDeclaration(&variables, &arguments);
    for (i, argument) in arguments.iter().enumerate() {
        if !areGenericArgumentsAllowed && isGenericFunctionTypeOrAlias(scope, argument) {
            result.push(TypeArgumentIssue {
                index: i,
                argument: argument.clone(),
                typeParameter: variables[i].id,
                enclosingType: Some(ty.clone()),
                invertedType: None,
                isGenericTypeAsArgumentIssue: true,
            });
        } else {
            let declared = scope.bound(variables[i].id);
            if !matches!(declared, DartType::Invalid) {
                let bound = substitution.substituteType(scope, &declared);
                if !types.isSubtypeOf(argument, &bound) {
                    result.push(TypeArgumentIssue {
                        index: i,
                        argument: argument.clone(),
                        typeParameter: variables[i].id,
                        enclosingType: Some(ty.clone()),
                        invertedType: None,
                        isGenericTypeAsArgumentIssue: false,
                    });
                }
            }
        }
    }
    if result.is_empty() {
        return vec![];
    }
    if !allowSuperBounded {
        return result;
    }
    let mut isCorrectSuperBounded = true;
    let Some(invertedType) = convertSuperBoundedToRegularBounded(types, ty, Variance::covariant) else { return result };
    // Upstream keeps the variables and arguments it had when the inverted
    // type is none of these kinds.
    match &invertedType {
        DartType::Interface { .. } | DartType::Typedef { .. } | DartType::FutureOr { .. } => {
            let (v, a) = variablesAndArguments(types, &invertedType).unwrap();
            variables = v;
            arguments = a;
        }
        _ => {}
    }
    substitution = TypeSubstitution::fromDeclaration(&variables, &arguments);
    for (i, argument) in arguments.iter().enumerate() {
        if isGenericFunctionTypeOrAlias(scope, argument) {
            isCorrectSuperBounded = false;
        } else if !types.isSubtypeOf(argument, &substitution.substituteType(scope, &scope.bound(variables[i].id))) {
            isCorrectSuperBounded = false;
        }
    }
    if isCorrectSuperBounded {
        return vec![];
    }
    for issue in &mut result {
        issue.invertedType = Some(invertedType.clone());
    }
    result
}

/// `findTypeArgumentIssuesForInvocation`.
pub fn findTypeArgumentIssuesForInvocation(
    types: &Types,
    parameters: &[TypeParameter],
    arguments: &[DartType],
    areGenericArgumentsAllowed: bool,
) -> Vec<TypeArgumentIssue> {
    let scope = &types.scope;
    let mut result = Vec::new();
    let substitution = TypeSubstitution::fromDeclaration(parameters, arguments);
    for (i, argument) in arguments.iter().enumerate() {
        let issue = |generic: bool| TypeArgumentIssue {
            index: i,
            argument: argument.clone(),
            typeParameter: parameters[i].id,
            enclosingType: None,
            invertedType: None,
            isGenericTypeAsArgumentIssue: generic,
        };
        if matches!(argument, DartType::Intersection { .. }) {
            result.push(issue(false));
        } else if !areGenericArgumentsAllowed && isGenericFunctionTypeOrAlias(scope, argument) {
            result.push(issue(true));
        } else {
            let declared = scope.bound(parameters[i].id);
            if !matches!(declared, DartType::Invalid) {
                let bound = substitution.substituteType(scope, &declared);
                if !types.isSubtypeOf(argument, &bound) {
                    result.push(issue(false));
                }
            }
        }
    }
    result
}

/// `convertSuperBoundedToRegularBounded`.
pub fn convertSuperBoundedToRegularBounded(types: &Types, ty: &DartType, variance: u8) -> Option<DartType> {
    SuperBoundedTypeInverter { types }.visit(&types.scope, ty, variance)
}

/// `_SuperBoundedTypeInverter`.
struct SuperBoundedTypeInverter<'t, 'a> {
    types: &'t Types<'a>,
}

impl SuperBoundedTypeInverter<'_, '_> {
    fn flipTop(variance: u8) -> bool {
        variance != Variance::contravariant
    }

    fn flipBottom(variance: u8) -> bool {
        variance == Variance::contravariant
    }

    fn topType(&self) -> DartType {
        self.types.rawType(self.types.coreTypes.objectClass, Nullability::nullable)
    }

    fn bottomType() -> DartType {
        DartType::Never { nullability: Nullability::nonNullable }
    }

    fn bottomToTop(&self, node: &DartType, variance: u8) -> Option<DartType> {
        if self.types.isBottom(node) && Self::flipBottom(variance) { Some(self.topType()) } else { None }
    }
}

impl ReplacementVisitor for SuperBoundedTypeInverter<'_, '_> {
    fn visitDynamicType(&mut self, _scope: &Scope, _node: &DartType, variance: u8) -> Option<DartType> {
        if Self::flipTop(variance) { Some(Self::bottomType()) } else { None }
    }

    fn visitVoidType(&mut self, _scope: &Scope, _node: &DartType, variance: u8) -> Option<DartType> {
        if Self::flipTop(variance) { Some(Self::bottomType()) } else { None }
    }

    fn visitInterfaceType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        if self.types.isTop(node) && Self::flipTop(variance) {
            return Some(Self::bottomType());
        }
        defaultVisitInterfaceType(self, scope, node, variance)
    }

    fn visitFutureOrType(&mut self, scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        if self.types.isTop(node) && Self::flipTop(variance) {
            return Some(Self::bottomType());
        }
        defaultVisitFutureOrType(self, scope, node, variance)
    }

    fn visitNullType(&mut self, _scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        self.bottomToTop(node, variance)
    }

    fn visitNeverType(&mut self, _scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        self.bottomToTop(node, variance)
    }

    fn visitTypeParameterType(&mut self, _scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        self.bottomToTop(node, variance)
    }

    fn visitIntersectionType(&mut self, _scope: &Scope, node: &DartType, variance: u8) -> Option<DartType> {
        self.bottomToTop(node, variance)
    }
}

/// `Variance.meet`.
fn meet(a: u8, b: u8) -> u8 {
    a | b
}

/// `computeVariance`.
pub fn computeVariance(types: &Types, typeParameter: TypeParamId, ty: &DartType) -> u8 {
    VarianceCalculator { types, inProgress: HashSet::new(), typedefs: HashMap::new() }.compute(typeParameter, ty)
}

/// `VarianceCalculator`, with the memo upstream keeps for typedef bodies
/// (`computedVariances`), which is what reports a typedef that refers to
/// itself. Upstream also memoizes other types by identity; computing them
/// again gives the same answer.
struct VarianceCalculator<'t, 'a> {
    types: &'t Types<'a>,
    /// Typedef parameters whose typedef body is being computed.
    inProgress: HashSet<TypeParamId>,
    typedefs: HashMap<(TypeParamId, TypeParamId), u8>,
}

impl VarianceCalculator<'_, '_> {
    fn compute(&mut self, typeParameter: TypeParamId, ty: &DartType) -> u8 {
        let scope = &self.types.scope;
        let index = self.types.index();
        match ty {
            DartType::TypeParameter { parameter, .. } => {
                if !scope.isStructural(*parameter) && *parameter == typeParameter { Variance::covariant } else { Variance::unrelated }
            }
            DartType::Intersection { left, .. } => {
                let DartType::TypeParameter { parameter, .. } = **left else { unreachable!() };
                if parameter == typeParameter { Variance::covariant } else { Variance::unrelated }
            }
            DartType::Interface { classReference, typeArguments, .. } => {
                let parameters = &index.class(*classReference).expect("class").typeParameters;
                let mut result = Variance::unrelated;
                for (i, t) in typeArguments.iter().enumerate() {
                    let v = self.compute(typeParameter, t);
                    result = meet(result, Variance::combine(parameterVariance(&parameters[i]), v));
                }
                result
            }
            DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } => {
                let parameters = &index.extensionType(*extensionTypeDeclarationReference).expect("extension type").typeParameters;
                let mut result = Variance::unrelated;
                for (i, t) in typeArguments.iter().enumerate() {
                    let v = self.compute(typeParameter, t);
                    result = meet(result, Variance::combine(parameterVariance(&parameters[i]), v));
                }
                result
            }
            DartType::FutureOr { typeArgument, .. } => self.compute(typeParameter, typeArgument),
            DartType::Typedef { typedefReference, typeArguments, .. } => {
                let typedef = index.typedef(typedefReference.expect("typedef")).expect("typedef");
                let mut result = Variance::unrelated;
                for (i, t) in typeArguments.iter().enumerate() {
                    let typedefTypeParameter = typedef.typeParameters[i].id;
                    if self.inProgress.contains(&typedefTypeParameter) {
                        panic!("The typedef has a reference to itself.");
                    }
                    let argumentVariance = self.compute(typeParameter, t);
                    let bodyVariance = self.typedefBody(typedefTypeParameter, &typedef.r#type);
                    result = meet(result, Variance::combine(argumentVariance, bodyVariance));
                }
                result
            }
            DartType::Function(f) => {
                let mut result = Variance::unrelated;
                result = meet(result, self.compute(typeParameter, &f.returnType));
                for p in &f.typeParameters {
                    if self.compute(typeParameter, &scope.bound(p.id)) != Variance::unrelated {
                        result = Variance::invariant;
                    }
                }
                for t in &f.positionalParameters {
                    result = meet(result, Variance::combine(Variance::contravariant, self.compute(typeParameter, t)));
                }
                for n in &f.namedParameters {
                    result = meet(result, Variance::combine(Variance::contravariant, self.compute(typeParameter, &n.r#type)));
                }
                result
            }
            DartType::Record(r) => {
                let mut result = Variance::unrelated;
                for t in &r.positional {
                    result = meet(result, self.compute(typeParameter, t));
                }
                for n in &r.named {
                    result = meet(result, self.compute(typeParameter, &n.r#type));
                }
                result
            }
            DartType::Never { .. } | DartType::Null | DartType::Void | DartType::Dynamic | DartType::Invalid => Variance::unrelated,
        }
    }

    /// `computeVariance(typedefTypeParameter, typedefNode.type)`, memoized.
    fn typedefBody(&mut self, typedefTypeParameter: TypeParamId, body: &DartType) -> u8 {
        let key = (typedefTypeParameter, typedefTypeParameter);
        if let Some(v) = self.typedefs.get(&key) {
            return *v;
        }
        self.inProgress.insert(typedefTypeParameter);
        let v = self.compute(typedefTypeParameter, body);
        self.inProgress.remove(&typedefTypeParameter);
        self.typedefs.insert(key, v);
        v
    }
}

/// `isGenericFunctionTypeOrAlias`.
pub fn isGenericFunctionTypeOrAlias(scope: &Scope, ty: &DartType) -> bool {
    let ty = if matches!(ty, DartType::Typedef { .. }) { scope.unalias(ty) } else { ty.clone() };
    matches!(&ty, DartType::Function(f) if !f.typeParameters.is_empty())
}

/// `hasGenericFunctionTypeAsTypeArgument`.
pub fn hasGenericFunctionTypeAsTypeArgument(scope: &Scope, ty: &DartType) -> bool {
    fn go(scope: &Scope, ty: &DartType, isTypeArgument: bool) -> bool {
        match ty {
            DartType::Function(f) => {
                if isTypeArgument && !f.typeParameters.is_empty() {
                    return true;
                }
                go(scope, &f.returnType, false)
                    || f.positionalParameters.iter().any(|t| go(scope, t, false))
                    || f.namedParameters.iter().any(|n| go(scope, &n.r#type, false))
                    || f.typeParameters.iter().any(|p| go(scope, &scope.bound(p.id), false))
            }
            DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } | DartType::Extension { typeArguments, .. } => {
                typeArguments.iter().any(|t| go(scope, t, true))
            }
            DartType::FutureOr { typeArgument, .. } => go(scope, typeArgument, false),
            DartType::Intersection { left, right } => go(scope, left, false) || go(scope, right, false),
            DartType::Record(r) => r.positional.iter().any(|t| go(scope, t, false)) || r.named.iter().any(|n| go(scope, &n.r#type, false)),
            _ => false,
        }
    }
    go(scope, ty, false)
}
