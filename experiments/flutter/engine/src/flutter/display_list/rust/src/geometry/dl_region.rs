// Port of flutter/display_list/geometry/dl_region.h and dl_region.cc.
//
// Represents a region as a collection of non-overlapping rectangles.
// Implements a subset of SkRegion functionality optimized for quickly
// converting a set of overlapping rectangles to non-overlapping rectangles.
use crate::geometry::dl_geometry_types::DlIRect;

const K_BINARY_SEARCH_THRESHOLD: usize = 10;

type SpanChunkHandle = u32;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
struct Span {
    left: i32,
    right: i32,
}

impl Span {
    fn new(left: i32, right: i32) -> Self {
        Span { left, right }
    }
}

/// Spans of all lines are stored in a single buffer. Each chunk starts with
/// one `Span` whose `left` holds the chunk size, as upstream does. Capacity
/// growth follows upstream (`max(min, 2 * capacity, 512)`), so `capacity()`
/// and the reservations that `MakeUnion`/`MakeIntersection` make from it match.
#[derive(Clone, Debug, Default)]
struct SpanBuffer {
    capacity: usize,
    spans: Vec<Span>,
}

impl SpanBuffer {
    fn reserve(&mut self, capacity: usize) {
        if self.capacity < capacity {
            self.spans.reserve(capacity - self.spans.len());
            self.capacity = capacity;
        }
    }

    fn capacity(&self) -> usize {
        self.capacity
    }

    fn store_chunk(&mut self, chunk: &[Span]) -> SpanChunkHandle {
        let chunk_size = chunk.len();
        let size = self.spans.len();
        let min_capacity = size + chunk_size + 1;
        if self.capacity < min_capacity {
            let new_capacity = min_capacity.max(self.capacity * 2).max(512);
            self.reserve(new_capacity);
        }
        let res = size as SpanChunkHandle;
        self.spans.push(Span::new(chunk_size as i32, 0));
        self.spans.extend_from_slice(chunk);
        res
    }

    fn get_chunk_size(&self, handle: SpanChunkHandle) -> usize {
        debug_assert!((handle as usize) < self.spans.len());
        // Upstream reads the int32 `left` back as size_t.
        self.spans[handle as usize].left as usize
    }

    fn get_spans(&self, handle: SpanChunkHandle) -> &[Span] {
        let begin = handle as usize + 1;
        &self.spans[begin..begin + self.get_chunk_size(handle)]
    }
}

#[derive(Clone, Copy, Debug)]
struct SpanLine {
    top: i32,
    bottom: i32,
    chunk_handle: SpanChunkHandle,
}

#[derive(Clone, Debug, Default)]
pub struct DlRegion {
    lines: Vec<SpanLine>,
    bounds: DlIRect,
    span_buffer: SpanBuffer,
}

impl DlRegion {
    /// Creates an empty region.
    pub fn new() -> Self {
        Self::default()
    }

    /// Creates region by bulk adding the rectangles.
    /// Matches SkRegion::op(rect, SkRegion::kUnion_Op) behavior.
    pub fn from_rects(rects: &[DlIRect]) -> Self {
        let mut region = Self::default();
        region.set_rects(rects);
        region
    }

    /// Creates region covering area of a rectangle.
    pub fn from_rect(rect: &DlIRect) -> Self {
        let mut region = DlRegion { bounds: *rect, ..Default::default() };
        let span = [Span::new(rect.get_left(), rect.get_right())];
        let line = region.make_line(rect.get_top(), rect.get_bottom(), &span);
        region.lines.push(line);
        region
    }

