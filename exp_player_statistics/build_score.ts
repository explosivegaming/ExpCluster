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
		user.checkPermission("exp_player_statistics.no_build_score");
		return true;
	} catch (err) {
		if (err instanceof lib.PermissionError) {
			return false;
		}
		throw err;
	}
}

/** Offers the build score of each player who leaves to the Chat Relay plugin. Nothing here depends on it. */
export function offerBuildScore(controller: Controller) {
	let send: Send | undefined;

	controller.handle(messages.SessionEndedEvent, async ({ name, stats }: messages.SessionEndedEvent, src: lib.Address) => {
		const { MachinesBuilt: built = 0, MachinesRemoved: removed = 0, DeconstructionPlannerUsed: planner = 0 } = stats;
		const instance = controller.instances.get(src.id);
		if (send && instance && (built || removed || planner) && !isExempt(controller, name)) {
			send(instance, { player: name, built, removed, planner });
		}
	});

	return {
		events: {
			build_score: {
				subscribe: (given: Send) => {
					send = given;
					return () => { send = undefined; };
				},
				template: "{player} left. Build score {score} (built {built}, removed {removed}), "
					+ "deconstruction planner uses: {planner}",
				variables: {
					score: ({ built, removed }: BuildScore) => built - removed,
				},
				description: "What a player built minus what they removed, when they leave.",
				example: { player: "Ada", built: 30, removed: 5, planner: 1 },
				defaults: { enabled: true, channel: "maintenance" },
			},
		},
	};
}
