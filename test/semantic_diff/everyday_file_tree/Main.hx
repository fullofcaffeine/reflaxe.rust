import sys.FileSystem;
import sys.io.File;
import haxe.io.Path;
// Files: a small tree on disk, a line index, an append log and a binary table.
typedef Entry = {path:String, size:Int, lines:Int};
class Main {
	static function walk(dir:String, visit:String->Void):Void { var names = FileSystem.readDirectory(dir); names.sort(Reflect.compare); for (n in names) { var p = Path.join([dir, n]); if (FileSystem.isDirectory(p)) walk(p, visit) else visit(p); } }
	static function remove(p:String):Void { if (FileSystem.isDirectory(p)) { for (n in FileSystem.readDirectory(p)) remove(p + "/" + n); FileSystem.deleteDirectory(p); } else FileSystem.deleteFile(p); }
	static function main() {
		var root = Path.join([Sys.getCwd(), "tmp_files_" + Std.random(1000000)]);
		FileSystem.createDirectory(root + "/a/b");
		File.saveContent(root + "/a/one.txt", "alpha\nbeta\r\ngamma"); File.saveContent(root + "/a/b/two.md", "# title\n\ntext beta\n"); File.saveContent(root + "/z.txt", "");
		var entries:Array<Entry> = [];
		walk(root, p -> { var t = File.getContent(p); entries.push({path: p.substr(root.length + 1), size: FileSystem.stat(p).size, lines: t == "" ? 0 : t.split("\n").length}); });
		for (e in entries) Sys.println(e.path + " " + e.size + " " + e.lines + " " + Path.extension(e.path) + " " + Path.withoutDirectory(e.path) + " " + Path.directory(e.path));
		var log = File.append(root + "/log.txt"); log.writeString("first\n"); log.close(); log = File.append(root + "/log.txt"); log.writeString("second\n"); log.close();
		var input = File.read(root + "/log.txt"); var seen = [];
		try while (true) seen.push(input.readLine()) catch (e:haxe.io.Eof) {} input.close(); Sys.println(seen);
		var out = File.write(root + "/t.bin", true); for (i in 0...5) { out.writeInt32(i * i); out.writeDouble(i / 4); } out.close();
		var bin = File.read(root + "/t.bin", true); bin.seek(12 * 3, SeekBegin); Sys.println(bin.readInt32() + " " + bin.readDouble() + " " + bin.tell()); bin.seek(-12, SeekEnd); Sys.println(bin.readInt32() + " " + bin.eof()); bin.close();
		File.copy(root + "/z.txt", root + "/y.txt"); FileSystem.rename(root + "/y.txt", root + "/x.txt"); Sys.println(FileSystem.exists(root + "/y.txt") + " " + FileSystem.exists(root + "/x.txt"));
		try { File.getContent(root + "/nothing"); Sys.println("no"); } catch (e:haxe.Exception) Sys.println("missing");
		Sys.println(Path.normalize("a//b/../c/./d.txt") + " " + Path.withExtension("x/y.tar.gz", "zip") + " " + new Path("/q/r.s").file + " " + Path.isAbsolute("/q") + " " + Path.addTrailingSlash("q"));
		remove(root); Sys.println(FileSystem.exists(root));
	}
}
