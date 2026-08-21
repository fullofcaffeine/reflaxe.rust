package reflaxe.rust;

#if macro
import haxe.io.Bytes;
import reflaxe.rust.SupportCrateRequestPlan.SupportCrateRequest;

/**
	One copied, validated source file with no machine-local locator.

	Why / What / How
	- Output code must not reopen an authored path after source admission.
	- This value keeps only the logical relative path, admitted digest, and copied bytes.
	- The constructor and accessor copy the byte buffer so later code cannot change the admitted value.
**/
final class SupportCrateSourceFile {
	public final relativePath:String;
	public final sha256:String; // numeric-suffix-guard: allow-standard-encoding (SHA-256)
	final byteValues:Bytes;

	public function new(relativePath:String, bytes:Bytes,
		sha256:String) { // numeric-suffix-guard: allow-standard-encoding (SHA-256)
		this.relativePath = relativePath;
		this.byteValues = bytes.sub(0, bytes.length);
		this.sha256 = sha256;
	}

	public function bytes():Bytes {
		return byteValues.sub(0, byteValues.length);
	}
}

/**
	One request plus the exact helper-selected classpath ordinal and admitted bytes.

	Why / What / How
	- A normalized metadata request does not prove which active classpath supplied its source.
	- This value binds that request to the helper-selected ordinal and the complete validated file set.
	- Array copies keep the request-local plan detached from mutable protocol and output collections.
**/
final class SupportCratePlanEntry {
	public final request:SupportCrateRequest;
	public final selectedClasspathRef:Int;
	final sourceFileValues:Array<SupportCrateSourceFile>;

	public function new(request:SupportCrateRequest, selectedClasspathRef:Int, sourceFiles:Array<SupportCrateSourceFile>) {
		this.request = request;
		this.selectedClasspathRef = selectedClasspathRef;
		this.sourceFileValues = sourceFiles.copy();
	}

	public function sourceFiles():Array<SupportCrateSourceFile> {
		return sourceFileValues.copy();
	}
}

/**
	Request-local authority over copied and independently validated source bytes.

	Why / What / How
	- Stage 3 publication needs one immutable input that contains no ambient source locator.
	- The plan contains all admitted crate entries for one compiler request, or an explicit empty value.
	- Accessors return copies. Output code can derive files and hashes but cannot add or replace entries.
**/
final class SupportCratePlan {
	final entryValues:Array<SupportCratePlanEntry>;

	public function new(entries:Array<SupportCratePlanEntry>) {
		this.entryValues = entries.copy();
	}

	public function entries():Array<SupportCratePlanEntry> {
		return entryValues.copy();
	}

	public static function empty():SupportCratePlan {
		return new SupportCratePlan([]);
	}

	public function isEmpty():Bool {
		return entryValues.length == 0;
	}
}
#end
