import t from "tap";
import * as lib from "@clusterio/lib";
import { Controller } from "@clusterio/controller";
import entrypoint from "../dist/node/controller.js";
import * as messages from "../dist/node/messages.js";
import { plugin as pluginDeclaration } from "../dist/node/index.js";

// The controller validates message classes against the link registry
for (const Message of pluginDeclaration.messages) {
	lib.Link.register(Message);
}

const logger = { child: () => logger, info: () => {}, warn: () => {}, error: () => {}, verbose: () => {} };

const fromInstance = lib.Address.fromShorthand({ instanceId: 1 });

/** Run the plugin on a real controller, which is side effect free while not started, returns its handlers. */
async function startPlugin(t2, databaseDirectory = t2.testdir()) {
	const controllerConfig = new lib.ControllerConfig("controller", {
		"controller.database_directory": databaseDirectory,
	});
	const controller = new Controller(logger, logger, [], controllerConfig);

	const state = { broadcasts: [] };
	controller.subscriptions.broadcast = event => {
		state.broadcasts.push(event);
	};

	const handlers = new Map();
	const handle = controller.handle.bind(controller);
	controller.handle = (Class, handler) => {
		handlers.set(Class, handler);
		handle(Class, handler);
	};
	const subscriptionHandle = controller.subscriptions.handle.bind(controller.subscriptions);
	controller.subscriptions.handle = (Class, handler) => {
		handlers.set(Class, handler);
		subscriptionHandle(Class, handler);
	};

	const { hooks } = await entrypoint({ plugin: { name: "exp_player_statistics" }, controller, logger });
	const delta = (name, stats) => new messages.StatisticsDelta(name, stats);
	return {
		controller,
		hooks,
		state,
		handlers,
		update: (...deltas) => handlers.get(messages.StatisticsUpdateEvent)(
			new messages.StatisticsUpdateEvent(deltas.map(([name, stats]) => delta(name, stats))), fromInstance,
		),
		get: name => handlers.get(messages.StatisticsGetRequest)(new messages.StatisticsGetRequest(name), fromInstance),
		list: () => handlers.get(messages.StatisticsListRequest)(new messages.StatisticsListRequest(), fromInstance),
		/** The stored totals, without the values get adds from the clusterio user */
		stored: async name => (await handlers.get(messages.StatisticsListRequest)(
			new messages.StatisticsListRequest(), fromInstance,
		)).find(player => player.id === name)?.stats,
		subscription: lastRequestTimeMs => handlers.get(messages.PlayerStatisticsUpdatedEvent)({ lastRequestTimeMs }),
	};
}

t.test("entrypoint attaches to save and shutdown", async t2 => {
	const { controller } = await startPlugin(t2);
	for (const hook of ["save", "shutdown"]) {
		t2.ok([...controller.hooks[hook].attached].includes("exp_player_statistics"), `attached to ${hook}`);
	}
});

