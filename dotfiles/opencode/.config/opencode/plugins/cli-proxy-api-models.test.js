import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import plugin from "./cli-proxy-api-models.js";

const OPENAI_VARIANT = (effort) => ({
	id: effort,
	settings: {
		reasoningEffort: effort,
		reasoningSummary: "auto",
		include: ["reasoning.encrypted_content"],
	},
});

const gpt56Sol = {
	slug: "gpt-5.6-sol",
	display_name: "GPT 5.6 Sol",
	visibility: "list",
	context_window: 272000,
	max_context_window: 921000,
	max_tokens: 128000,
	input_modalities: ["text", "image"],
	service_tiers: [{ id: "priority", name: "Fast" }],
	supported_reasoning_levels: [
		{ effort: "low" },
		{ effort: "medium" },
		{ effort: "high" },
		{ effort: "xhigh" },
		{ effort: "max" },
		{ effort: "ultra" },
	],
};

const gpt54Mini = {
	slug: "gpt-5.4-mini",
	display_name: "GPT 5.4 Mini",
	visibility: "list",
	context_window: 272000,
	max_tokens: 128000,
	service_tiers: [],
	supported_reasoning_levels: [{ effort: "low" }, { effort: "medium" }, { effort: "high" }, { effort: "xhigh" }],
};

const codexAutoReview = {
	slug: "codex-auto-review",
	display_name: "Codex Auto Review",
	visibility: "hide",
	context_window: 272000,
	max_tokens: 128000,
	supported_reasoning_levels: [{ effort: "medium" }],
};

const catalog = { models: [gpt56Sol, gpt54Mini, codexAutoReview] };

// A models.dev model as OpenCode 2 gives it to a provider transform.
function sourceModel(id, overrides = {}) {
	return {
		id,
		modelID: id,
		providerID: "openai",
		name: `models.dev ${id}`,
		capabilities: { tools: true, input: ["text", "image", "pdf"], output: ["text"] },
		variants: [OPENAI_VARIANT("minimal")],
		time: { released: 1700000000000 },
		cost: [{ input: 1, output: 8, cache: { read: 0.1, write: 0 } }],
		status: "active",
		enabled: true,
		limit: { context: 400000, input: 272000, output: 128000 },
		...overrides,
	};
}

const modelsDevSolFast = sourceModel("gpt-5.6-sol-fast", {
	modelID: "gpt-5.6-sol",
	settings: { serviceTier: "priority" },
	experimental: { speed: { base: "gpt-5.6-sol", id: "fast", faster: true } },
	cost: [{ input: 2, output: 16, cache: { read: 0.2, write: 0 } }],
});

async function withCatalogServer(handler, fn) {
	const requests = [];
	const server = createServer((req, res) => {
		requests.push({ url: req.url, authorization: req.headers.authorization });
		const result = handler(req);
		res.statusCode = result.status ?? 200;
		res.setHeader("content-type", "application/json");
		res.end(JSON.stringify(result.body ?? {}));
	});
	await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
	const { port } = server.address();
	try {
		return await fn({ baseURL: `http://127.0.0.1:${port}/v1`, requests });
	} finally {
		await new Promise((resolve) => server.close(resolve));
	}
}

async function withCacheDir(env, fn) {
	const cacheHome = mkdtempSync(join(tmpdir(), "cli-proxy-api-models-"));
	const previous = {};
	const vars = {
		XDG_CACHE_HOME: cacheHome,
		OPENCODE_CLI_PROXY_MODELS_PROVIDER: undefined,
		OPENCODE_CLI_PROXY_MODELS_OVERWRITE: undefined,
		OPENCODE_CLI_PROXY_MODELS_FORCE_REFRESH: undefined,
		OPENCODE_CLI_PROXY_MODELS_CACHE_DAYS: undefined,
		...env,
	};
	for (const [key, value] of Object.entries(vars)) {
		previous[key] = process.env[key];
		if (value === undefined) delete process.env[key];
		else process.env[key] = value;
	}
	try {
		return await fn(join(cacheHome, "opencode", "cli-proxy-api-models.json"));
	} finally {
		for (const [key, value] of Object.entries(previous)) {
			if (value === undefined) delete process.env[key];
			else process.env[key] = value;
		}
		rmSync(cacheHome, { recursive: true, force: true });
	}
}

function captureWarnings() {
	const warnings = [];
	const original = console.warn;
	console.warn = (...args) => warnings.push(args.join(" "));
	return {
		warnings,
		restore: () => {
			console.warn = original;
		},
	};
}

