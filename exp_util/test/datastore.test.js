import assert from "node:assert/strict";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import test from "node:test";
import * as lib from "@clusterio/lib";
import { silenceLegacyLogger } from "../../test/controller.js";
import { jsonIdProvider } from "../dist/node/datastore.js";

silenceLegacyLogger(test, lib.logger);

async function database(t) {
	const dir = await mkdtemp(path.join(tmpdir(), "exp-datastore-"));
	t.after(() => rm(dir, { recursive: true, force: true }));
	return path.join(dir, "records.json");
}

const logger = { verbose() {} };

test("load existing records, migrate before decoding and save the same JSON format", async t => {
	const filePath = await database(t);
	const provider = jsonIdProvider({
		logger, filePath,
		migrations: rows => rows.map(row => ({ ...row, count: row.count ?? row.total })),
		fromJson: row => ({ id: row.id, count: row.count }),
	});
	assert.equal((await provider.load()).size, 0);
	await writeFile(filePath, JSON.stringify([{ id: "Ada", total: 3 }]));
	const records = await provider.load();
	assert.deepEqual(records.get("Ada"), { id: "Ada", count: 3 });
	records.set("Ada", { id: "Ada", count: 4 });
	await provider.save(records);
	assert.deepEqual(JSON.parse(await readFile(filePath, "utf8")), [{ id: "Ada", count: 4 }]);
	assert.deepEqual(await provider.load(), records);
});

test("a decoding error is propagated once and the original file stays intact", async t => {
	const filePath = await database(t);
	const original = '[{"id":1}]';
	await writeFile(filePath, original);
	const failure = new TypeError("invalid record");
	let calls = 0;
	const provider = jsonIdProvider({
		logger, filePath,
		fromJson: () => {
			calls++;
			throw failure;
		},
	});
	await assert.rejects(provider.load(), err => err === failure);
	assert.equal(calls, 1);
	assert.equal(await readFile(filePath, "utf8"), original);
});
