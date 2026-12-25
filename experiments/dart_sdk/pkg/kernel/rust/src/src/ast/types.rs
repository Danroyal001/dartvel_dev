// Port of lib/src/ast/types.dart: the parts of `DartType` the type algebra
// relies on (`declaredNullability`, `nullability`, `withDeclaredNullability`,
// `equals` with `Assumptions`, `TypedefType.unalias`,
// `ExtensionType.extensionTypeErasure`, `TypeParameter`/`StructuralParameter`
// `.computeNullabilityFromBound`, `NeverType.fromNullability`), plus
// `ExtensionTypeDeclaration.inherentNullability` (lib/src/ast/declarations.dart)
// and `Variance.combine` (pkg/_fe_analyzer_shared shared_type.dart).
//
// Upstream's types hold their parameters by identity: a
// `TypeParameterType`'s `parameter.bound` is a field of the node. Here a type
// names its parameter by id, so a [Scope] answers what the node would: the
// component's own parameters through the [NodeIndex], and the structural
// parameters the algebra creates (upstream's `new StructuralParameter(..)`)
// from a table of its own, with ids above every id the component uses.
// Nominal and structural parameters are one variant in `DartType`
// (`DartType::TypeParameter`); [Scope::isStructural] tells them apart, as
// upstream's `TypeParameterType`/`StructuralParameterType` classes do.
use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::rc::Rc;

use crate::ast::*;
use crate::core_types::Nullability;
use crate::reference_index::{NodeIndex, TypeParameterDeclaration};
use crate::type_algebra::combineNullabilitiesForSubstitution;

/// `Variance` (its `index`): what the serialized variance byte encodes.
pub mod Variance {
    pub const unrelated: u8 = 0;
    pub const covariant: u8 = 1;
    pub const contravariant: u8 = 2;
    pub const invariant: u8 = 3;

    /// `Variance.combine`.
    pub fn combine(a: u8, b: u8) -> u8 {
        if a == unrelated || b == unrelated {
            return unrelated;
        }
        if a == invariant || b == invariant {
            return invariant;
        }
        if a == b { covariant } else { contravariant }
    }
}

/// `TypeParameter.legacyCovariantSerializationMarker`.
pub const legacyCovariantSerializationMarker: u8 = 4;

/// `TypeParameter.variance` (a legacy-covariant parameter is covariant).
pub fn parameterVariance(parameter: &TypeParameter) -> u8 {
    if parameter.variance == legacyCovariantSerializationMarker { Variance::covariant } else { parameter.variance }
}

/// A type parameter, as the [Scope] finds it.
#[derive(Clone)]
pub enum Param<'a> {
    Indexed(&'a TypeParameter),
    Fresh(Rc<TypeParameter>),
}

impl std::ops::Deref for Param<'_> {
    type Target = TypeParameter;
    fn deref(&self) -> &TypeParameter {
        match self {
            Param::Indexed(p) => p,
            Param::Fresh(p) => p,
        }
    }
}

/// What upstream reaches through a type parameter's identity (see the top of
/// this file).
pub struct Scope<'a> {
    pub index: &'a NodeIndex<'a>,
    fresh: RefCell<HashMap<TypeParamId, (Rc<TypeParameter>, bool)>>,
    nextId: Cell<TypeParamId>,
}

impl<'a> Scope<'a> {
    pub fn new(index: &'a NodeIndex<'a>) -> Self {
        Scope { index, fresh: RefCell::new(HashMap::new()), nextId: Cell::new(index.component.nextTypeParam) }
    }

