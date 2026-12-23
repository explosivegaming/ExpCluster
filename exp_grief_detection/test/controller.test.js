import t from "tap";
import * as lib from "@clusterio/lib";
import { Controller } from "@clusterio/controller";
import { PlayerStatisticsHooks } from "@expcluster/player-statistics/dist/node/controller.js";
import entrypoint from "../dist/node/controller.js";
import { plugin } from "../dist/node/index.js";

for (const permission of plugin.permissions) {
	lib.definePermission(permission);
}

const instance = { id: 1, status: "running" };

/** Run the plugin on a real controller, with the hooks of the real statistics plugin unless told not to. */
async function startPlugin(t2, { loaded = true } = {}) {
	const errors = [];
	const logger = { child: () => logger, info: () => {}, warn: () => {}, error: msg => errors.push(msg), verbose: () => {} };
	const config = new lib.ControllerConfig("controller", { "controller.database_directory": t2.testdir() });
	const controller = new Controller(logger, logger, [], config);
	const hooks = new PlayerStatisticsHooks(logger);
	const api = await entrypoint({
		controller, logger, plugin,
		plugins: { waitFor: async name => (loaded && name === "exp_player_statistics" ? { hooks } : undefined) },
	});
	return {
		controller, errors, event: api.chatRelay.events.session_ended,
		leave: (player, stats) => hooks.sessionEnded.invoke(instance, { player, stats }),
	};
}

t.test("reports what a player did, once", async t2 => {
	const { event, leave } = await startPlugin(t2);
	const sent = [];
	event.trigger((...args) => sent.push(args));
	await leave("alice", { MachinesBuilt: 30, MachinesRemoved: 5, DeconstructionPlannerUsed: 1, Kills: 9 });
	t2.strictSame(sent, [[instance, { player: "alice", built: 30, removed: 5, planner: 1 }]]);
	t2.equal(event.variables.score(sent[0][1]), 25);

	await leave("bob", { DeconstructionPlannerUsed: 2 });
	t2.strictSame(sent[1][1], { player: "bob", built: 0, removed: 0, planner: 2 });
	await leave("carol", { Kills: 9 });
	t2.equal(sent.length, 2, "carol built and removed nothing");
});

t.test("exempt players are left out", async t2 => {
	const { controller, errors, event, leave } = await startPlugin(t2);
	const sent = [];
	event.trigger((_instance, session) => sent.push(session.player));
	const role = (id, permissions) => controller.roles.set(new lib.Role(id, `role ${id}`, "", new Set(permissions)));
	role(5, ["exp_grief_detection.exempt"]);
	role(6, ["core.control.connect"]);
	role(7, ["core.admin"]);
	for (const [name, id] of [["alice", 5], ["bob", 6], ["admin", 7]]) {
		const user = controller.users.getOrCreateUser(name);
		user.roleIds = new Set([id]);
		controller.users.records.set(user);
	}
	for (const name of ["alice", "admin", "bob", "carol"]) {
		await leave(name, { MachinesRemoved: 1 });
	}
	t2.strictSame(sent, ["bob", "carol"], "carol has no user");
	t2.strictSame(errors, []);
});

t.test("loads without a listener, and without the statistics plugin", async t2 => {
	const { leave, errors } = await startPlugin(t2);
	await leave("alice", { MachinesBuilt: 1 });
	t2.strictSame(errors, []);

	const without = await startPlugin(t2, { loaded: false });
	without.event.trigger(() => t2.fail("nothing to report"));
	t2.strictSame(without.errors, ["exp_player_statistics is not loaded, sessions can not be checked"]);
});

t.test("the example has every value of the message", async t2 => {
	const { event } = await startPlugin(t2);
	const names = [...event.template.matchAll(/\{(\w+)\}/g)].map(match => match[1]);
	t2.strictSame(names.filter(name => !(name in event.example) && !(name in event.variables)), []);
	t2.strictSame(event.defaults, { enabled: true, channel: "maintenance" }, "never public by default");
});
