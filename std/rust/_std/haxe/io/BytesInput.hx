package haxe.io;

/**
	`haxe.io.BytesInput` (Rust target override)

	Why
	- The upstream class copies each byte through `BytesData`. On this target a block of bytes can move
	  inside the Rust buffer in one call.

	What
	- Reads a `Bytes` value, or a part of it, as an `Input`, with the public members of the upstream class.

	How
	- Keeps the `Bytes` and a position. `readBytes` uses `Bytes.blit`.
**/
class BytesInput extends Input {
	var b:Bytes;
	var pos:Int;
	var len:Int;
	var totlen:Int;

	/** The current position in the stream in bytes. **/
	public var position(get, set):Int;

	/** The length of the stream in bytes. **/
	public var length(get, never):Int;

	public function new(b:Bytes, ?pos:Int, ?len:Int) {
		var start:Int = pos == null ? 0 : pos;
		var count:Int = len == null ? b.length - start : len;
		if (start < 0 || count < 0 || start + count > b.length)
			throw Error.OutsideBounds;
		this.b = b;
		this.pos = start;
		this.len = count;
		this.totlen = count;
	}

	inline function get_position():Int
		return pos;

	inline function get_length():Int
		return totlen;

	function set_position(p:Int):Int {
		if (p < 0)
			p = 0;
		else if (p > length)
			p = length;
		len = totlen - p;
		return pos = p;
	}

	override public function readByte():Int {
		if (len == 0)
			throw new Eof();
		len--;
		return b.get(pos++);
	}

	override public function readBytes(buf:Bytes, pos:Int, len:Int):Int {
		if (pos < 0 || len < 0 || pos + len > buf.length)
			throw Error.OutsideBounds;
		if (this.len == 0 && len > 0)
			throw new Eof();
		var count = this.len < len ? this.len : len;
		buf.blit(pos, b, this.pos, count);
		this.pos += count;
		this.len -= count;
		return count;
	}
}
