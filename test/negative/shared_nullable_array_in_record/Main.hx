/** A record keeps the array itself, so an array that other code can use cannot get nullable elements. **/
class Main {
	static function main() {
		var counts = [1, 2];
		var row:{counts:Array<Null<Int>>} = {counts: counts};
		row.counts.push(null);
		Sys.println(counts);
	}
}
