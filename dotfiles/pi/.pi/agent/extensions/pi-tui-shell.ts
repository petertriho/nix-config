import { isAbsolute, relative, resolve, sep } from "node:path";
import {
  CustomEditor,
  type ExtensionAPI,
  type ExtensionContext,
  type KeybindingsManager,
  type ReadonlyFooterDataProvider,
} from "@earendil-works/pi-coding-agent";
import type {
  Component,
  EditorComponent,
  EditorTheme,
  TUI,
  TuiMouseEvent,
  TuiMouseEventResult,
} from "@earendil-works/pi-tui";
import {
  stripTerminalSequences,
  truncateToWidth,
  visibleWidth,
} from "@earendil-works/pi-tui";

/**
 * Factory pi stores via `ctx.ui.setEditorComponent`. Not re-exported by the
 * public packages, so it is mirrored here from pi's `ExtensionUIContext`.
 */
type EditorFactory = (
  tui: TUI,
  theme: EditorTheme,
  keybindings: KeybindingsManager,
) => EditorComponent;

export type ModelInfo = {
  provider: string;
  id: string;
  contextWindow: number;
};

export type ContextDisplay = {
  text: string;
  percent: number | null;
};

export type SessionUsage = {
  input: number;
  output: number;
  cacheRead: number;
  cacheWrite: number;
  cost: number;
};

export type SessionAccounting = {
  usage: SessionUsage;
  context: ContextDisplay;
};

export type SessionAccountingCache = {
  read(ctx: ExtensionContext, model: ModelInfo | undefined): SessionAccounting;
  invalidate(): void;
};

export type ShellTheme = ExtensionContext["ui"]["theme"];
type FrameTheme = ShellTheme;
type FrameColor = Parameters<FrameTheme["fg"]>[0];
export type ThinkingLevel = ReturnType<ExtensionAPI["getThinkingLevel"]>;
type BorderPriority = "left" | "right";
// Shared with pi-cliproxyapi-provider. These statuses belong in the model header.
const FAST_STATUS_KEY = "cliproxyapi-fast";
const QUOTA_RESUME_STATUS_KEY = "cliproxyapi-quota-resume";
const QUOTA_WAIT_STATUS_KEY = "cliproxyapi-quota-wait";
const MODEL_HEADER_STATUS_KEYS = new Set([
  FAST_STATUS_KEY,
  QUOTA_RESUME_STATUS_KEY,
  QUOTA_WAIT_STATUS_KEY,
]);
export type LifecycleState = "ready" | "working" | "settling";

type LifecycleTimers = {
  now(): number;
  setInterval(
    callback: () => void,
    delay: number,
  ): ReturnType<typeof setInterval>;
  clearInterval(timer: ReturnType<typeof setInterval>): void;
};

export type LifecycleController = {
  readonly state: LifecycleState;
  readonly spinnerIndex: number;
  readonly timerActive: boolean;
  readonly turnStartedAt: number | undefined;
  start(): void;
  end(): void;
  settle(): void;
  reset(): void;
};

export type ActivityPhase = "thinking" | "responding" | "settling";

export type ActiveTool = {
  toolCallId: string;
  toolName: string;
  order: number;
};

export type ActivitySnapshot = {
  phase: ActivityPhase | undefined;
  turn: number | undefined;
  currentTool: ActiveTool | undefined;
  activeToolCount: number;
};

export type ActivityTracker = {
  readonly snapshot: ActivitySnapshot;
  startTurn(turnIndex: number): void;
  setPhase(phase: ActivityPhase): void;
  startTool(toolCallId: string, toolName: string): void;
  endTool(toolCallId: string): void;
  settle(): void;
  reset(): void;
};

