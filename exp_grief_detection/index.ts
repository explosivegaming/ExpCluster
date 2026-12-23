import * as lib from "@clusterio/lib";

declare module "@clusterio/lib" {
	export interface Permissions {
		"exp_grief_detection.exempt": never;
	}
}

export const plugin: lib.PluginDeclaration = {
	name: "exp_grief_detection",
	title: "ExpGaming - Grief Detection",
	description: "Clusterio plugin showing moderators what each player built and removed",

	controllerEntrypoint: "./dist/node/controller.js",

	permissions: [
		{
			name: "exp_grief_detection.exempt",
			title: "Exempt from grief detection",
			description: "Do not report what these players built and removed",
		},
	],
};
