// Port of flutter/shell/common/resource_cache_limit_calculator.h and .cc.

use fml::memory::weak_ptr::WeakPtr;

pub trait ResourceCacheLimitItem {
    /// The expected GPU resource cache limit in bytes. This will be called
    /// on the platform thread.
    fn get_resource_cache_limit(&self) -> usize;
}

pub struct ResourceCacheLimitCalculator {
    items_: Vec<WeakPtr<dyn ResourceCacheLimitItem>>,
    max_bytes_threshold_: usize,
}

impl ResourceCacheLimitCalculator {
    pub fn new(max_bytes_threshold: usize) -> Self {
        ResourceCacheLimitCalculator { items_: Vec::new(), max_bytes_threshold_: max_bytes_threshold }
    }

    /// This will be called on the platform thread.
    pub fn add_resource_cache_limit_item(&mut self, item: &WeakPtr<dyn ResourceCacheLimitItem>) {
        self.items_.push(item.clone());
    }

    /// The maximum GPU resource cache limit in bytes calculated by
    /// `ResourceCacheLimitItem`s. This will be called on the platform
    /// thread.
    pub fn get_resource_cache_max_bytes(&mut self) -> usize {
        let mut max_bytes: usize = 0;
        let max_bytes_threshold = if self.max_bytes_threshold_ > 0 { self.max_bytes_threshold_ } else { usize::MAX };
        let mut live_items = Vec::new();
        for item in &self.items_ {
            if let Some(live) = item.get() {
                live_items.push(item.clone());
                // size_t arithmetic wraps, as upstream's does.
                max_bytes = max_bytes.wrapping_add(live.get_resource_cache_limit());
            }
        }
        self.items_ = live_items;
        std::cmp::min(max_bytes, max_bytes_threshold)
    }
}