// biome-ignore lint/suspicious/noControlCharactersInRegex: Matches ANSI SGR resets in rendered TUI lines.
const ANSI_BACKGROUND_RESET_PATTERN = /\x1b\[(?:0|49)?m/g;

export function createLifecycleController(
  onChange: () => void,
  timers: LifecycleTimers = {
    now: Date.now,
    setInterval,
    clearInterval,
  },
): LifecycleController {
  let state: LifecycleState = "ready";
  let spinnerIndex = 0;
  let spinnerTimer: ReturnType<typeof setInterval> | undefined;
  let turnStartedAt: number | undefined;

  const stopTimer = () => {
    if (spinnerTimer === undefined) return;
    timers.clearInterval(spinnerTimer);
    spinnerTimer = undefined;
  };

  const startTimer = () => {
    if (spinnerTimer !== undefined) return;
    spinnerIndex = 0;
    spinnerTimer = timers.setInterval(() => {
      spinnerIndex = (spinnerIndex + 1) % 10;
      onChange();
    }, 80);
  };

  return {
    get state() {
      return state;
    },
    get spinnerIndex() {
      return spinnerIndex;
    },
    get timerActive() {
      return spinnerTimer !== undefined;
    },
    get turnStartedAt() {
      return turnStartedAt;
    },
    start() {
      state = "working";
      turnStartedAt ??= timers.now();
      startTimer();
      onChange();
    },
    end() {
      state = "settling";
      onChange();
    },
    settle() {
      state = "ready";
      turnStartedAt = undefined;
      stopTimer();
      onChange();
    },
    reset() {
      state = "ready";
      spinnerIndex = 0;
      turnStartedAt = undefined;
      stopTimer();
      onChange();
    },
  };
}

export function createActivityTracker(onChange: () => void): ActivityTracker {
  let phase: ActivityPhase | undefined;
  let turn: number | undefined;
  let toolOrder = 0;
  const activeTools = new Map<string, ActiveTool>();

  const currentTool = (): ActiveTool | undefined => {
    let current: ActiveTool | undefined;
    for (const tool of activeTools.values()) {
      if (!current || tool.order > current.order) current = tool;
    }
    return current;
  };

  return {
    get snapshot() {
      const tool = currentTool();
      return {
        phase,
        turn,
        currentTool: tool ? { ...tool } : undefined,
        activeToolCount: activeTools.size,
      };
    },
    startTurn(turnIndex: number) {
      const nextTurn = Math.max(1, Math.floor(turnIndex) + 1);
      const changed = turn !== nextTurn || phase !== "thinking";
      turn = nextTurn;
      phase = "thinking";
      if (changed) onChange();
    },
    setPhase(nextPhase: ActivityPhase) {
      if (phase === nextPhase) return;
      phase = nextPhase;
      onChange();
    },
    startTool(toolCallId: string, toolName: string) {
      toolOrder += 1;
      activeTools.set(toolCallId, { toolCallId, toolName, order: toolOrder });
      onChange();
    },
    endTool(toolCallId: string) {
      if (!activeTools.delete(toolCallId)) return;
      onChange();
    },
    settle() {
      const changed = phase !== "settling" || activeTools.size > 0;
      phase = "settling";
      activeTools.clear();
      if (changed) onChange();
    },
    reset() {
      const changed =
        phase !== undefined || turn !== undefined || activeTools.size > 0;
      phase = undefined;
      turn = undefined;
      toolOrder = 0;
      activeTools.clear();
      if (changed) onChange();
    },
  };
}

export function formatTokens(count: number): string {
  if (count < 1000) return count.toString();
  if (count < 10000) return `${(count / 1000).toFixed(1)}k`;
  if (count < 1000000) return `${Math.round(count / 1000)}k`;
  if (count < 10000000) return `${(count / 1000000).toFixed(1)}M`;
  return `${Math.round(count / 1000000)}M`;
}

function formatCwd(cwd: string): string {
  const home = process.env.HOME || process.env.USERPROFILE;
  if (!home) return cwd;

  const resolvedCwd = resolve(cwd);
  const resolvedHome = resolve(home);
  const relativeToHome = relative(resolvedHome, resolvedCwd);
  const isInsideHome =
    relativeToHome === "" ||
    (relativeToHome !== ".." &&
      !relativeToHome.startsWith(`..${sep}`) &&
      !isAbsolute(relativeToHome));

  if (!isInsideHome) return cwd;
  return relativeToHome === "" ? "~" : `~${sep}${relativeToHome}`;
}

export function span(
  theme: FrameTheme,
  color: FrameColor,
  text: string,
): string {
  return theme.fg(color, text);
}

function separator(theme: FrameTheme, text = " · "): string {
  return span(theme, "dim", text);
}

export function thinkingLevelText(theme: FrameTheme, level: ThinkingLevel): string {
  return theme.getThinkingBorderColor(level)(level);
}

function tailToWidth(text: string, width: number): string {
  if (width <= 0) return "";
  if (visibleWidth(text) <= width) return text;

  const graphemes = Array.from(
    new Intl.Segmenter(undefined, { granularity: "grapheme" }).segment(text),
    ({ segment }) => segment,
  );
  let tail = "";

  for (let index = graphemes.length - 1; index >= 0; index -= 1) {
    const candidate = `${graphemes[index]}${tail}`;
    if (visibleWidth(candidate) > width) break;
    tail = candidate;
  }

  return tail;
}

export function compactCwd(cwd: string, width: number): string {
  if (width <= 0) return "";
  if (visibleWidth(cwd) <= width) return cwd;

  const homePrefix = cwd.startsWith(`~${sep}`) ? `~${sep}` : "";
  const rootPrefix = homePrefix === "" && cwd.startsWith(sep) ? sep : "";
  const parts = cwd.split(sep).filter((part) => part !== "" && part !== "~");
  const tail = parts.at(-1) ?? cwd;
  const marker = `${homePrefix || rootPrefix}…${sep}`;
  const markerWidth = visibleWidth(marker);

  if (markerWidth >= width) {
    return truncateToWidth(homePrefix ? `${homePrefix}…` : "…", width, "");
  }

  return `${marker}${tailToWidth(tail, width - markerWidth)}`;
}

export function editorBottomLeftText(
  theme: FrameTheme,
  cwd: string,
  width?: number,
): string {
  if (width === undefined) return ` ${span(theme, "accent", cwd)} `;
  if (width <= 0) return "";

  const horizontalPadding = width >= 2 ? 2 : 0;
  const contentWidth = width - horizontalPadding;
  const padding = horizontalPadding > 0 ? " " : "";
  return `${padding}${span(theme, "accent", compactCwd(cwd, contentWidth))}${padding}`;
}

export function editorTopLeftText(
  theme: FrameTheme,
  model: ModelInfo | undefined,
  thinking: ThinkingLevel,
  width?: number,
  fast = false,
  quotaStatus = "",
): string {
  const quotaText = sanitizePlainTerminalText(quotaStatus);
  const statusText = [
    fast ? span(theme, "warning", "fast") : "",
    quotaText ? span(theme, "warning", quotaText) : "",
  ].filter(Boolean).join(separator(theme));
  const statusSuffix = statusText ? `${separator(theme)}${statusText}` : "";
  const thinkText = `${span(theme, "muted", "think ")}${thinkingLevelText(theme, thinking)}${statusSuffix}`;
  const identity = model
    ? `${span(theme, "accent", sanitizePlainTerminalText(model.provider))}${span(
        theme,
        "dim",
        "/",
      )}${span(theme, "text", sanitizePlainTerminalText(model.id))}`
    : span(theme, "muted", "no model");

  // Unconstrained: full model identity followed by thinking and provider state.
  if (width === undefined) {
    return ` ${identity}${separator(theme)}${thinkText} `;
  }
  if (width <= 0) return "";

  // Compact the model identity first, then thinking. Keep provider state visible;
  // Fast leads the quota label so billing state survives even at tiny widths.
  const horizontalPadding = width >= 2 ? 2 : 0;
  const contentWidth = width - horizontalPadding;
  const leftPadding = horizontalPadding > 0 ? " " : "";
  const rightPadding = leftPadding;
  const sep = separator(theme);
  const sepWidth = visibleWidth(sep);
  const thinkWidth = visibleWidth(thinkText);

  if (contentWidth <= thinkWidth) {
    let compact = thinkText;
    if (statusText && contentWidth < thinkWidth) {
      const levelAndStatus = `${thinkingLevelText(theme, thinking)}${statusSuffix}`;
      compact = visibleWidth(levelAndStatus) <= contentWidth ? levelAndStatus : statusText;
    }
    return `${leftPadding}${truncateToWidth(compact, contentWidth, "")}${rightPadding}`;
  }

  const identityBudget = contentWidth - thinkWidth - sepWidth;
  if (identityBudget <= 0) {
    return `${leftPadding}${thinkText}${rightPadding}`;
  }
  const idOnly = model
    ? span(theme, "text", sanitizePlainTerminalText(model.id))
    : identity;
  const fitIdentity = (budget: number): string => {
    if (visibleWidth(identity) <= budget) return identity;
    if (visibleWidth(idOnly) <= budget) return idOnly;
    return truncateToWidth(idOnly, budget, "");
  };
  return `${leftPadding}${fitIdentity(identityBudget)}${sep}${thinkText}${rightPadding}`;
}

const CONTEXT_METER_SEGMENTS = 5;

export function contextMeterFill(
  percent: number | null,
  segments = CONTEXT_METER_SEGMENTS,
): number | null {
  if (percent === null || !Number.isFinite(percent)) return null;
  const segmentCount = Math.max(0, Math.floor(segments));
  const normalized = Math.max(0, Math.min(100, percent));
  return Math.round((normalized / 100) * segmentCount);
}

function contextColor(percent: number | null): FrameColor {
  if (percent === null) return "muted";
  if (percent > 90) return "error";
  if (percent > 70) return "warning";
  return "accent";
}

export function contextMeterText(
  theme: FrameTheme,
  context: ContextDisplay,
  segments = CONTEXT_METER_SEGMENTS,
): string {
  const segmentCount = Math.max(0, Math.floor(segments));
  const filled = contextMeterFill(context.percent, segmentCount);
  if (filled === null) return span(theme, "dim", "░".repeat(segmentCount));
  const empty = segmentCount - filled;
  const filledText =
    filled > 0
      ? span(theme, contextColor(context.percent), "█".repeat(filled))
      : "";
  const emptyText = empty > 0 ? span(theme, "dim", "░".repeat(empty)) : "";
  return `${filledText}${emptyText}`;
}

function editorTopRightContent(
  theme: FrameTheme,
  context: ContextDisplay,
  cost: number,
  options: { showCost: boolean; showLabel: boolean; showMeter: boolean },
): string {
  const contextParts: string[] = [];
  if (options.showLabel) contextParts.push(span(theme, "muted", "ctx"));
  if (options.showMeter) contextParts.push(contextMeterText(theme, context));
  contextParts.push(span(theme, contextColor(context.percent), context.text));
  const contextText = contextParts.join(" ");
  // Hide zero-cost sessions (e.g. local/offline models) instead of showing $0.000.
  if (!options.showCost || cost <= 0) return contextText;
  const costText = `${span(theme, "muted", "$")}${span(
    theme,
    "text",
    cost.toFixed(3),
  )}`;
  return `${costText}${separator(theme)}${contextText}`;
}

function fitEditorTopRightText(
  theme: FrameTheme,
  context: ContextDisplay,
  cost: number,
  width: number,
): string {
  if (width <= 0) return "";

  const horizontalPadding = width >= 2 ? 2 : 0;
  const contentWidth = width - horizontalPadding;
  const padding = horizontalPadding > 0 ? " " : "";
  const candidates = [
    editorTopRightContent(theme, context, cost, {
      showCost: true,
      showLabel: true,
      showMeter: true,
    }),
    editorTopRightContent(theme, context, cost, {
      showCost: false,
      showLabel: true,
      showMeter: true,
    }),
    editorTopRightContent(theme, context, cost, {
      showCost: false,
      showLabel: true,
      showMeter: false,
    }),
    editorTopRightContent(theme, context, cost, {
      showCost: false,
      showLabel: false,
      showMeter: false,
    }),
  ];
  const fitted = candidates.find(
    (candidate) => visibleWidth(candidate) <= contentWidth,
  );
  if (fitted !== undefined) return `${padding}${fitted}${padding}`;

  const absolute = span(
    theme,
    contextColor(context.percent),
    truncateToWidth(context.text, contentWidth, ""),
  );
  return `${padding}${absolute}${padding}`;
}

export function editorTopRightText(
  theme: FrameTheme,
  context: ContextDisplay,
  cost: number,
  width?: number,
): string {
  if (width !== undefined) {
    return fitEditorTopRightText(theme, context, cost, width);
  }
  return ` ${editorTopRightContent(theme, context, cost, {
    showCost: true,
    showLabel: true,
    showMeter: true,
  })} `;
}

export type EditorTurnInfo = {
  state: LifecycleState;
  spinnerFrame: string;
  elapsedMs?: number;
  activity?: ActivitySnapshot;
};

export type EditorBottomRightInput = {
  usage: SessionUsage;
  turn: EditorTurnInfo;
  width?: number;
};

function sessionUsageStatsText(
  theme: FrameTheme,
  usage: SessionUsage,
  includeCache = true,
): string {
  const statSpecs = [
    { label: "↑", value: usage.input, color: "accent", cache: false },
    { label: "↓", value: usage.output, color: "success", cache: false },
    { label: "R", value: usage.cacheRead, color: "muted", cache: true },
    { label: "W", value: usage.cacheWrite, color: "muted", cache: true },
  ] satisfies Array<{
    label: string;
    value: number;
    color: FrameColor;
    cache: boolean;
  }>;
  const stats: string[] = [];
  for (const stat of statSpecs) {
    if (stat.value <= 0 || (!includeCache && stat.cache)) continue;
    stats.push(
      `${span(theme, stat.color, stat.label)}${span(theme, "text", formatTokens(stat.value))}`,
    );
  }
  return stats.join(separator(theme, " "));
}

function activityIndicatorText(
  theme: FrameTheme,
  turn: EditorTurnInfo,
  options: { showCount: boolean; showTurn: boolean; showElapsed: boolean },
): string {
  if (turn.state === "ready") return "";

  const snapshot = turn.activity;
  const currentTool = snapshot?.currentTool;
  const sanitizedTool = currentTool
    ? sanitizePlainTerminalText(currentTool.toolName)
    : "";
  const phase =
    snapshot?.phase ?? (turn.state === "settling" ? "settling" : "thinking");
  const label = sanitizedTool || (currentTool ? "tool" : phase);
  const additionalTools = Math.max(0, (snapshot?.activeToolCount ?? 0) - 1);
  const countText =
    options.showCount && additionalTools > 0
      ? span(theme, "muted", ` +${additionalTools}`)
      : "";
  const primary = `${span(theme, "accent", turn.spinnerFrame)} ${span(
    theme,
    "accent",
    label,
  )}${countText}`;
  const details: string[] = [];
  if (options.showTurn && snapshot?.turn !== undefined) {
    details.push(span(theme, "muted", `t${snapshot.turn}`));
  }
  if (options.showElapsed && turn.elapsedMs !== undefined) {
    details.push(span(theme, "text", formatDuration(turn.elapsedMs)));
  }
  return [primary, ...details].join(separator(theme));
}

function joinBorderParts(theme: FrameTheme, parts: string[]): string {
  const visibleParts = parts.filter((part) => visibleWidth(part) > 0);
  if (visibleParts.length === 0) return "";
  return ` ${visibleParts.join(separator(theme))} `;
}

function fitEditorBottomRightText(
  theme: FrameTheme,
  usage: SessionUsage,
  turn: EditorTurnInfo,
  width: number,
): string {
  if (width <= 0) return "";

  const horizontalPadding = width >= 2 ? 2 : 0;
  const contentWidth = width - horizontalPadding;
  const padding = horizontalPadding > 0 ? " " : "";
  const stats = sessionUsageStatsText(theme, usage);
  const ioStats = sessionUsageStatsText(theme, usage, false);
  const activity = (options: {
    showCount: boolean;
    showTurn: boolean;
    showElapsed: boolean;
  }) => activityIndicatorText(theme, turn, options);
  const combine = (statsText: string, activityText: string) => {
    if (!statsText) return activityText;
    if (!activityText) return statsText;
    return `${statsText}${separator(theme)}${activityText}`;
  };

  const fullActivity = activity({
    showCount: true,
    showTurn: true,
    showElapsed: true,
  });
  const noCountActivity = activity({
    showCount: false,
    showTurn: true,
    showElapsed: true,
  });
  const compactActivity = activity({
    showCount: false,
    showTurn: false,
    showElapsed: true,
  });
  const baseActivity = activity({
    showCount: false,
    showTurn: false,
    showElapsed: false,
  });
  const candidates =
    turn.state === "ready"
      ? [stats, ioStats]
      : [
          combine(stats, fullActivity),
          combine(ioStats, fullActivity),
          combine(ioStats, noCountActivity),
          combine(ioStats, compactActivity),
          compactActivity,
          baseActivity,
        ];
  const fitted = candidates.find(
    (candidate) => visibleWidth(candidate) <= contentWidth,
  );
  if (fitted !== undefined) {
    return fitted === "" ? "" : `${padding}${fitted}${padding}`;
  }

  const fallback = turn.state === "ready" ? ioStats || stats : baseActivity;
  if (!fallback) return "";
  return `${padding}${truncateToWidth(fallback, contentWidth, "")}${padding}`;
}

export function editorBottomRightText(
  theme: FrameTheme,
  input: EditorBottomRightInput,
): string {
  if (input.width !== undefined) {
    return fitEditorBottomRightText(
      theme,
      input.usage,
      input.turn,
      input.width,
    );
  }
  const stats = sessionUsageStatsText(theme, input.usage);
  const activity = activityIndicatorText(theme, input.turn, {
    showCount: true,
    showTurn: true,
    showElapsed: true,
  });
  return joinBorderParts(theme, [stats, activity]);
}

// biome-ignore lint/suspicious/noControlCharactersInRegex: Removes terminal control bytes from untrusted display text.
const TERMINAL_CONTROL_PATTERN = /[\x00-\x1f\x7f]/g;

/** Strip terminal controls from untrusted text while keeping printable content. */
export function sanitizePlainTerminalText(text: string): string {
  return stripTerminalSequences(text)
    .replace(TERMINAL_CONTROL_PATTERN, " ")
    .replace(/ +/g, " ")
    .trim();
}

export function applyOuterMargin(lines: string[], width: number): string[] {
  if (width <= 0) return lines.map(() => "");
  if (width === 1) return lines.map((line) => (line ? " " : ""));

  const contentWidth = width - 2;
  return lines.map((line) => {
    if (line === "") return "";
    const content = truncateToWidth(line, contentWidth, "");
    const padding = " ".repeat(
      Math.max(0, contentWidth - visibleWidth(content)),
    );
    return ` ${content}${padding} `;
  });
}

function renderStatusFooterContent(
  theme: ShellTheme,
  statuses: Iterable<string>,
  width: number,
): string[] {
  if (width <= 0) return [];

  const statusText = Array.from(statuses)
    .filter((status) => visibleWidth(status) > 0)
    .join(separator(theme));
  if (visibleWidth(statusText) === 0) return [];
  return [truncateToWidth(statusText, width, "")];
}

export function renderStatusFooter(
  theme: ShellTheme,
  statuses: Iterable<string>,
  width: number,
): string[] {
  const contentWidth = Math.max(0, width - 2);
  return applyOuterMargin(
    renderStatusFooterContent(theme, statuses, contentWidth),
    width,
  );
}

function usageNumber(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ? value : 0;
}

function addUsage(totals: SessionUsage, usage: unknown): void {
  const value = usage as
    | {
        input?: unknown;
        output?: unknown;
        cacheRead?: unknown;
        cacheWrite?: unknown;
        cost?: { total?: unknown };
      }
    | undefined;

  totals.input += usageNumber(value?.input);
  totals.output += usageNumber(value?.output);
  totals.cacheRead += usageNumber(value?.cacheRead);
  totals.cacheWrite += usageNumber(value?.cacheWrite);
  totals.cost += usageNumber(value?.cost?.total);
}

function computeSessionUsage(ctx: ExtensionContext): SessionUsage {
  const totals: SessionUsage = {
    input: 0,
    output: 0,
    cacheRead: 0,
    cacheWrite: 0,
    cost: 0,
  };

  for (const entry of ctx.sessionManager.getEntries()) {
    if (entry.type === "usage") {
      addUsage(totals, entry.usage);
    } else if (entry.type === "message") {
      if (
        entry.message.role === "assistant" ||
        entry.message.role === "toolResult"
      ) {
        addUsage(totals, entry.message.usage);
      }
    } else if (
      (entry.type === "branch_summary" || entry.type === "compaction") &&
      entry.usage
    ) {
      addUsage(totals, entry.usage);
    }
  }

  return totals;
}

function formatDuration(elapsedMs: number): string {
  const elapsedSeconds = Math.max(0, Math.floor(elapsedMs / 1000));
  if (elapsedSeconds < 60) return `${elapsedSeconds}s`;

  const minutes = Math.floor(elapsedSeconds / 60);
  const seconds = elapsedSeconds % 60;
  if (minutes < 60) return `${minutes}m${seconds}s`;

  const hours = Math.floor(minutes / 60);
  return `${hours}h${minutes % 60}m`;
}

function formatContext(
  ctx: ExtensionContext,
  model: ModelInfo | undefined,
): ContextDisplay {
  const usage = ctx.getContextUsage();
  const contextWindow = usage?.contextWindow ?? model?.contextWindow;

  if (!contextWindow) return { text: "?", percent: null };

  const limit = formatTokens(contextWindow);
  if (!usage || usage.tokens === null) {
    return { text: `?/${limit}`, percent: null };
  }

  return {
    text: `${formatTokens(usage.tokens)}/${limit}`,
    percent: usage.percent,
  };
}

export function createSessionAccountingCache(): SessionAccountingCache {
  let cached:
    | {
        ctx: ExtensionContext;
        sessionManager: ExtensionContext["sessionManager"];
        sessionId: string;
        leafId: string | null;
        entryCount: number | undefined;
        model: ModelInfo | undefined;
        contextWindow: number | undefined;
        accounting: SessionAccounting;
      }
    | undefined;

  return {
    read(
      ctx: ExtensionContext,
      model: ModelInfo | undefined,
    ): SessionAccounting {
      const sessionManager = ctx.sessionManager;
      const sessionId = sessionManager.getSessionId();
      const leafId = sessionManager.getLeafId();
      // Pi 0.99.1 has this cheap counter at runtime, but its readonly extension
      // type omits it. Without it, the leaf still detects append-only changes.
      const entryCount = (
        sessionManager as typeof sessionManager & { getEntryCount?(): number }
      ).getEntryCount?.();
      const contextWindow = model?.contextWindow;
      if (
        cached &&
        cached.ctx === ctx &&
        cached.sessionManager === sessionManager &&
        cached.sessionId === sessionId &&
        cached.leafId === leafId &&
        cached.entryCount === entryCount &&
        cached.model === model &&
        cached.contextWindow === contextWindow
      ) {
        return cached.accounting;
      }

      cached = {
        ctx,
        sessionManager,
        sessionId,
        leafId,
        entryCount,
        model,
        contextWindow,
        accounting: {
          usage: computeSessionUsage(ctx),
          context: formatContext(ctx, model),
        },
      };
      return cached.accounting;
    },
    invalidate(): void {
      cached = undefined;
    },
  };
}

type FitBorderInput = {
  left: string;
  right: string;
  width: number;
  border: (text: string) => string;
  leftCorner: string;
  rightCorner: string;
  priority: BorderPriority;
  truncateLeft?: (width: number) => string;
  truncateRight?: (width: number) => string;
};

function fitBorder(input: FitBorderInput): string {
  const {
    left,
    right,
    width,
    border,
    leftCorner,
    rightCorner,
    priority,
    truncateLeft,
    truncateRight,
  } = input;
  if (width <= 0) return "";
  if (width === 1) return border(leftCorner);
  if (width === 2) return `${border(leftCorner)}${border(rightCorner)}`;
  if (width === 3) {
    return `${border(leftCorner)}${border("─")}${border(rightCorner)}`;
  }

  // The rails are fixed frame structure, not label padding. Reserve them
  // alongside the corners so callers' intentional label spaces stay intact.
  const innerWidth = width - 4;
  let leftText = left;
  let rightText = right;
  let leftWidth = visibleWidth(leftText);
  let rightWidth = visibleWidth(rightText);
  let minimumGap = leftWidth > 0 && rightWidth > 0 ? 1 : 0;

  const fitLeft = () => {
    const maximumWidth = Math.max(0, innerWidth - rightWidth - minimumGap);
    if (leftWidth <= maximumWidth) return;
    leftText = truncateLeft
      ? truncateLeft(maximumWidth)
      : truncateToWidth(leftText, maximumWidth, "");
    leftWidth = visibleWidth(leftText);
  };

  const fitRight = () => {
    const maximumWidth = Math.max(0, innerWidth - leftWidth - minimumGap);
    if (rightWidth <= maximumWidth) return;
    rightText = truncateRight
      ? truncateRight(maximumWidth)
      : truncateToWidth(rightText, maximumWidth, "");
    rightWidth = visibleWidth(rightText);
  };

  if (priority === "right") {
    fitLeft();
    minimumGap = leftWidth > 0 && rightWidth > 0 ? 1 : 0;
    fitRight();
  } else {
    fitRight();
    minimumGap = leftWidth > 0 && rightWidth > 0 ? 1 : 0;
    fitLeft();
  }

  const fillWidth = Math.max(0, innerWidth - leftWidth - rightWidth);
  return `${border(leftCorner)}${border("─")}${leftText}${border("─".repeat(fillWidth))}${rightText}${border("─")}${border(rightCorner)}`;
}

function frameLine(
  line: string,
  width: number,
  border: (text: string) => string,
  leftEdge = "│",
  rightEdge = "│",
): string {
  if (width <= 0) return "";
  if (width === 1) return border(leftEdge);

  const innerWidth = width - 2;
  const content =
    visibleWidth(line) > innerWidth
      ? truncateToWidth(line, innerWidth, "")
      : line;
  const padding = " ".repeat(Math.max(0, innerWidth - visibleWidth(content)));
  return `${border(leftEdge)}${content}${padding}${border(rightEdge)}`;
}

function panelLine(line: string, width: number, theme: FrameTheme): string {
  if (width <= 0) return "";
  const selectedBg = theme.getBgAnsi("selectedBg");
  const preserveBackground = (text: string) =>
    text.replace(
      ANSI_BACKGROUND_RESET_PATTERN,
      (reset) => `${reset}${selectedBg}`,
    );
  if (width === 1) {
    return theme.bg(
      "selectedBg",
      preserveBackground(truncateToWidth(line, width, "")),
    );
  }

  const contentWidth = width - 2;
  const content = truncateToWidth(line, contentWidth, "");
  const padding = " ".repeat(Math.max(0, contentWidth - visibleWidth(content)));
  return theme.bg("selectedBg", preserveBackground(` ${content}${padding} `));
}

function isEditorBorderLine(
  line: string | undefined,
  horizontalBorder: string,
  scrollDirection: "↑" | "↓",
  width: number,
): boolean {
  if (line === undefined) return false;
  if (line === horizontalBorder) return true;
  // pi-tui 0.85 colors the whole border with one ANSI wrap, while older
  // versions wrapped each cell. Strict equality fails across the two
  // styles under real themes, so compare the stripped text at equal width.
  if (
    visibleWidth(line) === width &&
    stripTerminalSequences(line) ===
      stripTerminalSequences(horizontalBorder)
  ) {
    return true;
  }
  // Uncolored plain-dash fallback (covers stripped test fixtures).
  if (
    visibleWidth(line) === width &&
    /^─+$/.test(stripTerminalSequences(line))
  ) {
    return true;
  }
  return (
    line.includes(scrollDirection) &&
    line.includes(" more ") &&
    visibleWidth(line) === width
  );
}

export type EditorShellRows = {
  theme: FrameTheme;
  width: number;
  nativeLines: string[];
  showingAutocomplete: boolean;
  topLeft: string;
  topRight: string;
  bottomLeft: string;
  bottomRight: string;
  fitBottomLeft(width: number): string;
  /** Constrained top-left fit: preserve provider state, compact model identity. */
  fitTopLeft?(width: number): string;
  /** Constrained top-right fit: preserve context, remove cost first. */
  fitTopRight?(width: number): string;
  /** Constrained bottom-right fit: preserve activity, then I/O, then cache. */
  fitBottomRight?(width: number): string;
};

/** Where the composed shell put the editor's own rows, for mouse translation. */
export type EditorShellLayout = {
  rows: string[];
  /** Autocomplete rows drawn above the frame, without the blank row after them. */
  autocompleteRows: number;
  /** Whether the editor drew its own border lines, which the frame replaced. */
  framedNativeBorders: boolean;
};

const LEADING_SGR = /^(?:\x1b\[[0-9;:]*m)+/;
const TRAILING_SGR = /(?:\x1b\[[0-9;:]*m)+$/;

/**
 * Paint with the color that an editor border line was drawn in.
 *
 * Inner editor layers recolor the native border lines, for example
 * vimify's INSERT border. The shell replaces those lines with its own
 * frame, so the frame reuses their color. Returns undefined for an uncolored
 * line.
 */
function borderPaintFromLine(
  line: string | undefined,
): ((text: string) => string) | undefined {
  if (line === undefined) return undefined;
  const open = LEADING_SGR.exec(line)?.[0];
  if (open === undefined) return undefined;
  const close = TRAILING_SGR.exec(line)?.[0] ?? "\x1b[0m";
  return (text) => `${open}${text}${close}`;
}

export function composeEditorShellRows(input: EditorShellRows): string[] {
  return layoutEditorShellRows(input).rows;
}

export function layoutEditorShellRows(
  input: EditorShellRows,
): EditorShellLayout {
  const {
    theme,
    width,
    nativeLines: renderedLines,
    showingAutocomplete,
    topLeft,
    topRight,
    bottomLeft,
    bottomRight,
    fitBottomLeft,
    fitTopLeft,
    fitTopRight,
    fitBottomRight,
  } = input;
  const border = (text: string) => theme.fg("border", text);
  const nativeWidth = Math.max(1, width - 2);
  // Single wrap matches pi-tui 0.85+ `renderTopBorder`; stripped comparison
  // in `isEditorBorderLine` keeps older per-cell borders matching too.
  const horizontalBorder = border("─".repeat(nativeWidth));
  const hasNativeBorders =
    renderedLines.length >= 2 &&
    isEditorBorderLine(renderedLines[0], horizontalBorder, "↑", nativeWidth);
  const nativeLines = hasNativeBorders ? renderedLines.slice(1) : renderedLines;
  let editorLines = hasNativeBorders ? nativeLines.slice(0, -1) : nativeLines;
  let nativeBottomBorder = hasNativeBorders ? nativeLines.at(-1) : undefined;
  let autocompleteLines: string[] = [];

  if (showingAutocomplete && hasNativeBorders) {
    const editorBottomIndex = nativeLines.findIndex((line) =>
      isEditorBorderLine(line, horizontalBorder, "↓", nativeWidth),
    );

    if (editorBottomIndex >= 0 && editorBottomIndex < nativeLines.length - 1) {
      editorLines = nativeLines.slice(0, editorBottomIndex);
      nativeBottomBorder = nativeLines[editorBottomIndex];
      autocompleteLines = nativeLines.slice(editorBottomIndex + 1);
    }
  }

  const topBorder =
    (hasNativeBorders ? borderPaintFromLine(renderedLines[0]) : undefined) ??
    border;
  const bottomBorder = borderPaintFromLine(nativeBottomBorder) ?? border;
  const rows = [
    ...autocompleteLines.map((line) => panelLine(line, width, theme)),
    ...(autocompleteLines.length > 0 ? [""] : []),
    fitBorder({
      left: topLeft,
      right: topRight,
      width,
      border: topBorder,
      leftCorner: "╭",
      rightCorner: "╮",
      priority: "right",
      truncateLeft: fitTopLeft,
      truncateRight: fitTopRight,
    }),
    ...editorLines.map((line) => frameLine(line, width, topBorder)),
    fitBorder({
      left: bottomLeft,
      right: bottomRight,
      width,
      border: bottomBorder,
      leftCorner: "╰",
      rightCorner: "╯",
      priority: "left",
      truncateLeft: fitBottomLeft,
      truncateRight: fitBottomRight,
    }),
  ];
  return {
    rows,
    autocompleteRows: autocompleteLines.length,
    framedNativeBorders: hasNativeBorders,
  };
}

/** Columns the framed row draws before the editor's own first column. */
const FRAME_LEFT_COLUMNS = 2;

/**
 * Map a mouse event on the framed editor to the coordinates the editor drew.
 *
 * The frame adds the outer margin and the left edge, and moves autocomplete
 * rows above the frame, so Pi's editor would otherwise place the caret two
 * columns to the right of the click. Without a frame (fewer than two rows),
 * the event passes through unchanged.
 *
 * @param editorRows - Rows the editor drew last, so autocomplete rows map
 *   back below its bottom border.
 */
export function translateFramedMouseEvent<
  Event extends { x: number; y: number; width: number; height: number },
>(
  event: Event,
  layout: Pick<EditorShellLayout, "autocompleteRows" | "framedNativeBorders"> & {
    framed: boolean;
    editorRows: number;
  },
): Event {
  if (!layout.framed) return event;
  const width = Math.max(1, event.width - 2 * FRAME_LEFT_COLUMNS);
  const x = event.x - FRAME_LEFT_COLUMNS;
  const above = layout.autocompleteRows;
  const offset = above > 0 ? above + 1 : 0;
  let y: number;
  if (event.y < above) {
    // Pi draws its autocomplete list below its bottom border.
    y = layout.editorRows + 2 + event.y;
  } else if (event.y < offset) {
    // The blank row between the list and the frame maps to the top border,
    // where a click focuses the editor without moving the caret.
    y = 0;
  } else {
    // Without native borders the frame adds a top row of its own.
    y = event.y - offset - (layout.framedNativeBorders ? 0 : 1);
  }
  return { ...event, x, y, width, height: Math.max(1, event.height - offset) };
}

/**
 * Global symbols survive jiti hot reloads, unlike module-local Symbol() values.
 * The frame tag exposes the logical inner factory, the instance tag marks an
 * editor that already carries the frame, and the interceptor tags retain the
 * original UI accessors so a new extension generation can recover safely.
 */
const FRAME_TAG = Symbol.for("pi-tui-shell-frame");
const FRAME_INSTANCE_TAG = Symbol.for("pi-tui-shell-frame-instance");
const EDITOR_INTERCEPTOR_TAG = Symbol.for("pi-tui-shell-editor-interceptor");
const EDITOR_GETTER_TAG = Symbol.for("pi-tui-shell-editor-getter");

type SetEditor = (factory: EditorFactory | undefined) => void;
type GetEditor = () => EditorFactory | undefined;
type TaggedEditorFactory = EditorFactory & { [FRAME_TAG]?: FrameTagPayload };
type InterceptedSetEditor = SetEditor & {
  [EDITOR_INTERCEPTOR_TAG]?: EditorInterceptorPayload;
};
type InterceptedGetEditor = GetEditor & {
  [EDITOR_GETTER_TAG]?: EditorGetterPayload;
};

interface FrameTagPayload {
  inner: EditorFactory | undefined;
}

interface EditorInterceptorPayload {
  original: SetEditor;
}

interface EditorGetterPayload {
  original: GetEditor;
}

/** State of the frame on one editor instance. */
interface FrameInstancePayload {
  ctx: ExtensionContext;
  framed: boolean;
  autocompleteRows: number;
  framedNativeBorders: boolean;
}

type FramedEditor = EditorComponent & {
  [FRAME_INSTANCE_TAG]?: FrameInstancePayload;
  handleMouse?(event: TuiMouseEvent): TuiMouseEventResult | undefined;
  isShowingAutocomplete?(): boolean;
  /** Pi's editor keeps the count of text rows it drew last. */
  renderedVisibleLineCount?: number;
};

/**
 * The factory that `getEditorComponent()` reports when no extension set one.
 * Wrappers such as vimify only wrap an existing factory, so the logical
 * chain always starts from Pi's plain editor.
 */
const plainEditorFactory: EditorFactory = (tui, theme, keybindings) =>
  new CustomEditor(tui, theme, keybindings);

/** The unframed factory behind a factory that the shell installed. */
function logicalEditorFactory(
  factory: EditorFactory | undefined,
): EditorFactory {
  const tagged = factory as TaggedEditorFactory | undefined;
  if (tagged !== undefined && FRAME_TAG in tagged) {
    return tagged[FRAME_TAG]?.inner ?? plainEditorFactory;
  }
  return factory ?? plainEditorFactory;
}

export default function piTuiShell(pi: ExtensionAPI): void {
  const spinnerFrames = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"];
  let activeTui: TUI | undefined;
  let activeModel: ModelInfo | undefined;
  let footerData: ReadonlyFooterDataProvider | undefined;
  let tuiSessionActive = false;
  let restoreEditorAccessors: (() => void) | undefined;
  const lifecycle = createLifecycleController(() => activeTui?.requestRender());
  const activity = createActivityTracker(() => activeTui?.requestRender());
  const accounting = createSessionAccountingCache();

  // ── Editor frame ───────────────────────────────────────────────────────────
  // pi-tui-shell frames whichever editor is active. The frame is the outermost
  // layer: other extensions (pi-history, vimify) wrap the logical, unframed
  // factory and patch the editor instance in place, and the shell then patches
  // that same instance last. They therefore see the editor's own rows and
  // coordinates, and Pi's layout holds the real editor, not a decorator.

  /** Render the shell frame around `innerLines` (already at the inner width). */
  function renderEditorFrame(opts: {
    ctx: ExtensionContext;
    width: number;
    innerLines: string[];
    showingAutocomplete: boolean;
  }): EditorShellLayout {
    const { ctx, width, innerLines, showingAutocomplete } = opts;
    const shellWidth = Math.max(1, width - 2);
    const theme = ctx.ui.theme;
    const thinking = pi.getThinkingLevel();
    const statuses = footerData?.getExtensionStatuses();
    const fast = statuses?.has(FAST_STATUS_KEY) ?? false;
    const quotaStatus = activeModel?.provider === "cliproxyapi"
      ? sanitizePlainTerminalText(
          statuses?.get(QUOTA_WAIT_STATUS_KEY) ||
          statuses?.get(QUOTA_RESUME_STATUS_KEY) || "",
        )
      : "";
    const topLeft = editorTopLeftText(theme, activeModel, thinking, undefined, fast, quotaStatus);

    const { context, usage } = accounting.read(ctx, activeModel);
    const minimumTopLeftWidth = visibleWidth(
      ` think ${thinking}${fast ? " · fast" : ""}${quotaStatus ? ` · ${quotaStatus}` : ""} `,
    );
    const topRightBudget = Math.max(0, shellWidth - 3 - minimumTopLeftWidth);
    const topRight = editorTopRightText(
      theme,
      context,
      usage.cost,
      topRightBudget,
    );

    const cwd = sanitizePlainTerminalText(
      formatCwd(ctx.sessionManager.getCwd()),
    );
    const bottomLeft = editorBottomLeftText(theme, cwd);
    const elapsedMs =
      lifecycle.state !== "ready" && lifecycle.turnStartedAt !== undefined
        ? Date.now() - lifecycle.turnStartedAt
        : undefined;
    const turn: EditorTurnInfo = {
      state: lifecycle.state,
      spinnerFrame: spinnerFrames[lifecycle.spinnerIndex] ?? spinnerFrames[0],
      elapsedMs,
      activity: activity.snapshot,
    };
    const bottomRight = editorBottomRightText(theme, { usage, turn });

    const layout = layoutEditorShellRows({
      theme,
      width: shellWidth,
      nativeLines: innerLines,
      showingAutocomplete,
      topLeft,
      topRight,
      bottomLeft,
      bottomRight,
      fitBottomLeft: (maximumWidth) =>
        editorBottomLeftText(theme, cwd, maximumWidth),
      fitTopLeft: (maximumWidth) =>
        editorTopLeftText(theme, activeModel, thinking, maximumWidth, fast, quotaStatus),
      fitTopRight: (maximumWidth) =>
        editorTopRightText(theme, context, usage.cost, maximumWidth),
      fitBottomRight: (maximumWidth) =>
        editorBottomRightText(theme, { usage, turn, width: maximumWidth }),
    });
    return { ...layout, rows: applyOuterMargin(layout.rows, width) };
  }

  /**
   * Frame an editor instance in place: its `render` draws the shell around
   * the rows that the inner layers produced, and its `handleMouse` maps
   * clicks back to those rows. Idempotent through `FRAME_INSTANCE_TAG`, so a
   * factory that returns a cached instance is not framed twice.
   */
  function frameEditor(
    editor: FramedEditor,
    ctx: ExtensionContext,
    tui: TUI,
  ): FramedEditor {
    activeTui = tui;
    const existing = editor[FRAME_INSTANCE_TAG];
    if (existing !== undefined) {
      existing.ctx = ctx;
      return editor;
    }
    const state: FrameInstancePayload = {
      ctx,
      framed: false,
      autocompleteRows: 0,
      framedNativeBorders: false,
    };
    editor[FRAME_INSTANCE_TAG] = state;

    const render = editor.render.bind(editor);
    editor.render = (width: number): string[] => {
      const shellWidth = Math.max(1, width - 2);
      const nativeWidth = Math.max(1, shellWidth - 2);
      // Inner layers (vimify INSERT) may swap this color while they draw;
      // the frame then takes the color of the border lines they drew.
      editor.borderColor = (text: string) =>
        state.ctx.ui.theme.fg("border", text);
      const lines = render(nativeWidth);
      if (lines.length < 2) {
        state.framed = false;
        return applyOuterMargin(lines, width);
      }
      const layout = renderEditorFrame({
        ctx: state.ctx,
        width,
        innerLines: lines,
        showingAutocomplete: editor.isShowingAutocomplete?.() ?? false,
      });
      state.framed = true;
      state.autocompleteRows = layout.autocompleteRows;
      state.framedNativeBorders = layout.framedNativeBorders;
      return layout.rows;
    };

    const handleMouse = editor.handleMouse?.bind(editor);
    if (handleMouse !== undefined) {
      editor.handleMouse = (event: TuiMouseEvent) =>
        handleMouse(
          translateFramedMouseEvent(event, {
            ...state,
            editorRows: editor.renderedVisibleLineCount ?? 0,
          }),
        );
    }
    return editor;
  }

  pi.on("model_select", (event) => {
    activeModel = event.model;
    accounting.invalidate();
    activeTui?.requestRender();
  });

  pi.on("thinking_level_select", () => {
    activeTui?.requestRender();
  });

  pi.on("turn_start", (event) => {
    if (!tuiSessionActive) return;
    activity.startTurn(event.turnIndex);
  });

  pi.on("message_start", (event) => {
    if (!tuiSessionActive || event.message.role !== "assistant") return;
    activity.setPhase("responding");
  });

  pi.on("message_update", (event) => {
    if (!tuiSessionActive || event.message.role !== "assistant") return;
    activity.setPhase("responding");
  });

  pi.on("tool_execution_start", (event) => {
    if (!tuiSessionActive) return;
    activity.startTool(event.toolCallId, event.toolName);
  });

  pi.on("tool_execution_end", (event) => {
    if (!tuiSessionActive) return;
    activity.endTool(event.toolCallId);
  });

  pi.on("message_end", () => {
    accounting.invalidate();
  });

  pi.on("turn_end", () => {
    accounting.invalidate();
  });

  pi.on("session_compact", () => {
    accounting.invalidate();
  });

  pi.on("session_tree", () => {
    accounting.invalidate();
  });

  pi.on("agent_start", (_event, ctx) => {
    if (!tuiSessionActive) return;
    activeModel = ctx.model;
    activity.setPhase("thinking");
    lifecycle.start();
  });

  pi.on("agent_end", (_event, ctx) => {
    if (!tuiSessionActive) return;
    activeModel = ctx.model;
    accounting.invalidate();
    activity.settle();
    lifecycle.end();
  });

  pi.on("agent_settled", (_event, ctx) => {
    if (!tuiSessionActive) return;
    activeModel = ctx.model;
    activity.reset();
    lifecycle.settle();
  });

  pi.on("session_shutdown", () => {
    restoreEditorAccessors?.();
    tuiSessionActive = false;
    footerData = undefined;
    activeTui = undefined;
    lifecycle.reset();
    activity.reset();
    accounting.invalidate();
    activeModel = undefined;
  });

  pi.on("session_start", (_event, ctx) => {
    footerData = undefined;
    accounting.invalidate();
    tuiSessionActive = ctx.mode === "tui";
    if (!tuiSessionActive) {
      restoreEditorAccessors?.();
      activeTui = undefined;
      lifecycle.reset();
      activity.reset();
      activeModel = undefined;
      return;
    }

    // Frame every editor install at install time, then pre-frame the current
    // editor ahead of the first paint. Both run before any await: vimify
    // wraps the logical factory from a timer that it starts in its own
    // `session_start`, and it needs this getter in place by then.
    // resources_discover re-affirms the frame afterward.
    installEditorAccessors(ctx);
    installFramedEditor(ctx);
    activeTui = undefined;
    lifecycle.reset();
    activity.reset();
    activeModel = ctx.model;
    ctx.ui.setWorkingVisible(false);
    ctx.ui.setFooter((tui, theme, provider) => {
      activeTui = tui;
      footerData = provider;
      return {
        render(width: number): string[] {
          const statuses = [...provider.getExtensionStatuses()]
            .filter(([key]) => !MODEL_HEADER_STATUS_KEYS.has(key))
            .map(([, text]) => text);
          return renderStatusFooter(
            theme,
            statuses,
            width,
          );
        },
        invalidate(): void {},
      } satisfies Component;
    });
  });

  /**
   * Wrap a factory so that every editor it builds is framed last.
   *
   * The logical factory is unwrapped first, so a factory that the shell
   * framed before is never framed twice.
   */
  function createFramedEditorFactory(
    candidate: EditorFactory | undefined,
    ctx: ExtensionContext,
  ): TaggedEditorFactory {
    const base =
      (candidate as TaggedEditorFactory | undefined)?.[FRAME_TAG]?.inner ??
      candidate;
    const factory: TaggedEditorFactory = (tui, theme, keybindings) => {
      const editor = (base ?? plainEditorFactory)(tui, theme, keybindings);
      return frameEditor(editor, ctx, tui);
    };
    factory[FRAME_TAG] = { inner: base };
    return factory;
  }

  /**
   * Patch `ctx.ui.setEditorComponent` and `ctx.ui.getEditorComponent`.
   *
   * The setter frames every factory that an extension installs, so no
   * unframed editor is ever painted. The getter reports the logical, unframed
   * factory, or Pi's plain editor factory when none is set. Wrappers that
   * compose the current factory (pi-history, vimify) therefore build on an
   * unframed editor, and the frame stays the outermost layer. Guarded so that
   * repeated `session_start`s do not stack wrappers on the same `ctx.ui`.
   */
  function installEditorAccessors(ctx: ExtensionContext): void {
    restoreEditorAccessors?.();

    const ui = ctx.ui as {
      setEditorComponent: InterceptedSetEditor;
      getEditorComponent: InterceptedGetEditor;
    };
    const currentSetter = ui.setEditorComponent;
    const originalSet =
      currentSetter[EDITOR_INTERCEPTOR_TAG]?.original ?? currentSetter;
    const wrappedSet = ((factory: EditorFactory | undefined) => {
      originalSet(createFramedEditorFactory(factory, ctx));
    }) as InterceptedSetEditor;
    wrappedSet[EDITOR_INTERCEPTOR_TAG] = { original: originalSet };

    const currentGetter = ui.getEditorComponent;
    const originalGet =
      currentGetter[EDITOR_GETTER_TAG]?.original ?? currentGetter;
    const wrappedGet = (() =>
      logicalEditorFactory(originalGet())) as InterceptedGetEditor;
    wrappedGet[EDITOR_GETTER_TAG] = { original: originalGet };

    ui.setEditorComponent = wrappedSet;
    ui.getEditorComponent = wrappedGet;

    restoreEditorAccessors = () => {
      if (ui.setEditorComponent === wrappedSet) {
        ui.setEditorComponent = originalSet as InterceptedSetEditor;
      }
      if (ui.getEditorComponent === wrappedGet) {
        ui.getEditorComponent = originalGet as InterceptedGetEditor;
      }
      restoreEditorAccessors = undefined;
    };
  }

  /**
   * Install the framed factory for the current logical factory. Called from
   * both `session_start` and `resources_discover`.
   *
   * Pi paints the editor on a deferred render (`process.nextTick`, then a
   * coalesced `setTimeout`), while `session_start` runs inside the microtask
   * chain of `bindExtensions`, ahead of that paint. Installing the frame in
   * `session_start` puts it in place before the first paint, so the unframed
   * default editor never flashes. `resources_discover` runs it again after
   * every `session_start`; the `FRAME_TAG` keeps both calls idempotent.
   */
  function installFramedEditor(ctx: ExtensionContext): void {
    ctx.ui.setEditorComponent(ctx.ui.getEditorComponent());
  }

  pi.on("resources_discover", (_event, ctx) => {
    if (!tuiSessionActive) return;
    installFramedEditor(ctx);
  });
}
