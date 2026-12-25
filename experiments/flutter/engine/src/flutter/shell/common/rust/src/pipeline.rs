// Port of flutter/shell/common/pipeline.h and pipeline.cc.
//
// The generic `Pipeline<R>`; `FramePipeline` (`Pipeline<FrameItem>`, in
// rasterizer.h) waits for `flow`'s layer tree. A `ResourcePtr`
// (`std::unique_ptr<R>`, which may be null) is an `Option<Box<R>>`, and a
// `Consumer` (a `std::function`, which may be empty) an
// `Option<&mut dyn FnMut>`. Upstream's continuation binds the pipeline's raw
// `this`, so a continuation outliving its pipeline is undefined behaviour
// there; here `produce` takes the pipeline's `Arc` and the continuation
// keeps it alive.

use std::collections::VecDeque;
use std::sync::atomic::{AtomicI32, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};

use fml::synchronization::semaphore::Semaphore;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct PipelineProduceResult {
    /// Whether the item was successfully pushed into the pipeline.
    pub success: bool,
    /// Whether it is the first item of the pipeline. Only valid when
    /// `success` is `true`.
    pub is_first_item: bool,
}

#[allow(non_camel_case_types)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PipelineConsumeResult {
    NoneAvailable,
    Done,
    MoreAvailable,
}

pub fn get_next_pipeline_trace_id() -> usize {
    static PIPELINE_LAST_TRACE_ID: AtomicUsize = AtomicUsize::new(0);
    PIPELINE_LAST_TRACE_ID.fetch_add(1, Ordering::SeqCst).wrapping_add(1)
}

type Continuation<R> = Box<dyn FnMut(Option<Box<R>>, usize) -> PipelineProduceResult + Send>;

/// Denotes a spot in the pipeline reserved for the producer to finish
/// preparing a completed pipeline resource.
pub struct ProducerContinuation<R> {
    continuation_: Option<Continuation<R>>,
    trace_id_: u64,
}

impl<R> Default for ProducerContinuation<R> {
    fn default() -> Self {
        ProducerContinuation { continuation_: None, trace_id_: 0 }
    }
}

impl<R> ProducerContinuation<R> {
    fn new(continuation: Continuation<R>, trace_id: u64) -> Self {
        let continuation = ProducerContinuation { continuation_: Some(continuation), trace_id_: trace_id };
        let flow_ids = [trace_id];
        fml::trace_event_async_begin0_with_flow_ids!("flutter", "PipelineItem", trace_id as i64, 1, flow_ids);
        fml::trace_flow_begin!("flutter", "PipelineItem", trace_id as i64);
        fml::trace_event_async_begin0!("flutter", "PipelineProduce", trace_id as i64);
        continuation
    }

    /// Completes the continuation with the specified resource.
    #[must_use]
    pub fn complete(&mut self, resource: Option<Box<R>>) -> PipelineProduceResult {
        let mut result = PipelineProduceResult::default();
        if let Some(mut continuation) = self.continuation_.take() {
            result = continuation(resource, self.trace_id_ as usize);
            fml::trace_event_async_end0!("flutter", "PipelineProduce", self.trace_id_ as i64);
            fml::trace_flow_step!("flutter", "PipelineItem", self.trace_id_ as i64);
        }
        result
    }

    /// `explicit operator bool`.
    pub fn as_bool(&self) -> bool {
        self.continuation_.is_some()
    }
}

impl<R> Drop for ProducerContinuation<R> {
    fn drop(&mut self) {
        if let Some(mut continuation) = self.continuation_.take() {
            continuation(None, self.trace_id_ as usize);
            fml::trace_event_async_end0!("flutter", "PipelineProduce", self.trace_id_ as i64);
            // The continuation is being dropped on the floor. End the flow.
            fml::trace_flow_end!("flutter", "PipelineItem", self.trace_id_ as i64);
            fml::trace_event_async_end0!("flutter", "PipelineItem", self.trace_id_ as i64);
        }
    }
}

/// A thread-safe queue of resources for a single consumer and a single
/// producer, with a maximum queue depth.
///
/// Pipelines support two key operations: produce and consume.
///
/// The consumer calls |Consume| to wait for a resource to be produced and
/// consume it when ready.
///
/// The producer calls |Produce| to generate a `ProducerContinuation` which
/// provides a means to enqueue a resource in the pipeline, if the pipeline is
/// below its maximum depth. When the resource has been prepared, the producer
/// calls `Complete` on the continuation, which enqueues the resource and
/// signals the waiting consumer.
///
/// Pipelines generate the following tracing information:
/// * PipelineItem: async flow tracking time taken from the time a producer
///   calls |Produce| to the time a consumer consumes calls |Consume|.
/// * PipelineProduce: async flow tracking time taken from the time a
///   producer calls |Produce| to the time they complete the
///   `ProducerContinuation` with a resource.
/// * Pipeline Depth: counter of inflight resource producers.
///
/// The primary use of this class is as the frame pipeline used in Flutter's
/// animator/rasterizer.
pub struct Pipeline<R> {
    empty_: Semaphore,
    available_: Semaphore,
    inflight_: AtomicI32,
    queue_: Mutex<VecDeque<(Option<Box<R>>, usize)>>,
}

