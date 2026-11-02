# Performance fixture evidence

- A successful exit or a plausible timing ratio does not prove the workload ran.
  Keep benchmark inputs opaque to target optimization where needed and make the
  result observable. Check the result against an independently authored oracle.
- An unreachable print branch is not an observation. Inspect optimized target
  output when adding or changing a workload; a checksum alone can still hide a
  workload folded into a constant.
- Preserve the same workload across Haxe profiles and the handwritten reference.
  Keep instrumentation outside the arithmetic kernel and disclose startup, I/O,
  allocation, and instrumentation costs included by the timing boundary.
- A changed workload or observation protocol needs new evidence. Preserve the
  historical baseline and reject incompatible comparisons; do not reset a
  baseline or loosen thresholds merely to obtain a passing result.
