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

use kernel::ast::{Component, MetadataRepository};
use kernel::binary::ast_from_binary::loadComponentWithMetadataInOrder;
use kernel::binary::ast_to_binary::writeComponentToBytes;
use vm::transformations::type_flow::Upstream;
use vm::transformations::type_flow::stage::transformComponent;

/// The version of this interface; the driver refuses a library with another.
pub const INTERFACE_VERSION: u32 = 1;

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

static QUIET: Once = Once::new();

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
    QUIET.call_once(|| std::panic::set_hook(Box::new(|_| {})));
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
