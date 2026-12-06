import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";

const PLUGIN_NAME = "cli-proxy-api-models";
const DEFAULT_PROVIDER_ID = "openai";
const DEFAULT_CACHE_DAYS = 7;
const DEFAULT_TIMEOUT_MS = 5000;
const DEFAULT_OVERWRITE = "1";
const CACHE_VERSION = 2;

// A provider transform runs again at each provider reload. After a failed
// catalog request, wait this long before a transform requests it again.
const RETRY_AFTER_MS = 60 * 1000;

// Any client_version query value switches CLIProxyAPI from the bare OpenAI
// model list to the Codex catalog, which carries visibility, display names,
// context windows, output limits, reasoning levels and service tiers.
const CATALOG_CLIENT_VERSION = "opencode";

const OPENAI_REASONING_INCLUDE = ["reasoning.encrypted_content"];

// The catalog advertises "ultra" (Codex multi-agent delegation) for the
// gpt-5.6 models, but CLIProxyAPI rejects it: `level "ultra" not supported,
// valid levels: low, medium, high, xhigh, max` (internal/thinking/validate.go).
const PROXY_REJECTED_EFFORTS = ["ultra"];

// OpenCode 2 serves a service tier as its own "<id>-<speed>" model, whose
// request goes to the base model with `serviceTier` set. models.dev names the
// priority tier "fast". With the experimental `model_speeds` flag, models.dev
// also sets `experimental.speed`, and the model picker then shows the tier as
// a speed of the base model instead of as a separate model.
const FAST_SERVICE_TIER = "priority";
const FAST_SPEED_ID = "fast";

function numberFromEnv(name, fallback) {
  const value = Number(process.env[name]);
  return Number.isFinite(value) && value > 0 ? value : fallback;
}

function boolFromEnv(name, fallback) {
  const value = process.env[name];
  if (value === undefined || value === "") return boolFromString(fallback);
  return boolFromString(value);
}

function boolFromString(value) {
  return !/^(0|false|no|off)$/i.test(value);
}

function positiveNumber(value) {
  return typeof value === "number" && Number.isFinite(value) && value > 0
    ? value
    : null;
}

function clone(value) {
  return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
}

function cachePath() {
  const root =
    process.env.XDG_CACHE_HOME || join(process.env.HOME || ".", ".cache");
  return join(root, "opencode", `${PLUGIN_NAME}.json`);
}

export function normalizeModelsURL(baseURL) {
  const url = new URL(baseURL);
  url.pathname = url.pathname.replace(/\/$/, "") + "/models";
  url.search = `client_version=${CATALOG_CLIENT_VERSION}`;
  url.hash = "";
  return url.toString();
}

// Resolves an `{env:NAME}` reference that reaches the plugin unresolved.
export function resolveApiKey(value) {
  if (typeof value !== "string" || !value) return undefined;
  const ref = /^\{env:([^}]+)\}$/.exec(value);
  return ref ? process.env[ref[1]] || undefined : value;
}

function isCatalogModel(value) {
  return (
    !!value &&
    typeof value === "object" &&
    typeof value.id === "string" &&
    typeof value.name === "string" &&
    typeof value.hidden === "boolean" &&
    Array.isArray(value.efforts) &&
    Array.isArray(value.serviceTiers)
  );
}

function readCache(path, modelsURL, maxAgeMs) {
  if (!existsSync(path)) return null;

  try {
    const cache = JSON.parse(readFileSync(path, "utf8"));
    if (
      cache.version !== CACHE_VERSION ||
      cache.modelsURL !== modelsURL ||
      typeof cache.updatedAt !== "number" ||
      !Array.isArray(cache.models) ||
      !cache.models.every(isCatalogModel)
    )
      return null;

    const age = Date.now() - cache.updatedAt;
    return { models: cache.models, stale: !(age >= 0 && age < maxAgeMs) };
  } catch (error) {
    console.warn(`[${PLUGIN_NAME}] Failed to read cache: ${error.message}`);
    return null;
  }
}

