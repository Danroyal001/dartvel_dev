// Port of lib/transformations/obfuscation_prohibitions_annotator.dart.
//
// The names an obfuscating gen_snapshot must keep: those of entry points
// and `@pragma('vm:keep-name')` declarations, their classes and libraries,
// in the order upstream's visitor adds them.
use kernel::ast::*;
use kernel::reference_index::NodeIndex;

use crate::metadata::obfuscation_prohibitions::{ObfuscationProhibitionsMetadata, ObfuscationProhibitionsMetadataRepository};
use crate::modular::transformations::pragma::{ConstantPragmaAnnotationParser, ParsedPragma};

/// `transformComponent`, with no `--keep-class-names-implementing` (the
/// caller declines the stage for that option): adds the repository with the
/// component's metadata.
pub fn transformComponent(component: &mut Component) -> Result<(), String> {
    let names = protectedNames(component)?;
    let protectedNames = names.iter().map(|n| component.strings.intern(n.as_bytes())).collect();
    let mut repository = ObfuscationProhibitionsMetadataRepository();
    repository.mapping.insert(MetadataNode::owner(MetadataOwner::Component), ObfuscationProhibitionsMetadata { protectedNames });
    component.addMetadataRepository(Box::new(repository));
    Ok(())
}

/// `ObfuscationProhibitionsVisitor` over [component]: the protected names,
/// each once, in the order first added.
fn protectedNames(component: &Component) -> Result<Vec<String>, String> {
    let index = NodeIndex::new(component);
    let parser = ConstantPragmaAnnotationParser::new(&index);
    let mut names: Vec<String> = Vec::new();
    fn add(names: &mut Vec<String>, name: String) {
        if !names.contains(&name) {
            names.push(name);
        }
    }
    // `_checkAnnotations`: [class] is the declaration's class (none for a
    // library member or for the class itself).
    let check = |names: &mut Vec<String>, annotations: &[Expression], name: String, isField: bool, class: Option<&Class>, library: &Library| -> Result<(), String> {
        for annotation in annotations {
            match parser.parsePragma(annotation)? {
                Some(ParsedPragma::EntryPoint(_)) | Some(ParsedPragma::KeepName) => {
                    add(names, name.clone());
                    if isField {
                        add(names, format!("{name}="));
                    }
                    if let Some(c) = class {
                        add(names, index.string(c.name));
                    }
                    add(names, index.importUri(library));
                    break;
                }
                _ => {}
            }
        }
        Ok(())
    };
    for library in &component.libraries {
        // `Library.visitChildren`: classes, then extension type
        // declarations' procedures, then the library's procedures and fields.
        for class in &library.classes {
            check(&mut names, &class.annotations, index.string(class.name), false, None, library)?;
            for c in &class.constructors {
                check(&mut names, &c.annotations, index.string(c.name.text), false, Some(class), library)?;
            }
            for p in &class.procedures {
                check(&mut names, &p.annotations, index.string(p.name.text), false, Some(class), library)?;
            }
            for f in &class.fields {
                check(&mut names, &f.annotations, index.string(f.name.text), true, Some(class), library)?;
            }
        }
        for x in &library.extensionTypeDeclarations {
            for p in &x.procedures {
                // Upstream throws "Unexpected parent" for one of these.
                for annotation in &p.annotations {
                    if matches!(parser.parsePragma(annotation)?, Some(ParsedPragma::EntryPoint(_)) | Some(ParsedPragma::KeepName)) {
                        return Err("an entry point inside an extension type declaration".into());
                    }
                }
            }
        }
        for p in &library.procedures {
            check(&mut names, &p.annotations, index.string(p.name.text), false, None, library)?;
        }
        for f in &library.fields {
            check(&mut names, &f.annotations, index.string(f.name.text), true, None, library)?;
        }
    }
    Ok(names)
}
