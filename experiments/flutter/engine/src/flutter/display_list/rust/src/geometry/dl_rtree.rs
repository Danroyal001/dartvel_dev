// Port of flutter/display_list/geometry/dl_rtree.h and dl_rtree.cc.
//
// An R-Tree that divides up space into grouped regions to accelerate
// spatial queries. The rectangles (with ids) are grouped into families of
// at most `K_MAX_CHILDREN` nodes per parent, generation by generation, until
// one root node holds the bounds of everything.
use std::cell::OnceCell;
use std::collections::LinkedList;

use crate::geometry::dl_geometry_types::{DlIRect, DlRect};
use crate::geometry::dl_region::DlRegion;

const K_MAX_CHILDREN: u32 = 11;

#[derive(Clone, Copy, Debug, Default)]
struct Node {
    bounds: DlRect,
    // Upstream's union of `{index, count}` (interior nodes) and `id`
    // (leaves): `id` aliases `child.index`.
    child_index: u32,
    child_count: u32,
}

impl Node {
    fn id(&self) -> i32 {
        self.child_index as i32
    }
}

const K_EMPTY: DlRect = DlRect::make_ltrb(0.0, 0.0, 0.0, 0.0);

#[derive(Debug)]
pub struct DlRTree {
    nodes: Vec<Node>,
    leaf_count: i32,
    invalid_id: i32,
    region: OnceCell<DlRegion>,
}

impl DlRTree {
    /// Construct an R-Tree from the list of rectangles respecting the order
    /// in which they appear in the list. An optional array of integer ids
    /// can be provided to tag each rectangle with information needed by the
    /// caller, as well as an optional predicate that can filter out
    /// rectangles with ids that do not qualify for the indexing. Empty
    /// rectangles are never indexed.
    ///
    /// `rects` stands in for upstream's (`rects`, `N`) pair; `ids`, when
    /// present, must be at least as long.
    pub fn new(rects: &[DlRect], ids: Option<&[i32]>) -> Self {
        Self::with_predicate(rects, ids, |_| true, -1)
    }

    pub fn with_predicate(
        rects: &[DlRect],
        ids: Option<&[i32]>,
        predicate: impl Fn(i32) -> bool,
        invalid_id: i32,
    ) -> Self {
        let mut tree = DlRTree {
            nodes: Vec::new(),
            leaf_count: 0,
            invalid_id,
            region: OnceCell::new(),
        };
        let n = rects.len();
        if n == 0 {
            return tree;
        }

        let mut leaf_count = 0i32;
        for i in 0..n {
            if !rects[i].is_empty() && ids.is_none_or(|ids| predicate(ids[i])) {
                leaf_count += 1;
            }
        }
        tree.leaf_count = leaf_count;

        // Count up total nodes for all generations
        let mut total_node_count = leaf_count as u32;
        let mut gen_count = leaf_count as u32;
        while gen_count > 1 {
            let family_count = gen_count.div_ceil(K_MAX_CHILDREN);
            total_node_count += family_count;
            gen_count = family_count;
        }

        tree.nodes.resize(total_node_count as usize, Node::default());

        // Now place only the tagged rects into the leaf nodes
        let mut leaf_index = 0usize;
        let mut id = invalid_id;
        for i in 0..n {
            if !rects[i].is_empty() {
                let accept = match ids {
                    None => true,
                    Some(ids) => {
                        id = ids[i];
                        predicate(id)
                    }
                };
                if accept {
                    let node = &mut tree.nodes[leaf_index];
                    leaf_index += 1;
                    node.bounds = rects[i];
                    node.child_index = id as u32;
                }
            }
        }
        debug_assert!(leaf_index as i32 == leaf_count);

        // --- Implementation note ---
        // Many R-Tree algorithms attempt to consolidate nearby rectangles
        // into branches of the tree in order to maximize the benefit of
        // bounds testing against whole sub-trees. The Display List use case,
        // though, is based on showing a list of rendering operations that
        // were executed in order and so the order of the rects should be
        // preserved. Every node is filled with a sibling-by-sibling slice of
        // the previous generation, spread evenly with a Bresenham counter.
        let mut gen_start = 0u32;
        gen_count = leaf_count as u32;
        while gen_count > 1 {
            let gen_end = gen_start + gen_count;

            let family_count = gen_count.div_ceil(K_MAX_CHILDREN);
            debug_assert!(gen_end + family_count <= total_node_count);

            // D is used similarly to the Bresenham line algorithm to
            // distribute nodes amongst the families.
            let mut d: i64 = 0;
            let mut sibling_index = gen_start;
            let mut parent_index = gen_end;
            let mut parent: Option<usize> = None;
            while sibling_index < gen_end {
                d += family_count as i64;
                if d > 0 {
                    d -= gen_count as i64;
                    debug_assert!(parent_index < gen_end + family_count);
                    let p = &mut tree.nodes[parent_index as usize];
                    p.bounds = K_EMPTY;
                    p.child_index = sibling_index;
                    p.child_count = 0;
                    parent = Some(parent_index as usize);
                    parent_index += 1;
                }
                let p = parent.expect("parent");
                let sibling_bounds = tree.nodes[sibling_index as usize].bounds;
                sibling_index += 1;
                let node = &mut tree.nodes[p];
                node.bounds = node.bounds.union(&sibling_bounds);
                node.child_count += 1;
            }
            debug_assert!(d == 0);
            debug_assert!(sibling_index == gen_end);
            debug_assert!(parent_index == gen_end + family_count);
            gen_start = gen_end;
            gen_count = family_count;
        }
        debug_assert!(gen_start + gen_count == total_node_count);
        tree
    }

