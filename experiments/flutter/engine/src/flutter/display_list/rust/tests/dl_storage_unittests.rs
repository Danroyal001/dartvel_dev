// Port of flutter/display_list/dl_storage_unittests.cc; every TEST, in order.
#![forbid(unsafe_code)]
use display_list::dl_storage::DisplayListStorage;

#[test]
fn default_constructed() {
    let storage = DisplayListStorage::new();
    assert!(storage.base().is_null());
    assert_eq!(storage.size(), 0);
    assert_eq!(storage.capacity(), 0);
}

#[test]
fn allocation() {
    let mut storage = DisplayListStorage::new();
    assert!(!storage.allocate(10).as_ptr().is_null());
    assert!(!storage.base().is_null());
    assert_eq!(storage.size(), 10);
    assert_eq!(storage.capacity(), DisplayListStorage::K_DL_PAGE_SIZE);
}

#[test]
fn post_move() {
    let mut original = DisplayListStorage::new();
    assert!(!original.allocate(10).as_ptr().is_null());

    let moved = original.take();

    assert!(original.base().is_null());
    assert_eq!(original.size(), 0);
    assert_eq!(original.capacity(), 0);

    assert!(!moved.base().is_null());
    assert_eq!(moved.size(), 10);
    assert_eq!(moved.capacity(), DisplayListStorage::K_DL_PAGE_SIZE);
}

#[test]
fn next_power_of_two_size() {
    for (input, expected) in [
        (0, 1),
        (1, 1),
        (2, 2),
        (3, 4),
        (4, 4),
        (5, 8),
        (7, 8),
        (15, 16),
        (31, 32),
        (63, 64),
        (127, 128),
        (255, 256),
        (511, 512),
        (1023, 1024),
        (2047, 2048),
        (4095, 4096),
        (8191, 8192),
        (16383, 16384),
        (32767, 32768),
        (65535, 65536),
        (131071, 131072),
    ] {
        assert_eq!(DisplayListStorage::next_power_of_two_size(input), expected);
    }
}
