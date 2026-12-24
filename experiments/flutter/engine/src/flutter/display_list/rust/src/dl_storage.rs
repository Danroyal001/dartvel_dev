// Port of flutter/display_list/dl_storage.h and dl_storage.cc.
//
// Manages a buffer allocated with the same page-rounding policy as
// upstream: capacity grows to the next power of two of the bytes in use,
// at least one page, and new bytes are zeroed.

/// Manages a buffer allocated with malloc in upstream; a `Vec<u8>` whose
/// length is the capacity here.
#[derive(Debug, Default)]
pub struct DisplayListStorage {
    buffer: Option<Vec<u8>>,
    used: usize,
    allocated: usize,
}

impl DisplayListStorage {
    pub const K_DL_PAGE_SIZE: usize = 4096;

    pub fn new() -> Self {
        Self::default()
    }

    /// Returns a pointer to the base of the storage, or null when nothing is
    /// allocated (upstream `base()`).
    pub fn base(&self) -> *const u8 {
        match &self.buffer {
            Some(buffer) => buffer.as_ptr(),
            None => std::ptr::null(),
        }
    }

    /// The bytes in use.
    pub fn as_slice(&self) -> &[u8] {
        match &self.buffer {
            Some(buffer) => &buffer[..self.used],
            None => &[],
        }
    }

    pub fn as_mut_slice(&mut self) -> &mut [u8] {
        match &mut self.buffer {
            Some(buffer) => &mut buffer[..self.used],
            None => &mut [],
        }
    }

    /// Returns the currently allocated size.
    pub fn size(&self) -> usize {
        self.used
    }

    /// Returns the maximum currently allocated space.
    pub fn capacity(&self) -> usize {
        self.allocated
    }

    /// Ensures the indicated number of bytes are available and returns them
    /// (upstream returns a pointer to their start).
    pub fn allocate(&mut self, needed: usize) -> &mut [u8] {
        if self.used + needed > self.allocated {
            const _: () = assert!(DisplayListStorage::K_DL_PAGE_SIZE.is_power_of_two());
            let new_size = Self::next_power_of_two_size(self.used + needed).max(Self::K_DL_PAGE_SIZE);
            let old_size = self.allocated;
            self.realloc(new_size);
            assert!(self.allocated == new_size);
            assert!(self.allocated >= old_size);
            assert!(self.used + needed <= self.allocated);
        }
        let start = self.used;
        self.used += needed;
        assert!(self.used <= self.allocated);
        &mut self.buffer.as_mut().unwrap()[start..start + needed]
    }

    /// Reallocates the storage to exactly the bytes in use.
    pub fn trim(&mut self) {
        self.realloc(self.used);
    }

    /// Resets the storage and allocation of the object to an empty state.
    pub fn reset(&mut self) {
        self.buffer = None;
        self.used = 0;
        self.allocated = 0;
    }

    /// Moves the storage out, leaving this one empty (upstream's move
    /// constructor and move assignment).
    pub fn take(&mut self) -> DisplayListStorage {
        std::mem::take(self)
    }

    pub fn next_power_of_two_size(x: usize) -> usize {
        if x == 0 {
            return 1;
        }
        let mut x = x - 1;
        x |= x >> 1;
        x |= x >> 2;
        x |= x >> 4;
        x |= x >> 8;
        x |= x >> 16;
        if usize::BITS > 32 {
            x |= x >> 32;
        }
        x.wrapping_add(1)
    }

    fn realloc(&mut self, count: usize) {
        // std::realloc keeps the old bytes; Vec::resize zeroes new ones,
        // which upstream's allocate() does with memset after realloc.
        let buffer = self.buffer.get_or_insert_with(Vec::new);
        buffer.resize(count, 0);
        buffer.shrink_to_fit();
        self.allocated = count;
    }
}