function writeCache(path, modelsURL, models) {
  try {
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(
      path,
      JSON.stringify(
        { version: CACHE_VERSION, modelsURL, updatedAt: Date.now(), models },
        null,
        2,
      ) + "\n",
    );
  } catch (error) {
    console.warn(`[${PLUGIN_NAME}] Failed to write cache: ${error.message}`);
  }
}

export function normalizeCatalogModel(model) {
  if (!model || typeof model !== "object") return null;
  const id = typeof model.slug === "string" ? model.slug.trim() : "";
  if (!id) return null;

  const displayName =
    typeof model.display_name === "string" ? model.display_name.trim() : "";
  const levels = Array.isArray(model.supported_reasoning_levels)
    ? model.supported_reasoning_levels
    : [];
  const efforts = levels
    .map((level) =>
      level && typeof level.effort === "string"
        ? level.effort.trim().toLowerCase()
        : "",
    )
    .filter((effort, index, all) => effort && all.indexOf(effort) === index);
  const tiers = Array.isArray(model.service_tiers) ? model.service_tiers : [];
  const serviceTiers = tiers
    .map((tier) => (typeof tier === "string" ? tier : tier?.id))
    .filter((tier) => typeof tier === "string" && tier);

  return {
    id,
    name: displayName || id,
    hidden: String(model.visibility ?? "").toLowerCase() === "hide",
    contextWindow:
      positiveNumber(model.context_window) ??
      positiveNumber(model.max_context_window),
    maxTokens: positiveNumber(model.max_tokens),
    efforts,
    serviceTiers,
  };
}

async function fetchModels(modelsURL, apiKey, timeoutMs) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), timeoutMs);

  try {
    const headers = {};
    if (apiKey) headers.Authorization = `Bearer ${apiKey}`;

    const response = await fetch(modelsURL, {
      headers,
      signal: controller.signal,
    });
    if (!response.ok)
      throw new Error(`${response.status} ${response.statusText}`);

    const body = await response.json();
    const entries = Array.isArray(body)
      ? body
      : Array.isArray(body?.models)
        ? body.models
        : Array.isArray(body?.data)
          ? body.data
          : null;
    if (!entries)
      throw new Error("response did not include a models array");

    return entries.map(normalizeCatalogModel).filter(Boolean);
  } finally {
    clearTimeout(timeout);
  }
}

// The same request settings that OpenCode 2.4.5 gives the reasoning variants
// of a models.dev OpenAI model.
export function buildVariants(efforts) {
  return efforts.map((effort) => ({
    id: effort,
    settings: {
      reasoningEffort: effort,
      reasoningSummary: "auto",
      include: [...OPENAI_REASONING_INCLUDE],
    },
  }));
}

// Mirrors `Model.Info.default` of @opencode/schema 2.4.5, for models that
// only the proxy serves. A plain copy keeps the plugin free of runtime
// imports.
export function defaultModelInfo(providerID, id) {
  return {
    id,
    modelID: id,
    providerID,
    name: id,
    capabilities: { tools: true, input: ["text", "image"], output: ["text"] },
    variants: [],
    time: { released: 0 },
    cost: [],
    status: "active",
    enabled: true,
    limit: { context: 200_000, output: 32_000 },
  };
}

// One entry for the model, and one for its fast tier when the catalog lists
// the priority service tier.
export function catalogEntries(model) {
  const efforts = model.efforts.filter(
    (effort) => !PROXY_REJECTED_EFFORTS.includes(effort),
  );
  const entry = {
    id: model.id,
    name: model.name,
    variants: buildVariants(efforts),
    limit:
      model.contextWindow && model.maxTokens
        ? { context: model.contextWindow, output: model.maxTokens }
        : null,
  };
  const entries = [entry];
  if (model.serviceTiers.includes(FAST_SERVICE_TIER)) {
    entries.push({
      ...entry,
      id: `${model.id}-${FAST_SPEED_ID}`,
      name: `${model.name} Fast`,
      speed: { base: model.id, id: FAST_SPEED_ID, faster: true },
    });
  }
  return entries;
}

