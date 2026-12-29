// Port of lib/transformations/type_flow/transformer.dart, in progress: so far
// the two passes `transformComponent` runs before the analysis,
// `CleanupAnnotations` and `MoveFieldInitializers`; the tree shaker is in
// tree_shaker.rs. `TFADevirtualization`, `SignatureShaker`,
// `UnboxingInfoManager` and `AnnotateKernel` are not ported yet (see
// ../README.md and rust/ROADMAP.md).
use std::collections::HashSet;

use kernel::ast::*;
use kernel::binary::tag::Tag;
use kernel::core_types::getClass;
use kernel::reference_index::NodeIndex;
use kernel::visitor_mut::NodeMut;

use super::keys::forEachNodeMut;
use super::utils::{SideEffectFacts, cloneOffsets, fieldFlagLate, fieldFlagStatic, freshVariables};

/// `CleanupAnnotations`: removes every annotation but `@pragma` (and
/// package:meta's `RecordUse`) from variables, members, classes and
/// libraries, and every annotation from other nodes. The protobuf handler's
/// annotations are not kept: gen_kernel runs without it (the protobuf
/// tree shaker is not ported).
pub struct CleanupAnnotations {
    pragmaClass: CnId,
    recordUseClasses: HashSet<CnId>,
}

impl CleanupAnnotations {
    pub fn new(component: &Component) -> Self {
        let index = NodeIndex::new(component);
        let pragmaClass = getClass(&index, "dart:core", "pragma").expect("dart:core::pragma");
        let mut recordUseClasses = HashSet::new();
        for library in &component.libraries {
            if index.importUri(library) != "package:meta/meta.dart" {
                continue;
            }
            for c in &library.classes {
                if component.strings.get(c.name) == b"RecordUse" {
                    recordUseClasses.insert(c.reference);
                }
            }
        }
        CleanupAnnotations { pragmaClass, recordUseClasses }
    }

    /// `_keepAnnotation`.
    fn keepAnnotation(&self, constants: &[Constant], annotation: &Expression) -> bool {
        let constant = match annotation {
            Expression::ConstantExpression { constant, .. } | Expression::FileUriConstantExpression { constant, .. } => {
                *constant
            }
            _ => return false,
        };
        match &constants[constant as usize] {
            Constant::Instance { classReference, .. } => {
                *classReference == self.pragmaClass || self.recordUseClasses.contains(classReference)
            }
            _ => false,
        }
    }

    fn keep(&self, constants: &[Constant], annotations: &mut Vec<Expression>) {
        if annotations.is_empty() {
            return;
        }
        annotations.retain(|a| self.keepAnnotation(constants, a));
    }

    /// `visitComponent`.
    pub fn visitComponent(&self, component: &mut Component) {
        let constants = std::mem::take(&mut component.constants);
        for library in component.libraries.iter_mut() {
            self.keep(&constants, &mut library.annotations);
            for d in library.dependencies.iter_mut() {
                d.annotations.clear();
            }
            for p in library.parts.iter_mut() {
                p.annotations.clear();
            }
            for t in library.typedefs.iter_mut() {
                t.annotations.clear();
            }
            for c in library.classes.iter_mut() {
                self.keep(&constants, &mut c.annotations);
                for f in c.fields.iter_mut() {
                    self.keep(&constants, &mut f.annotations);
                }
                for k in c.constructors.iter_mut() {
                    self.keep(&constants, &mut k.annotations);
                }
                for p in c.procedures.iter_mut() {
                    self.keep(&constants, &mut p.annotations);
                }
            }
            for x in library.extensions.iter_mut() {
                x.annotations.clear();
            }
            for x in library.extensionTypeDeclarations.iter_mut() {
                x.annotations.clear();
                for p in x.procedures.iter_mut() {
                    self.keep(&constants, &mut p.annotations);
                }
            }
            for f in library.fields.iter_mut() {
                self.keep(&constants, &mut f.annotations);
            }
            for p in library.procedures.iter_mut() {
                self.keep(&constants, &mut p.annotations);
            }
        }
        // Inside: variables keep their pragmas, every other annotatable
        // node (type parameters) loses all.
        forEachNodeMut(component, &mut |n| match n {
            NodeMut::Variable(v) => self.keep(&constants, &mut v.annotations),
            NodeMut::TypeParameter(p) => p.annotations.clear(),
            _ => {}
        });
        // Type parameters of typedefs and extensions are not under a
        // member (componentRootsMut lists them as roots, reached above).
        component.constants = constants;
    }
}

