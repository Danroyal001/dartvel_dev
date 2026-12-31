// Ours, not a port: gives the component after the stage the canonical names
// gen_kernel's own output has.
//
// gen_kernel names a node only when it writes its output, after the stage.
// The driver had to write the component for the stage first, which named
// every node that had no name yet; the driver says which names those were.
// Here they are taken off again and given back, in the order gen_kernel's
// writer would make them (`Library.ensureCanonicalNames`, every class
// dirty), to the nodes still in the component. The names of nodes the stage
// removed are not given back, as gen_kernel never makes them. The writer's
// link table follows the name tree, so this decides it.

use std::collections::HashSet;

use kernel::ast::*;
use kernel::canonical_name::CanonicalNames;
use kernel::fx::HashMap;

/// Takes the names at [madeForTheStage] ("::"-joined paths from a
/// library's name) off [component] and gives back those of nodes still in
/// it, in gen_kernel's order.
pub fn renameAsGenKernel(component: &mut Component, madeForTheStage: &HashSet<Vec<u8>>) -> Result<(), String> {
    if madeForTheStage.is_empty() {
        return Ok(());
    }
    let mut detached: HashMap<(CnId, StrId), CnId> = HashMap::default();
    // The top names of the subtrees made for the stage.
    let mut tops: Vec<CnId> = Vec::new();
    {
        let names = &component.names;
        let strings = &component.strings;
        let mut stack: Vec<(CnId, Vec<u8>)> = component.libraries.iter().map(|l| (l.reference, strings.get(names.name(l.reference)).to_vec())).collect();
        stack.reverse();
        while let Some((name, path)) = stack.pop() {
            if madeForTheStage.contains(&path) {
                tops.push(name);
                continue;
            }
            for &child in names.children(name).iter().rev() {
                let mut childPath = path.clone();
                childPath.extend_from_slice(b"::");
                childPath.extend_from_slice(strings.get(names.name(child)));
                stack.push((child, childPath));
            }
        }
    }
    for top in tops {
        detach(&mut component.names, top, &mut detached);
    }
    let names = std::mem::take(&mut component.names);
    let mut namer = Namer { names, detached, strings: &component.strings };
    let result = namer.ensureAll(component);
    component.names = namer.names;
    result
}

/// Takes [top] and everything under it off the tree, remembering where
/// each was in [detached].
fn detach(names: &mut CanonicalNames, top: CnId, detached: &mut HashMap<(CnId, StrId), CnId>) {
    let mut stack = vec![top];
    while let Some(name) = stack.pop() {
        let children = names.children(name).to_vec();
        for child in children {
            stack.push(child);
        }
        let parent = names.parent(name).unwrap_or(CanonicalNames::root);
        let text = names.name(name);
        names.removeChild(parent, text);
        detached.insert((parent, text), name);
    }
}

struct Namer<'s> {
    names: CanonicalNames,
    detached: HashMap<(CnId, StrId), CnId>,
    strings: &'s StringPool,
}