    /// Creates union region of region a and b.
    /// Matches SkRegion a; a.op(b, SkRegion::kUnion_Op) behavior.
    pub fn make_union(a: &DlRegion, b: &DlRegion) -> DlRegion {
        if a.is_empty() {
            return b.clone();
        } else if b.is_empty() {
            return a.clone();
        } else if a.is_simple() && a.bounds.contains_rect(&b.bounds) {
            return a.clone();
        } else if b.is_simple() && b.bounds.contains_rect(&a.bounds) {
            return b.clone();
        }

        let mut res = DlRegion { bounds: a.bounds.union(&b.bounds), ..Default::default() };
        res.span_buffer
            .reserve(a.span_buffer.capacity() + b.span_buffer.capacity());
        res.lines.reserve(a.lines.len() + b.lines.len());

        let (mut ai, mut bi) = (0usize, 0usize);
        let (a_end, b_end) = (a.lines.len(), b.lines.len());
        debug_assert!(ai != a_end && bi != b_end);
        let a_buffer = &a.span_buffer;
        let b_buffer = &b.span_buffer;

        let mut tmp: Vec<Span> = Vec::new();
        let mut cur_top = i32::MIN;

        while ai != a_end && bi != b_end {
            let a_it = a.lines[ai];
            let b_it = b.lines[bi];
            let a_top = cur_top.max(a_it.top);
            let b_top = cur_top.max(b_it.top);
            if a_it.bottom <= b_top {
                res.append_line(a_top, a_it.bottom, a_buffer.get_spans(a_it.chunk_handle));
                ai += 1;
            } else if b_it.bottom <= a_top {
                res.append_line(b_top, b_it.bottom, b_buffer.get_spans(b_it.chunk_handle));
                bi += 1;
            } else if a_top < b_top {
                res.append_line(a_top, b_top, a_buffer.get_spans(a_it.chunk_handle));
                cur_top = b_top;
                if cur_top == a_it.bottom {
                    ai += 1;
                }
            } else if b_top < a_top {
                res.append_line(b_top, a_top, b_buffer.get_spans(b_it.chunk_handle));
                cur_top = a_top;
                if cur_top == b_it.bottom {
                    bi += 1;
                }
            } else {
                let new_bottom = a_it.bottom.min(b_it.bottom);
                debug_assert!(a_top == b_top);
                debug_assert!(new_bottom > a_top);
                let size = Self::union_line_spans(
                    &mut tmp,
                    a_buffer.get_spans(a_it.chunk_handle),
                    b_buffer.get_spans(b_it.chunk_handle),
                );
                res.append_line(a_top, new_bottom, &tmp[..size]);
                cur_top = new_bottom;
                if cur_top == a_it.bottom {
                    ai += 1;
                }
                if cur_top == b_it.bottom {
                    bi += 1;
                }
            }
        }

        debug_assert!(ai == a_end || bi == b_end);

        while ai != a_end {
            let a_it = a.lines[ai];
            let a_top = cur_top.max(a_it.top);
            res.append_line(a_top, a_it.bottom, a_buffer.get_spans(a_it.chunk_handle));
            ai += 1;
        }

        while bi != b_end {
            let b_it = b.lines[bi];
            let b_top = cur_top.max(b_it.top);
            res.append_line(b_top, b_it.bottom, b_buffer.get_spans(b_it.chunk_handle));
            bi += 1;
        }

        res
    }

