import type { Controller, InstanceRecord } from "@clusterio/controller";
import * as lib from "@clusterio/lib";
import * as messages from "./messages.js";

/** What a player did between joining an instance and leaving it. */
export interface BuildScore {
	player: string;
	built: number;
	removed: number;
	planner: number;
}

export type Send = (instance: InstanceRecord, score: BuildScore) => void;

function isExempt(controller: Controller, player: string) {
	const user = controller.users.getByName(player);
	if (!user) {
		return false;
	}
	try {
		// Scenario registers the bypass. Player Statistics can also run without it.
		const bypass = "exp_scenario.bypass.build_score";
		user.checkPermission(lib.permissions.has(bypass) ? bypass as lib.PermissionName : "core.admin");
		return true;
	} catch (err) {
		if (err instanceof lib.PermissionError) {
			return false;
		}
		throw err;
	}
}

/** Register the session handler and return the optional Chat Relay event definition. */
export function registerBuildScore(controller: Controller) {
	let send: Send | undefined;

	controller.handle(messages.SessionEndedEvent, async ({ name, stats }: messages.SessionEndedEvent, src: lib.Address) => {
		const { MachinesBuilt: built = 0, MachinesRemoved: removed = 0, DeconstructionPlannerUsed: planner = 0 } = stats;
		if (!send || !(built || removed || planner)) {
			return;
		}
		const instance = controller.instances.get(src.id);
		if (instance && !isExempt(controller, name)) {
			send(instance, { player: name, built, removed, planner });
		}
	});

	// Chat Relay discovers this object on the controller plugin's returned chatRelay property.
	// https://github.com/PHIDIAS0303/chat_relay/blob/main/docs/plugin-notifications.md
	return {
		events: {
			build_score: {
				subscribe: (given: Send) => {
					send = given;
					return () => { send = undefined; };
				},
				template: "Build score of {player}: {score} (built {built}, removed {removed}), "
					+ "deconstruction planner uses: {planner}",
				variables: {
					score: ({ built, removed }: BuildScore) => built - removed,
				},
				description: "Report machines built, machines removed and deconstruction planner uses when a player leaves.",
				example: { player: "Ada", built: 3, removed: 2, planner: 1 },
				defaults: { enabled: true, channel: "maintenance" },
			},
		},
	};
}