t.test("controller plugin", t2 => {
	t2.test("StatisticsUpdateEvent adds the deltas to the totals", async t3 => {
		const { update, stored } = await startPlugin(t3);
		await update(["alice", { Kills: 2, AfkTime: 5 }], ["bob", { Deaths: 1 }]);
		await update(["alice", { Kills: 3, Deaths: 1 }]);

		t3.strictSame(await stored("alice"), { Kills: 5, AfkTime: 5, Deaths: 1 }, "deltas are summed per stat");
		t3.strictSame(await stored("bob"), { Deaths: 1 });
	});

	t2.test("StatisticsGetRequest adds Playtime and JoinCount from the clusterio user", async t3 => {
		const { controller, update, get } = await startPlugin(t3);
		const user = controller.users.getOrCreateUser("alice");
		user.instanceStats.set(1, lib.PlayerStats.fromJSON({ join_count: 3, online_time_ms: 125.5 * 60e3 }));
		user.recalculatePlayerStats();
		await update(["alice", { Kills: 1 }]);

		t3.strictSame((await get("alice")).stats, { Kills: 1, Playtime: 125, JoinCount: 3 });
		t3.strictSame((await get("bob")).stats, { Playtime: 0, JoinCount: 0 }, "no user and no record");
	});

	t2.test("StatisticsUpdateEvent merges deltas for the same player in one update", async t3 => {
		const { update, stored, state } = await startPlugin(t3);
		await update(["alice", { Kills: 1 }], ["alice", { Kills: 2 }]);

		t3.strictSame(await stored("alice"), { Kills: 3 });
		t3.equal(state.broadcasts.length, 1, "one broadcast");
		t3.strictSame(state.broadcasts[0].updates.map(player => player.id), ["alice"], "with the player once");
	});

	t2.test("StatisticsUpdateEvent ignores values which are not finite or zero", async t3 => {
		const { update, stored } = await startPlugin(t3);
		await update(["alice", { Kills: 1, Deaths: 0, Bad: Infinity, Worse: NaN }]);
		t3.strictSame(await stored("alice"), { Kills: 1 });
	});

	t2.test("StatisticsGetRequest gives an empty record for an unknown player", async t3 => {
		const { get, list } = await startPlugin(t3);
		const record = await get("carol");
		t3.equal(record.id, "carol");
		t3.strictSame(record.stats, { Playtime: 0, JoinCount: 0 });
		t3.strictSame(await list(), [], "nothing is stored");
	});

	t2.test("StatisticsListRequest lists every player", async t3 => {
		const { update, list } = await startPlugin(t3);
		await update(["alice", { Kills: 1 }], ["bob", { Kills: 2 }]);
		t3.strictSame((await list()).map(player => player.id).sort(), ["alice", "bob"]);
	});

	t2.test("subscribing replays only newer records", async t3 => {
		const { update, subscription } = await startPlugin(t3);
		await update(["alice", { Kills: 1 }]);
		const all = await subscription(0);
		t3.strictSame(all.updates.map(player => player.id), ["alice"]);
		t3.equal(await subscription(all.updates[0].updatedAtMs), null, "nothing newer");
	});

	t2.test("totals are saved and loaded", async t3 => {
		const directory = t3.testdir();
		const first = await startPlugin(t3, directory);
		await first.update(["alice", { Kills: 4 }]);
		await first.controller.hooks.save.invoke();

		const second = await startPlugin(t3, directory);
		t3.strictSame(await second.stored("alice"), { Kills: 4 });
	});

	t2.end();
});

t.test("permissions", async t2 => {
	const names = pluginDeclaration.permissions.map(permission => permission.name);
	t2.strictSame(names, ["exp_player_statistics.view"]);
	for (const Message of [
		messages.StatisticsGetRequest, messages.StatisticsListRequest, messages.PlayerStatisticsUpdatedEvent,
	]) {
		t2.equal(Message.permission, "exp_player_statistics.view", `${Message.name} needs view`);
	}
	t2.equal(messages.StatisticsUpdateEvent.permission, null, "updates only come from instances");
	t2.strictSame(messages.StatisticsUpdateEvent.src, "instance");
});

t.test("messages round trip through json", async t2 => {
	const record = new messages.PlayerStatistics("alice", { Kills: 1 }, 10);
	t2.strictSame(messages.PlayerStatistics.fromJSON(JSON.parse(JSON.stringify(record))), record);
	const event = new messages.StatisticsUpdateEvent([new messages.StatisticsDelta("bob", { Deaths: 2 })]);
	t2.strictSame(messages.StatisticsUpdateEvent.fromJSON(JSON.parse(JSON.stringify(event))), event);
	const last = new messages.StatisticsUpdateEvent([new messages.StatisticsDelta("bob", {}, true)]);
	t2.strictSame(messages.StatisticsUpdateEvent.fromJSON(JSON.parse(JSON.stringify(last))), last);
});

