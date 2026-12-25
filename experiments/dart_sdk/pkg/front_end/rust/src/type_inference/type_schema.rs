// Port of lib/src/type_inference/type_schema.dart: `UnknownType` (the `_` of
// type schemas) and `isKnown`. The structural context types
// (`InvocationStructuralContextType`, `LookupStructuralContextType`) and
// the schema printer are not ported.
use kernel::ast::DartType;
use kernel::src::ast::types::{Scope, auxiliaryType, isAuxiliaryType};

/// `new UnknownType()`: kernel's stand-in for an auxiliary type
/// (`kernel::src::ast::types::auxiliaryType`).
pub fn UnknownType() -> DartType {
    auxiliaryType()
}

/// `type is UnknownType`.
pub fn isUnknownType(ty: &DartType) -> bool {
    isAuxiliaryType(ty)
}

/// `isKnown`: whether [schema] has no `UnknownType` in it
/// (`_HasUnknownVisitor`, a `FindTypeVisitor`).
pub fn isKnown(scope: &Scope, schema: &DartType) -> bool {
    !hasUnknown(scope, schema)
}

fn hasUnknown(scope: &Scope, ty: &DartType) -> bool {
    if isUnknownType(ty) {
        return true;
    }
    let go = |t: &DartType| hasUnknown(scope, t);
    match ty {
        DartType::Function(f) => {
            go(&f.returnType)
                || f.positionalParameters.iter().any(go)
                || f.namedParameters.iter().any(|n| go(&n.r#type))
                || f.typeParameters.iter().any(|p| {
                    let parameter = scope.parameter(p.id);
                    go(&parameter.bound) || go(&parameter.defaultType)
                })
        }
        DartType::Interface { typeArguments, .. } | DartType::Typedef { typeArguments, .. } | DartType::Extension { typeArguments, .. } => {
            typeArguments.iter().any(go)
        }
        DartType::Intersection { left, right } => go(left) || go(right),
        DartType::FutureOr { typeArgument, .. } => go(typeArgument),
        DartType::Record(r) => r.positional.iter().any(go) || r.named.iter().any(|n| go(&n.r#type)),
        _ => false,
    }
}
