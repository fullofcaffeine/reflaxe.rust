package reflaxe.rust;

#if (macro || reflaxe_runtime)
import reflaxe.rust.incremental.UnitCache;
import haxe.macro.Context;
import reflaxe.output.DataAndFileInfo;
import reflaxe.output.OutputPath;
import reflaxe.output.StringOrBytes;
import reflaxe.rust.RustSourceMap;
import reflaxe.rust.RustSourceMap.RustPrintedSourceFile;
import reflaxe.rust.RustSourceMap.RustSourceMapEncoding;
import reflaxe.rust.ast.RustAST;
import reflaxe.rust.ast.RustAST.RustFile;
import reflaxe.rust.ast.RustASTTransformer;
import reflaxe.rust.ast.RustASTPrinter;
import reflaxe.rust.facts.EffectLedger;
import reflaxe.rust.facts.FactReadLog;

using reflaxe.helpers.BaseTypeHelper;

@:access(reflaxe.rust.RustCompiler)
class RustOutputIterator {
	var compiler:RustCompiler;
	var context:CompilationContext;
	var index:Int;
	var maxIndex:Int;

	/** The source-map encoding of this compilation; each file is encoded when its last chunk is printed. **/
	final sourceMap:RustSourceMapEncoding;

	/** How many printed chunks each generated file has in all (usually one). **/
	final chunkTotals:Map<String, Int> = [];

	/** The chunks printed so far of each generated file that is not encoded yet. **/
	final pendingChunks:Map<String, Array<RustPrintedSourceFile>> = [];

	public function new(compiler:RustCompiler) {
		this.compiler = compiler;
		this.context = compiler.createCompilationContext();
		this.compiler.currentCompilationContext = this.context;
		this.index = 0;
		this.maxIndex = compiler.classes.length + compiler.enums.length + compiler.typedefs.length + compiler.abstracts.length;
		this.sourceMap = RustSourceMap.beginEncoding(Sys.getCwd());
		for (collection in [compiler.classes, compiler.enums, compiler.typedefs, compiler.abstracts])
			for (astData in collection) {
				var file = generatedFile(astData);
				chunkTotals.set(file, (chunkTotals.exists(file) ? chunkTotals.get(file) : 0) + 1);
			}
		// With no file to print, `next` never reaches its last-file branch; the logs still describe the units.
		if (maxIndex == 0)
			compiler.emitFactsReadLog();
	}

	public function hasNext():Bool {
		return index < maxIndex;
	}

	public function next():DataAndFileInfo<StringOrBytes> {
		var unitKind = index < compiler.classes.length ? "class" : (index < compiler.classes.length + compiler.enums.length ? "enum" : null);
		var astData:DataAndFileInfo<RustFile> = if (index < compiler.classes.length) {
			compiler.classes[index];
		} else if (index < compiler.classes.length + compiler.enums.length) {
			compiler.enums[index - compiler.classes.length];
		} else if (index < compiler.classes.length + compiler.enums.length + compiler.typedefs.length) {
			compiler.typedefs[index - compiler.classes.length - compiler.enums.length];
		} else {
			compiler.abstracts[
				index - compiler.classes.length - compiler.enums.length - compiler.typedefs.length
			];
		}
		index++;
		// Transforming and printing belong to the unit that lowered this file: the passes' counters are its
		// effects, and the metal-island question is one of its reads (step 8d-2). Only classes and enums
		// return files; the typedef and abstract hooks return none.
		if (unitKind == null || astData.baseType == null)
			Context.error("internal compiler error: generated Rust file `" + moduleLabel(astData) + "` has no class or enum unit",
				Context.currentPos());
		var unitKey = RustCompiler.declarationKey(astData.baseType);
		var file = generatedFile(astData);
		// A reused unit's print-time effects and reads were installed with the rest of its entry
		// (`RustCompiler.reuseUnit`), so its saved text is written as it is, and only the warnings its
		// printing raised are raised again here, in print order.
		var reused = UnitCache.reusedEntry(unitKind + ":" + unitKey);
		var code:Null<String> = null;
		// The first printed unit of a Haxe module registers the position module-level diagnostics use,
		// whether or not it is reused.
		context.setCurrentModule(moduleLabel(astData), modulePos(astData));
		if (reused != null) {
			code = reused.text;
			EffectLedger.beginUnit(unitKind, unitKey, true);
			EffectLedger.adopt(reused.effects, true);
			EffectLedger.endUnit();
		} else {
			FactReadLog.beginUnit(unitKind, unitKey);
			EffectLedger.beginUnit(unitKind, unitKey, true);
			var transformed = RustASTTransformer.transform(astData.data, context);
			var printed = RustASTPrinter.printFileWithSourceMap(transformed, file);
			recordSourceMap(file, printed);
			code = printed.code;
			EffectLedger.endUnit();
			FactReadLog.endUnit();
		}
		UnitCache.notePrinted(unitKind + ":" + unitKey, file, code, astData.baseType, chunkTotals.get(file) > 1);
		if (index == maxIndex) {
			compiler.setExtraFile(OutputPath.fromStr("rust-source-map.json"),
				RustSourceMap.joinFiles(sourceMap, EffectLedger.valuesOf(SourceMap)));
			// The logs are complete only now, after the print-time passes.
			compiler.emitFactsReadLog();
		}
		return astData.withOutput(StringOrBytes.fromString(code));
	}

