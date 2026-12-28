// Not an upstream file: upstream has no task_runner unittest. These check
// that a `TaskRunner` subclass (`TaskRunner::with_overrides`) behaves as a
// C++ subclass of `fml::TaskRunner` does: every virtual call reaches the
// override, including the calls `RunNowOrPostTask` and
// `RunNowAndFlushMessages` make through the base pointer, and a method the
// subclass does not override is the base class's.

use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};

use super::closure::closure;
use super::memory::ref_ptr::{RefPtr, adopt_ref};
use super::message_loop::MessageLoop;
use super::message_loop_impl::MessageLoopImpl;
use super::task_queue_id::TaskQueueId;
use super::task_runner::*;
use super::time::time_delta::TimeDelta;
use super::time::time_point::TimePoint;

/// Records each call, as the shell's EmbedderTaskRunner forwards each to the
/// embedder; it owns no loop (its base gets a null one).
struct Recording {
    calls: Arc<Mutex<Vec<String>>>,
    on_current_thread: bool,
}

impl TaskRunnerOverrides for Recording {
    fn post_task(&self, _base: &TaskRunner, task: closure) {
        self.calls.lock().unwrap().push("post_task".into());
        task.call();
    }

    fn post_task_for_time(&self, _base: &TaskRunner, _task: closure, target_time: TimePoint) {
        self.calls.lock().unwrap().push(format!("post_task_for_time {}", target_time.to_epoch_delta().to_nanoseconds()));
    }

    fn post_delayed_task(&self, _base: &TaskRunner, _task: closure, delay: TimeDelta) {
        self.calls.lock().unwrap().push(format!("post_delayed_task {}", delay.to_nanoseconds()));
    }

    fn runs_tasks_on_current_thread(&self, _base: &TaskRunner) -> bool {
        self.calls.lock().unwrap().push("runs_tasks_on_current_thread".into());
        self.on_current_thread
    }

    fn get_task_queue_id(&self, _base: &TaskRunner) -> TaskQueueId {
        TaskQueueId::new(424242)
    }
}

fn recording(on_current_thread: bool) -> (RefPtr<TaskRunner>, Arc<Mutex<Vec<String>>>) {
    let calls = Arc::new(Mutex::new(Vec::new()));
    let runner = adopt_ref(TaskRunner::with_overrides(
        RefPtr::<dyn MessageLoopImpl>::null(),
        Box::new(Recording { calls: calls.clone(), on_current_thread }),
    ));
    (runner, calls)
}

#[test]
fn every_virtual_method_reaches_the_override() {
    let (runner, calls) = recording(false);
    let ran = Arc::new(AtomicUsize::new(0));
    let counter = ran.clone();
    runner.post_task(closure::new(move || {
        counter.fetch_add(1, Ordering::SeqCst);
    }));
    runner.post_task_for_time(closure::new(|| {}), TimePoint::from_epoch_delta(TimeDelta::from_nanoseconds(7)));
    runner.post_delayed_task(closure::new(|| {}), TimeDelta::from_milliseconds(3));
    assert!(!runner.runs_tasks_on_current_thread());
    assert_eq!(runner.get_task_queue_id(), TaskQueueId::new(424242));
    assert_eq!(ran.load(Ordering::SeqCst), 1);
    assert_eq!(
        *calls.lock().unwrap(),
        vec![
            "post_task".to_string(),
            "post_task_for_time 7".to_string(),
            "post_delayed_task 3000000".to_string(),
            "runs_tasks_on_current_thread".to_string(),
        ]
    );
}

#[test]
fn run_now_or_post_task_asks_the_override() {
    // Not on the runner's thread: the task is posted through the override.
    let (runner, calls) = recording(false);
    TaskRunner::run_now_or_post_task(&runner, closure::new(|| {}));
    assert_eq!(*calls.lock().unwrap(), vec!["runs_tasks_on_current_thread".to_string(), "post_task".to_string()]);

    // On it: run now, nothing posted.
    let (runner, calls) = recording(true);
    let ran = Arc::new(AtomicUsize::new(0));
    let counter = ran.clone();
    TaskRunner::run_now_or_post_task(
        &runner,
        closure::new(move || {
            counter.fetch_add(1, Ordering::SeqCst);
        }),
    );
    assert_eq!(ran.load(Ordering::SeqCst), 1);
    assert_eq!(*calls.lock().unwrap(), vec!["runs_tasks_on_current_thread".to_string()]);
}

#[test]
fn run_now_and_flush_messages_posts_the_flush_through_the_override() {
    let (runner, calls) = recording(true);
    TaskRunner::run_now_and_flush_messages(&runner, closure::new(|| {}));
    assert_eq!(*calls.lock().unwrap(), vec!["runs_tasks_on_current_thread".to_string(), "post_task".to_string()]);
}

/// Overrides only `post_task`, counting, then calls the base class's.
struct CountingPosts {
    posts: Arc<AtomicUsize>,
}

impl TaskRunnerOverrides for CountingPosts {
    fn post_task(&self, base: &TaskRunner, task: closure) {
        self.posts.fetch_add(1, Ordering::SeqCst);
        base.base_post_task(task);
    }
}

#[test]
fn methods_not_overridden_are_the_base_classs() {
    std::thread::spawn(|| {
        MessageLoop::ensure_initialized_for_current_thread();
        let message_loop = MessageLoop::get_current();
        let loop_impl = message_loop.get_loop_impl();
        let posts = Arc::new(AtomicUsize::new(0));
        let runner =
            adopt_ref(TaskRunner::with_overrides(loop_impl.clone(), Box::new(CountingPosts { posts: posts.clone() })));
        // The base class's answers, from the loop.
        assert!(runner.runs_tasks_on_current_thread());
        assert_eq!(runner.get_task_queue_id(), loop_impl.get_task_queue_id());
        // The override, which calls the base: the task reaches the loop.
        let ran = Arc::new(AtomicUsize::new(0));
        let counter = ran.clone();
        runner.post_task(closure::new(move || {
            counter.fetch_add(1, Ordering::SeqCst);
        }));
        message_loop.run_expired_tasks_now();
        assert_eq!(posts.load(Ordering::SeqCst), 1);
        assert_eq!(ran.load(Ordering::SeqCst), 1);
    })
    .join()
    .unwrap();
}
