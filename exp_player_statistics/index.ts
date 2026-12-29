import * as lib from "@clusterio/lib";
import * as messages from "./messages.js";

declare module "@clusterio/lib" {
	export interface Permissions {
		"exp_player_statistics.view": never;
		"exp_player_statistics.bypass.build_score": never;
	}
}

export const plugin: lib.PluginDeclaration = {
	name: "exp_player_statistics",
	title: "ExpGaming - Player Statistics",
	description: "Clusterio plugin keeping player statistics on the controller",

	controllerEntrypoint: "./dist/node/controller.js",
	instanceEntrypoint: "./dist/node/instance.js",

	messages: [
		messages.StatisticsUpdateEvent,
		messages.SessionEndedEvent,
		messages.PlayerStatisticsUpdatedEvent,
		messages.StatisticsGetRequest,
		messages.StatisticsListRequest,
	],

	permissions: [
		{
			name: "exp_player_statistics.view",
			title: "View player statistics",
			description: "View the statistics of every player and subscribe to their updates",
			grantByDefault: true,
		},
		{
			name: "exp_player_statistics.bypass.build_score",
			title: "Bypass build score reports",
			description: "Skip build score reports for players with this Clusterio permission or core.admin. Discord roles and Factorio admin status alone do not qualify.",
		},
	],

	webEntrypoint: "./web",
	routes: [
		"/exp_player_statistics",
	],
};