    /// Creates intersection region of region a and b.
    /// Matches SkRegion a; a.op(b, SkRegion::kIntersect_Op) behavior.
    pub fn make_intersection(a: &DlRegion, b: &DlRegion) -> DlRegion {
        if !a.bounds.intersects_with_rect(&b.bounds) {
            return DlRegion::default();
        } else if a.is_simple() && b.is_simple() {
            let res = a.bounds.intersection(&b.bounds);
            debug_assert!(res.is_some());
            return match res {
                Some(r) => DlRegion::from_rect(&r),
                None => DlRegion::default(),
            };
        } else if a.is_simple() && a.bounds.contains_rect(&b.bounds) {
            return b.clone();
        } else if b.is_simple() && b.bounds.contains_rect(&a.bounds) {
            return a.clone();
        }

        let mut res = DlRegion::default();
        res.span_buffer
            .reserve(a.span_buffer.capacity().max(b.span_buffer.capacity()));
        res.lines.reserve(a.lines.len().min(b.lines.len()));

        let (mut ai, mut bi) = Self::get_intersection_iterators(&a.lines, &b.lines);
        let (a_end, b_end) = (a.lines.len(), b.lines.len());
        let a_buffer = &a.span_buffer;
        let b_buffer = &b.span_buffer;

        let mut tmp: Vec<Span> = Vec::new();
        let mut cur_top = i32::MIN;

        while ai != a_end && bi != b_end {
            let a_it = a.lines[ai];
            let b_it = b.lines[bi];
            let a_top = cur_top.max(a_it.top);
            let b_top = cur_top.max(b_it.top);
            if a_it.bottom <= b_top {
                ai += 1;
            } else if b_it.bottom <= a_top {
                bi += 1;
            } else {
                let top = a_top.max(b_top);
                let bottom = a_it.bottom.min(b_it.bottom);
                debug_assert!(top < bottom);
                let size = Self::intersect_line_spans(
                    &mut tmp,
                    a_buffer.get_spans(a_it.chunk_handle),
                    b_buffer.get_spans(b_it.chunk_handle),
                );
                if size > 0 {
                    res.append_line(top, bottom, &tmp[..size]);
                    res.bounds = res.bounds.union(&DlIRect::make_ltrb(
                        tmp[0].left,
                        top,
                        tmp[size - 1].right,
                        bottom,
                    ));
                }
                cur_top = bottom;
                if cur_top == a_it.bottom {
                    ai += 1;
                }
                if cur_top == b_it.bottom {
                    bi += 1;
                }
            }
        }
        debug_assert!(ai == a_end || bi == b_end);
        res
    }

    /// Returns list of non-overlapping rectangles that cover current region.
    /// If `deband` is false, each span line will result in separate
    /// rectangles, closely matching SkRegion::Iterator behavior.
    /// If `deband` is true, matching rectangles from adjacent span lines will
    /// be merged into single rectangle.
    pub fn get_rects(&self, deband: bool) -> Vec<DlIRect> {
        let mut rects: Vec<DlIRect> = Vec::new();
        if self.is_empty() {
            return rects;
        } else if self.is_simple() {
            rects.push(self.bounds);
            return rects;
        }

        let mut rect_count = 0usize;
        let mut previous_span_end = 0usize;
        for line in &self.lines {
            rect_count += self.span_buffer.get_chunk_size(line.chunk_handle);
        }
        rects.reserve(rect_count);

        for line in &self.lines {
            for span in self.span_buffer.get_spans(line.chunk_handle) {
                let mut top = line.top;
                if deband {
                    let mut iter = previous_span_end;
                    // If there is rectangle previously in rects on which this
                    // one is a vertical continuation, remove the previous
                    // rectangle and expand this one vertically to cover the
                    // area.
                    while iter != 0 {
                        iter -= 1;
                        let r = rects[iter];
                        if r.get_bottom() < top {
                            // Went all the way to previous span line.
                            break;
                        } else if r.get_left() == span.left && r.get_right() == span.right {
                            debug_assert!(r.get_bottom() == top);
                            top = r.get_top();
                            rects.remove(iter);
                            previous_span_end -= 1;
                            break;
                        }
                    }
                }
                rects.push(DlIRect::make_ltrb(span.left, top, span.right, line.bottom));
            }
            previous_span_end = rects.len();
        }
        rects
    }

    /// Returns maximum and minimum axis values of rectangles in this region.
    /// If region is empty returns SKIRect::MakeEmpty().
    pub fn bounds(&self) -> &DlIRect {
        &self.bounds
    }