// A plugin context with one provider. `run()` replays the registered provider
// transforms, as OpenCode does at each provider reload, and returns the model
// list that they set (null when they leave the provider untouched).
function fakeContext({ settings, models = [], getProvider } = {}) {
	const info = { id: "openai", name: "OpenAI", activation: "auto", package: "@opencode/ai/providers/openai", settings };
	const record = { provider: info, models: new Map(models.map((model) => [model.id, Object.freeze(model)])) };
	const transforms = [];
	const ctx = {
		reloads: 0,
		models: null,
		run() {
			let next = null;
			const editor = {
				get: (providerID) => (providerID === "openai" ? record : undefined),
				models: {
					set: (providerID, list) => {
						assert.equal(providerID, "openai");
						next = list;
					},
				},
			};
			for (const transform of transforms) transform(editor);
			ctx.models = next;
			return next;
		},
		provider: {
			get: getProvider ?? (async ({ providerID }) => ({ location: {}, data: providerID === "openai" ? info : undefined })),
			transform: async (callback) => {
				transforms.push(callback);
				return { dispose: async () => {} };
			},
			reload: async () => {
				ctx.reloads += 1;
				ctx.run();
			},
		},
	};
	return ctx;
}

async function runPlugin(options) {
	const ctx = fakeContext(options);
	await plugin.setup(ctx);
	ctx.run();
	return ctx;
}

function byID(models) {
	return Object.fromEntries((models ?? []).map((model) => [model.id, model]));
}

function writeCache(path, cache) {
	mkdirSync(join(path, ".."), { recursive: true });
	writeFileSync(path, JSON.stringify(cache));
}

function cachedModel(id) {
	return { id, name: id, hidden: false, contextWindow: 1000, maxTokens: 100, efforts: ["low"], serviceTiers: [] };
}

function catalogCache(baseURL, updatedAt, models) {
	return { version: 2, modelsURL: `${baseURL}/models?client_version=opencode`, updatedAt, models };
}

async function waitFor(check, timeoutMs = 2000) {
	const deadline = Date.now() + timeoutMs;
	while (Date.now() < deadline) {
		if (check()) return;
		await new Promise((resolve) => setTimeout(resolve, 20));
	}
	throw new Error("condition not met in time");
}

test("exports a V2 server plugin without runtime imports", () => {
	assert.equal(plugin.id, "cli-proxy-api-models");
	assert.equal(typeof plugin.setup, "function");
});

test("replaces the provider models with the visible catalog models", async () => {
	await withCacheDir({}, async () => {
		await withCatalogServer(() => ({ body: catalog }), async ({ baseURL, requests }) => {
			const ctx = await runPlugin({
				settings: { baseURL, apiKey: "sk-test" },
				models: [sourceModel("gpt-5.6-sol"), modelsDevSolFast, sourceModel("gpt-4o")],
			});

			assert.deepEqual(requests, [{ url: "/v1/models?client_version=opencode", authorization: "Bearer sk-test" }]);
			const models = byID(ctx.models);
			// codex-auto-review is hidden, and the proxy does not serve gpt-4o.
			assert.deepEqual(Object.keys(models).sort(), ["gpt-5.4-mini", "gpt-5.6-sol", "gpt-5.6-sol-fast"]);

			const sol = models["gpt-5.6-sol"];
			assert.equal(sol.name, "GPT 5.6 Sol");
			assert.equal(sol.modelID, "gpt-5.6-sol");
			assert.deepEqual(sol.limit, { context: 272000, output: 128000 });
			// Advertised by the catalog, rejected by CLIProxyAPI.
			assert.deepEqual(
				sol.variants.map((variant) => variant.id),
				["low", "medium", "high", "xhigh", "max"],
			);
			assert.deepEqual(sol.variants[4], OPENAI_VARIANT("max"));
			// models.dev data that the catalog does not carry stays.
			assert.deepEqual(sol.capabilities.input, ["text", "image", "pdf"]);
			assert.deepEqual(sol.cost, sourceModel("gpt-5.6-sol").cost);

			const fast = models["gpt-5.6-sol-fast"];
			assert.equal(fast.name, "GPT 5.6 Sol Fast");
			assert.equal(fast.modelID, "gpt-5.6-sol");
			assert.deepEqual(fast.settings, { serviceTier: "priority" });
			assert.deepEqual(fast.experimental, { speed: { base: "gpt-5.6-sol", id: "fast", faster: true } });
			assert.deepEqual(fast.limit, sol.limit);
			assert.deepEqual(fast.variants, sol.variants);
			assert.deepEqual(fast.cost, modelsDevSolFast.cost);

			const mini = models["gpt-5.4-mini"];
			assert.equal(mini.name, "GPT 5.4 Mini");
			assert.equal(mini.modelID, "gpt-5.4-mini");
			assert.equal(mini.providerID, "openai");
			assert.equal(mini.enabled, true);
			assert.deepEqual(mini.capabilities, { tools: true, input: ["text", "image"], output: ["text"] });
			assert.deepEqual(
				mini.variants.map((variant) => variant.id),
				["low", "medium", "high", "xhigh"],
			);
		});
	});
});

