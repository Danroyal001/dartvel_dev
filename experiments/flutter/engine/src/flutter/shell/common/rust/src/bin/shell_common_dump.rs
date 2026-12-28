// Not an upstream file: the Rust side of the shell/common oracle; the same
// commands and output as oracle/shell_common_dump.cc, over the port.

use std::collections::BTreeMap;
use std::io::{self, Read, Write};
use std::sync::Arc;

use fml::memory::weak_ptr::{WeakPtr, WeakPtrFactory};
use fml::thread::ThreadConfig;
use shell_common::base64::{Base64, Error};
use shell_common::pipeline::{Pipeline, PipelineConsumeResult, ProducerContinuation};
use shell_common::resource_cache_limit_calculator::{ResourceCacheLimitCalculator, ResourceCacheLimitItem};
use shell_common::thread_host::{ThreadHostConfig, Type};

fn unhex(hex: &str) -> Vec<u8> {
    if hex == "-" {
        return Vec::new();
    }
    (0..hex.len() / 2).map(|i| u8::from_str_radix(&hex[2 * i..2 * i + 2], 16).unwrap()).collect()
}

fn hex(data: &[u8]) -> String {
    if data.is_empty() {
        return "-".into();
    }
    data.iter().map(|b| format!("{b:02x}")).collect()
}

fn error_name(error: Error) -> &'static str {
    match error {
        Error::kNone => "none",
        Error::kBadPadding => "badpadding",
        Error::kBadChar => "badchar",
    }
}

fn consume_code(result: PipelineConsumeResult) -> i32 {
    match result {
        PipelineConsumeResult::NoneAvailable => 0,
        PipelineConsumeResult::Done => 1,
        PipelineConsumeResult::MoreAvailable => 2,
    }
}

fn thread_type(code: i32) -> Type {
    match code {
        1 => Type::kPlatform,
        2 => Type::kUi,
        4 => Type::kRaster,
        8 => Type::kIo,
        16 => Type::kProfiler,
        _ => panic!("unknown thread type {code}"),
    }
}

struct Item {
    limit_: usize,
}

impl ResourceCacheLimitItem for Item {
    fn get_resource_cache_limit(&self) -> usize {
        self.limit_
    }
}

struct OwnedItem {
    _item: Arc<Item>,
    weak_factory_: WeakPtrFactory<Item>,
}

impl OwnedItem {
    fn get_weak_ptr(&self) -> WeakPtr<dyn ResourceCacheLimitItem> {
        self.weak_factory_.get_weak_ptr().upcast(|w| w as std::sync::Weak<dyn ResourceCacheLimitItem>)
    }
}