    /// Returns whether this region intersects with a rectangle.
    pub fn intersects_rect(&self, rect: &DlIRect) -> bool {
        if self.is_empty() {
            return false;
        }

        let bounds_intersect = self.bounds.intersects_with_rect(rect);

        if self.is_simple() {
            return bounds_intersect;
        }

        if !bounds_intersect {
            return false;
        }

        let lines = &self.lines;
        let end = lines.len();
        let mut it = 0usize;
        if lines.len() > K_BINARY_SEARCH_THRESHOLD
            && lines[K_BINARY_SEARCH_THRESHOLD].bottom <= rect.get_top()
        {
            it = K_BINARY_SEARCH_THRESHOLD
                + 1
                + lines[K_BINARY_SEARCH_THRESHOLD + 1..]
                    .partition_point(|line| line.bottom <= rect.get_top());
        } else {
            while it != end && lines[it].bottom <= rect.get_top() {
                it += 1;
            }
        }
        while it != end && lines[it].top < rect.get_bottom() {
            debug_assert!(rect.get_top() < lines[it].bottom && lines[it].top < rect.get_bottom());
            for span in self.span_buffer.get_spans(lines[it].chunk_handle) {
                if span.left >= rect.get_right() {
                    break;
                }
                if span.right > rect.get_left() {
                    return true;
                }
            }
            it += 1;
        }
        false
    }

    /// Returns whether this region intersects with another region.
    pub fn intersects(&self, region: &DlRegion) -> bool {
        if self.is_empty() || region.is_empty() {
            return false;
        }

        let our_complex = self.is_complex();
        let their_complex = region.is_complex();
        let bounds_intersect = self.bounds.intersects_with_rect(&region.bounds);

        if !our_complex && !their_complex {
            return bounds_intersect;
        }

        if !bounds_intersect {
            return false;
        }

        if !our_complex {
            return region.intersects_rect(&self.bounds);
        }

        if !their_complex {
            return self.intersects_rect(&region.bounds);
        }

        let (mut ours, mut theirs) = Self::get_intersection_iterators(&self.lines, &region.lines);
        let ours_end = self.lines.len();
        let theirs_end = region.lines.len();

        while ours != ours_end && theirs != theirs_end {
            let o = self.lines[ours];
            let t = region.lines[theirs];
            if o.bottom <= t.top {
                ours += 1;
            } else if t.bottom <= o.top {
                theirs += 1;
            } else {
                debug_assert!(o.top < t.bottom && t.top < o.bottom);
                if Self::spans_intersect(
                    self.span_buffer.get_spans(o.chunk_handle),
                    region.span_buffer.get_spans(t.chunk_handle),
                ) {
                    return true;
                }
                if o.bottom < t.bottom {
                    ours += 1;
                } else {
                    theirs += 1;
                }
            }
        }
        false
    }

    /// Returns true if region is empty (contains no rectangles).
    pub fn is_empty(&self) -> bool {
        self.lines.is_empty()
    }

    /// Returns true if region is not empty and contains more than one
    /// rectangle.
    pub fn is_complex(&self) -> bool {
        self.lines.len() > 1
            || (self.lines.len() == 1
                && self.span_buffer.get_chunk_size(self.lines[0].chunk_handle) > 1)
    }

    /// Returns true if region can be represented by single rectangle or is
    /// empty.
    pub fn is_simple(&self) -> bool {
        !self.is_complex()
    }

