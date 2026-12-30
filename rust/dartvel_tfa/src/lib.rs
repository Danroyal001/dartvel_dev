// Ours, not a port: the C interface the TFA driver (driver/) calls.
//
// The driver is gen_kernel with one step changed: where gen_kernel --aot
// calls `globalTypeFlow.transformComponent`, it writes the component to
// bytes, hands them to `dartvel_tfa_stage`, and reads the answer back. The
// answer is the component after the whole type-flow stage (pkg/vm's
// `transformComponent`), byte for byte what upstream writes, or a refusal;
// on a refusal the driver exits and the CLI compiles with the SDK's own
// gen_kernel.
//
// This is the one file of the workspace with `unsafe`: the pointers of the
// C interface. Everything behind it is the safe port.

use std::sync::Once;

mod call_site_marks;
mod names;

use call_site_marks::CallSiteMarks;
use kernel::ast::{CnId, Component, DartType, MetadataNode, MetadataOwner, MetadataRepository};
use kernel::binary::ast_from_binary::loadComponentWithMetadataInOrder;
use kernel::binary::ast_to_binary::{TraceOnly, metadataNodesOf, writeComponentToBytes};
use kernel::fx::{HashMap, HashSet};
use vm::metadata::Repository;
use vm::modular::metadata::call_site_attributes::{CallSiteAttributesMetadata, CallSiteAttributesMetadataRepository};
use vm::modular::transformations::call_site_annotator;
use vm::transformations::{deferred_loading, obfuscation_prohibitions_annotator};
use vm::transformations::type_flow::Upstream;
use vm::transformations::type_flow::stage::{PhaseClock, transformComponent};

/// The version of this interface; the driver refuses a library with another.
pub const INTERFACE_VERSION: u32 = 2;

/// The stack the stage runs on. The port recurses over the tree as upstream
/// does; the Dart VM grows its stack, a Rust thread does not.
const STACK_BYTES: usize = 1 << 30;

/// The whole stage on a component in binary form: `Ok` with the component
/// after it, `Err` with why the port declined.
pub fn stage(input: &[u8]) -> Result<Vec<u8>, String> {
    let input = input.to_vec();
    let (answer, answered) = std::sync::mpsc::channel::<Result<Vec<u8>, String>>();
    // The worker hands the answer back as soon as it has it and frees the
    // component afterwards, while the caller goes on.
    std::thread::Builder::new()
        .name("dartvel_tfa".into())
        .stack_size(STACK_BYTES)
        .spawn(move || {
            // Upstream reads TFA's input with no repositories added.
            let mut component: Component =
                match loadComponentWithMetadataInOrder(&input, &[], &|| -> Vec<Box<dyn MetadataRepository>> { vec![] }) {
                    Ok(component) => component,
                    Err(e) => {
                        let _ = answer.send(Err(e.to_string()));
                        return;
                    }
                };
            drop(input);
            let result = transformComponent(&mut component, Upstream::Dart3_14_2)
                .and_then(|()| writeComponentToBytes(&component).map_err(|e| e.to_string()));
            let _ = answer.send(result);
            drop(component);
        })
        .map_err(|e| format!("no thread for the stage: {e}"))?;
    // A panic drops the sender without an answer.
    answered.recv().unwrap_or_else(|_| Err("the stage panicked".into()))
}