test("builds a missing fast tier from the base model as a separate model", async () => {
	await withCacheDir({}, async () => {
		await withCatalogServer(() => ({ body: { models: [gpt56Sol] } }), async ({ baseURL }) => {
			const ctx = await runPlugin({ settings: { baseURL }, models: [sourceModel("gpt-5.6-sol")] });

			const fast = byID(ctx.models)["gpt-5.6-sol-fast"];
			assert.equal(fast.name, "GPT 5.6 Sol Fast");
			assert.equal(fast.modelID, "gpt-5.6-sol");
			assert.deepEqual(fast.settings, { serviceTier: "priority" });
			// models.dev uses no speeds for this provider (model_speeds is off).
			assert.equal(fast.experimental, undefined);
			assert.deepEqual(fast.capabilities.input, ["text", "image", "pdf"]);
		});
	});
});

test("builds a missing fast tier as a speed when models.dev uses speeds", async () => {
	await withCacheDir({}, async () => {
		await withCatalogServer(() => ({ body: { models: [gpt56Sol, gpt54Mini] } }), async ({ baseURL }) => {
			const gpt4oFast = sourceModel("gpt-4o-fast", {
				modelID: "gpt-4o",
				experimental: { speed: { base: "gpt-4o", id: "fast", faster: true } },
			});
			const ctx = await runPlugin({ settings: { baseURL }, models: [gpt4oFast] });

			const models = byID(ctx.models);
			assert.equal(models["gpt-4o-fast"], undefined);
			const fast = models["gpt-5.6-sol-fast"];
			assert.equal(fast.modelID, "gpt-5.6-sol");
			assert.deepEqual(fast.settings, { serviceTier: "priority" });
			assert.deepEqual(fast.experimental, { speed: { base: "gpt-5.6-sol", id: "fast", faster: true } });
			assert.deepEqual(fast.capabilities, { tools: true, input: ["text", "image"], output: ["text"] });
		});
	});
});

test("keeps existing models unchanged when overwrite is disabled", async () => {
	await withCacheDir({ OPENCODE_CLI_PROXY_MODELS_OVERWRITE: "0" }, async () => {
		await withCatalogServer(() => ({ body: catalog }), async ({ baseURL }) => {
			const mine = sourceModel("gpt-5.6-sol", { name: "Mine" });
			const ctx = await runPlugin({ settings: { baseURL }, models: [mine, sourceModel("gpt-4o")] });

			const models = byID(ctx.models);
			assert.deepEqual(models["gpt-5.6-sol"], mine);
			assert.equal(models["gpt-5.4-mini"].name, "GPT 5.4 Mini");
			assert.equal(models["gpt-4o"], undefined);
		});
	});
});

test("resolves an unresolved env reference in the API key", async () => {
	await withCacheDir({ CLI_PROXY_API_KEY_TEST: "sk-env" }, async () => {
		await withCatalogServer(() => ({ body: catalog }), async ({ baseURL, requests }) => {
			await runPlugin({ settings: { baseURL, apiKey: "{env:CLI_PROXY_API_KEY_TEST}" } });
			assert.equal(requests[0].authorization, "Bearer sk-env");
		});
	});
});

test("serves a fresh cache without contacting the proxy", async () => {
	await withCacheDir({}, async (cachePath) => {
		await withCatalogServer(() => ({ body: catalog }), async ({ baseURL, requests }) => {
			writeCache(cachePath, catalogCache(baseURL, Date.now(), [cachedModel("cached-model")]));

			const ctx = await runPlugin({ settings: { baseURL } });

			assert.equal(requests.length, 0);
			assert.equal(ctx.reloads, 0);
			assert.deepEqual(Object.keys(byID(ctx.models)), ["cached-model"]);
			assert.deepEqual(ctx.models[0].limit, { context: 1000, output: 100 });
		});
	});
});

