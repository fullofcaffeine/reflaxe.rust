package reflaxe.rust;

#if macro
import haxe.io.Bytes;
import reflaxe.rust.CargoNameGrammar;
import reflaxe.rust.SupportCrateDependencyPolicy.SupportCrateDependencyPlan;
import reflaxe.rust.SupportCrateDependencyPolicy.SupportCrateGovernedPackage;
import reflaxe.rust.SupportCrateRequestPlan.SupportCrateRequest;

/**
	Renders the only Cargo manifest bytes accepted for one support crate.

	Why / What / How
	- A registry package can declare a Rust library name that differs from its package name.
	- Each dependency uses the normalized key checked by the namespace planner and keeps the
	  authored registry package in an explicit `package` selector.
	- Cargo then exposes the exact key the compiler validated, independent of upstream library naming.
**/
final class SupportCrateManifestRenderer {
	public static function render(request:SupportCrateRequest):Bytes {
		return renderSupport(request, null);
	}

	/** Renders a published support manifest whose dependencies are exact reviewed local packages. */
	public static function renderPublished(request:SupportCrateRequest, dependencyPlan:SupportCrateDependencyPlan):Bytes {
		return renderSupport(request, dependencyPlan);
	}

	/** Renders the closed manifest for one copied governed dependency package. */
	public static function renderGovernedPackage(value:SupportCrateGovernedPackage):Bytes {
		var output = new StringBuf();
		output.add('[package]\n');
		output.add('name = "${value.name}"\n');
		output.add('version = "${value.version}"\n');
		output.add('edition = "2021"\n');
		output.add('publish = false\n');
		output.add('license = "${value.license}"\n\n');
		output.add('autobins = false\n');
		output.add('autoexamples = false\n');
		output.add('autotests = false\n');
		output.add('autobenches = false\n\n');
		output.add('[lib]\n');
		output.add('path = "src/lib.rs"\n\n');
		output.add('[dependencies]\n');
		return Bytes.ofString(output.toString());
	}

	static function renderSupport(request:SupportCrateRequest, dependencyPlan:Null<SupportCrateDependencyPlan>):Bytes {
		var output = new StringBuf();
		output.add('[package]\n');
		output.add('name = "${request.name}"\n');
		output.add('version = "0.0.0"\n');
		output.add('edition = "2021"\n');
		output.add('publish = false\n\n');
		output.add('autobins = false\n');
		output.add('autoexamples = false\n');
		output.add('autotests = false\n');
		output.add('autobenches = false\n\n');
		output.add('[lib]\n');
		output.add('path = "src/lib.rs"\n\n');
		output.add('[dependencies]\n');
		for (dependency in request.dependencies()) {
			output.add(CargoNameGrammar.crateIdentity(dependency.name));
			output.add(' = { package = "');
			output.add(dependency.name);
			if (dependencyPlan == null) {
				output.add('", version = "');
				output.add(dependency.version);
			} else {
				var governed = dependencyPlan.packageFor(dependency);
				output.add('", path = "../../');
				output.add(governed.outputRoot());
				output.add('", version = "');
				output.add(governed.requestVersion);
			}
			output.add('", default-features = ');
			output.add(dependency.defaultFeatures ? 'true' : 'false');
			output.add(', features = [');
			var features = dependency.features();
			for (index in 0...features.length) {
				if (index > 0)
					output.add(', ');
				output.add('"');
				output.add(features[index]);
				output.add('"');
			}
			output.add('] }\n');
		}
		return Bytes.ofString(output.toString());
	}
}
#end
