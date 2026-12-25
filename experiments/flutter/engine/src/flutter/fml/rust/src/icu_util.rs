// Port of flutter/fml/icu_util.h and flutter/fml/icu_util.cc.
//
// Upstream links ICU (//flutter/third_party/icu) and calls
// `udata_setCommonData` directly. This crate has no build-time ICU
// dependency, so `udata::set_common_data` finds the function at run time:
// first in the process itself (an engine that links ICU statically, with
// unrenamed symbols or with ICU's version suffix), then in the system's
// `libicuuc.so`. Upstream's `ICUContext` lives in the .cc file; it is public
// here so its cases can be tested without the process-wide once flag.

use std::sync::Once;

use crate::fml_check_at;
use crate::mapping::{FileMapping, Mapping, Protection};
use crate::file::{open_file, FilePermission};
use crate::paths;

const FILE: &str = "flutter/fml/icu_util.cc";

pub struct ICUContext {
    valid_: bool,
    mapping_: Option<Box<dyn Mapping + Send + Sync>>,
}

impl ICUContext {
    pub fn from_path(icu_data_path: &str) -> ICUContext {
        let mut context = ICUContext { valid_: false, mapping_: None };
        context.valid_ = context.setup_mapping(icu_data_path) && context.setup_icu();
        context
    }

    pub fn from_mapping(mapping: Option<Box<dyn Mapping + Send + Sync>>) -> ICUContext {
        let mut context = ICUContext { valid_: false, mapping_: mapping };
        context.valid_ = context.setup_icu();
        context
    }

    fn setup_mapping(&mut self, icu_data_path: &str) -> bool {
        // Check if the path exists and it readable directly.
        let mut fd = open_file(icu_data_path, false, FilePermission::kRead);

        // Check the path relative to the current executable.
        if !fd.is_valid() {
            let directory = paths::get_executable_directory_path();

            if !directory.0 {
                return false;
            }

            let path_relative_to_executable = paths::join_paths(&[directory.1, icu_data_path.as_bytes().to_vec()]);

            fd = open_file(path_relative_to_executable, false, FilePermission::kRead);
        }

        if !fd.is_valid() {
            return false;
        }

        let file_mapping = FileMapping::new(&fd, &[Protection::kRead]);

        if file_mapping.get_size() != 0 {
            self.mapping_ = Some(Box::new(file_mapping));
            return true;
        }

        false
    }

    fn setup_icu(&self) -> bool {
        if self.get_size() == 0 {
            return false;
        }

        let mut err_code = udata::U_ZERO_ERROR;
        udata::set_common_data(self.get_mapping(), &mut err_code);
        err_code == udata::U_ZERO_ERROR
    }

    pub fn get_mapping(&self) -> *const u8 {
        match &self.mapping_ {
            Some(mapping) => mapping.get_mapping(),
            None => std::ptr::null(),
        }
    }

    pub fn get_size(&self) -> usize {
        match &self.mapping_ {
            Some(mapping) => mapping.get_size(),
            None => 0,
        }
    }

    pub fn is_valid(&self) -> bool {
        self.valid_
    }
}

fn initialize_icu_once(icu_data_path: &str) {
    // Upstream's `static ICUContext* context = new ...`: never freed, since
    // ICU keeps pointing into the mapping for the rest of the process.
    let context: &'static ICUContext = Box::leak(Box::new(ICUContext::from_path(icu_data_path)));
    fml_check_at!(
        FILE,
        97,
        "context->IsValid()",
        context.is_valid(),
        "Must be able to initialize the ICU context. Tried: {}",
        icu_data_path
    );
}

static G_ICU_INIT_FLAG: Once = Once::new();

/// `InitializeICU(icu_data_path = "")`.
pub fn initialize_icu(icu_data_path: &str) {
    G_ICU_INIT_FLAG.call_once(|| initialize_icu_once(icu_data_path));
}

fn initialize_icu_from_mapping_once(mapping: Box<dyn Mapping + Send + Sync>) {
    let context: &'static ICUContext = Box::leak(Box::new(ICUContext::from_mapping(Some(mapping))));
    fml_check_at!(
        FILE,
        109,
        "context->IsValid()",
        context.is_valid(),
        "Unable to initialize the ICU context from a mapping."
    );
}

pub fn initialize_icu_from_mapping(mapping: Box<dyn Mapping + Send + Sync>) {
    G_ICU_INIT_FLAG.call_once(move || initialize_icu_from_mapping_once(mapping));
}

/// What icu_util.cc uses of `unicode/udata.h`.
mod udata {
    use std::ffi::c_void;
    use std::sync::OnceLock;

    use crate::memory::ref_ptr::RefPtr;
    use crate::native_library::NativeLibrary;

    /// `UErrorCode` (an `int` enum in `unicode/utypes.h`).
    pub type UErrorCode = i32;
    pub const U_ZERO_ERROR: UErrorCode = 0;
    /// What a build reports when it can find no ICU to call.
    pub const U_MISSING_RESOURCE_ERROR: UErrorCode = 2;

    type SetCommonData = unsafe extern "C" fn(data: *const c_void, err: *mut UErrorCode);

    /// The library the function was found in, kept loaded for the process.
    struct Resolved {
        _library: RefPtr<NativeLibrary>,
        function: Option<SetCommonData>,
    }

    fn find_in(library: &RefPtr<NativeLibrary>) -> Option<SetCommonData> {
        let library = library.get()?;
        // ICU renames its symbols with its major version unless built with
        // U_DISABLE_RENAMING; try the plain name, then each suffix.
        let names = std::iter::once("udata_setCommonData".to_string())
            .chain((44..=120).map(|version| format!("udata_setCommonData_{version}")));
        for name in names {
            // SAFETY: `udata_setCommonData` has this signature in every ICU
            // release (`void (const void*, UErrorCode*)`), under either name.
            if let Some(function) = unsafe { library.resolve_function::<SetCommonData>(&name) } {
                return Some(function);
            }
        }
        None
    }

    fn resolve() -> &'static Resolved {
        static RESOLVED: OnceLock<Resolved> = OnceLock::new();
        RESOLVED.get_or_init(|| {
            let process = NativeLibrary::create_for_current_process();
            if let Some(function) = find_in(&process) {
                return Resolved { _library: process, function: Some(function) };
            }
            for path in ["libicuuc.so", "libicuuc.so.78", "libicuuc.so.76", "libicuuc.so.74", "libicuuc.so.72", "libicuuc.so.70"] {
                let library = NativeLibrary::create(path);
                if let Some(function) = find_in(&library) {
                    return Resolved { _library: library, function: Some(function) };
                }
            }
            Resolved { _library: RefPtr::null(), function: None }
        })
    }

    pub fn set_common_data(data: *const u8, err_code: &mut UErrorCode) {
        match resolve().function {
            // SAFETY: the function is ICU's (see `find_in`); `data` is the
            // start of a mapping the caller keeps alive for the process, as
            // ICU requires, and `err_code` is a valid `UErrorCode`.
            Some(function) => unsafe { function(data as *const c_void, err_code) },
            None => *err_code = U_MISSING_RESOURCE_ERROR,
        }
    }
}
