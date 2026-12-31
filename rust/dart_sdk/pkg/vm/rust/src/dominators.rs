// Port of lib/dominators.dart.
//
// Lengauer and Tarjan's dominator tree, over vertices numbered 0..n with
// their successor lists. `dominator[v]` is `None` for the root and for
// vertices not reachable from it.

/// `computeDominators(root)`: each vertex's immediate dominator.
pub fn computeDominators(successors: &[Vec<usize>], root: usize) -> Vec<Option<usize>> {
    let n = successors.len();
    let mut semi = vec![0usize; n];
    let mut label: Vec<usize> = (0..n).collect();
    let mut ancestor: Vec<Option<usize>> = vec![None; n];
    let mut parent: Vec<Option<usize>> = vec![None; n];
    let mut predecessors: Vec<Vec<usize>> = vec![Vec::new(); n];
    let mut bucket: Vec<Option<Vec<usize>>> = vec![None; n];
    let mut dominator: Vec<Option<usize>> = vec![None; n];
    // `vertex`, 1-based as upstream's (slot 0 unused).
    let mut vertex: Vec<usize> = vec![usize::MAX];

    // `dfs`, without recursion: upstream adds `v` to `w`'s predecessors
    // after returning from `w` (or at once when `w` was already seen), in
    // successor order.
    {
        let mut stack: Vec<(usize, usize)> = Vec::new();
        let start = |v: usize, semi: &mut Vec<usize>, label: &mut Vec<usize>, ancestor: &mut Vec<Option<usize>>, vertex: &mut Vec<usize>| {
            vertex.push(v);
            semi[v] = vertex.len() - 1;
            label[v] = v;
            ancestor[v] = None;
        };
        start(root, &mut semi, &mut label, &mut ancestor, &mut vertex);
        stack.push((root, 0));
        while let Some(&mut (v, ref mut next)) = stack.last_mut() {
            if *next < successors[v].len() {
                let w = successors[v][*next];
                *next += 1;
                if semi[w] == 0 {
                    parent[w] = Some(v);
                    start(w, &mut semi, &mut label, &mut ancestor, &mut vertex);
                    stack.push((w, 0));
                } else {
                    predecessors[w].push(v);
                }
            } else {
                stack.pop();
                if let Some(&(u, _)) = stack.last() {
                    predecessors[v].push(u);
                }
            }
        }
    }

    fn compress(v: usize, ancestor: &mut [Option<usize>], label: &mut [usize], semi: &[usize]) {
        // `forestCompress`, without recursion: upstream recurses into the
        // ancestor while the ancestor has one of its own, then updates each
        // vertex on the way back, deepest first.
        let mut chain = Vec::new();
        let mut x = v;
        while let Some(a) = ancestor[x] {
            if ancestor[a].is_none() {
                break;
            }
            chain.push(x);
            x = a;
        }
        for &x in chain.iter().rev() {
            let a = ancestor[x].unwrap();
            if semi[label[a]] < semi[label[x]] {
                label[x] = label[a];
            }
            ancestor[x] = ancestor[a];
        }
    }

    fn eval(v: usize, ancestor: &mut [Option<usize>], label: &mut [usize], semi: &[usize]) -> usize {
        if ancestor[v].is_none() {
            v
        } else {
            compress(v, ancestor, label, semi);
            label[v]
        }
    }

    for i in (2..vertex.len()).rev() {
        let w = vertex[i];
        for k in 0..predecessors[w].len() {
            let v = predecessors[w][k];
            if semi[v] == 0 {
                continue; // Unreachable
            }
            let u = eval(v, &mut ancestor, &mut label, &semi);
            if semi[u] < semi[w] {
                semi[w] = semi[u];
            }
        }
        let z = vertex[semi[w]];
        bucket[z].get_or_insert_with(Vec::new).push(w);
        ancestor[w] = parent[w];
        let z = parent[w].unwrap();
        if let Some(b) = bucket[z].take() {
            for v in b {
                let u = eval(v, &mut ancestor, &mut label, &semi);
                dominator[v] = if semi[u] < semi[v] { Some(u) } else { parent[w] };
            }
        }
    }
    for i in 2..vertex.len() {
        let w = vertex[i];
        if dominator[w] != Some(vertex[semi[w]]) {
            dominator[w] = dominator[dominator[w].unwrap()];
        }
    }
    dominator
}

/// `isDominatedBy`: whether [other] is [v] or one of its dominators.
pub fn isDominatedBy(dominator: &[Option<usize>], v: usize, other: usize) -> bool {
    let mut d = Some(v);
    while let Some(x) = d {
        if x == other {
            return true;
        }
        d = dominator[x];
    }
    false
}
