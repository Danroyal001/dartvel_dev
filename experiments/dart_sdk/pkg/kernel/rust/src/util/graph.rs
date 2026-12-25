// Port of lib/util/graph.dart: `Graph` and `computeStrongComponents`
// (Tarjan's algorithm as upstream writes it, components in the order it
// finds them).

/// `Graph<T>`, with vertices numbered 0..n.
pub trait Graph {
    /// `vertices`.
    fn vertices(&self) -> Vec<usize>;
    /// `neighborsOf`.
    fn neighborsOf(&self, vertex: usize) -> Vec<usize>;
}

/// `computeStrongComponents`.
pub fn computeStrongComponents(graph: &dyn Graph) -> Vec<Vec<usize>> {
    struct State {
        result: Vec<Vec<usize>>,
        count: usize,
        preorderNumbers: std::collections::HashMap<usize, usize>,
        unassigned: Vec<usize>,
        candidates: Vec<usize>,
        assigned: std::collections::HashSet<usize>,
    }
    fn recursivelySearch(graph: &dyn Graph, state: &mut State, vertex: usize) {
        state.preorderNumbers.insert(vertex, state.count);
        state.count += 1;
        state.unassigned.push(vertex);
        state.candidates.push(vertex);
        for neighbor in graph.neighborsOf(vertex) {
            match state.preorderNumbers.get(&neighbor).copied() {
                None => recursivelySearch(graph, state, neighbor),
                Some(neighborPreorderNumber) => {
                    if !state.assigned.contains(&neighbor) {
                        while state.preorderNumbers[state.candidates.last().unwrap()] > neighborPreorderNumber {
                            state.candidates.pop();
                        }
                    }
                }
            }
        }
        if *state.candidates.last().unwrap() == vertex {
            let mut component = Vec::new();
            loop {
                let top = state.unassigned.pop().unwrap();
                component.push(top);
                state.assigned.insert(top);
                if top == vertex {
                    break;
                }
            }
            state.result.push(component);
            state.candidates.pop();
        }
    }
    let mut state = State {
        result: Vec::new(),
        count: 0,
        preorderNumbers: Default::default(),
        unassigned: Vec::new(),
        candidates: Vec::new(),
        assigned: Default::default(),
    };
    for vertex in graph.vertices() {
        if !state.preorderNumbers.contains_key(&vertex) {
            recursivelySearch(graph, &mut state, vertex);
        }
    }
    state.result
}
