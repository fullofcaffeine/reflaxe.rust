# Threading In `reflaxe.rust` (sys.thread)

## Why This Needs A Dedicated Design

Haxe's `sys.thread.*` API implies **true parallel execution** of Haxe code. In most mature Haxe targets
(HL, C++, JVM, etc), Haxe values can be shared between threads (directly or indirectly), and the runtime
is responsible for making that safe.

`reflaxe.rust` currently models Haxe object identity with a thread-safe handle implementation:

- `HxRef<T>` is backed by `Arc<...>` + locking (`runtime/hxrt/src/cell.rs`); that representation is
  an implementation detail rather than the public compatibility unit.

This keeps Haxe class/reference semantics while allowing admitted values to cross OS-thread
boundaries when the owning API and payload bounds permit it. The opaque handle name alone is not a
blanket `Send + Sync` promise; see [HxRef Lifecycle and Payload Contract](hxref-lifecycle.md).

### Programs without threads

A program that never starts a second thread can leave this protection out with
`-D rust_thread_model=single`. Objects then use `Rc` and `RefCell` instead of `Arc` and locks. In a benchmark
that keeps a binary heap in an object, this made the program about five times faster.
`-D rust_thread_model=auto` leaves the choice to the compiler.

- Rust checks the choice. Nothing in this form can be sent to another thread, and the generated code has no
  `unsafe`, so the crate does not compile if an object could reach one.
- Rust cannot check static variables: each thread would silently have its own. The compiler therefore also
  refuses programs that could run Haxe code on another thread without a Haxe thread: those with their own Rust
  files and those with `@:rustTest` methods, because Cargo runs each test on its own thread.
- Rust text in the application, in `__rust__` code or in a `@:rustImpl` body, is not inspected. Do not start
  threads there. With `auto`, a program with such code keeps the shared form.
- `haxe.Timer.delay`, `haxe.MainLoop`, `haxe.Http` and `sys.net` need the shared form, because they use threads
  or sockets inside.
- Where the shared form would wait forever for a lock that the same thread already holds, this form stops with
  Rust's "already borrowed" message.

This document defines the intended production direction for `sys.thread` in `reflaxe.rust`.

Canonical status note:

- for the current stable/preview/caveat classification, read [Concurrency Posture](concurrency-posture.md)

## What "Production-Ready Threads" Mean Here

For `sys.thread` to be considered correct and production-ready, the target should:

1. Support `sys.thread.Thread.create` executing Haxe code on an OS thread.
2. Support `Thread.sendMessage` / `Thread.readMessage` with Haxe values that are safe to transfer.
3. Provide the core synchronization primitives:
   - `sys.thread.Lock`
   - `sys.thread.Mutex` (re-entrant per Haxe docs)
   - `sys.thread.Condition`
   - `sys.thread.Semaphore`
   - `sys.thread.Tls<T>`
4. Keep existing codegen stable: do not introduce deadlocks, UB, or data races.
5. Keep CI deterministic: add a stable example that spawns threads and synchronizes with `Lock`/`Mutex`.

## Rust-First Concurrency Layer

`sys.thread.*` remains the portable API. For Rust-first code (`reflaxe_rust_profile=metal`),
`std/rust/concurrent/*` adds typed wrappers over Rust-native primitives:

- `rust.concurrent.Channel<T>` + `rust.concurrent.Channels`: typed `create/send/recv/tryRecv`.
- `rust.concurrent.Task<T>` + `rust.concurrent.Tasks`: typed `spawn/join`.
- `rust.concurrent.Mutex<T>` + `rust.concurrent.Mutexes`:
  `create/get/set/replace/update/withRef/withMut`.
- `rust.concurrent.RwLock<T>` + `rust.concurrent.RwLocks`:
  `create/read/write/replace/update/withRead/withWrite`.

These APIs route through `hxrt::concurrent` so application/example code stays injection-free and typed.
The scoped guard helpers keep Rust lock guards inside HXRT and expose only callback-scoped
`rust.Ref<T>` / `rust.MutRef<T>` tokens; see
[RAII guard and lifetime-island rules](raii-guard-lifetime-islands.md).
The guard remains held across the callback. Same-handle nested access is rejected before acquisition
with the catchable `HXRT-LOCK-REENTRANCY` String prefix; callback throws release the guard and marker.
Different-handle nesting is supported, but applications remain responsible for a consistent
cross-thread lock order.

