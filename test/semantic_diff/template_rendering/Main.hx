class Main {
 static function main() {
  Sys.println(new haxe.Template("::if a::yes::end::|").execute({a: true}) + new haxe.Template("::if a::x::else::no::end::").execute({a: false}));
  Sys.println(new haxe.Template("Hi ::name::, ::foreach items::[::__current__::]::end:: ::if (n > 2)::big::elseif (n == 1)::one::else::small::end::").execute({name: "Bo", items: ["a", "b"], n: 3}));
 }
}