/// `MoveFieldInitializers`: moves initializers of instance fields that may
/// have side effects into the constructors.
pub struct MoveFieldInitializers;

impl MoveFieldInitializers {
    pub fn transformComponent(component: &mut Component) {
        let facts = SideEffectFacts::of(component);
        let emptyName = component.strings.intern(b"");
        let mut nextVar = component.nextVar;
        for library in component.libraries.iter_mut() {
            for cls in library.classes.iter_mut() {
                Self::transformClass(cls, &facts, emptyName, &mut nextVar);
            }
        }
        component.nextVar = nextVar;
    }

    fn transformClass(cls: &mut Class, facts: &SideEffectFacts, emptyName: StrId, nextVar: &mut VarId) {
        if cls.fields.is_empty() {
            return;
        }
        // Instance fields with non-trivial initializers.
        let fields: Vec<usize> = (0..cls.fields.len())
            .filter(|&i| {
                let f = &cls.fields[i];
                f.flags & fieldFlagStatic == 0
                    && f.flags & fieldFlagLate == 0
                    && f.initializer.as_ref().is_some_and(|init| facts.mayHaveSideEffects(init))
            })
            .collect();
        if fields.is_empty() {
            return;
        }
        let mut isFirst = true;
        for c in cls.constructors.iter_mut() {
            // `_isRedirectingConstructor`.
            if matches!(c.initializers.last(), Some(Initializer::Redirecting { .. })) {
                continue;
            }
            let initializedFields: HashSet<CnId> = c
                .initializers
                .iter()
                .filter_map(|i| match i {
                    Initializer::Field { fieldReference, .. } => Some(*fieldReference),
                    _ => None,
                })
                .collect();
            let mut newInitializers = Vec::with_capacity(fields.len() + c.initializers.len());
            for &fi in &fields {
                let f = &cls.fields[fi];
                let mut initExpr: Expression = (**f.initializer.as_ref().unwrap()).clone();
                if !isFirst {
                    freshVariables(&mut initExpr, nextVar);
                    cloneOffsets(&mut initExpr);
                }
                if c.fileUri != f.fileUri {
                    initExpr = match initExpr {
                        Expression::ConstantExpression { r#type, constant, .. }
                        | Expression::FileUriConstantExpression { r#type, constant, .. } => {
                            Expression::FileUriConstantExpression { fileOffset: noOffset, fileUri: f.fileUri, r#type, constant }
                        }
                        other => Expression::FileUriExpression {
                            fileOffset: noOffset,
                            fileUri: f.fileUri,
                            expression: Box::new(other),
                        },
                    };
                }
                let newInit = if initializedFields.contains(&f.fieldReference) {
                    let variable = Variable {
                        id: *nextVar,
                        kind: Tag::SyntheticVariable,
                        fileOffset: noOffset,
                        fileEqualsOffset: noOffset,
                        annotations: vec![],
                        flags: kernel::text::ast_to_text::VariableFlag::Synthesized,
                        name: emptyName,
                        r#type: DartType::Dynamic,
                        initializer: Some(Box::new(initExpr)),
                    };
                    *nextVar += 1;
                    Initializer::Local { fileOffset: noOffset, variable: Box::new(variable) }
                } else {
                    Initializer::Field {
                        fileOffset: noOffset,
                        isSynthetic: false,
                        fieldReference: f.fieldReference,
                        value: Box::new(initExpr),
                    }
                };
                newInitializers.push(newInit);
            }
            newInitializers.append(&mut c.initializers);
            c.initializers = newInitializers;
            isFirst = false;
        }
        for &fi in &fields {
            cls.fields[fi].initializer = None;
        }
    }
}

/// The steps of `transformComponent` before the analysis.
pub fn beforeAnalysis(component: &mut Component) {
    let cleanup = CleanupAnnotations::new(component);
    cleanup.visitComponent(component);
    MoveFieldInitializers::transformComponent(component);
}
