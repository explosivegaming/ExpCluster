import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { packageFiles, setPackageVersion } from "../scripts/prepare_release.mts";


describe("scripts/prepare_release", function() {
	it("replaces only the package version", function() {
		const text = (version) => `${JSON.stringify({
			name: "@expcluster/scenario",
			version,
			dependencies: { a: "7.0.5" },
		}, null, "\t")}\n`;
		assert.equal(setPackageVersion(text("7.0.5"), "7.1.0"), text("7.1.0"));
	});
	it("throws if there is no version", function() {
		assert.throws(() => setPackageVersion('{\n\t"name": "x"\n}\n', "7.1.0"), /No version field/);
	});
	it("finds the plugin packages", async function() {
		const files = await packageFiles();
		assert(files.includes("exp_scenario/package.json"));
		assert(files.every(file => /^exp_\w+\/package\.json$/.test(file)));
	});
});
