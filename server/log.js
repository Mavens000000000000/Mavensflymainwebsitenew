/**
 * Structured logging: one JSON object per line, so Coolify's log view
 * and any future shipper can filter by field instead of regexing prose.
 */

function emit(level, msg, fields) {
  const line = { ts: new Date().toISOString(), level, msg, ...fields };
  // stderr for warn/error so `docker logs` severity split works.
  (level === "info" ? process.stdout : process.stderr)
    .write(`${JSON.stringify(line)}\n`);
}

module.exports = {
  info: (msg, fields = {}) => emit("info", msg, fields),
  warn: (msg, fields = {}) => emit("warn", msg, fields),
  error: (msg, fields = {}) => emit("error", msg, fields),
};
