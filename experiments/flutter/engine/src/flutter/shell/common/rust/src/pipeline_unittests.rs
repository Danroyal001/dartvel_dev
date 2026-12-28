// Port of flutter/shell/common/pipeline_unittests.cc.

use std::sync::Arc;

use super::pipeline::*;

type IntPipeline = Pipeline<i32>;
type Continuation = ProducerContinuation<i32>;

#[test]
fn consume_one_val() {
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(2));

    let mut continuation: Continuation = pipeline.produce();

    let test_val = 1;
    let result = continuation.complete(Some(Box::new(test_val)));
    assert!(result.success);
    assert!(result.is_first_item);

    let consume_result = pipeline.consume(Some(&mut |v: Option<Box<i32>>| assert_eq!(*v.unwrap(), test_val)));

    assert_eq!(consume_result, PipelineConsumeResult::Done);
}

#[test]
fn continuation_can_only_be_used_once() {
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(2));

    let mut continuation: Continuation = pipeline.produce();

    let test_val = 1;
    let mut result = continuation.complete(Some(Box::new(test_val)));
    assert!(result.success);
    assert!(result.is_first_item);

    let consume_result_1 = pipeline.consume(Some(&mut |v: Option<Box<i32>>| assert_eq!(*v.unwrap(), test_val)));

    result = continuation.complete(Some(Box::new(test_val)));
    assert!(!result.success);
    assert_eq!(consume_result_1, PipelineConsumeResult::Done);

    let consume_result_2 = pipeline.consume(Some(&mut |_v: Option<Box<i32>>| panic!("FAIL()")));

    result = continuation.complete(Some(Box::new(test_val)));
    assert!(!result.success);
    assert_eq!(consume_result_2, PipelineConsumeResult::NoneAvailable);
}

#[test]
fn pushing_more_than_depth_completes_first_submission() {
    let depth = 1;
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(depth));

    let mut continuation_1: Continuation = pipeline.produce();
    let mut continuation_2: Continuation = pipeline.produce();

    let (test_val_1, test_val_2) = (1, 2);
    let mut result = continuation_1.complete(Some(Box::new(test_val_1)));
    assert!(result.success);
    assert!(result.is_first_item);
    result = continuation_2.complete(Some(Box::new(test_val_2)));
    assert!(!result.success);

    let consume_result_1 = pipeline.consume(Some(&mut |v: Option<Box<i32>>| assert_eq!(*v.unwrap(), test_val_1)));

    assert_eq!(consume_result_1, PipelineConsumeResult::Done);
}

#[test]
fn pushing_multi_processes_in_order() {
    let depth = 2;
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(depth));

    let mut continuation_1: Continuation = pipeline.produce();
    let mut continuation_2: Continuation = pipeline.produce();

    let (test_val_1, test_val_2) = (1, 2);
    let mut result = continuation_1.complete(Some(Box::new(test_val_1)));
    assert!(result.success);
    assert!(result.is_first_item);
    result = continuation_2.complete(Some(Box::new(test_val_2)));
    assert!(result.success);
    assert!(!result.is_first_item);

    let consume_result_1 = pipeline.consume(Some(&mut |v: Option<Box<i32>>| assert_eq!(*v.unwrap(), test_val_1)));
    assert_eq!(consume_result_1, PipelineConsumeResult::MoreAvailable);

    let consume_result_2 = pipeline.consume(Some(&mut |v: Option<Box<i32>>| assert_eq!(*v.unwrap(), test_val_2)));
    assert_eq!(consume_result_2, PipelineConsumeResult::Done);
}

#[test]
fn produce_if_empty_does_not_consume_when_queue_is_not_empty() {
    let depth = 2;
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(depth));

    let mut continuation_1: Continuation = pipeline.produce();
    let mut continuation_2: Continuation = pipeline.produce_if_empty();

    let (test_val_1, test_val_2) = (1, 2);
    let mut result = continuation_1.complete(Some(Box::new(test_val_1)));
    assert!(result.success);
    assert!(result.is_first_item);
    result = continuation_2.complete(Some(Box::new(test_val_2)));
    assert!(!result.success);

    let consume_result_1 = pipeline.consume(Some(&mut |v: Option<Box<i32>>| assert_eq!(*v.unwrap(), test_val_1)));
    assert_eq!(consume_result_1, PipelineConsumeResult::Done);
}

#[test]
fn produce_if_empty_successful_if_queue_is_empty() {
    let depth = 1;
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(depth));

    let mut continuation_1: Continuation = pipeline.produce_if_empty();

    let test_val_1 = 1;
    let result = continuation_1.complete(Some(Box::new(test_val_1)));
    assert!(result.success);
    assert!(result.is_first_item);

    let consume_result_1 = pipeline.consume(Some(&mut |v: Option<Box<i32>>| assert_eq!(*v.unwrap(), test_val_1)));
    assert_eq!(consume_result_1, PipelineConsumeResult::Done);
}

// Not upstream's: what the header promises and no upstream test checks.

#[test]
fn a_dropped_continuation_commits_no_resource_and_frees_its_slot() {
    // Upstream's ProducerContinuation destructor calls the continuation with
    // nullptr: the null resource is queued and the consumer receives it.
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(1));
    drop(pipeline.produce());
    let mut received = Vec::new();
    let consume_result = pipeline.consume(Some(&mut |v: Option<Box<i32>>| received.push(v)));
    assert_eq!(consume_result, PipelineConsumeResult::Done);
    assert_eq!(received, vec![None]);
    // The slot is free again.
    let mut continuation = pipeline.produce();
    assert!(continuation.as_bool());
    assert!(continuation.complete(Some(Box::new(5))).success);
}

#[test]
fn a_full_pipeline_hands_out_an_empty_continuation() {
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(1));
    let first = pipeline.produce();
    let mut second = pipeline.produce();
    assert!(first.as_bool());
    assert!(!second.as_bool());
    let result = second.complete(Some(Box::new(1)));
    assert!(!result.success && !result.is_first_item);
    assert!(Continuation::default().complete(None) == PipelineProduceResult::default());
}

#[test]
fn consume_without_a_consumer_or_a_resource_takes_nothing() {
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(2));
    assert_eq!(pipeline.consume(Some(&mut |_v: Option<Box<i32>>| panic!("nothing to consume"))), PipelineConsumeResult::NoneAvailable);
    let mut continuation = pipeline.produce();
    assert!(continuation.complete(Some(Box::new(3))).success);
    assert_eq!(pipeline.consume(None), PipelineConsumeResult::NoneAvailable);
    // The resource is still there.
    assert_eq!(pipeline.consume(Some(&mut |v: Option<Box<i32>>| assert_eq!(*v.unwrap(), 3))), PipelineConsumeResult::Done);
}

#[test]
fn trace_ids_increase() {
    let first = get_next_pipeline_trace_id();
    let second = get_next_pipeline_trace_id();
    assert!(second > first);
}

#[test]
fn a_zero_depth_pipeline_is_valid_and_always_full() {
    // Both semaphores are created with sem_init, which accepts a count of 0.
    let pipeline: Arc<IntPipeline> = Arc::new(IntPipeline::new(0));
    assert!(pipeline.is_valid());
    assert!(!pipeline.produce().as_bool());
}
