# Oracle review disposition: haxe_rust-p6hs.12 eighth pass

## Finding disposition

1. **Protected script pathname race — closed.** Buffer-backed execution passed every synchronized replacement retest.
2. **Archive pathname race — accepted and fixed.** The installer now reads the archive into one retained Node buffer, hashes that buffer, and supplies that same buffer to `/usr/bin/tar` through standard input. It never reopens the archive pathname after acceptance.

## Verification

The installer contract asserts one retained archive read, buffer-backed tar input, and absence of pathname-based extraction. Accepted archives, changed archives, extraction ordering, execution ordering, and version mismatch tests pass.

## Conclusion

The final archive check/use race was closed using the same verified-buffer rule as protected scripts. Another exact-evidence pass is required because the eighth review returned CHANGES REQUESTED.
