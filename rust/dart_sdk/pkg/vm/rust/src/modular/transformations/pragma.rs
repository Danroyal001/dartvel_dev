// Port of lib/modular/transformations/pragma.dart: the pragmas the VM reads
// (`ConstantPragmaAnnotationParser` with `VmTarget.isSupportedPragma`).
//
// Upstream throws a string on a malformed pragma; here that is an `Err`
// with the same text, which callers pass on (the stage then declines and
// Dart decides).
use kernel::ast::*;
use kernel::core_types::getClass;
use kernel::reference_index::NodeIndex;

pub const vmEntryPointPragmaName: &str = "vm:entry-point";
pub const vmExactResultTypePragmaName: &str = "vm:exact-result-type";
pub const kResultTypeUsesPassedTypeArguments: &str = "result-type-uses-passed-type-arguments";
pub const vmRecognizedPragmaName: &str = "vm:recognized";
pub const vmDisableUnboxedParametersPragmaName: &str = "vm:disable-unboxed-parameters";
pub const vmKeepNamePragmaName: &str = "vm:keep-name";
pub const vmPlatformConstPragmaName: &str = "vm:platform-const";
pub const vmPlatformConstIfPragmaName: &str = "vm:platform-const-if";
pub const vmFfiNative: &str = "vm:ffi:native";
pub const vmSharedPragmaName: &str = "vm:shared";
pub const vmDeeplyImmutablePragmaName: &str = "vm:deeply-immutable";
pub const vmInvisiblePragmaName: &str = "vm:invisible";
pub const wasmEntryPointPragmaName: &str = "wasm:entry-point";
pub const wasmExportPragmaName: &str = "wasm:export";
pub const dynModuleExtendablePragmaName: &str = "dyn-module:extendable";
pub const dynModuleImplicitlyExtendablePragmaName: &str = "dyn-module:implicitly-extendable";
pub const dynModuleCanBeOverriddenPragmaName: &str = "dyn-module:can-be-overridden";
pub const dynModuleCallablePragmaName: &str = "dyn-module:callable";
pub const dynModuleImplicitlyCallablePragmaName: &str = "dyn-module:implicitly-callable";
pub const dynModuleCanBeUsedAsTypePragmaName: &str = "dyn-module:can-be-used-as-type";
pub const dynModuleEntryPointPragmaName: &str = "dyn-module:entry-point";
pub const dynModuleDynamicallyCallablePragmaName: &str = "dyn-module:dynamically-callable";
pub const dynModuleImplicitlyDynamicallyCallablePragmaName: &str = "dyn-module:implicitly-dynamically-callable";

/// `PragmaEntryPointType`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PragmaEntryPointType {
    Default,
    Extendable,
    ImplicitlyExtendable,
    CanBeOverridden,
    GetterOnly,
    SetterOnly,
    InitializerOnly,
    CallOnly,
    CanBeUsedAsType,
    DynamicallyCallable,
}

/// `PragmaRecognizedType`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PragmaRecognizedType {
    AsmIntrinsic,
    GraphIntrinsic,
    Other,
}

/// `ParsedPragma` and its subclasses.
#[derive(Debug, Clone, PartialEq)]
pub enum ParsedPragma {
    EntryPoint(PragmaEntryPointType),
    ResultTypeByType { r#type: DartType, resultTypeUsesPassedTypeArguments: bool },
    ResultTypeByPath(String),
    Recognized(PragmaRecognizedType),
    DisableUnboxedParameters,
    KeepName,
    PlatformConst,
    FfiNative,
    DynModuleEntryPoint,
    VmShared,
    VmDeeplyImmutable,
    VmInvisible,
}

/// `ConstantPragmaAnnotationParser` for `VmTarget`.
pub struct ConstantPragmaAnnotationParser<'a> {
    index: &'a NodeIndex<'a>,
    /// `coreTypes.pragmaClass`, `pragmaName`, `pragmaOptions` (field
    /// references).
    pragmaClass: CnId,
    pragmaName: Option<CnId>,
    pragmaOptions: Option<CnId>,
}

impl<'a> ConstantPragmaAnnotationParser<'a> {
    pub fn new(index: &'a NodeIndex<'a>) -> Self {
        let pragmaClass = getClass(index, "dart:core", "pragma").expect("dart:core::pragma");
        let field = |name: &str| {
            index
                .class(pragmaClass)
                .and_then(|c| c.fields.iter().find(|f| index.string(f.name.text) == name))
                .map(|f| f.fieldReference)
        };
        ConstantPragmaAnnotationParser { index, pragmaClass, pragmaName: field("name"), pragmaOptions: field("options") }
    }

    /// `VmTarget.isSupportedPragma`.
    fn isSupportedPragma(name: &str) -> bool {
        name.starts_with("vm:") || name.starts_with("dyn-module:")
    }