    fn set_rects(&mut self, unsorted_rects: &[DlIRect]) {
        // setRects can only be called on empty regions.
        debug_assert!(self.lines.is_empty());

        let count = unsorted_rects.len();
        let mut rects: Vec<&DlIRect> = Vec::with_capacity(count);
        for r in unsorted_rects {
            rects.push(r);
            self.bounds = self.bounds.union(r);
        }
        // Upstream uses std::sort (not stable) with this comparator; rects
        // that tie on (top, left) are then only distinguished by right and
        // bottom, which the sweep below treats symmetrically, so a stable
        // sort gives the same lines.
        rects.sort_by(|a, b| {
            a.get_top()
                .cmp(&b.get_top())
                .then(a.get_left().cmp(&b.get_left()))
        });

        let mut active_end = 0usize;
        let mut next_rect = 0usize;
        let mut cur_y = i32::MIN;
        let mut working_spans: Vec<Span> = Vec::new();

        while next_rect < count || active_end > 0 {
            // First prune passed rects out of the active list
            let mut preserve_end = 0usize;
            for i in 0..active_end {
                let r = rects[i];
                if r.get_bottom() > cur_y {
                    rects[preserve_end] = r;
                    preserve_end += 1;
                }
            }
            active_end = preserve_end;

            // If we have no active rects any more, jump to the top of the
            // next available input rect.
            if active_end == 0 {
                if next_rect >= count {
                    // No active rects and no more rects to bring in. We
                    // are done.
                    break;
                }
                cur_y = rects[next_rect].get_top();
            }

            // Next, insert any new rects we've reached into the active list
            while next_rect < count {
                let r = rects[next_rect];
                if r.is_empty() {
                    // Upstream continues here without advancing next_rect,
                    // which never terminates on an empty input rect; kept
                    // as is (a drop-in does not change behavior).
                    continue;
                }
                if r.get_top() > cur_y {
                    break;
                }
                // We now know that we will be inserting this rect into
                // active list
                next_rect += 1;
                let mut insert_at = active_end;
                active_end += 1;
                while insert_at > 0 {
                    let ir = rects[insert_at - 1];
                    if ir.get_left() <= r.get_left() {
                        break;
                    }
                    rects[insert_at] = ir;
                    insert_at -= 1;
                }
                rects[insert_at] = r;
            }

            // We either preserved some rects in the active list or added
            // more from the remaining input rects, or we would have exited
            // the loop above. We might also have done both.
            debug_assert!(active_end != 0);

            // Compute the next Y value that will require reorganizing the
            // active list or bringing in new rects
            working_spans.clear();

            let mut start_x = rects[0].get_left();
            let mut end_x = rects[0].get_right();
            let mut end_y = rects[0].get_bottom();
            for r in rects.iter().take(active_end).skip(1) {
                if r.get_left() > end_x {
                    working_spans.push(Span::new(start_x, end_x));
                    start_x = r.get_left();
                    end_x = r.get_right();
                } else if end_x < r.get_right() {
                    end_x = r.get_right();
                }
                if end_y > r.get_bottom() {
                    end_y = r.get_bottom();
                }
            }
            working_spans.push(Span::new(start_x, end_x));

            // end_y must not pass by the top of the next input rect
            if next_rect < count && end_y > rects[next_rect].get_top() {
                end_y = rects[next_rect].get_top();
            }

            // If all of the rules above work out, we should never collapse
            // the current Y range to 0
            debug_assert!(end_y > cur_y);

            let extend = match self.lines.last() {
                Some(last) => last.bottom == cur_y && self.spans_equal(last, &working_spans),
                None => false,
            };
            if extend {
                self.lines.last_mut().unwrap().bottom = end_y;
            } else {
                let line = self.make_line(cur_y, end_y, &working_spans);
                self.lines.push(line);
            }
            cur_y = end_y;
        }
    }

    fn append_line(&mut self, top: i32, bottom: i32, spans: &[Span]) {
        let extend = match self.lines.last() {
            Some(last) => last.bottom == top && self.spans_equal(last, spans),
            None => false,
        };
        if extend {
            self.lines.last_mut().unwrap().bottom = bottom;
        } else {
            let line = self.make_line(top, bottom, spans);
            self.lines.push(line);
        }
    }

    fn make_line(&mut self, top: i32, bottom: i32, spans: &[Span]) -> SpanLine {
        let handle = self.span_buffer.store_chunk(spans);
        SpanLine { top, bottom, chunk_handle: handle }
    }

    fn spans_equal(&self, line: &SpanLine, spans: &[Span]) -> bool {
        self.span_buffer.get_spans(line.chunk_handle) == spans
    }

