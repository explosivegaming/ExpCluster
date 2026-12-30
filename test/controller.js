/** Clusterio #1278 added a logger before the existing cluster logger. */
export function createController(Controller, logger, config, canRestart = false) {
	return Controller.length === 3
		? new Controller(logger, [], config, canRestart)
		: new Controller(logger, logger, [], config, canRestart);
}

/** The 2.1.2 providers write to a global logger that has no transports in tests. */
export function silenceLegacyLogger(t, logger) {
	if (!logger) {
		return;
	}
	const silent = logger.silent;
	logger.silent = true;
	t.after(() => {
		logger.silent = silent;
	});
}
