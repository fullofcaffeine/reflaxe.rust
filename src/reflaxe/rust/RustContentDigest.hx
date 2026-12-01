package reflaxe.rust;

import haxe.ds.Vector;
import haxe.io.Bytes;

/**
	SHA-256 digests of byte content, computed fast enough to run on every compilation.

	Why
	- `rust-source-map.json` records a SHA-256 digest of every generated Rust file, so a lookup can
	  refuse a map whose file has since changed. Support crates check their sources and toolchain the
	  same way. These digests are part of published contracts, so they must stay SHA-256.
	- The compiler runs inside Haxe's macro interpreter, which has no native SHA-256. The standard
	  `haxe.crypto.Sha256` first copies the whole input into an array of words and adds 32-bit values
	  through 16-bit halves (for targets without 32-bit integers). In the interpreter that took about
	  a second for each megabyte, a visible share of a large crate's generation time (haxe_rust-sz3l).

	What
	- `sha256Hex(bytes)` returns the same lowercase 64-digit text as
	  `haxe.crypto.Sha256.make(bytes).toHex()`, about twice as fast in the interpreter. From 256 MiB on
	  the standard version overflows its 32-bit bit length; this one still gives the true SHA-256.

	How
	- Reads each 64-byte block straight from the input and keeps the message schedule in one reused
	  vector. Only the last one or two blocks, which hold the padding and the bit length, are copied.
	- Words are 32-bit `Int` values. Every reader of a word masks it (`>>>`, `& 0xff`, `& 15`) or
	  combines it with bitwise operators, so a target that widens a sum still gives the same digest.
	- The bit length is written as 64 bits, so inputs of any size the runtime can hold are correct.
**/
class RustContentDigest {
	static final ROUND_CONSTANTS:Vector<Int> = Vector.fromArrayCopy([
		0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be,
		0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa,
		0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85,
		0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
		0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f,
		0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
	]);

	static inline final HEX_DIGITS = "0123456789abcdef";

	/** Returns the lowercase hexadecimal SHA-256 digest of `data`. **/
	public static function sha256Hex(data:Bytes):String {
		if (data == null)
			throw "SHA-256 input cannot be null";
		var state = Vector.fromArrayCopy([
			0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
		]);
		var schedule = new Vector<Int>(64);
		var length = data.length;
		var wholeBlocksEnd = length - length % 64;
		var offset = 0;
		while (offset < wholeBlocksEnd) {
			compressBlock(data, offset, schedule, state);
			offset += 64;
		}

		// The rest of the input, the 0x80 marker, zero padding, and the 64-bit big-endian bit length.
		var restLength = length - wholeBlocksEnd;
		var tailLength = restLength + 9 <= 64 ? 64 : 128;
		var tail = Bytes.alloc(tailLength);
		tail.fill(0, tailLength, 0);
		tail.blit(0, data, wholeBlocksEnd, restLength);
		tail.set(restLength, 0x80);
		writeWord(tail, tailLength - 8, length >>> 29);
		writeWord(tail, tailLength - 4, length << 3);
		var tailOffset = 0;
		while (tailOffset < tailLength) {
			compressBlock(tail, tailOffset, schedule, state);
			tailOffset += 64;
		}

		var hex = new StringBuf();
		for (index in 0...8) {
			var word = state[index];
			var shift = 28;
			while (shift >= 0) {
				hex.addChar(StringTools.fastCodeAt(HEX_DIGITS, (word >>> shift) & 15));
				shift -= 4;
			}
		}
		return hex.toString();
	}

	static inline function writeWord(target:Bytes, position:Int, word:Int):Void {
		target.set(position, (word >>> 24) & 0xff);
		target.set(position + 1, (word >>> 16) & 0xff);
		target.set(position + 2, (word >>> 8) & 0xff);
		target.set(position + 3, word & 0xff);
	}

	/** Mixes the 64-byte block at `offset` into `state` (FIPS 180-4, section 6.2.2). **/
	static function compressBlock(data:Bytes, offset:Int, schedule:Vector<Int>, state:Vector<Int>):Void {
		for (index in 0...16) {
			var position = offset + (index << 2);
			schedule[index] = (data.get(position) << 24) | (data.get(position + 1) << 16) | (data.get(position + 2) << 8) | data.get(position + 3);
		}
		for (index in 16...64) {
			var early = schedule[index - 15];
			var late = schedule[index - 2];
			var earlyMix = ((early >>> 7) | (early << 25)) ^ ((early >>> 18) | (early << 14)) ^ (early >>> 3);
			var lateMix = ((late >>> 17) | (late << 15)) ^ ((late >>> 19) | (late << 13)) ^ (late >>> 10);
			schedule[index] = (schedule[index - 16] + earlyMix + schedule[index - 7] + lateMix) | 0;
		}
		var a = state[0];
		var b = state[1];
		var c = state[2];
		var d = state[3];
		var e = state[4];
		var f = state[5];
		var g = state[6];
		var h = state[7];
		for (index in 0...64) {
			var choiceMix = ((e >>> 6) | (e << 26)) ^ ((e >>> 11) | (e << 21)) ^ ((e >>> 25) | (e << 7));
			var first = (h + choiceMix + ((e & f) ^ (~e & g)) + ROUND_CONSTANTS[index] + schedule[index]) | 0;
			var majorityMix = ((a >>> 2) | (a << 30)) ^ ((a >>> 13) | (a << 19)) ^ ((a >>> 22) | (a << 10));
			var second = (majorityMix + ((a & b) ^ (a & c) ^ (b & c))) | 0;
			h = g;
			g = f;
			f = e;
			e = (d + first) | 0;
			d = c;
			c = b;
			b = a;
			a = (first + second) | 0;
		}
		state[0] = (state[0] + a) | 0;
		state[1] = (state[1] + b) | 0;
		state[2] = (state[2] + c) | 0;
		state[3] = (state[3] + d) | 0;
		state[4] = (state[4] + e) | 0;
		state[5] = (state[5] + f) | 0;
		state[6] = (state[6] + g) | 0;
		state[7] = (state[7] + h) | 0;
	}
}