/// The stage and the passes gen_kernel runs after it (the call-site
/// annotator, obfuscation prohibitions, deferred loading), on a component in
/// binary form: `Ok` with gen_kernel's output kernel, `Err` with why the port
/// declined. The call-site marks the component carries (the annotator's
/// first run) are carried over the stage as gen_kernel keeps them.
pub fn kernel(input: &[u8], madeForTheStage: &[u8]) -> Result<Vec<u8>, String> {
    let input = input.to_vec();
    // One "::"-joined path per line.
    let madeForTheStage: std::collections::HashSet<Vec<u8>> =
        madeForTheStage.split(|&b| b == b'\n').filter(|l| !l.is_empty()).map(|l| l.to_vec()).collect();
    let (answer, answered) = std::sync::mpsc::channel::<Result<Vec<u8>, String>>();
    std::thread::Builder::new()
        .name("dartvel_tfa".into())
        .stack_size(STACK_BYTES)
        .spawn(move || {
            let mut clock = PhaseClock::new();
            let mut component: Component = match loadComponentWithMetadataInOrder(&input, &[], &|| -> Vec<Box<dyn MetadataRepository>> {
                vec![Box::new(CallSiteAttributesMetadataRepository())]
            }) {
                Ok(component) => component,
                Err(e) => {
                    let _ = answer.send(Err(e.to_string()));
                    return;
                }
            };
            clock.mark("kernel: read");
            let result = afterLoading(&mut component, &madeForTheStage).map(|mut kernel| {
                // gen_kernel's SDK hash: the one the driver wrote the input with.
                if input.len() >= 18 && kernel.len() >= 18 {
                    kernel[8..18].copy_from_slice(&input[8..18]);
                }
                kernel
            });
            let _ = answer.send(result);
            drop(component);
        })
        .map_err(|e| format!("no thread for the stage: {e}"))?;
    // A panic drops the sender without an answer.
    answered.recv().unwrap_or_else(|_| Err("the stage panicked".into()))
}

/// [kernel] on the component read.
fn afterLoading(component: &mut Component, madeForTheStage: &std::collections::HashSet<Vec<u8>>) -> Result<Vec<u8>, String> {
    let mut clock = PhaseClock::new();
    let marks = {
        // Upstream's stage reads its input with no repositories: the
        // marks are taken off before it.
        let mut first: HashMap<usize, DartType> = HashMap::default();
        let mut owners: HashSet<CnId> = HashSet::default();
        let repositories = std::mem::take(&mut component.metadata);
        for repository in repositories {
            let any: Box<dyn std::any::Any> = repository;
            if let Ok(repository) = any.downcast::<Repository<CallSiteAttributesMetadata>>() {
                for node in repository.mapping.keys() {
                    if let MetadataOwner::Node(owner) = node.owner {
                        owners.insert(owner);
                    }
                }
                if !owners.is_empty() {
                    for (address, node) in metadataNodesOf(component, TraceOnly::Owners(owners.clone())).map_err(|e| e.0)? {
                        if let Some(mark) = repository.mapping.get(&node) {
                            first.insert(address, mark.receiverType.clone());
                        }
                    }
                }
            }
        }
        CallSiteMarks::of(component, &first, &owners)
    };
    clock.mark("kernel: first call-site marks");
    transformComponent(component, Upstream::Dart3_14_2)?;
    clock.mark("kernel: stage");
    // gen_kernel's passes after the stage, on a new class hierarchy.
    let mut callSites = CallSiteAttributesMetadataRepository();
    {
        let carried = marks.found(component);
        let annotated = call_site_annotator::annotate(component);
        if !carried.is_empty() || !annotated.is_empty() {
            let addresses: HashSet<usize> = carried.iter().map(|m| m.1).chain(annotated.iter().map(|m| m.0)).collect();
            let positions: HashMap<usize, MetadataNode> = metadataNodesOf(component, TraceOnly::Addresses(addresses)).map_err(|e| e.0)?.into_iter().collect();
            let at = |address: usize| positions.get(&address).copied().ok_or_else(|| "a call-site mark on a node not in the tree".to_string());
            for (_, address, mark) in carried {
                callSites.mapping.insert(at(address)?, mark);
            }
            for (address, receiverType) in annotated {
                callSites.mapping.insert(at(address)?, CallSiteAttributesMetadata { receiverType });
            }
        }
    }
    // The annotator's repository was gen_kernel's component's first, before
    // the stage's.
    component.metadata.insert(0, Box::new(callSites));
    clock.mark("kernel: call-site annotator");
    obfuscation_prohibitions_annotator::transformComponent(component)?;
    clock.mark("kernel: obfuscation prohibitions");
    deferred_loading::transformComponent(component)?;
    clock.mark("kernel: deferred loading");
    names::renameAsGenKernel(component, madeForTheStage)?;
    clock.mark("kernel: names");
    let written = writeComponentToBytes(component).map_err(|e| e.to_string());
    clock.mark("kernel: write");
    written
}