function modelInfo(providerID, entry, source) {
  const model = clone(source);
  model.id = entry.id;
  model.providerID = providerID;
  model.name = entry.name;
  model.variants = clone(entry.variants);
  if (entry.limit) model.limit = { ...entry.limit };
  return model;
}

// A fast tier that models.dev does not define, built from its base model.
function fastModelInfo(providerID, entry, base, speeds) {
  const model = modelInfo(providerID, entry, base);
  model.modelID = entry.speed.base;
  model.settings = { ...model.settings, serviceTier: FAST_SERVICE_TIER };
  if (speeds) {
    model.experimental = { ...model.experimental, speed: { ...entry.speed } };
  } else if (model.experimental) {
    delete model.experimental.speed;
  }
  return model;
}

// Replaces the provider's model inventory with the models that the proxy
// serves. Known models keep their models.dev data (capabilities, cost,
// service tier requests), with the catalog names, limits and reasoning
// variants on top.
export function applyCatalog(editor, providerID, catalog, overwrite) {
  const record = editor.get(providerID);
  if (!record) return;

  const visible = catalog.filter((model) => !model.hidden);
  if (visible.length === 0) return;

  const known = (id) => record.models.get(id);
  // Follow the `model_speeds` mode that models.dev used for this provider.
  const speeds = [...record.models.values()].some(
    (model) => model.experimental?.speed,
  );
  const models = [];
  for (const model of visible) {
    for (const entry of catalogEntries(model)) {
      const existing = known(entry.id);
      if (existing && !overwrite) {
        models.push(clone(existing));
      } else if (existing) {
        models.push(modelInfo(providerID, entry, existing));
      } else if (entry.speed) {
        const base =
          known(entry.speed.base) ??
          defaultModelInfo(providerID, entry.speed.base);
        models.push(fastModelInfo(providerID, entry, base, speeds));
      } else {
        models.push(
          modelInfo(providerID, entry, defaultModelInfo(providerID, entry.id)),
        );
      }
    }
  }

  editor.models.set(providerID, models);
}

function catalogSource(settings) {
  const baseURL =
    typeof settings?.baseURL === "string" && settings.baseURL
      ? settings.baseURL
      : null;
  if (!baseURL) return null;

  const cacheDays = numberFromEnv(
    "OPENCODE_CLI_PROXY_MODELS_CACHE_DAYS",
    DEFAULT_CACHE_DAYS,
  );
  return {
    modelsURL: normalizeModelsURL(baseURL),
    apiKey: resolveApiKey(settings.apiKey),
    path: cachePath(),
    maxAgeMs: cacheDays * 24 * 60 * 60 * 1000,
    timeoutMs: numberFromEnv(
      "OPENCODE_CLI_PROXY_MODELS_TIMEOUT_MS",
      DEFAULT_TIMEOUT_MS,
    ),
  };
}

