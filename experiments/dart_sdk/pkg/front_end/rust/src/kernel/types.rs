// Not a mirrored file: the type-system operations the constant evaluator
// asks for (`TypeEnvironment.isSubtypeOf` of lib/src/types.dart, `norm` of
// pkg/kernel/lib/src/norm.dart, `isInstantiated`,
// `containsFreeTypeParameters`, `extensionTypeErasure`), behind one
// interface.
//
// The full type system is ported separately (branch agent/rust-cfe-types).
// Until it lands, each operation here answers only where its answer is
// certain to be upstream's, and otherwise returns `None`, which makes the
// evaluator decline (Dart decides). When the type-system port is merged,
// these functions delegate to it and the `None` cases go away.

use kernel::ast::*;
use kernel::class_hierarchy::ClassHierarchy;
use kernel::core_types::{CoreTypes, Nullability};

pub struct Types<'a> {
    pub core: &'a CoreTypes<'a>,
    pub hierarchy: &'a ClassHierarchy<'a>,
}

impl<'a> Types<'a> {
    fn isObject(&self, t: &DartType) -> bool {
        matches!(t, DartType::Interface { classReference, typeArguments, .. } if *classReference == self.core.objectClass && typeArguments.is_empty())
    }

    /// `isTop`, for the types this module decides.
    fn isTop(&self, t: &DartType) -> bool {
        match t {
            DartType::Dynamic | DartType::Void => true,
            DartType::Interface { nullability, .. } => self.isObject(t) && *nullability == Nullability::nullable,
            _ => false,
        }
    }

    /// Whether the type is made only of what [isSubtypeOf] decides exactly.
    fn simple(&self, t: &DartType) -> bool {
        match t {
            DartType::Dynamic | DartType::Void | DartType::Null => true,
            DartType::Interface { typeArguments, nullability, .. } => {
                *nullability != Nullability::undetermined && typeArguments.iter().all(|a| self.simple(a))
            }
            _ => false,
        }
    }

    /// `TypeEnvironment.isSubtypeOf(s, t)` with sound null safety, where it
    /// is decided exactly: interface types (with interface type arguments),
    /// `Null` and the top types. `None` otherwise.
    pub fn isSubtypeOf(&self, s: &DartType, t: &DartType) -> Option<bool> {
        if self.isTop(t) {
            return Some(true);
        }
        if !self.simple(t) {
            return None;
        }
        // `Object` (non-nullable) accepts every non-nullable type.
        if self.isObject(t) {
            return match s {
                DartType::Null => Some(false),
                DartType::Dynamic | DartType::Void => Some(false),
                DartType::Interface { nullability, .. } => Some(*nullability == Nullability::nonNullable),
                DartType::Function(f) => Some(f.nullability == Nullability::nonNullable),
                DartType::Record(r) => Some(r.nullability == Nullability::nonNullable),
                _ => None,
            };
        }
        match (s, t) {
            (DartType::Dynamic | DartType::Void, _) => Some(false),
            (DartType::Null, DartType::Null) => Some(true),
            (DartType::Null, DartType::Interface { nullability, .. }) => Some(*nullability == Nullability::nullable),
            (_, DartType::Null) => match s {
                DartType::Interface { .. } => Some(false),
                _ => None,
            },
            (DartType::Interface { nullability: sn, classReference: sc, typeArguments: sa }, DartType::Interface { nullability: tn, classReference: tc, typeArguments: ta }) => {
                if !sa.iter().all(|a| self.simple(a)) || *sn == Nullability::undetermined {
                    return None;
                }
                if *sn == Nullability::nullable && *tn != Nullability::nullable {
                    return Some(false);
                }
                let args = match self.hierarchy.getInterfaceTypeArgumentsAsInstanceOfClass(*sc, sa, *tc) {
                    Some(args) => args,
                    None => return Some(false),
                };
                if args.len() != ta.len() {
                    return None;
                }
                for (a, b) in args.iter().zip(ta.iter()) {
                    match self.isSubtypeOf(a, b) {
                        Some(true) => {}
                        Some(false) => return Some(false),
                        None => return None,
                    }
                }
                Some(true)
            }
            (DartType::Function(f), DartType::Interface { classReference, nullability, .. }) if *classReference == self.core.functionClass => {
                Some(f.nullability == Nullability::nonNullable || *nullability == Nullability::nullable)
            }
            (DartType::Function(_), DartType::Interface { .. }) => Some(false),
            (DartType::Record(r), DartType::Interface { classReference, nullability, .. }) if *classReference == self.core.recordClass => {
                Some(r.nullability == Nullability::nonNullable || *nullability == Nullability::nullable)
            }
            (DartType::Record(_), DartType::Interface { .. }) => Some(false),
            _ => None,
        }
    }
}

