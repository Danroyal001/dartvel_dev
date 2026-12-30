// Port of lib/transformations/deferred_loading.dart.
//
// Splits the program's libraries into loading units along deferred
// imports: a library dominated (in the import graph from the root
// library) by a deferred import's target goes in that target's unit.
use kernel::ast::*;
use kernel::fx::HashMap;
use kernel::reference_index::NodeIndex;

use crate::dominators::{computeDominators, isDominatedBy};
use crate::metadata::loading_units::{LoadingUnit, LoadingUnitsMetadata, LoadingUnitsMetadataRepository};
use crate::modular::transformations::pragma::{ConstantPragmaAnnotationParser, ParsedPragma};

/// `LibraryDependency.DeferredFlag`.
const DEPENDENCY_DEFERRED: u8 = 1 << 1;

/// `transformComponent`: adds the repository with the component's loading
/// units.
pub fn transformComponent(component: &mut Component) -> Result<(), String> {
    let units = computeLoadingUnits(component)?;
    let loadingUnits = units
        .into_iter()
        .map(|(id, parentId, uris)| LoadingUnit {
            id,
            parentId,
            libraryUris: uris.iter().map(|u| component.strings.intern(u.as_bytes())).collect(),
        })
        .collect();
    let mut repository = LoadingUnitsMetadataRepository();
    repository.mapping.insert(MetadataNode::owner(MetadataOwner::Component), LoadingUnitsMetadata { loadingUnits });
    component.addMetadataRepository(Box::new(repository));
    Ok(())
}

/// `HasEntryPointVisitor.hasEntryPoint`: whether a class or member of
/// [library] (or a class's member) carries an entry-point pragma.
fn hasEntryPoint(parser: &ConstantPragmaAnnotationParser, library: &Library) -> Result<bool, String> {
    let any = |annotations: &[Expression]| -> Result<bool, String> {
        for a in annotations {
            if matches!(parser.parsePragma(a)?, Some(ParsedPragma::EntryPoint(_))) {
                return Ok(true);
            }
        }
        Ok(false)
    };
    for c in &library.classes {
        if any(&c.annotations)? {
            return Ok(true);
        }
        for x in &c.constructors {
            if any(&x.annotations)? {
                return Ok(true);
            }
        }
        for x in &c.procedures {
            if any(&x.annotations)? {
                return Ok(true);
            }
        }
        for x in &c.fields {
            if any(&x.annotations)? {
                return Ok(true);
            }
        }
    }
    for x in &library.extensionTypeDeclarations {
        for p in &x.procedures {
            if any(&p.annotations)? {
                return Ok(true);
            }
        }
    }
    for x in &library.procedures {
        if any(&x.annotations)? {
            return Ok(true);
        }
    }
    for x in &library.fields {
        if any(&x.annotations)? {
            return Ok(true);
        }
    }
    Ok(false)
}

/// `computeLoadingUnits`: (id, parent id, library URIs) of each unit,
/// parents before children.
fn computeLoadingUnits(component: &Component) -> Result<Vec<(u32, u32, Vec<String>)>, String> {
    let index = NodeIndex::new(component);
    let parser = ConstantPragmaAnnotationParser::new(&index);
    let libraries = &component.libraries;
    let n = libraries.len();
    let byReference: HashMap<CnId, usize> = libraries.iter().enumerate().map(|(i, l)| (l.reference, i)).collect();

    // 1. The dominator tree of the import graph.
    let mut successors: Vec<Vec<usize>> = vec![Vec::new(); n];
    for (i, library) in libraries.iter().enumerate() {
        for dep in &library.dependencies {
            let target = *byReference.get(&dep.targetLibrary).ok_or("an import of a library not in the component")?;
            successors[i].push(target);
        }
    }
    let main = component.mainMethod.ok_or("no main method")?;
    let root = index.enclosingLibrary(main).and_then(|l| byReference.get(&l.reference).copied()).ok_or("main's library is not in the component")?;
    let mut isLoadingRoot = vec![true; n];
    // Fake imports from the root library to every core library or library
    // with an entry point, so they land in the root's unit.
    for i in 0..n {
        if i == root {
            continue;
        }
        if index.importUri(&libraries[i]).starts_with("dart:") || hasEntryPoint(&parser, &libraries[i])? {
            successors[root].push(i);
            isLoadingRoot[i] = false;
        }
    }
    let dominator = computeDominators(&successors, root);

    // 2. The loading unit roots.
    for importer in 0..n {
        if importer != root && dominator[importer].is_none() {
            continue; // Unreachable library.
        }
        for dep in &libraries[importer].dependencies {
            if dep.flags & DEPENDENCY_DEFERRED != 0 {
                continue;
            }
            let importee = byReference[&dep.targetLibrary];
            if isDominatedBy(&dominator, importer, importee) {
                continue;
            }
            isLoadingRoot[importee] = false;
        }
    }
    if !isLoadingRoot[root] {
        return Err("the root library is not a loading root".into());
    }
    // Units by their root library, in library order.
    let mut unitOf: Vec<Option<usize>> = vec![None; n];
    let mut unitRoot: Vec<usize> = Vec::new();
    let mut members: Vec<Vec<usize>> = Vec::new();
    for v in 0..n {
        if isLoadingRoot[v] {
            unitOf[v] = Some(unitRoot.len());
            unitRoot.push(v);
            members.push(vec![v]);
        }
    }

    // 3. Every library to its dominating unit.
    for v in 0..n {
        if isLoadingRoot[v] {
            continue;
        }
        let Some(mut dom) = dominator[v] else { continue }; // Unreachable.
        while unitOf[dom].is_none() {
            dom = dominator[dom].ok_or("a library with no loading unit above it")?;
        }
        let unit = unitOf[dom].unwrap();
        unitOf[v] = Some(unit);
        members[unit].push(v);
    }

    // 4. Parents before children, breadth first from the root's unit.
    let parentOf = |unit: usize| -> Option<usize> { dominator[unitRoot[unit]].map(|d| unitOf[d].unwrap()) };
    let mut children: Vec<Vec<usize>> = vec![Vec::new(); unitRoot.len()];
    for unit in 0..unitRoot.len() {
        if let Some(parent) = parentOf(unit) {
            children[parent].push(unit);
        }
    }
    let mut order: Vec<usize> = vec![unitOf[root].unwrap()];
    let mut id = vec![0u32; unitRoot.len()];
    let mut i = 0;
    while i < order.len() {
        let unit = order[i];
        i += 1;
        id[unit] = i as u32;
        order.extend(children[unit].iter().copied());
    }
    Ok(order
        .into_iter()
        .map(|unit| {
            let parentId = parentOf(unit).map(|p| id[p]).unwrap_or(0);
            (id[unit], parentId, members[unit].iter().map(|&l| index.importUri(&libraries[l])).collect())
        })
        .collect())
}