impl Namer<'_> {
    /// `getChild`: the child named [text], given back when it was taken
    /// off.
    fn child(&mut self, parent: CnId, text: StrId) -> Result<CnId, String> {
        if let Some(existing) = self.names.child(parent, text) {
            return Ok(existing);
        }
        match self.detached.remove(&(parent, text)) {
            Some(id) => {
                self.names.attach(parent, id)?;
                Ok(id)
            }
            None => Err(format!("no canonical name {} under {parent}", String::from_utf8_lossy(self.strings.get(text)))),
        }
    }

    fn qualifier(&self, text: &[u8]) -> Result<StrId, String> {
        // The qualifiers are in the pool of any component with a member.
        self.strings_find(text).ok_or_else(|| format!("no string {}", String::from_utf8_lossy(text)))
    }

    fn strings_find(&self, text: &[u8]) -> Option<StrId> {
        self.strings.strings.iter().position(|s| &**s == text).map(|i| i as StrId)
    }

    /// `getChildFromQualifiedName`: a private name under its library's URI.
    fn qualified(&mut self, parent: CnId, name: &Name) -> Result<CnId, String> {
        let text = self.strings.get(name.text);
        if text.first() == Some(&b'_') {
            let library = name.library.ok_or("a private name with no library")?;
            let uri = self.names.name(library);
            let under = self.child(parent, uri)?;
            self.child(under, name.text)
        } else {
            self.child(parent, name.text)
        }
    }

    /// `bindCanonicalNames` of a member: its name, checked against the
    /// reference the node holds.
    fn member(&mut self, parent: CnId, qualifier: StrId, name: &Name, reference: CnId) -> Result<(), String> {
        let under = self.child(parent, qualifier)?;
        let found = self.qualified(under, name)?;
        if found != reference {
            return Err(format!("canonical name {found} is not the node's own {reference}"));
        }
        Ok(())
    }

    fn named(&mut self, parent: CnId, text: StrId, reference: CnId) -> Result<(), String> {
        let found = self.child(parent, text)?;
        if found != reference {
            return Err(format!("canonical name {found} is not the node's own {reference}"));
        }
        Ok(())
    }

    fn field(&mut self, parent: CnId, field: &Field, q: &Qualifiers) -> Result<(), String> {
        self.member(parent, q.fields, &field.name, field.fieldReference)?;
        self.member(parent, q.getters, &field.name, field.getterReference)?;
        if let Some(setter) = field.setterReference {
            self.member(parent, q.setters, &field.name, setter)?;
        }
        Ok(())
    }

    fn procedure(&mut self, parent: CnId, procedure: &Procedure, q: &Qualifiers) -> Result<(), String> {
        let qualifier = match procedure.kind {
            ProcedureKind::Getter => q.getters,
            ProcedureKind::Setter => q.setters,
            ProcedureKind::Factory => q.factories,
            _ => q.methods,
        };
        self.member(parent, qualifier, &procedure.name, procedure.reference)
    }

    /// `Library.ensureCanonicalNames` for every library, every class dirty.
    fn ensureAll(&mut self, component: &Component) -> Result<(), String> {
        let q = Qualifiers {
            typedefs: self.qualifier(b"@typedefs").unwrap_or(StrId::MAX),
            fields: self.qualifier(b"@fields").unwrap_or(StrId::MAX),
            getters: self.qualifier(b"@getters").unwrap_or(StrId::MAX),
            setters: self.qualifier(b"@setters").unwrap_or(StrId::MAX),
            methods: self.qualifier(b"@methods").unwrap_or(StrId::MAX),
            factories: self.qualifier(b"@factories").unwrap_or(StrId::MAX),
            constructors: self.qualifier(b"@constructors").unwrap_or(StrId::MAX),
        };
        for library in &component.libraries {
            let parent = library.reference;
            for typedef in &library.typedefs {
                let under = self.child(parent, q.typedefs)?;
                self.named(under, typedef.name, typedef.reference)?;
            }
            for field in &library.fields {
                self.field(parent, field, &q)?;
            }
            for procedure in &library.procedures {
                self.procedure(parent, procedure, &q)?;
            }
            for class in &library.classes {
                self.named(parent, class.name, class.reference)?;
                for field in &class.fields {
                    self.field(class.reference, field, &q)?;
                }
                for procedure in &class.procedures {
                    self.procedure(class.reference, procedure, &q)?;
                }
                for constructor in &class.constructors {
                    self.member(class.reference, q.constructors, &constructor.name, constructor.reference)?;
                }
            }
            for extension in &library.extensions {
                self.named(parent, extension.name, extension.reference)?;
            }
            for declaration in &library.extensionTypeDeclarations {
                self.named(parent, declaration.name, declaration.reference)?;
                for procedure in &declaration.procedures {
                    self.procedure(declaration.reference, procedure, &q)?;
                }
            }
        }
        Ok(())
    }
}

/// The ids of the member qualifiers (`@fields`...).
struct Qualifiers {
    typedefs: StrId,
    fields: StrId,
    getters: StrId,
    setters: StrId,
    methods: StrId,
    factories: StrId,
    constructors: StrId,
}