/// `norm` (pkg/kernel/lib/src/norm.dart) where it leaves the type as it is
/// or only turns `Never?` into `Null`; `None` for what needs the rest of
/// the algorithm (`FutureOr`, type parameters, intersections).
pub fn norm(t: &DartType) -> Option<DartType> {
    Some(match t {
        DartType::Dynamic | DartType::Void | DartType::Null | DartType::Invalid => t.clone(),
        DartType::Never { nullability } => {
            if *nullability == Nullability::nullable {
                DartType::Null
            } else {
                t.clone()
            }
        }
        DartType::Interface { nullability, classReference, typeArguments } => DartType::Interface {
            nullability: *nullability,
            classReference: *classReference,
            typeArguments: typeArguments.iter().map(norm).collect::<Option<Vec<_>>>()?,
        },
        DartType::Function(f) => {
            if !f.typeParameters.is_empty() {
                return None;
            }
            DartType::Function(Box::new(FunctionType {
                nullability: f.nullability,
                typeParameters: vec![],
                requiredParameterCount: f.requiredParameterCount,
                positionalParameters: f.positionalParameters.iter().map(norm).collect::<Option<Vec<_>>>()?,
                namedParameters: f
                    .namedParameters
                    .iter()
                    .map(|n| norm(&n.r#type).map(|t| NamedType { name: n.name, r#type: t, isRequired: n.isRequired }))
                    .collect::<Option<Vec<_>>>()?,
                returnType: Box::new(norm(&f.returnType)?),
            }))
        }
        DartType::Record(r) => DartType::Record(Box::new(RecordType {
            nullability: r.nullability,
            positional: r.positional.iter().map(norm).collect::<Option<Vec<_>>>()?,
            named: r
                .named
                .iter()
                .map(|n| norm(&n.r#type).map(|t| NamedType { name: n.name, r#type: t, isRequired: n.isRequired }))
                .collect::<Option<Vec<_>>>()?,
        })),
        _ => return None,
    })
}

/// Whether the type mentions a type parameter (`isInstantiated` is its
/// negation once the environment has substituted what it binds).
pub fn mentionsTypeParameter(t: &DartType) -> bool {
    match t {
        DartType::TypeParameter { .. } | DartType::Intersection { .. } => true,
        DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } => typeArguments.iter().any(mentionsTypeParameter),
        DartType::Extension { typeArguments, extensionTypeErasure, .. } => {
            typeArguments.iter().any(mentionsTypeParameter) || mentionsTypeParameter(extensionTypeErasure)
        }
        DartType::FutureOr { typeArgument, .. } => mentionsTypeParameter(typeArgument),
        DartType::Function(f) => {
            !f.typeParameters.is_empty()
                || f.positionalParameters.iter().any(mentionsTypeParameter)
                || f.namedParameters.iter().any(|n| mentionsTypeParameter(&n.r#type))
                || mentionsTypeParameter(&f.returnType)
        }
        DartType::Record(r) => r.positional.iter().any(mentionsTypeParameter) || r.named.iter().any(|n| mentionsTypeParameter(&n.r#type)),
        _ => false,
    }
}

/// Whether the type holds an extension type anywhere (its erasure is not
/// ported here).
pub fn mentionsExtensionType(t: &DartType) -> bool {
    match t {
        DartType::Extension { .. } => true,
        DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } => typeArguments.iter().any(mentionsExtensionType),
        DartType::FutureOr { typeArgument, .. } => mentionsExtensionType(typeArgument),
        DartType::Function(f) => {
            f.positionalParameters.iter().any(mentionsExtensionType)
                || f.namedParameters.iter().any(|n| mentionsExtensionType(&n.r#type))
                || mentionsExtensionType(&f.returnType)
                || f.typeParameters.iter().any(|p| mentionsExtensionType(&p.bound) || mentionsExtensionType(&p.defaultType))
        }
        DartType::Record(r) => r.positional.iter().any(mentionsExtensionType) || r.named.iter().any(|n| mentionsExtensionType(&n.r#type)),
        DartType::Intersection { left, right } => mentionsExtensionType(left) || mentionsExtensionType(right),
        _ => false,
    }
}

/// Whether a type parameter that no enclosing function type declares
/// occurs in the type (`containsFreeTypeParameters`, and the negation of
/// `isInstantiated` once the environment has substituted what it binds).
pub fn hasFreeTypeParameter(t: &DartType) -> bool {
    fn walk(t: &DartType, bound: &mut Vec<TypeParamId>) -> bool {
        match t {
            DartType::TypeParameter { parameter, .. } => !bound.contains(parameter),
            DartType::Intersection { left, right } => walk(left, bound) || walk(right, bound),
            DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } => typeArguments.iter().any(|a| walk(a, bound)),
            DartType::Extension { typeArguments, .. } => typeArguments.iter().any(|a| walk(a, bound)),
            DartType::FutureOr { typeArgument, .. } => walk(typeArgument, bound),
            DartType::Function(f) => {
                let height = bound.len();
                bound.extend(f.typeParameters.iter().map(|p| p.id));
                let found = f.typeParameters.iter().any(|p| walk(&p.bound, bound) || walk(&p.defaultType, bound))
                    || f.positionalParameters.iter().any(|p| walk(p, bound))
                    || f.namedParameters.iter().any(|n| walk(&n.r#type, bound))
                    || walk(&f.returnType, bound);
                bound.truncate(height);
                found
            }
            DartType::Record(r) => r.positional.iter().any(|p| walk(p, bound)) || r.named.iter().any(|n| walk(&n.r#type, bound)),
            _ => false,
        }
    }
    walk(t, &mut Vec::new())
}

/// Whether a function type that declares type parameters occurs in the
/// type (upstream compares those up to renaming, which `Constants::key`
/// does not do yet).
pub fn mentionsFunctionTypeParameters(t: &DartType) -> bool {
    match t {
        DartType::Function(f) => {
            !f.typeParameters.is_empty()
                || f.positionalParameters.iter().any(mentionsFunctionTypeParameters)
                || f.namedParameters.iter().any(|n| mentionsFunctionTypeParameters(&n.r#type))
                || mentionsFunctionTypeParameters(&f.returnType)
        }
        DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } | DartType::Extension { typeArguments, .. } => {
            typeArguments.iter().any(mentionsFunctionTypeParameters)
        }
        DartType::FutureOr { typeArgument, .. } => mentionsFunctionTypeParameters(typeArgument),
        DartType::Record(r) => r.positional.iter().any(mentionsFunctionTypeParameters) || r.named.iter().any(|n| mentionsFunctionTypeParameters(&n.r#type)),
        DartType::Intersection { left, right } => mentionsFunctionTypeParameters(left) || mentionsFunctionTypeParameters(right),
        _ => false,
    }
}
