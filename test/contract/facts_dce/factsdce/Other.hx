package factsdce;

/** The only uses of `Probed.extra` and `Inner.callback`; each variant define drops one. **/
class Other {
	public static function go(probed:Probed, inner:Inner):Void {
		#if !facts_dce_no_extra
		probed.extra = 2;
		#end
		#if !facts_dce_no_callback
		inner.callback = function() {};
		#end
		trace(probed.kept + inner.id);
	}
}
