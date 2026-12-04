// SPDX-License-Identifier: GPL-3.0-or-later
// Ollama as a pi provider, with its models discovered at startup instead of
// listed by hand in models.json: every pulled model that supports tool calls
// (an agent without tools can't edit files) shows up in /model as ollama/<name>.
// Ollama not running → no provider, no error; start it and /reload.
//
// Context: Ollama serves 4096 tokens by default whatever the model supports,
// which is far too small for agentic coding. Raise it server-side, e.g.
// OLLAMA_CONTEXT_LENGTH=32768 (see ~/Scripts/intelligence.sh / docs/PI.md).
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const BASE = (process.env.OLLAMA_HOST || "http://127.0.0.1:11434").replace(/\/$/, "");
// What pi is told the window is when neither the server nor the model says.
const FALLBACK_CTX = Number(process.env.OLLAMA_CONTEXT_LENGTH) || 32768;

async function json(path: string, body?: unknown): Promise<any> {
	const res = await fetch(BASE + path, {
		method: body ? "POST" : "GET",
		headers: body ? { "content-type": "application/json" } : undefined,
		body: body ? JSON.stringify(body) : undefined,
		signal: AbortSignal.timeout(2000),
	});
	if (!res.ok) throw new Error(`${path}: HTTP ${res.status}`);
	return res.json();
}

export default async function (pi: ExtensionAPI) {
	let tags: any;
	try {
		tags = await json("/api/tags");
	} catch {
		return; // not running / not installed
	}
	const models = [];
	for (const m of tags.models ?? []) {
		let show: any = {};
		try {
			show = await json("/api/show", { model: m.name });
		} catch {
			continue;
		}
		const caps: string[] = show.capabilities ?? [];
		if (!caps.includes("tools")) continue;
		const info = show.model_info ?? {};
		const trained = Number(Object.entries(info).find(([k]) => k.endsWith(".context_length"))?.[1]) || 0;
		// The window actually served is the smaller of the model's and the server's.
		const ctx = trained ? Math.min(trained, FALLBACK_CTX) : FALLBACK_CTX;
		models.push({
			id: m.name,
			name: `${m.name} (local)`,
			reasoning: caps.includes("thinking"),
			input: caps.includes("vision") ? ["text", "image"] : ["text"],
			cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
			contextWindow: ctx,
			maxTokens: Math.min(8192, Math.floor(ctx / 4)),
		});
	}
	if (models.length === 0) return;
	pi.registerProvider("ollama", {
		name: "Ollama (local)",
		baseUrl: BASE + "/v1",
		apiKey: "ollama", // Ollama ignores it; pi needs one to list the models
		api: "openai-completions",
		models,
	});
}
