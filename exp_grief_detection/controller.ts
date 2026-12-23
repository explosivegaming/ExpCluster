import type { Controller, ControllerPluginContext, InstanceRecord } from "@clusterio/controller";
import * as lib from "@clusterio/lib";
import type { PlayerStatistics } from "@expcluster/player-statistics/dist/node/controller.js";

interface Session {
	player: string;
	built: number;
	removed: number;
	planner: number;
}

function isExempt(controller: Controller, player: string) {
	const user = controller.users.getByName(player);
	if (!user) {
		return false;
	}
	try {
		user.checkPermission("exp_grief_detection.exempt");
		return true;
	} catch (err) {
		if (err instanceof lib.PermissionError) {
			return false;
		}
		throw err;
	}
}

/** Reports what each player built and removed when they leave. */
export default async function (context: ControllerPluginContext) {
	const { controller, plugin, logger } = context;
	const statistics = await context.plugins.waitFor<PlayerStatistics>("exp_player_statistics");
	if (!statistics) {
		logger.error("exp_player_statistics is not loaded, sessions can not be checked");
	}

	function watch(send: (instance: InstanceRecord, session: Session) => void) {
		statistics?.hooks.sessionEnded.attach(plugin.name, async (instance, { player, stats }) => {
			const { MachinesBuilt: built = 0, MachinesRemoved: removed = 0, DeconstructionPlannerUsed: planner = 0 } = stats;
			if ((built || removed || planner) && !isExempt(controller, player)) {
				send(instance, { player, built, removed, planner });
			}
		});
	}

	return {
		// Read by the Chat Relay plugin when it is installed, nothing here depends on it
		chatRelay: {
			events: {
				session_ended: {
					trigger: watch,
					template: "{player} built {built} and removed {removed} (score {score}), "
						+ "deconstruction planner uses: {planner}",
					variables: {
						score: (session: Session) => session.built - session.removed,
					},
					label: "Player session",
					description: "What a player built and removed, when they leave.",
					example: { player: "Ada", built: 30, removed: 5, planner: 1 },
					defaults: { enabled: true, channel: "maintenance" },
				},
			},
		},
	};
}