	/**
		Encodes `file`'s source-map entry once its last chunk is printed, and records the entry and the file's
		length and digest as effects of the current unit (`source-map`, `printed`). A reused unit can then
		supply its entry without printing. A file several units print (two declarations in one Rust module)
		is recorded by the unit that printed its last chunk.
	**/
	function recordSourceMap(file:String, printed:RustPrintedSourceFile):Void {
		var chunks = pendingChunks.get(file);
		if (chunks == null) {
			chunks = [];
			pendingChunks.set(file, chunks);
		}
		chunks.push(printed);
		if (chunks.length < chunkTotals.get(file))
			return;
		pendingChunks.remove(file);
		var encoded = RustSourceMap.encodeFile(sourceMap, chunks);
		EffectLedger.set(SourceMap, file, encoded.json);
		EffectLedger.set(Printed, file, encoded.byteLength + ":" + encoded.contentHash);
	}

	/**
		Reconstructs the exact relative filename owned by Reflaxe's file-per-module writer.

		Why / What / How
		- `DataAndFileInfo` exposes the typed filename inputs, but `OutputManager.overrideFileName` is
		  private and offers no public path query. Source maps still need the name before the manager writes
		  the returned chunk.
		- This narrow adapter mirrors the framework's `overrideDirectory + overrideFileName/moduleId`
		  rule and reads the compiler's configured extension instead of duplicating `.rs` as policy.
		- A missing base type fails here because Reflaxe's file-per-module writer also requires it.
	**/
	function generatedFile(astData:DataAndFileInfo<RustFile>):String {
		if (astData.baseType == null)
			throw "Rust file-per-module source mapping requires Reflaxe base-type metadata";
		var name = astData.overrideFileName != null ? astData.overrideFileName : astData.baseType.moduleId();
		var relative = (astData.overrideDirectory != null ? astData.overrideDirectory + "/" : "") + name;
		return RustSourceMap.requireRelativePath(relative + compiler.options.fileOutputExtension, "generated Rust file");
	}

	inline function moduleLabel(astData:DataAndFileInfo<RustFile>):String {
		var base = astData.baseType;
		if (base != null) {
			if (base.module != null && base.module.length > 0)
				return base.module;
			if (base.pack != null && base.pack.length > 0)
				return base.pack.concat([base.name]).join(".");
			return base.name;
		}
		if (astData.overrideFileName != null && astData.overrideFileName.length > 0)
			return astData.overrideFileName;
		return "<unknown>";
	}

	inline function modulePos(astData:DataAndFileInfo<RustFile>):Null<haxe.macro.Expr.Position> {
		return astData.baseType != null ? astData.baseType.pos : null;
	}
}
#end
