// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop notification when pi finishes and waits for input (Claude Code's
// "task done" notification). Interactive sessions only: `pi -p` output stays
// clean for scripts. Uses notify-send, so the island shows it like any other
// notification, whatever terminal pi runs in.
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { basename } from "node:path";

export default function (pi: ExtensionAPI) {
	// agent_settled, not agent_end: pi may still retry, compact or run queued follow-ups.
	pi.on("agent_settled", async (_event, ctx) => {
		if (!ctx.hasUI) return;
		try {
			await pi.exec("notify-send", ["-a", "pi", "-i", "utilities-terminal", "Pi", `Ready for input · ${basename(ctx.cwd ?? process.cwd())}`]);
		} catch {
			// no notification daemon: nothing to do
		}
	});
}