impl<R: Send + 'static> Pipeline<R> {
    pub fn new(depth: u32) -> Self {
        Pipeline {
            empty_: Semaphore::new(depth),
            available_: Semaphore::new(0),
            inflight_: AtomicI32::new(0),
            queue_: Mutex::new(VecDeque::new()),
        }
    }

    pub fn is_valid(&self) -> bool {
        self.empty_.is_valid() && self.available_.is_valid()
    }

    fn trace_depth(self: &Arc<Self>) {
        fml::fml_trace_counter!(
            "flutter",
            "Pipeline Depth",
            Arc::as_ptr(self) as usize as i64,
            "frames in flight",
            self.inflight_.load(Ordering::SeqCst) as i64
        );
    }

    /// Creates a `ProducerContinuation` that a producer can use to add a
    /// resource to the queue.
    ///
    /// If the queue is already at its maximum depth, the
    /// `ProducerContinuation` is returned with success = false.
    pub fn produce(self: &Arc<Self>) -> ProducerContinuation<R> {
        if !self.empty_.try_wait() {
            return ProducerContinuation::default();
        }
        self.inflight_.fetch_add(1, Ordering::SeqCst);
        self.trace_depth();
        let pipeline = self.clone();
        ProducerContinuation::new(
            Box::new(move |resource, trace_id| pipeline.producer_commit(resource, trace_id)),
            get_next_pipeline_trace_id() as u64,
        )
    }

    /// Creates a `ProducerContinuation` that will only push the task if the
    /// queue is empty.
    ///
    /// Prefer using |Produce|. ProducerContinuation returned by this method
    /// doesn't guarantee that the frame will be rendered.
    pub fn produce_if_empty(self: &Arc<Self>) -> ProducerContinuation<R> {
        if !self.empty_.try_wait() {
            return ProducerContinuation::default();
        }
        self.inflight_.fetch_add(1, Ordering::SeqCst);
        self.trace_depth();
        let pipeline = self.clone();
        ProducerContinuation::new(
            Box::new(move |resource, trace_id| pipeline.producer_commit_if_empty(resource, trace_id)),
            get_next_pipeline_trace_id() as u64,
        )
    }

    #[must_use]
    pub fn consume(&self, consumer: Option<&mut dyn FnMut(Option<Box<R>>)>) -> PipelineConsumeResult {
        let Some(consumer) = consumer else {
            return PipelineConsumeResult::NoneAvailable;
        };

        if !self.available_.try_wait() {
            return PipelineConsumeResult::NoneAvailable;
        }

        let (resource, trace_id, items_count) = {
            let mut queue = self.queue_.lock().unwrap_or_else(|e| e.into_inner());
            let (resource, trace_id) = queue.pop_front().expect("a signalled pipeline has an item");
            (resource, trace_id, queue.len())
        };

        consumer(resource);

        self.empty_.signal();
        self.inflight_.fetch_sub(1, Ordering::SeqCst);

        fml::trace_flow_end!("flutter", "PipelineItem", trace_id as i64);
        fml::trace_event_async_end0!("flutter", "PipelineItem", trace_id as i64);

        if items_count > 0 { PipelineConsumeResult::MoreAvailable } else { PipelineConsumeResult::Done }
    }

    /// Commits a produced resource to the queue and signals the consumer
    /// that a resource is available.
    fn producer_commit(&self, resource: Option<Box<R>>, trace_id: usize) -> PipelineProduceResult {
        let is_first_item;
        {
            let mut queue = self.queue_.lock().unwrap_or_else(|e| e.into_inner());
            is_first_item = queue.is_empty();
            queue.push_back((resource, trace_id));
        }

        // Ensure the queue mutex is not held as that would be a
        // pessimization.
        self.available_.signal();
        PipelineProduceResult { success: true, is_first_item }
    }

    fn producer_commit_if_empty(&self, resource: Option<Box<R>>, trace_id: usize) -> PipelineProduceResult {
        {
            let mut queue = self.queue_.lock().unwrap_or_else(|e| e.into_inner());
            if !queue.is_empty() {
                // Bail if the queue is not empty, opens up spaces to produce
                // other frames.
                self.empty_.signal();
                return PipelineProduceResult { success: false, is_first_item: false };
            }

            queue.push_back((resource, trace_id));
        }

        // Ensure the queue mutex is not held as that would be a
        // pessimization.
        self.available_.signal();
        PipelineProduceResult { success: true, is_first_item: true }
    }
}