    /// Search the rectangles and return a vector of leaf node indices for
    /// rectangles that intersect the query. Note that the indices are
    /// internal indices of the stored data and not the index of the
    /// rectangles or ids in the constructor list. The returned indices may
    /// not themselves be in numerical order, but they will represent the
    /// rectangles and IDs in the order in which they were passed into the
    /// constructor. The actual rectangle and ID associated with each index
    /// can be retrieved using `id` and `bounds_at`.
    pub fn search(&self, query: &DlRect, results: &mut Vec<i32>) {
        if query.is_empty() {
            return;
        }
        if self.nodes.is_empty() {
            debug_assert!(self.leaf_count == 0);
            return;
        }
        let root = self.nodes.last().unwrap();
        if root.bounds.intersects_with_rect(query) {
            if self.nodes.len() == 1 {
                debug_assert!(self.leaf_count == 1);
                // The root node is the only node and it is a leaf node
                results.push(0);
            } else {
                self.search_node(root, query, results);
            }
        }
    }

    /// Return the ID for the indicated result of a query or `invalid_id` if
    /// the index is not a valid leaf node index.
    pub fn id(&self, result_index: i32) -> i32 {
        if result_index >= 0 && result_index < self.leaf_count {
            self.nodes[result_index as usize].id()
        } else {
            self.invalid_id
        }
    }

    /// Returns maximum and minimum axis values of rectangles in this R-Tree.
    /// If R-Tree is empty returns an empty DlRect.
    pub fn bounds(&self) -> &DlRect {
        match self.nodes.last() {
            Some(root) => &root.bounds,
            None => &K_EMPTY,
        }
    }

    /// Return the rectangle bounds for the indicated result of a query or an
    /// empty rect if the index is not a valid leaf node index.
    pub fn bounds_at(&self, result_index: i32) -> &DlRect {
        if result_index >= 0 && result_index < self.leaf_count {
            &self.nodes[result_index as usize].bounds
        } else {
            &K_EMPTY
        }
    }

    /// Returns the bytes used by the object and all of its node data.
    /// Upstream: `sizeof(DlRTree) + sizeof(Node) * nodes_.size()` on 64-bit
    /// (the C++ object is 120 bytes with SkRefCnt and the optional region,
    /// a node 24 bytes).
    pub fn bytes_used(&self) -> usize {
        const SIZEOF_DL_RTREE: usize = 120;
        const SIZEOF_NODE: usize = 24;
        SIZEOF_DL_RTREE + SIZEOF_NODE * self.nodes.len()
    }

    /// Returns the number of leaf nodes corresponding to non-empty
    /// rectangles that were returned from the predicate.
    pub fn leaf_count(&self) -> i32 {
        self.leaf_count
    }

    /// Return the total number of nodes used in the R-Tree, both leaf and
    /// non-leaf nodes where the latter are used to group leaf nodes in
    /// accelerated searches.
    pub fn node_count(&self) -> i32 {
        self.nodes.len() as i32
    }

    /// Finds the rects in the tree that intersect with the query rect.
    ///
    /// The returned list of rectangles will be non-overlapping. In other
    /// words, the bounds of each rect in the result list are mutually
    /// exclusive.
    ///
    /// If `deband` is true, then matching rectangles from adjacent DlRegion
    /// spanlines will be joined together. This is useful for example when
    /// generating the screen damage on Impeller.
    pub fn search_and_consolidate_rects(&self, query: &DlRect, deband: bool) -> LinkedList<DlRect> {
        // Get the indexes for the operations that intersect with the query
        // rect.
        let mut intermediary_results = Vec::new();
        self.search(query, &mut intermediary_results);

        let rects: Vec<DlIRect> = intermediary_results
            .iter()
            .map(|&index| DlIRect::round_out(self.bounds_at(index)))
            .collect();
        let region = DlRegion::from_rects(&rects);
        region
            .get_rects(deband)
            .iter()
            .map(DlRect::make)
            .collect()
    }

    /// Returns DlRegion that represents the union of all rectangles in the
    /// R-Tree.
    pub fn region(&self) -> &DlRegion {
        self.region.get_or_init(|| {
            let rects: Vec<DlIRect> = self.nodes[..self.leaf_count as usize]
                .iter()
                .map(|node| DlIRect::round_out(&node.bounds))
                .collect();
            DlRegion::from_rects(&rects)
        })
    }

    /// Returns DlRegion that represents the union of all rectangles in the
    /// R-Tree intersected with the query rect.
    pub fn region_query(&self, query: &DlRect) -> DlRegion {
        DlRegion::make_intersection(self.region(), &DlRegion::from_rect(&DlIRect::round_out(query)))
    }

    fn search_node(&self, parent: &Node, query: &DlRect, results: &mut Vec<i32>) {
        // Caller protects against empty query
        let start = parent.child_index as i32;
        let end = start + parent.child_count as i32;
        for i in start..end {
            let node = &self.nodes[i as usize];
            if node.bounds.intersects_with_rect(query) {
                if i < self.leaf_count {
                    results.push(i);
                } else {
                    self.search_node(node, query, results);
                }
            }
        }
    }
}
