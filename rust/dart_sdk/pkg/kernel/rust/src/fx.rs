// Ours, not a port: the hash maps and sets the ports use. Upstream's are
// Dart's `LinkedHashMap`s, whose order the ports never take from a hash map
// (they keep an order themselves where upstream's matters), so the hasher is
// free to be fast: FxHash's multiply-rotate (binary/ast_from_binary.rs)
// instead of std's SipHash, which guards against collision attacks the
// compiler's own input does not mount.
pub use crate::binary::ast_from_binary::{FxBuildHasher, FxHasher};

pub type HashMap<K, V> = std::collections::HashMap<K, V, FxBuildHasher>;
pub type HashSet<K> = std::collections::HashSet<K, FxBuildHasher>;

/// A map from small dense ids (canonical names, type parameters) to values:
/// a vector indexed by the id, so a lookup is one bounds check.
#[derive(Clone, Debug)]
pub struct DenseMap<V> {
    slots: Vec<Option<V>>,
}

impl<V> Default for DenseMap<V> {
    fn default() -> Self {
        DenseMap { slots: Vec::new() }
    }
}

impl<V> DenseMap<V> {
    /// Puts [value] at [key], replacing what was there (as `HashMap::insert`).
    pub fn insert(&mut self, key: u32, value: V) -> Option<V> {
        let i = key as usize;
        if i >= self.slots.len() {
            self.slots.resize_with(i + 1, || None);
        }
        self.slots[i].replace(value)
    }

    pub fn get(&self, key: &u32) -> Option<&V> {
        self.slots.get(*key as usize).and_then(|slot| slot.as_ref())
    }

    pub fn contains_key(&self, key: &u32) -> bool {
        self.get(key).is_some()
    }
}

impl<V> DenseMap<V> {
    /// The entries, by increasing id.
    pub fn iter(&self) -> impl Iterator<Item = (u32, &V)> {
        self.slots.iter().enumerate().filter_map(|(i, slot)| slot.as_ref().map(|v| (i as u32, v)))
    }
}