    /// The parameter [id] names.
    pub fn parameter(&self, id: TypeParamId) -> Param<'a> {
        if let Some((p, _)) = self.fresh.borrow().get(&id) {
            return Param::Fresh(p.clone());
        }
        Param::Indexed(self.index.typeParameter(id).unwrap_or_else(|| panic!("type parameter {id} not in scope")))
    }

    /// `parameter.bound`.
    pub fn bound(&self, id: TypeParamId) -> DartType {
        self.parameter(id).bound.clone()
    }

    /// Whether [id] is a parameter of this scope's own.
    pub fn isFresh(&self, id: TypeParamId) -> bool {
        self.fresh.borrow().contains_key(&id)
    }

    /// Whether [id] is a `StructuralParameter` (of a function type) rather
    /// than a `TypeParameter`.
    pub fn isStructural(&self, id: TypeParamId) -> bool {
        if let Some((_, structural)) = self.fresh.borrow().get(&id) {
            return *structural;
        }
        matches!(self.index.typeParameterDeclaration(id), Some(TypeParameterDeclaration::Structural))
    }

    /// `new StructuralParameter(name, bound, defaultType)` or
    /// `new TypeParameter(..)` ([structural] false): a parameter of the
    /// algebra's own, with a new id.
    pub fn newParameter(&self, template: &TypeParameter, bound: DartType, defaultType: DartType, structural: bool) -> TypeParamId {
        let id = self.nextId.get();
        self.nextId.set(id.checked_add(1).expect("type parameter ids"));
        let parameter = TypeParameter { id, bound, defaultType, annotations: vec![], ..template.clone() };
        self.fresh.borrow_mut().insert(id, (Rc::new(parameter), structural));
        id
    }

    /// Declares [parameter] (whose id the caller chose) in this scope.
    pub fn declare(&self, parameter: TypeParameter, structural: bool) {
        if parameter.id >= self.nextId.get() {
            self.nextId.set(parameter.id + 1);
        }
        self.fresh.borrow_mut().insert(parameter.id, (Rc::new(parameter), structural));
    }

    /// A fresh id, for a parameter declared later with [Scope::declare].
    pub fn reserveId(&self) -> TypeParamId {
        let id = self.nextId.get();
        self.nextId.set(id + 1);
        id
    }

    /// `parameter.bound = bound` on a parameter of this scope's own.
    pub fn setBound(&self, id: TypeParamId, bound: DartType) {
        let mut fresh = self.fresh.borrow_mut();
        let entry = fresh.get_mut(&id).expect("a parameter of the scope's own");
        let mut parameter = (*entry.0).clone();
        parameter.bound = bound;
        entry.0 = Rc::new(parameter);
    }

    /// `parameter.defaultType = defaultType` on a parameter of this scope's own.
    pub fn setDefaultType(&self, id: TypeParamId, defaultType: DartType) {
        let mut fresh = self.fresh.borrow_mut();
        let entry = fresh.get_mut(&id).expect("a parameter of the scope's own");
        let mut parameter = (*entry.0).clone();
        parameter.defaultType = defaultType;
        entry.0 = Rc::new(parameter);
    }

    /// The current copy of each parameter of [ids] (after [Scope::setBound]).
    pub fn parameters(&self, ids: &[TypeParamId]) -> Vec<TypeParameter> {
        ids.iter().map(|id| (*self.parameter(*id)).clone()).collect()
    }

    /// `TypeParameter.computeNullabilityFromBound` /
    /// `StructuralParameter.computeNullabilityFromBound`.
    pub fn computeNullabilityFromBound(&self, id: TypeParamId) -> u8 {
        let parameter = self.parameter(id);
        let bound = &parameter.bound;
        let mut nullabilityDependsOnItself = false;
        {
            let mut ty = bound;
            while let DartType::FutureOr { typeArgument, .. } = ty {
                ty = typeArgument;
            }
            // Each kind checks for a type of its own kind; an id names one
            // parameter of one kind.
            if let DartType::TypeParameter { parameter: p, .. } = ty {
                if *p == id {
                    nullabilityDependsOnItself = true;
                }
            }
        }
        if nullabilityDependsOnItself {
            return Nullability::undetermined;
        }
        let boundNullability = if matches!(bound, DartType::Invalid) { Nullability::undetermined } else { self.nullability(bound) };
        if boundNullability == Nullability::nullable || boundNullability == Nullability::undetermined {
            Nullability::undetermined
        } else {
            boundNullability
        }
    }

    /// `new TypeParameterType.withDefaultNullability(parameter)`.
    pub fn withDefaultNullability(&self, id: TypeParamId) -> DartType {
        DartType::TypeParameter { declaredNullability: self.computeNullabilityFromBound(id), parameter: id }
    }

    /// `DartType.declaredNullability`.
    pub fn declaredNullability(&self, ty: &DartType) -> u8 {
        match ty {
            DartType::Never { nullability } => *nullability,
            DartType::Invalid | DartType::Dynamic | DartType::Void | DartType::Null => Nullability::nullable,
            DartType::Interface { nullability, .. } | DartType::Typedef { nullability, .. } => *nullability,
            DartType::Function(f) => f.nullability,
            DartType::Record(r) => r.nullability,
            DartType::TypeParameter { declaredNullability, .. }
            | DartType::Extension { declaredNullability, .. }
            | DartType::FutureOr { declaredNullability, .. } => *declaredNullability,
            // `IntersectionType.declaredNullability => nullability`.
            DartType::Intersection { .. } => self.nullability(ty),
        }
    }

    /// `DartType.nullability`.
    pub fn nullability(&self, ty: &DartType) -> u8 {
        match ty {
            DartType::FutureOr { declaredNullability, typeArgument } => {
                uniteNullabilities(self.nullability(typeArgument), *declaredNullability)
            }
            DartType::Intersection { left, right } => {
                let lhsNullability = self.nullability(left);
                let rhsNullability = self.nullability(right);
                if lhsNullability == Nullability::nullable {
                    rhsNullability
                } else if lhsNullability == Nullability::nonNullable || rhsNullability == Nullability::nonNullable {
                    Nullability::nonNullable
                } else {
                    Nullability::undetermined
                }
            }
            DartType::Extension { declaredNullability, extensionTypeDeclarationReference, .. } => {
                combineNullabilitiesForSubstitution(self.inherentNullability(*extensionTypeDeclarationReference), *declaredNullability)
            }
            other => self.declaredNullability(other),
        }
    }

    /// `ExtensionTypeDeclaration.inherentNullability`.
    pub fn inherentNullability(&self, declaration: CnId) -> u8 {
        let node = self.index.extensionType(declaration).expect("extension type declaration");
        for supertype in &node.implements {
            match supertype {
                DartType::Extension { extensionTypeDeclarationReference, .. } => {
                    if self.inherentNullability(*extensionTypeDeclarationReference) != Nullability::undetermined {
                        return Nullability::nonNullable;
                    }
                }
                _ => return Nullability::nonNullable,
            }
        }
        Nullability::undetermined
    }

    /// `DartType.isPotentiallyNullable`.
    pub fn isPotentiallyNullable(&self, ty: &DartType) -> bool {
        let n = self.nullability(ty);
        n == Nullability::nullable || n == Nullability::undetermined
    }

    /// `DartType.isPotentiallyNonNullable`.
    pub fn isPotentiallyNonNullable(&self, ty: &DartType) -> bool {
        let n = self.nullability(ty);
        n == Nullability::nonNullable || n == Nullability::undetermined
    }

    /// `DartType.withDeclaredNullability`.
    pub fn withDeclaredNullability(&self, ty: &DartType, n: u8) -> DartType {
        match ty {
            // `AuxiliaryType`s (front_end's `UnknownType`) keep their
            // nullability.
            _ if isAuxiliaryType(ty) => ty.clone(),
            DartType::Invalid | DartType::Dynamic | DartType::Void | DartType::Null => ty.clone(),
            DartType::Never { .. } => neverFromNullability(n),
            DartType::Interface { classReference, typeArguments, .. } => {
                DartType::Interface { nullability: n, classReference: *classReference, typeArguments: typeArguments.clone() }
            }
            DartType::Typedef { typedefReference, typeArguments, .. } => {
                DartType::Typedef { nullability: n, typedefReference: *typedefReference, typeArguments: typeArguments.clone() }
            }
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
            DartType::TypeParameter { parameter, .. } => DartType::TypeParameter { declaredNullability: n, parameter: *parameter },
            DartType::Extension { extensionTypeDeclarationReference, typeArguments, extensionTypeErasure, .. } => DartType::Extension {
                declaredNullability: n,
                extensionTypeDeclarationReference: *extensionTypeDeclarationReference,
                typeArguments: typeArguments.clone(),
                extensionTypeErasure: extensionTypeErasure.clone(),
            },
            DartType::FutureOr { typeArgument, .. } => DartType::FutureOr { declaredNullability: n, typeArgument: typeArgument.clone() },
            DartType::Intersection { left, right } => {
                if self.declaredNullability(left) == n {
                    return ty.clone();
                }
                DartType::Intersection { left: Box::new(self.withDeclaredNullability(left, n)), right: right.clone() }
            }
        }
    }

    /// `new ExtensionType(declaration, nullability, typeArguments)`, with the
    /// erasure the port's `DartType::Extension` carries.
    pub fn newExtensionType(&self, declaration: CnId, declaredNullability: u8, typeArguments: Vec<DartType>) -> DartType {
        let erasure = self.computeTypeErasure(declaration, &typeArguments, declaredNullability);
        DartType::Extension {
            declaredNullability,
            extensionTypeDeclarationReference: declaration,
            typeArguments,
            extensionTypeErasure: Box::new(erasure),
        }
    }

    /// `ExtensionType.extensionTypeErasure` (`_computeTypeErasure`).
    pub fn computeTypeErasure(&self, declaration: CnId, typeArguments: &[DartType], declaredNullability: u8) -> DartType {
        let node = self.index.extensionType(declaration).expect("extension type declaration");
        let ids: Vec<TypeParamId> = node.typeParameters.iter().map(|p| p.id).collect();
        let mut result = crate::type_algebra::TypeSubstitution::fromPairs(&ids, typeArguments)
            .substituteType(self, &node.declaredRepresentationType);
        result = self.computeExtensionTypeErasure(&result);
        let erasureNullability = if declaredNullability == Nullability::nullable {
            combineNullabilitiesForSubstitution(self.nullability(&result), declaredNullability)
        } else {
            self.nullability(&result)
        };
        self.withDeclaredNullability(&result, erasureNullability)
    }

    /// `computeExtensionTypeErasure` (lib/src/extension_type_erasure.dart).
    pub fn computeExtensionTypeErasure(&self, ty: &DartType) -> DartType {
        use crate::src::replacement_visitor::ReplacementVisitor;
        struct Erasure;
        impl ReplacementVisitor for Erasure {
            fn visitExtensionType(&mut self, scope: &Scope, node: &DartType, _variance: u8) -> Option<DartType> {
                let DartType::Extension { declaredNullability, extensionTypeDeclarationReference, typeArguments, .. } = node else {
                    unreachable!()
                };
                Some(scope.computeTypeErasure(*extensionTypeDeclarationReference, typeArguments, *declaredNullability))
            }
        }
        Erasure.visit(self, ty, Variance::covariant).unwrap_or_else(|| ty.clone())
    }

    /// `TypedefType.unaliasOnce`.
    pub fn unaliasOnce(&self, ty: &DartType) -> DartType {
        let DartType::Typedef { nullability, typedefReference, typeArguments } = ty else { return ty.clone() };
        let node = self.index.typedef(typedefReference.expect("typedef reference")).expect("typedef");
        let ids: Vec<TypeParamId> = node.typeParameters.iter().map(|p| p.id).collect();
        let result = crate::type_algebra::TypeSubstitution::fromPairs(&ids, typeArguments).substituteType(self, &node.r#type);
        let n = combineNullabilitiesForSubstitution(self.declaredNullability(&result), *nullability);
        self.withDeclaredNullability(&result, n)
    }

    /// `DartType.unalias`.
    pub fn unalias(&self, ty: &DartType) -> DartType {
        let mut result = ty.clone();
        while matches!(result, DartType::Typedef { .. }) && !isAuxiliaryType(&result) {
            result = self.unaliasOnce(&result);
        }
        result
    }

    /// `DartType ==` (`equals(other, null)`).
    pub fn equal(&self, a: &DartType, b: &DartType) -> bool {
        self.equals(a, b, &mut Vec::new())
    }

    /// `DartType.equals(other, assumptions)`; [assumptions] holds the
    /// structural parameters assumed equal (`Assumptions`).
    pub fn equals(&self, a: &DartType, b: &DartType, assumptions: &mut Vec<(TypeParamId, TypeParamId)>) -> bool {
        match (a, b) {
            (DartType::Invalid, DartType::Invalid)
            | (DartType::Dynamic, DartType::Dynamic)
            | (DartType::Void, DartType::Void)
            | (DartType::Null, DartType::Null) => true,
            (DartType::Never { .. }, DartType::Never { .. }) => self.nullability(a) == self.nullability(b),
            (
                DartType::Interface { classReference: c1, typeArguments: a1, .. },
                DartType::Interface { classReference: c2, typeArguments: a2, .. },
            ) => self.nullability(a) == self.nullability(b) && c1 == c2 && self.equalLists(a1, a2, assumptions),
            (
                DartType::Typedef { typedefReference: c1, typeArguments: a1, .. },
                DartType::Typedef { typedefReference: c2, typeArguments: a2, .. },
            ) => self.nullability(a) == self.nullability(b) && c1 == c2 && self.equalLists(a1, a2, assumptions),
            (
                DartType::Extension { extensionTypeDeclarationReference: c1, typeArguments: a1, .. },
                DartType::Extension { extensionTypeDeclarationReference: c2, typeArguments: a2, .. },
            ) => self.nullability(a) == self.nullability(b) && c1 == c2 && self.equalLists(a1, a2, assumptions),
            (
                DartType::FutureOr { declaredNullability: n1, typeArgument: t1 },
                DartType::FutureOr { declaredNullability: n2, typeArgument: t2 },
            ) => n1 == n2 && self.equals(t1, t2, assumptions),
            (DartType::Intersection { left: l1, right: r1 }, DartType::Intersection { left: l2, right: r2 }) => {
                self.equals(l1, l2, assumptions) && self.equals(r1, r2, assumptions)
            }
            (DartType::TypeParameter { parameter: p1, .. }, DartType::TypeParameter { parameter: p2, .. }) => {
                let s1 = self.isStructural(*p1);
                let s2 = self.isStructural(*p2);
                if s1 != s2 {
                    return false;
                }
                if self.nullability(a) != self.nullability(b) {
                    return false;
                }
                if p1 == p2 {
                    return true;
                }
                s1 && assumptions.iter().any(|(x, y)| x == p1 && y == p2)
            }
            (DartType::Record(r1), DartType::Record(r2)) => {
                r1.nullability == r2.nullability
                    && r1.positional.len() == r2.positional.len()
                    && r1.named.len() == r2.named.len()
                    && self.equalLists(&r1.positional, &r2.positional, assumptions)
                    && r1.named.iter().zip(&r2.named).all(|(x, y)| self.equalNamed(x, y, assumptions))
            }
            (DartType::Function(f), DartType::Function(g)) => {
                if f.nullability != g.nullability {
                    return false;
                }
                if f.typeParameters.len() != g.typeParameters.len()
                    || f.requiredParameterCount != g.requiredParameterCount
                    || f.positionalParameters.len() != g.positionalParameters.len()
                    || f.namedParameters.len() != g.namedParameters.len()
                {
                    return false;
                }
                let mark = assumptions.len();
                if !f.typeParameters.is_empty() {
                    for (x, y) in f.typeParameters.iter().zip(&g.typeParameters) {
                        assumptions.push((x.id, y.id));
                    }
                    for (x, y) in f.typeParameters.iter().zip(&g.typeParameters) {
                        if !self.equals(&self.bound(x.id), &self.bound(y.id), assumptions) {
                            // Upstream returns without forgetting the
                            // assumptions; they are scoped to this call
                            // here, which only an `Assumptions` object
                            // reused after a failed comparison could tell.
                            assumptions.truncate(mark);
                            return false;
                        }
                    }
                }
                let result = self.equals(&f.returnType, &g.returnType, assumptions)
                    && self.equalLists(&f.positionalParameters, &g.positionalParameters, assumptions)
                    && f.namedParameters.iter().zip(&g.namedParameters).all(|(x, y)| self.equalNamed(x, y, assumptions));
                assumptions.truncate(mark);
                result
            }
            _ => false,
        }
    }

    fn equalLists(&self, a: &[DartType], b: &[DartType], assumptions: &mut Vec<(TypeParamId, TypeParamId)>) -> bool {
        a.len() == b.len() && a.iter().zip(b).all(|(x, y)| self.equals(x, y, assumptions))
    }

    fn equalNamed(&self, a: &NamedType, b: &NamedType, assumptions: &mut Vec<(TypeParamId, TypeParamId)>) -> bool {
        self.string(a.name) == self.string(b.name) && a.isRequired == b.isRequired && self.equals(&a.r#type, &b.r#type, assumptions)
    }

    /// A name's text.
    pub fn string(&self, id: StrId) -> &'a [u8] {
        self.index.component.strings.get(id)
    }

    /// `String.compareTo` on two names: UTF-16 code unit order.
    pub fn compareNames(&self, a: StrId, b: StrId) -> std::cmp::Ordering {
        let a = String::from_utf8_lossy(self.string(a));
        let b = String::from_utf8_lossy(self.string(b));
        a.encode_utf16().cmp(b.encode_utf16())
    }
}

/// The port's stand-in for an `AuxiliaryType`, a type the front end adds to
/// kernel's (only `UnknownType`, the `_` of type schemas, is supported): the
/// shared AST has no variant for one, so it is a typedef type that names no
/// typedef, which no component can contain. Its nullability is
/// `undetermined`, as `UnknownType`'s is; it equals only itself.
pub fn auxiliaryType() -> DartType {
    DartType::Typedef { nullability: Nullability::undetermined, typedefReference: None, typeArguments: vec![] }
}

/// Whether [ty] is [auxiliaryType].
pub fn isAuxiliaryType(ty: &DartType) -> bool {
    matches!(ty, DartType::Typedef { typedefReference: None, .. })
}

/// `uniteNullabilities` (lib/type_algebra.dart).
pub fn uniteNullabilities(a: u8, b: u8) -> u8 {
    crate::type_algebra::uniteNullabilities(a, b)
}

/// `NeverType.fromNullability`.
pub fn neverFromNullability(n: u8) -> DartType {
    if n == Nullability::undetermined {
        panic!("Unsupported nullability for 'NeverType': 'Nullability.undetermined'");
    }
    DartType::Never { nullability: n }
}