test("serves a stale cache at once, then refreshes it and reloads the provider", async () => {
	await withCacheDir({}, async (cachePath) => {
		await withCatalogServer(() => ({ body: catalog }), async ({ baseURL, requests }) => {
			const staleAt = Date.now() - 8 * 24 * 60 * 60 * 1000;
			writeCache(cachePath, catalogCache(baseURL, staleAt, [cachedModel("stale-model")]));

			const ctx = await runPlugin({ settings: { baseURL } });
			assert.deepEqual(Object.keys(byID(ctx.models)), ["stale-model"]);

			await waitFor(() => ctx.reloads === 1);
			assert.equal(requests.length, 1);
			assert.deepEqual(Object.keys(byID(ctx.models)).sort(), ["gpt-5.4-mini", "gpt-5.6-sol", "gpt-5.6-sol-fast"]);

			const refreshed = JSON.parse(readFileSync(cachePath, "utf8"));
			assert.ok(refreshed.updatedAt > staleAt);
			assert.deepEqual(
				refreshed.models.map((model) => [model.id, model.hidden]),
				[
					["gpt-5.6-sol", false],
					["gpt-5.4-mini", false],
					["codex-auto-review", true],
				],
			);
		});
	});
});

test("keeps the stale cache when the background refresh fails", async () => {
	const capture = captureWarnings();
	try {
		await withCacheDir({}, async (cachePath) => {
			await withCatalogServer(() => ({ status: 503, body: {} }), async ({ baseURL, requests }) => {
				const staleAt = Date.now() - 8 * 24 * 60 * 60 * 1000;
				writeCache(cachePath, catalogCache(baseURL, staleAt, [cachedModel("stale-model")]));

				const ctx = await runPlugin({ settings: { baseURL } });
				await waitFor(() => capture.warnings.length > 0);

				assert.equal(requests.length, 1);
				assert.equal(ctx.reloads, 0);
				assert.deepEqual(Object.keys(byID(ctx.run())), ["stale-model"]);
				assert.equal(JSON.parse(readFileSync(cachePath, "utf8")).updatedAt, staleAt);
			});
		});
	} finally {
		capture.restore();
	}
	assert.equal(capture.warnings.length, 1);
	assert.match(capture.warnings[0], /Background model refresh failed: 503/);
});

test("ignores a cache written for another catalog URL", async () => {
	await withCacheDir({}, async (cachePath) => {
		await withCatalogServer(() => ({ body: catalog }), async ({ baseURL, requests }) => {
			writeCache(cachePath, {
				...catalogCache(baseURL, Date.now(), [cachedModel("other-proxy-model")]),
				modelsURL: "http://127.0.0.1:1/v1/models?client_version=opencode",
			});

			const ctx = await runPlugin({ settings: { baseURL } });

			assert.equal(requests.length, 1);
			assert.deepEqual(Object.keys(byID(ctx.models)).sort(), ["gpt-5.4-mini", "gpt-5.6-sol", "gpt-5.6-sol-fast"]);
			assert.equal(JSON.parse(readFileSync(cachePath, "utf8")).modelsURL, `${baseURL}/models?client_version=opencode`);
		});
	});
});

test("leaves the provider untouched when discovery fails without a cache", async () => {
	const capture = captureWarnings();
	try {
		await withCacheDir({}, async () => {
			await withCatalogServer(() => ({ status: 500, body: {} }), async ({ baseURL, requests }) => {
				const ctx = await runPlugin({ settings: { baseURL }, models: [sourceModel("gpt-4o")] });

				assert.equal(ctx.models, null);
				// The transform does not retry at once after the failure in setup.
				assert.equal(ctx.run(), null);
				assert.equal(requests.length, 1);
				assert.equal(ctx.reloads, 0);
			});
		});
	} finally {
		capture.restore();
	}
	assert.equal(capture.warnings.length, 1);
	assert.match(capture.warnings[0], /Model discovery failed: 500/);
});

test("loads the catalog from the transform when setup cannot read the provider", async () => {
	const capture = captureWarnings();
	try {
		await withCacheDir({}, async () => {
			await withCatalogServer(() => ({ body: catalog }), async ({ baseURL, requests }) => {
				const ctx = await runPlugin({
					settings: { baseURL },
					getProvider: async () => {
						throw new Error("provider service unavailable");
					},
				});

				assert.equal(ctx.models, null);
				await waitFor(() => ctx.reloads === 1);
				assert.equal(requests.length, 1);
				assert.deepEqual(Object.keys(byID(ctx.models)).sort(), ["gpt-5.4-mini", "gpt-5.6-sol", "gpt-5.6-sol-fast"]);
			});
		});
	} finally {
		capture.restore();
	}
	assert.equal(capture.warnings.length, 1);
	assert.match(capture.warnings[0], /Failed to read provider openai: provider service unavailable/);
});
