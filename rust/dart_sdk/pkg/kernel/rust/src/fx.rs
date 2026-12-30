// Ours, not a port: the hash maps and sets the ports use. Upstream's are
// Dart's `LinkedHashMap`s, whose order the ports never take from a hash map
// (they keep an order themselves where upstream's matters), so the hasher is
// free to be fast: FxHash's multiply-rotate (binary/ast_from_binary.rs)
// instead of std's SipHash, which guards against collision attacks the
// compiler's own input does not mount.
pub use crate::binary::ast_from_binary::{FxBuildHasher, FxHasher};

pub type HashMap<K, V> = std::collections::HashMap<K, V, FxBuildHasher>;
pub type HashSet<K> = std::collections::HashSet<K, FxBuildHasher>;
