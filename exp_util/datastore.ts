import * as lib from "@clusterio/lib";

interface Options<V, J> {
	logger: lib.Logger;
	filePath: string;
	fromJson: (json: J) => V;
	migrations?: (raw: unknown[]) => J[];
}

/** Use Clusterio's own JSON storage on both sides of clusterio/clusterio#1279. */
export function jsonIdProvider<V extends lib.SubscribableValue, J>(options: Options<V, J>) {
	type Provider = lib.JsonIdDatastoreProvider<V, J>;
	const Provider = lib.JsonIdDatastoreProvider<V, J> as {
		new (options: Options<V, J>): Provider;
		new (filePath: string, fromJson: (json: J) => V, migrations?: (raw: unknown[]) => J[]): Provider;
	};

	// Both constructors have arity one and shipped in checkouts reporting 2.1.2.
	// The new constructor reads options.filePath immediately. The old one just
	// stores its argument. Neither does I/O until load or save.
	let readsOptions = false;
	const provider = new Provider({
		logger: options.logger,
		fromJson: options.fromJson,
		migrations: options.migrations,
		get filePath() {
			readsOptions = true;
			return options.filePath;
		},
	});
	return readsOptions ? provider : new Provider(options.filePath, options.fromJson, options.migrations);
}