// Holds the catalog for the provider transform. Transforms are synchronous,
// so they only read the cache file. Network requests run outside them, and a
// changed result calls `reload` so that OpenCode replays the transform.
export function createCatalog(reload) {
  let loaded = null;
  let inflight = null;
  const failedAt = new Map();

  function fetchCatalog(source) {
    if (inflight?.modelsURL === source.modelsURL) return inflight.promise;

    const promise = fetchModels(
      source.modelsURL,
      source.apiKey,
      source.timeoutMs,
    )
      .then((models) => {
        writeCache(source.path, source.modelsURL, models);
        failedAt.delete(source.modelsURL);
        const changed =
          loaded?.modelsURL !== source.modelsURL ||
          JSON.stringify(loaded.models) !== JSON.stringify(models);
        loaded = { modelsURL: source.modelsURL, models };
        return changed;
      })
      .catch((error) => {
        failedAt.set(source.modelsURL, Date.now());
        throw error;
      })
      .finally(() => {
        if (inflight?.promise === promise) inflight = null;
      });
    inflight = { modelsURL: source.modelsURL, promise };
    return promise;
  }

  function fetchInBackground(source, failure) {
    fetchCatalog(source)
      .then((changed) => (changed ? reload() : undefined))
      .catch((error) => {
        console.warn(`[${PLUGIN_NAME}] ${failure}: ${error.message}`);
      });
  }

  // Serves a loaded or cached catalog at once. A stale cache is refreshed in
  // the background.
  function fromCache(source) {
    if (loaded?.modelsURL === source.modelsURL) return loaded.models;
    if (process.env.OPENCODE_CLI_PROXY_MODELS_FORCE_REFRESH === "1")
      return null;

    const cached = readCache(source.path, source.modelsURL, source.maxAgeMs);
    if (!cached) return null;

    loaded = { modelsURL: source.modelsURL, models: cached.models };
    if (cached.stale)
      fetchInBackground(source, "Background model refresh failed");
    return cached.models;
  }

  return {
    // For plugin setup: waits for the proxy when no cache can serve.
    async load(settings) {
      const source = catalogSource(settings);
      if (!source) return null;
      const models = fromCache(source);
      if (models) return models;

      try {
        await fetchCatalog(source);
        return loaded.models;
      } catch (error) {
        console.warn(`[${PLUGIN_NAME}] Model discovery failed: ${error.message}`);
        return null;
      }
    },

    // For the provider transform: never waits. Without a catalog it requests
    // one in the background, at most once per RETRY_AFTER_MS after a failure.
    current(settings) {
      const source = catalogSource(settings);
      if (!source) return null;
      const models = fromCache(source);
      if (models) return models;

      const failed = failedAt.get(source.modelsURL);
      if (failed === undefined || Date.now() - failed >= RETRY_AFTER_MS)
        fetchInBackground(source, "Model discovery failed");
      return null;
    },
  };
}

async function providerSettings(ctx, providerID, timeoutMs) {
  let timer;
  try {
    const result = await Promise.race([
      ctx.provider.get({ providerID }),
      new Promise((_, reject) => {
        timer = setTimeout(
          () => reject(new Error(`timed out after ${timeoutMs} ms`)),
          timeoutMs,
        );
      }),
    ]);
    return result?.data?.settings ?? null;
  } catch (error) {
    console.warn(
      `[${PLUGIN_NAME}] Failed to read provider ${providerID}: ${error.message}`,
    );
    return null;
  } finally {
    clearTimeout(timer);
  }
}

export default {
  id: PLUGIN_NAME,
  async setup(ctx) {
    const providerID =
      process.env.OPENCODE_CLI_PROXY_MODELS_PROVIDER || DEFAULT_PROVIDER_ID;
    const catalog = createCatalog(() =>
      ctx.provider.reload().catch((error) => {
        console.warn(
          `[${PLUGIN_NAME}] Provider reload failed: ${error.message}`,
        );
      }),
    );

    const settings = await providerSettings(
      ctx,
      providerID,
      numberFromEnv("OPENCODE_CLI_PROXY_MODELS_TIMEOUT_MS", DEFAULT_TIMEOUT_MS),
    );
    if (settings?.baseURL) await catalog.load(settings);

    let warnedBaseURL = false;
    await ctx.provider.transform((editor) => {
      const record = editor.get(providerID);
      if (!record) return;

      // The provider record holds the current settings. Fall back to the
      // settings from setup when the record does not expose the base URL.
      const current = record.provider.settings?.baseURL
        ? record.provider.settings
        : settings;
      if (!current?.baseURL) {
        if (!warnedBaseURL)
          console.warn(`[${PLUGIN_NAME}] provider has no settings.baseURL`);
        warnedBaseURL = true;
        return;
      }
      const models = catalog.current(current);
      if (!models) return;

      applyCatalog(
        editor,
        providerID,
        models,
        boolFromEnv("OPENCODE_CLI_PROXY_MODELS_OVERWRITE", DEFAULT_OVERWRITE),
      );
    });
  },
};