fn main() {
    let mut text = String::new();
    io::stdin().read_to_string(&mut text).unwrap();
    let mut words = text.split_whitespace();
    let out = io::stdout();
    let mut out = io::BufWriter::new(out.lock());

    let mut pipeline: Option<Arc<Pipeline<i32>>> = None;
    let mut slots: [ProducerContinuation<i32>; 4] = Default::default();
    let mut calculator: Option<ResourceCacheLimitCalculator> = None;
    let mut items: BTreeMap<i32, OwnedItem> = BTreeMap::new();

    macro_rules! next {
        () => {
            words.next().expect("missing argument")
        };
    }
    macro_rules! num {
        ($t:ty) => {
            next!().parse::<$t>().expect("not a number")
        };
    }

    while let Some(op) = words.next() {
        match op {
            "enc" => {
                let input = unhex(next!());
                let mut buffer = vec![0u8; Base64::encoded_size(input.len()) + 1];
                let length = Base64::encode(&input, &mut buffer);
                out.write_all(format!("enc {} {} ", length, Base64::encoded_size(input.len())).as_bytes()).unwrap();
                out.write_all(&buffer[..length]).unwrap();
                out.write_all(b"\n").unwrap();
            }
            "dec" => {
                let input = unhex(next!());
                let mut measured = 12345;
                let measure_error = Base64::decode(&input, None, &mut measured);
                let mut buffer = vec![0u8; input.len() + 8];
                let mut length = 12345;
                let error = Base64::decode(&input, Some(&mut buffer), &mut length);
                write!(out, "dec {} {} {} ", error_name(measure_error), measured, error_name(error)).unwrap();
                if error == Error::kNone {
                    write!(out, "{} {}", length, hex(&buffer[..length])).unwrap();
                } else {
                    write!(out, "{length}").unwrap();
                }
                writeln!(out).unwrap();
            }
            "pnew" => {
                let depth = num!(u32);
                slots = Default::default();
                let new_pipeline = Arc::new(Pipeline::new(depth));
                writeln!(out, "pnew valid={}", new_pipeline.is_valid() as i32).unwrap();
                pipeline = Some(new_pipeline);
            }
            "prod" | "prodie" => {
                let slot = num!(usize);
                let p = pipeline.as_ref().unwrap();
                slots[slot] = if op == "prod" { p.produce() } else { p.produce_if_empty() };
                writeln!(out, "{} {}", op, slots[slot].as_bool() as i32).unwrap();
            }
            "comp" => {
                let slot = num!(usize);
                let value = num!(i32);
                let result = slots[slot].complete(if value < 0 { None } else { Some(Box::new(value)) });
                writeln!(
                    out,
                    "comp {} {} {}",
                    result.success as i32,
                    result.is_first_item as i32,
                    slots[slot].as_bool() as i32
                )
                .unwrap();
            }
            "drop" => {
                let slot = num!(usize);
                slots[slot] = ProducerContinuation::default();
                writeln!(out, "drop").unwrap();
            }
            "cons" => {
                let mut received = "not-called".to_string();
                let result = pipeline.as_ref().unwrap().consume(Some(&mut |value: Option<Box<i32>>| {
                    received = match value {
                        Some(v) => v.to_string(),
                        None => "null".into(),
                    };
                }));
                writeln!(out, "cons {} {}", consume_code(result), received).unwrap();
            }
            "consnull" => {
                let result = pipeline.as_ref().unwrap().consume(None);
                writeln!(out, "consnull {}", consume_code(result)).unwrap();
            }
            "tname" => {
                let ty = thread_type(num!(i32));
                let prefix = next!();
                let prefix = if prefix == "-" { "" } else { prefix };
                writeln!(out, "tname {}", ThreadHostConfig::make_thread_name(ty, prefix)).unwrap();
            }
            "tmask" => {
                let mask = num!(u64);
                let mut config = ThreadHostConfig::with_mask(mask, Arc::new(|_: &ThreadConfig| {}));
                loop {
                    let setter = next!();
                    if setter == "." {
                        break;
                    }
                    let thread_config = ThreadConfig::named(setter);
                    match setter {
                        "ui" => config.set_ui_config(&thread_config),
                        "platform" => config.set_platform_config(&thread_config),
                        "raster" => config.set_raster_config(&thread_config),
                        "io" => config.set_io_config(&thread_config),
                        "profiler" => config.set_profiler_config(&thread_config),
                        _ => {}
                    }
                }
                write!(out, "tmask {}", config.type_mask).unwrap();
                for code in [1, 2, 4, 8, 16] {
                    write!(out, " {}", config.is_thread_needed(thread_type(code)) as i32).unwrap();
                }
                writeln!(out).unwrap();
            }
            "rnew" => {
                let threshold = num!(usize);
                items.clear();
                calculator = Some(ResourceCacheLimitCalculator::new(threshold));
            }
            "radd" => {
                let id = num!(i32);
                let limit = num!(usize);
                let item = Arc::new(Item { limit_: limit });
                let weak_factory_ = WeakPtrFactory::new(&item);
                items.insert(id, OwnedItem { _item: item, weak_factory_ });
                calculator.as_mut().unwrap().add_resource_cache_limit_item(&items[&id].get_weak_ptr());
            }
            "rdel" => {
                let id = num!(i32);
                items.remove(&id);
            }
            "rget" => {
                writeln!(out, "rget {}", calculator.as_mut().unwrap().get_resource_cache_max_bytes()).unwrap();
            }
            _ => std::process::exit(2),
        }
    }
    drop(slots);
}