### Send/Sync boundary diagnostics

The compiler now scans spawn closures at typed AST time and warns when a job captures borrow-only or
runtime-dynamic values that cannot be proven `Send + Sync` safely at thread boundaries:

- `rust.Ref<T>`, `rust.MutRef<T>`
- `rust.Slice<T>`, `rust.MutSlice<T>`
- `rust.Str`
- `Dynamic`

Use `-D rust_send_sync_strict` to turn those diagnostics into hard compile errors in CI or release gates.
The stable identifiers are `HXRS-SEND-SYNC-WARNING` in advisory mode and
`HXRS-SEND-SYNC-ERROR` in strict mode. They protect the trigger and severity while allowing the
human guidance to improve. See [HxRef Lifecycle and Payload Contract](hxref-lifecycle.md) for the
payload and cycle qualifications that sit below this crossing rule.

## Current Status

As of 2026-02-09, `reflaxe.rust` has a minimal-but-correct threaded runtime model:

- Admitted shared payloads use the current thread-safe handle implementation when their declared
  bounds permit crossing; the representation is non-contractual.
- `sys.thread.Thread.create` spawns real OS threads.
- `Thread.sendMessage` / `Thread.readMessage` are implemented via per-thread message queues in `hxrt`.
- Spawned jobs and EventLoop callbacks share one unwind-safe registration scope. Normal return,
  uncaught Haxe throw, and Rust unwind all remove the child registration; later sends fail with
  `HXRT-THREAD-NOT-ALIVE` instead of accumulating unread messages.
- Uncaught Haxe exceptions terminate only the child and emit a best-effort
  `HXRT-THREAD-UNCAUGHT` diagnostic because the public API has no join/result channel. Exact payload
  formatting is intentionally not stable.
- The core synchronization primitives exist (`Lock`, `Mutex` (re-entrant), `Condition`, `Semaphore`, `Tls`).
- `sys.thread.EventLoop` exists and is backed by `hxrt::thread` per-thread event state.
- CI includes a deterministic smoke example: `examples/sys_thread_smoke`.

Known gaps (not yet parity with upstream targets):

1. `haxe.MainLoop` / `haxe.EntryPoint` integration is still narrower than full parity. Direct
   `sys.thread.EventLoop` operations (`run` / `promise` / `runPromised` / `progress` / `loop`) now have
   target-side smoke coverage (`test/snapshot/sys_thread_event_loop`), direct repeating-callback
   `repeat(...)/cancel(...)` behavior is now locked by
   `test/snapshot/sys_thread_event_loop_repeat_cancel`, and callback-unwind/promise balance is locked
   by `npm run test:thread-event-loop-lifecycle`. Repeats are advanced before callbacks so a throw does
   not silently delete them; unmatched `runPromised` calls fail before enqueue. Higher-level scheduler
   proof now covers both:
   - the basic `haxe.MainLoop.add(...)` + `haxe.EntryPoint.run()` path
     (`test/snapshot/haxe_mainloop_entrypoint_basic`, expected output `second,first`)
   - the thread-bridge path using `haxe.MainLoop.addThread(...)` +
     `haxe.MainLoop.runInMainThread(...)` with `haxe.EntryPoint.run()` wakeup/exit behavior
     (`test/snapshot/haxe_mainloop_entrypoint_thread_bridge`)
   This is still narrower than broad `--interp` scheduler parity, so wider MainLoop semantics remain
   caveat-heavy until a stronger oracle exists.

Tracking summary:

- Thread-safe heap baseline is complete and validated in CI.
- Core threading primitives are implemented.
- Direct `sys.thread.EventLoop` plus `repeat(...)/cancel(...)` now have target-side proof.
- Spawned-thread cleanup, callback-throw repeat state, cancel-then-throw, and promise underflow have
  isolated target-process proof on Linux and the curated Windows lane.
- `sys.thread.Deque`, `FixedThreadPool`, and `ElasticThreadPool` now have Rust-target smoke proof.
- Broader `haxe.MainLoop` / `haxe.EntryPoint` scheduler semantics remain the main caveat-heavy follow-up.
