// Not a mirrored file: the type operations the constant evaluator asks the
// kernel's type algebra for, in one place: `TypeEnvironment.isSubtypeOf`
// (lib/src/types.dart), `norm` (lib/src/norm.dart), `extensionTypeErasure`
// (lib/src/extension_type_erasure.dart), `substitute` with fresh structural
// parameters (lib/type_algebra.dart), `isInstantiated` and
// `containsFreeTypeParameters`, and the `DartType ==` that
// `Constant.==` compares types with.
//
// All of them delegate to the kernel crate's port of the type algebra
// (`kernel::src::types`, `kernel::src::norm`, `kernel::type_algebra`), which
// its own oracle proves identical to upstream's.

use std::collections::HashMap;

use kernel::ast::*;
use kernel::src::ast::types::Scope;
use kernel::type_algebra::TypeSubstitution;

pub use kernel::src::types::Types;

/// `isSubtypeOf`.
pub fn isSubtypeOf(types: &Types, s: &DartType, t: &DartType) -> bool {
    types.isSubtypeOf(s, t)
}

/// `norm`.
pub fn norm(types: &Types, t: &DartType) -> DartType {
    kernel::src::norm::norm(types, t)
}

/// `DartType.extensionTypeErasure`.
pub fn extensionTypeErasure(types: &Types, t: &DartType) -> DartType {
    types.scope.computeExtensionTypeErasure(t)
}

/// `substitute(type, map)`.
pub fn substitute(types: &Types, t: &DartType, map: &HashMap<TypeParamId, DartType>) -> DartType {
    if map.is_empty() {
        return t.clone();
    }
    TypeSubstitution { map: map.clone() }.substituteType(&types.scope, t)
}

/// Whether a `TypeParameterType` (a type parameter of a class, member or
/// local function, not a function type's own structural parameter) occurs
/// in the type: `!isInstantiated(type)` (`HasUninstantiatedVisitor`) and
/// `containsFreeTypeParameters`.
pub fn hasFreeTypeParameter(scope: &Scope, t: &DartType) -> bool {
    match t {
        DartType::TypeParameter { parameter, .. } => !scope.isStructural(*parameter),
        DartType::Intersection { left, right } => hasFreeTypeParameter(scope, left) || hasFreeTypeParameter(scope, right),
        DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } => typeArguments.iter().any(|a| hasFreeTypeParameter(scope, a)),
        DartType::Extension { typeArguments, .. } => typeArguments.iter().any(|a| hasFreeTypeParameter(scope, a)),
        DartType::FutureOr { typeArgument, .. } => hasFreeTypeParameter(scope, typeArgument),
        DartType::Function(f) => {
            f.typeParameters.iter().any(|p| hasFreeTypeParameter(scope, &p.bound) || hasFreeTypeParameter(scope, &p.defaultType))
                || f.positionalParameters.iter().any(|p| hasFreeTypeParameter(scope, p))
                || f.namedParameters.iter().any(|n| hasFreeTypeParameter(scope, &n.r#type))
                || hasFreeTypeParameter(scope, &f.returnType)
        }
        DartType::Record(r) => r.positional.iter().any(|p| hasFreeTypeParameter(scope, p)) || r.named.iter().any(|n| hasFreeTypeParameter(scope, &n.r#type)),
        _ => false,
    }
}

/// A key equal for two types exactly when upstream's `DartType ==` holds:
/// nullabilities as `nullability` computes them, a function type's own
/// parameters by their position (`equals` assumes them pairwise equal), and
/// every other type parameter by identity.
pub fn typeKey(scope: &Scope, t: &DartType) -> String {
    fn named(scope: &Scope, n: &NamedType, bound: &mut Vec<TypeParamId>, out: &mut String, strings: &dyn Fn(StrId) -> String) {
        out.push_str(&strings(n.name));
        out.push(if n.isRequired { '!' } else { ':' });
        walk(scope, &n.r#type, bound, out, strings);
    }
    fn list(scope: &Scope, ts: &[DartType], bound: &mut Vec<TypeParamId>, out: &mut String, strings: &dyn Fn(StrId) -> String) {
        out.push('<');
        for t in ts {
            walk(scope, t, bound, out, strings);
            out.push(',');
        }
        out.push('>');
    }
    fn walk(scope: &Scope, t: &DartType, bound: &mut Vec<TypeParamId>, out: &mut String, strings: &dyn Fn(StrId) -> String) {
        use std::fmt::Write;
        let n = scope.nullability(t);
        match t {
            DartType::Invalid => out.push_str("invalid"),
            DartType::Dynamic => out.push_str("dynamic"),
            DartType::Void => out.push_str("void"),
            DartType::Null => out.push_str("Null"),
            DartType::Never { .. } => {
                let _ = write!(out, "Never{n}");
            }
            DartType::Interface { classReference, typeArguments, .. } => {
                let _ = write!(out, "I{classReference}/{n}");
                list(scope, typeArguments, bound, out, strings);
            }
            DartType::Typedef { typedefReference, typeArguments, .. } => {
                let _ = write!(out, "T{typedefReference:?}/{n}");
                list(scope, typeArguments, bound, out, strings);
            }
            DartType::Extension { extensionTypeDeclarationReference, typeArguments, .. } => {
                let _ = write!(out, "E{extensionTypeDeclarationReference}/{n}");
                list(scope, typeArguments, bound, out, strings);
            }
            DartType::FutureOr { declaredNullability, typeArgument } => {
                let _ = write!(out, "F{declaredNullability}(");
                walk(scope, typeArgument, bound, out, strings);
                out.push(')');
            }
            DartType::Intersection { left, right } => {
                out.push_str("X(");
                walk(scope, left, bound, out, strings);
                out.push('&');
                walk(scope, right, bound, out, strings);
                out.push(')');
            }
            DartType::TypeParameter { parameter, .. } => match bound.iter().rposition(|p| p == parameter) {
                Some(position) => {
                    let _ = write!(out, "S{position}/{n}");
                }
                None => {
                    let structural = scope.isStructural(*parameter);
                    let _ = write!(out, "P{parameter}{}/{n}", if structural { "s" } else { "" });
                }
            },
            DartType::Record(r) => {
                let _ = write!(out, "R{}(", r.nullability);
                list(scope, &r.positional, bound, out, strings);
                for x in &r.named {
                    named(scope, x, bound, out, strings);
                    out.push(',');
                }
                out.push(')');
            }
            DartType::Function(f) => {
                let height = bound.len();
                bound.extend(f.typeParameters.iter().map(|p| p.id));
                let _ = write!(out, "Fn{}<", f.nullability);
                for p in &f.typeParameters {
                    walk(scope, &p.bound, bound, out, strings);
                    out.push(';');
                    walk(scope, &p.defaultType, bound, out, strings);
                    out.push(',');
                }
                let _ = write!(out, ">{}(", f.requiredParameterCount);
                list(scope, &f.positionalParameters, bound, out, strings);
                for x in &f.namedParameters {
                    named(scope, x, bound, out, strings);
                    out.push(',');
                }
                out.push_str(")->");
                walk(scope, &f.returnType, bound, out, strings);
                bound.truncate(height);
            }
        }
    }
    let component = scope.index.component;
    let strings = |id: StrId| String::from_utf8_lossy(component.strings.get(id)).into_owned();
    let mut out = String::new();
    walk(scope, t, &mut Vec::new(), &mut out, &strings);
    out
}
