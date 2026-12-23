import type { ControllerPluginContext, InstanceRecord } from "@clusterio/controller";
import * as lib from "@clusterio/lib";
import * as messages from "./messages.js";
import * as path from "node:path";

/** What a player gained from joining an instance until they left it. */
export interface PlayerSession {
	player: string;
	stats: Record<string, number>;
}

export class PlayerStatisticsHooks extends lib.AsyncHookCollection {
	/** A player left. Not invoked if part of the session was missed, such as after a controller restart. */
	readonly sessionEnded = this.newHook<[instance: InstanceRecord, session: PlayerSession]>();
}

/** What other controller plugins get from `context.plugins.waitFor("exp_player_statistics")`. */
export interface PlayerStatistics {
	hooks: PlayerStatisticsHooks;
}

/** Keeps the statistics totals of every player, instances send what was gained since their last update. */
export default async function (context: ControllerPluginContext): Promise<PlayerStatistics> {
	const { controller, plugin } = context;
	const databaseDirectory = controller.config.get("controller.database_directory");
	const players = await lib.SubscribableDatastore.fromProvider(new lib.JsonIdDatastoreProvider({
		logger: context.logger,
		filePath: path.join(databaseDirectory, "exp_player_statistics", "players.json"),
		fromJson: messages.PlayerStatistics.fromJSON.bind(messages.PlayerStatistics),
	}));

	function addDeltas(deltas: messages.StatisticsDelta[]) {
		const changed = new Map<string, messages.PlayerStatistics>();
		for (const delta of deltas) {
			// The last update of a player is sent even when nothing changed
			if (!Object.keys(delta.stats).length) {
				continue;
			}
			const record = changed.get(delta.name)
				?? players.getMutable(delta.name)
				?? new messages.PlayerStatistics(delta.name);
			for (const [name, value] of Object.entries(delta.stats)) {
				if (Number.isFinite(value) && value !== 0) {
					record.stats[name] = (record.stats[name] ?? 0) + value;
				}
			}
			changed.set(record.id, record);
		}
		if (changed.size) {
			players.setMany([...changed.values()]);
		}
	}

	const hooks = new PlayerStatisticsHooks(context.logger);
	/** What each player gained since they joined, by instance and name. Only holds players whose join was seen. */
	const sessions = new Map<number, Map<string, PlayerSession>>();

	function addToSessions(deltas: messages.StatisticsDelta[], instanceId: number) {
		const online = sessions.get(instanceId);
		const instance = controller.instances.get(instanceId);
		if (!online || !instance) {
			return;
		}
		for (const { name, stats, left } of deltas) {
			const session = online.get(name);
			if (!session) {
				continue;
			}
			for (const [statistic, value] of Object.entries(stats)) {
				if (Number.isFinite(value)) {
					session.stats[statistic] = (session.stats[statistic] ?? 0) + value;
				}
			}
			if (left) {
				online.delete(name);
				void hooks.sessionEnded.invoke(instance, session);
			}
		}
	}

	controller.hooks.playerEvent.attach(plugin.name, async (instance, event) => {
		if (event.type === "join") {
			const online = sessions.get(instance.id) ?? new Map<string, PlayerSession>();
			sessions.set(instance.id, online.set(event.name, { player: event.name, stats: {} }));
		}
	});

	// Updates can be lost while an instance is not running or not connected
	controller.hooks.instanceStatusChanged.attach(plugin.name, async instance => {
		if (instance.status !== "running") {
			sessions.delete(instance.id);
		}
	});

	players.on("update", updates => {
		controller.subscriptions.broadcast(new messages.PlayerStatisticsUpdatedEvent(updates));
	});

	controller.subscriptions.handle(messages.PlayerStatisticsUpdatedEvent, async request => {
		const updates = [...players.values()].filter(player => player.updatedAtMs > request.lastRequestTimeMs);
		return updates.length ? new messages.PlayerStatisticsUpdatedEvent(updates) : null;
	});

	controller.handle(messages.StatisticsUpdateEvent, async (event: messages.StatisticsUpdateEvent, src: lib.Address) => {
		addDeltas(event.deltas);
		addToSessions(event.deltas, src.id);
	});

	controller.handle(messages.StatisticsGetRequest, async (request: messages.StatisticsGetRequest) => {
		const record = players.get(request.name);
		return new messages.PlayerStatistics(request.name, {
			...record?.stats,
			...messages.userStatistics(controller.users.getByName(request.name), record?.stats),
		}, record?.updatedAtMs);
	});

	controller.handle(messages.StatisticsListRequest, async () => [...players.values()]);

	controller.hooks.save.attach(plugin.name, async () => {
		await players.save();
	});
	controller.hooks.shutdown.attach(plugin.name, async () => {
		await players.save();
	});

	return { hooks };
}