    fn constant(&self, id: ConstId) -> &'a Constant {
        &self.index.component.constants[id as usize]
    }

    fn text(&self, c: &Constant) -> String {
        format!("{c:?}")
    }

    /// `getEntryPointTypeFromOptions`.
    fn getEntryPointTypeFromOptions(&self, options: &Constant, pragmaName: &str) -> Result<Option<ParsedPragma>, String> {
        let r#type = match options {
            Constant::Null => Some(PragmaEntryPointType::Default),
            Constant::Bool(true) => Some(PragmaEntryPointType::Default),
            Constant::String(s) => Some(match self.index.string(*s).as_str() {
                "get" => PragmaEntryPointType::GetterOnly,
                "set" => PragmaEntryPointType::SetterOnly,
                "init" => PragmaEntryPointType::InitializerOnly,
                "call" => PragmaEntryPointType::CallOnly,
                _ => {
                    return Err(format!(
                        "Error: string directive to @pragma('{pragmaName}', ...) must be either 'get', 'set' or 'init' for fields or 'get' or 'call' for procedures."
                    ));
                }
            }),
            _ => None,
        };
        Ok(r#type.map(ParsedPragma::EntryPoint))
    }

    /// `parsePragma`.
    pub fn parsePragma(&self, annotation: &Expression) -> Result<Option<ParsedPragma>, String> {
        let constant = match annotation {
            Expression::ConstantExpression { constant, .. } | Expression::FileUriConstantExpression { constant, .. } => {
                self.constant(*constant)
            }
            Expression::Invalid { .. } => return Ok(None),
            other => return Err(format!("Error: non-constant annotation {other:?}")),
        };
        let fieldValues = match constant {
            Constant::Instance { classReference, fieldValues, .. } if *classReference == self.pragmaClass => fieldValues,
            Constant::Unevaluated { .. } => return Err(format!("Error: unevaluated constant {}", self.text(constant))),
            _ => return Ok(None),
        };
        let value = |field: Option<CnId>| -> Option<&'a Constant> {
            let field = field?;
            fieldValues.iter().find(|(f, _)| *f == field).map(|(_, v)| self.constant(*v))
        };
        let pragmaName = match value(self.pragmaName) {
            Some(Constant::String(s)) => self.index.string(*s),
            _ => return Ok(None),
        };
        if !Self::isSupportedPragma(&pragmaName) {
            return Ok(None);
        }
        let options = value(self.pragmaOptions).expect("pragma options");
        Ok(match pragmaName.as_str() {
            vmEntryPointPragmaName | wasmEntryPointPragmaName => return self.getEntryPointTypeFromOptions(options, &pragmaName),
            vmExactResultTypePragmaName => match options {
                Constant::TypeLiteral { r#type } => {
                    Some(ParsedPragma::ResultTypeByType { r#type: r#type.clone(), resultTypeUsesPassedTypeArguments: false })
                }
                Constant::String(s) => Some(ParsedPragma::ResultTypeByPath(self.index.string(*s))),
                Constant::List { entries, .. } if entries.len() == 2 => {
                    match (self.constant(entries[0]), self.constant(entries[1])) {
                        (Constant::TypeLiteral { r#type }, Constant::String(s))
                            if self.index.string(*s) == kResultTypeUsesPassedTypeArguments =>
                        {
                            Some(ParsedPragma::ResultTypeByType { r#type: r#type.clone(), resultTypeUsesPassedTypeArguments: true })
                        }
                        _ => {
                            return Err(format!(
                                "ERROR: Unsupported option to '{vmExactResultTypePragmaName}' pragma: {}",
                                self.text(options)
                            ));
                        }
                    }
                }
                _ => {
                    return Err(format!("ERROR: Unsupported option to '{vmExactResultTypePragmaName}' pragma: {}", self.text(options)));
                }
            },
            vmRecognizedPragmaName => {
                let r#type = match options {
                    Constant::String(s) => match self.index.string(*s).as_str() {
                        "asm-intrinsic" => Some(PragmaRecognizedType::AsmIntrinsic),
                        "graph-intrinsic" => Some(PragmaRecognizedType::GraphIntrinsic),
                        "other" => Some(PragmaRecognizedType::Other),
                        _ => None,
                    },
                    _ => None,
                };
                match r#type {
                    Some(t) => Some(ParsedPragma::Recognized(t)),
                    None => return Err(format!("ERROR: Unsupported option to '{vmRecognizedPragmaName}' pragma: {}", self.text(options))),
                }
            }
            vmDisableUnboxedParametersPragmaName => Some(ParsedPragma::DisableUnboxedParameters),
            vmKeepNamePragmaName => Some(ParsedPragma::KeepName),
            vmPlatformConstPragmaName => Some(ParsedPragma::PlatformConst),
            vmPlatformConstIfPragmaName => match options {
                Constant::Bool(true) => Some(ParsedPragma::PlatformConst),
                Constant::Bool(false) => None,
                _ => return Err(format!("ERROR: Non-boolean option to '{vmPlatformConstIfPragmaName}' pragma: {}", self.text(options))),
            },
            vmFfiNative => Some(ParsedPragma::FfiNative),
            wasmExportPragmaName => Some(ParsedPragma::EntryPoint(PragmaEntryPointType::Default)),
            dynModuleExtendablePragmaName => Some(ParsedPragma::EntryPoint(PragmaEntryPointType::Extendable)),
            dynModuleImplicitlyExtendablePragmaName => Some(ParsedPragma::EntryPoint(PragmaEntryPointType::ImplicitlyExtendable)),
            dynModuleCanBeOverriddenPragmaName => Some(ParsedPragma::EntryPoint(PragmaEntryPointType::CanBeOverridden)),
            dynModuleCanBeUsedAsTypePragmaName => Some(ParsedPragma::EntryPoint(PragmaEntryPointType::CanBeUsedAsType)),
            dynModuleCallablePragmaName | dynModuleImplicitlyCallablePragmaName => {
                return self.getEntryPointTypeFromOptions(options, &pragmaName);
            }
            dynModuleDynamicallyCallablePragmaName | dynModuleImplicitlyDynamicallyCallablePragmaName => {
                Some(ParsedPragma::EntryPoint(PragmaEntryPointType::DynamicallyCallable))
            }
            dynModuleEntryPointPragmaName => Some(ParsedPragma::DynModuleEntryPoint),
            vmSharedPragmaName => Some(ParsedPragma::VmShared),
            vmDeeplyImmutablePragmaName => Some(ParsedPragma::VmDeeplyImmutable),
            vmInvisiblePragmaName => Some(ParsedPragma::VmInvisible),
            _ => None,
        })
    }
}