/** Run the plugin with two running instances and collect the sessions it reports. */
async function startSessions(t2, listener) {
	const started = await startPlugin(t2);
	const { controller, hooks, handlers } = started;
	const instances = new Map([1, 2].map(id => [id, { id, status: "running" }]));
	controller.instances.get = id => instances.get(id);

	const ended = [];
	hooks.sessionEnded.attach("test", listener ?? (async (instance, session) => { ended.push([instance.id, session]); }));
	const event = (type, name, id) => controller.hooks.playerEvent.invoke(instances.get(id), { type, name });
	return {
		...started, ended,
		update: (name, stats, left, id = 1) => handlers.get(messages.StatisticsUpdateEvent)(
			new messages.StatisticsUpdateEvent([new messages.StatisticsDelta(name, stats, left)]),
			lib.Address.fromShorthand({ instanceId: id }),
		),
		join: (name, id = 1) => event("join", name, id),
		leave: (name, id = 1) => event("leave", name, id),
		status: async (id, status) => {
			const instance = instances.get(id);
			const previous = instance.status;
			instance.status = status;
			await controller.hooks.instanceStatusChanged.invoke(instance, previous);
		},
	};
}

t.test("sessionEnded hook", t2 => {
	t2.test("adds up every update since the player joined", async t3 => {
		const { ended, join, leave, stored, update } = await startSessions(t3);
		await update("alice", { MachinesBuilt: 100 });
		await join("alice");
		await update("alice", { MachinesBuilt: 10, Kills: 3 });
		await leave("alice"); // Clusterio reports this separately, it can arrive before the last update
		t3.strictSame(ended, [], "waits for the last update");
		await update("alice", { MachinesBuilt: 20, MachinesRemoved: 5 }, true);
		const before = await stored("alice");
		await update("alice", {}, true);
		await update("idle", {}, true);
		t3.strictSame([await stored("alice"), await stored("idle")], [before, undefined], "an empty update stores nothing");
		t3.strictSame(ended, [
			[1, { player: "alice", stats: { MachinesBuilt: 30, Kills: 3, MachinesRemoved: 5 } }],
		], "once");
	});

	t2.test("starts again each time the player joins", async t3 => {
		const { ended, join, update } = await startSessions(t3);
		await join("alice");
		await update("alice", { MachinesBuilt: 10 }, true);
		await join("alice");
		await update("alice", { MachinesBuilt: 4 }, true);
		t3.strictSame(ended.map(([, session]) => session.stats), [{ MachinesBuilt: 10 }, { MachinesBuilt: 4 }]);
	});

	t2.test("keeps instances and players apart", async t3 => {
		const { ended, join, update } = await startSessions(t3);
		await join("alice", 1);
		await join("alice", 2);
		await join("bob", 1);
		await update("bob", { MachinesBuilt: 2 }, false, 1);
		await update("alice", { MachinesBuilt: 3 }, true, 2);
		await update("alice", { MachinesBuilt: 1 }, true, 1);
		t3.strictSame(ended.map(([id, { player, stats }]) => [id, player, stats.MachinesBuilt]),
			[[2, "alice", 3], [1, "alice", 1]]);
	});

	t2.test("leaves out sessions with numbers missing", async t3 => {
		const { ended, join, update, status } = await startSessions(t3);
		await update("bob", { MachinesBuilt: 5 }, true);
		await join("carol");
		await status(1, "unknown");
		await status(1, "running");
		await update("carol", { MachinesBuilt: 5 }, true);
		t3.strictSame(ended, []);
	});

	t2.test("a listener that fails or never answers does not affect the statistics", async t3 => {
		for (const listener of [
			() => { throw new Error("broken"); },
			async () => { throw new Error("broken"); },
			() => new Promise(resolve => { setTimeout(resolve, 50); }),
		]) {
			const { join, update, stored } = await startSessions(t3, listener);
			await join("alice");
			await update("alice", { MachinesBuilt: 5 }, true);
			t3.strictSame(await stored("alice"), { MachinesBuilt: 5 });
		}
	});

	t2.end();
});
