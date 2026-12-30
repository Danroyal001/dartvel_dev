// Temporary debugging aid (not committed).
use kernel::binary::ast_from_binary::loadComponentFromBytes;
fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let mut b = std::fs::read(&a[0]).unwrap();
    if a.len() > 2 { let o: usize = a[1].parse().unwrap(); let m: u8 = a[2].parse().unwrap(); b[o] ^= m; }
    let c = loadComponentFromBytes(&b).unwrap();
    let s = |i| String::from_utf8_lossy(c.strings.get(i)).to_string();
    for l in &c.libraries {
        for k in &l.classes { println!("class {} node {} region {}", s(k.name), k.nodeId, k.lazyRegion);
            for p in &k.procedures { println!("  proc {} node {} seq {} ref {}", s(p.name.text), p.nodeId, p.readSeq, p.reference); }
            for f in &k.fields { println!("  field {} node {} seq {}", s(f.name.text), f.nodeId, f.readSeq); } }
        for e in &l.extensionTypeDeclarations { println!("etd {}", s(e.name));
            for p in &e.procedures { println!("  proc {} node {} seq {} ref {}", s(p.name.text), p.nodeId, p.readSeq, p.reference); } }
    }
    for id in 0..c.names.len() as u32 { let mut v = vec![]; let mut x = Some(id); while let Some(n) = x { if c.names.isRoot(n) { break; } v.push(s(c.names.name(n))); x = c.names.parent(n); } v.reverse(); println!("cn {id}: {} node {:?}", v.join("::"), c.bindings.nodes.get(id as usize).copied().flatten().map(|b| (b.id, b.members, b.region))); }
    for (i, r) in c.bindings.classes.iter().enumerate() { println!("region {i} loaded {} by {} err {:?}", r.loaded, r.loadedBy, r.error); }
}
#[allow(dead_code)]
fn unused() {}