    // Returns number of valid spans in res. For performance reasons res is
    // never downsized.
    fn union_line_spans(res: &mut Vec<Span>, a: &[Span], b: &[Span]) -> usize {
        struct OrderedSpanAccumulator<'a> {
            len: usize,
            res: &'a mut Vec<Span>,
            last: i32,
        }
        impl OrderedSpanAccumulator<'_> {
            fn accumulate(&mut self, span: Span) {
                if span.left > self.last || self.len == 0 {
                    self.res[self.len] = span;
                    self.len += 1;
                    self.last = span.right;
                } else if span.right > self.last {
                    debug_assert!(self.len > 0);
                    self.res[self.len - 1].right = span.right;
                    self.last = span.right;
                }
            }
        }

        let min_size = a.len() + b.len();
        if res.len() < min_size {
            res.resize(min_size, Span::default());
        }

        let mut accumulator = OrderedSpanAccumulator { len: 0, res, last: i32::MIN };
        let (mut i1, mut i2) = (0usize, 0usize);

        loop {
            if a[i1].left < b[i2].left {
                accumulator.accumulate(a[i1]);
                i1 += 1;
                if i1 == a.len() {
                    break;
                }
            } else {
                // Either b is first, or they have the same left
                accumulator.accumulate(b[i2]);
                i2 += 1;
                if i2 == b.len() {
                    break;
                }
            }
        }

        debug_assert!(i1 == a.len() || i2 == b.len());

        while i1 < a.len() {
            accumulator.accumulate(a[i1]);
            i1 += 1;
        }
        while i2 < b.len() {
            accumulator.accumulate(b[i2]);
            i2 += 1;
        }
        accumulator.len
    }

    fn intersect_line_spans(res: &mut Vec<Span>, a: &[Span], b: &[Span]) -> usize {
        // Upstream computes `size_t` (a + b - 1); both chunks are non-empty
        // here, so this never underflows.
        let min_size = a.len() + b.len() - 1;
        if res.len() < min_size {
            res.resize(min_size, Span::default());
        }
        let mut new_span = 0usize;
        let (mut i1, mut i2) = (0usize, 0usize);
        while i1 != a.len() && i2 != b.len() {
            if a[i1].right <= b[i2].left {
                i1 += 1;
            } else if b[i2].right <= a[i1].left {
                i2 += 1;
            } else {
                let left = a[i1].left.max(b[i2].left);
                let right = a[i1].right.min(b[i2].right);
                debug_assert!(left < right);
                res[new_span] = Span::new(left, right);
                new_span += 1;
                if a[i1].right == right {
                    i1 += 1;
                }
                if b[i2].right == right {
                    i2 += 1;
                }
            }
        }
        new_span
    }

    fn spans_intersect(a: &[Span], b: &[Span]) -> bool {
        let (mut i1, mut i2) = (0usize, 0usize);
        while i1 != a.len() && i2 != b.len() {
            if a[i1].right <= b[i2].left {
                i1 += 1;
            } else if b[i2].right <= a[i1].left {
                i2 += 1;
            } else {
                return true;
            }
        }
        false
    }

    fn get_intersection_iterators(a_lines: &[SpanLine], b_lines: &[SpanLine]) -> (usize, usize) {
        let mut a_it = 0usize;
        let mut b_it = 0usize;
        debug_assert!(!a_lines.is_empty() && !b_lines.is_empty());

        let a_len = a_lines.len();
        let b_len = b_lines.len();

        if a_len > K_BINARY_SEARCH_THRESHOLD
            && a_lines[K_BINARY_SEARCH_THRESHOLD].bottom <= b_lines[b_it].top
        {
            let top = b_lines[b_it].top;
            a_it = K_BINARY_SEARCH_THRESHOLD
                + 1
                + a_lines[K_BINARY_SEARCH_THRESHOLD + 1..].partition_point(|line| line.bottom <= top);
        } else if b_len > K_BINARY_SEARCH_THRESHOLD
            && b_lines[K_BINARY_SEARCH_THRESHOLD].bottom <= a_lines[a_it].top
        {
            let top = a_lines[a_it].top;
            b_it = K_BINARY_SEARCH_THRESHOLD
                + 1
                + b_lines[K_BINARY_SEARCH_THRESHOLD + 1..].partition_point(|line| line.bottom <= top);
        }
        (a_it, b_it)
    }
}
