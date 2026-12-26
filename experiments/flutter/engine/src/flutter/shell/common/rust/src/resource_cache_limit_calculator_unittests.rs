// Port of flutter/shell/common/resource_cache_limit_calculator_unittests.cc.

use std::sync::Arc;

use fml::memory::weak_ptr::{WeakPtr, WeakPtrFactory};

use super::resource_cache_limit_calculator::*;

struct TestResourceCacheLimitItem {
    resource_cache_limit_: usize,
}

impl ResourceCacheLimitItem for TestResourceCacheLimitItem {
    fn get_resource_cache_limit(&self) -> usize {
        self.resource_cache_limit_
    }
}

/// The item with its `WeakPtrFactory` member, as upstream's test class holds
/// one; dropping it invalidates the weak pointers it handed out.
struct OwnedItem {
    _item: Arc<TestResourceCacheLimitItem>,
    weak_factory_: WeakPtrFactory<TestResourceCacheLimitItem>,
}

impl OwnedItem {
    fn new(resource_cache_limit: usize) -> Box<OwnedItem> {
        let item = Arc::new(TestResourceCacheLimitItem { resource_cache_limit_: resource_cache_limit });
        let weak_factory_ = WeakPtrFactory::new(&item);
        Box::new(OwnedItem { _item: item, weak_factory_ })
    }

    fn get_weak_ptr(&self) -> WeakPtr<dyn ResourceCacheLimitItem> {
        self.weak_factory_.get_weak_ptr().upcast(|w| w as std::sync::Weak<dyn ResourceCacheLimitItem>)
    }
}

#[test]
fn get_resource_cache_max_bytes() {
    let mut calculator = ResourceCacheLimitCalculator::new(800);
    let item1 = OwnedItem::new(100);
    calculator.add_resource_cache_limit_item(&item1.get_weak_ptr());
    assert_eq!(calculator.get_resource_cache_max_bytes(), 100);
    let item2 = OwnedItem::new(200);
    calculator.add_resource_cache_limit_item(&item2.get_weak_ptr());
    assert_eq!(calculator.get_resource_cache_max_bytes(), 300);
    let item3 = OwnedItem::new(300);
    calculator.add_resource_cache_limit_item(&item3.get_weak_ptr());
    assert_eq!(calculator.get_resource_cache_max_bytes(), 600);
    let item4 = OwnedItem::new(400);
    calculator.add_resource_cache_limit_item(&item4.get_weak_ptr());
    assert_eq!(calculator.get_resource_cache_max_bytes(), 800);
    drop(item3);
    assert_eq!(calculator.get_resource_cache_max_bytes(), 700);
    drop(item2);
    assert_eq!(calculator.get_resource_cache_max_bytes(), 500);
    drop((item1, item4));
}