static QUIET: Once = Once::new();

/// glibc's malloc, tuned once for a run that allocates and frees a lot and
/// ends soon after: freed memory is kept for the next allocation instead
/// of going back to the system, and vectors up to 32 MB come from the heap
/// rather than from a fresh map each time they grow. Giving pages back and
/// faulting them in again, zeroed, cost about a tenth of the stage's time
/// (and a TLB flush on every thread of the driver's process each time).
fn tuneMalloc() {
    #[cfg(all(target_os = "linux", target_env = "gnu"))]
    {
        unsafe extern "C" {
            fn mallopt(param: i32, value: i32) -> i32;
        }
        const M_TRIM_THRESHOLD: i32 = -1;
        const M_TOP_PAD: i32 = -2;
        const M_MMAP_THRESHOLD: i32 = -3;
        // SAFETY: mallopt only changes glibc's malloc parameters.
        unsafe {
            mallopt(M_TRIM_THRESHOLD, i32::MAX);
            mallopt(M_TOP_PAD, 64 << 20);
            mallopt(M_MMAP_THRESHOLD, 32 << 20);
        }
    }
}

/// The interface version (see [INTERFACE_VERSION]).
#[unsafe(no_mangle)]
pub extern "C" fn dartvel_tfa_version() -> u32 {
    INTERFACE_VERSION
}

/// Runs [stage] on the `length` bytes at `input`. Returns 0 and the
/// component in `*output`/`*output_length`, or 1 and the reason (UTF-8) in
/// the same place. What it returns is freed with [dartvel_tfa_free].
///
/// # Safety
/// `input` points at `length` readable bytes; `output` and `output_length`
/// are writable.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dartvel_tfa_stage(
    input: *const u8,
    length: usize,
    output: *mut *mut u8,
    output_length: *mut usize,
) -> i32 {
    // A declined stage is an answer, not something to print.
    QUIET.call_once(|| {
        std::panic::set_hook(Box::new(|_| {}));
        tuneMalloc();
    });
    let bytes = unsafe { std::slice::from_raw_parts(input, length) };
    let (code, answer) = match std::panic::catch_unwind(|| stage(bytes)) {
        Ok(Ok(component)) => (0, component),
        Ok(Err(reason)) => (1, reason.into_bytes()),
        Err(_) => (1, b"the stage panicked".to_vec()),
    };
    let boxed = answer.into_boxed_slice();
    unsafe {
        *output_length = boxed.len();
        *output = Box::into_raw(boxed) as *mut u8;
    }
    code
}

/// Frees what [dartvel_tfa_stage] returned.
///
/// # Safety
/// `pointer` and `length` are exactly what one call of [dartvel_tfa_stage]
/// returned, and are freed once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dartvel_tfa_free(pointer: *mut u8, length: usize) {
    if !pointer.is_null() {
        drop(unsafe { Box::from_raw(std::ptr::slice_from_raw_parts_mut(pointer, length)) });
    }
}

/// Runs [kernel] on the `length` bytes at `input`, answering as
/// [dartvel_tfa_stage] does (freed with [dartvel_tfa_free]).
///
/// # Safety
/// As [dartvel_tfa_stage].
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dartvel_tfa_kernel(
    input: *const u8,
    length: usize,
    names: *const u8,
    names_length: usize,
    output: *mut *mut u8,
    output_length: *mut usize,
) -> i32 {
    QUIET.call_once(|| {
        std::panic::set_hook(Box::new(|_| {}));
        tuneMalloc();
    });
    let bytes = unsafe { std::slice::from_raw_parts(input, length) };
    let made = unsafe { std::slice::from_raw_parts(names, names_length) };
    let (code, answer) = match std::panic::catch_unwind(|| kernel(bytes, made)) {
        Ok(Ok(component)) => (0, component),
        Ok(Err(reason)) => (1, reason.into_bytes()),
        Err(_) => (1, b"the stage panicked".to_vec()),
    };
    let boxed = answer.into_boxed_slice();
    unsafe {
        *output_length = boxed.len();
        *output = Box::into_raw(boxed) as *mut u8;
    }
    code
}
