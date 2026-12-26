#[cfg(feature = "core")]
pub mod anon;
#[cfg(feature = "core")]
pub mod array;
#[cfg(feature = "async")]
pub mod async_;
#[cfg(feature = "core")]
pub mod bytes;
#[cfg(feature = "core")]
pub mod cell;
#[cfg(feature = "thread")]
pub mod concurrent;
#[cfg(feature = "date")]
pub mod date;
#[cfg(feature = "db")]
pub mod db;
#[cfg(feature = "core")]
pub mod dynamic;
#[cfg(feature = "core")]
pub mod exception;
#[cfg(feature = "fs")]
pub mod fs;
#[cfg(feature = "core")]
pub mod hxref;
#[cfg(feature = "io")]
pub mod io;
#[cfg(feature = "core")]
pub mod iter;
#[cfg(feature = "json")]
pub mod json;
#[cfg(feature = "core")]
pub mod math;
#[cfg(feature = "net")]
pub mod net;
#[cfg(feature = "core")]
pub mod path;
#[cfg(feature = "process")]
pub mod process;
#[cfg(feature = "ssl")]
pub mod ssl;
#[cfg(feature = "core")]
pub mod string;
#[cfg(feature = "core")]
pub mod sys;
#[cfg(feature = "thread")]
pub mod thread;
#[cfg(feature = "core")]
pub mod untyped_array;

pub fn init() {}

// `thread` and `async` start threads, and the TLS server of `net` needs callbacks that threads can share.
#[cfg(all(
    feature = "single_thread",
    any(feature = "thread", feature = "async", feature = "net")
))]
compile_error!("hxrt: `single_thread` cannot be combined with `thread`, `async` or `net`");
