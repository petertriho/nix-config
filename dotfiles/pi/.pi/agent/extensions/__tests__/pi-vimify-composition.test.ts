import assert from "node:assert/strict";
import test from "node:test";
import {
	CustomEditor,
	type ExtensionAPI,
	type ExtensionContext,
} from "@earendil-works/pi-coding-agent";
import type {
	AutocompleteProvider,
	EditorComponent,
	EditorTheme,
	TUI,
	TuiMouseEvent,
} from "@earendil-works/pi-tui";
import { stripTerminalSequences, visibleWidth } from "@earendil-works/pi-tui";
import { createJiti } from "jiti";
import { KeybindingsManager } from "../node_modules/@earendil-works/pi-coding-agent/dist/core/keybindings.js";
import {
	getEditorTheme,
	initTheme,
	theme,
} from "../node_modules/@earendil-works/pi-coding-agent/dist/modes/interactive/theme/theme.js";
import piHistory, {
	type PiHistoryDependencies,
	type PiHistoryStoreLike,
} from "../pi-history/index.ts";
import type { PromptItem } from "../pi-history/model.ts";
import piTuiShell from "../pi-tui-shell.ts";

// Node refuses to strip types under node_modules, and pi-vimify ships its
// TypeScript sources, so they load through jiti, as Pi loads them.
const jiti = createJiti(import.meta.url);
const vimifyPrompt = await jiti.import<
	typeof import("pi-vimify/src/prompt-editor.ts")
>("pi-vimify/src/prompt-editor.ts");
const vimifyConfig = await jiti.import<typeof import("pi-vimify/src/config.ts")>(
	"pi-vimify/src/config.ts",
);
const vimifyRows = await jiti.import<typeof import("pi-vimify/src/rows.ts")>(
	"pi-vimify/src/rows.ts",
);

initTheme("dark");

type EditorFactory = (
	tui: TUI,
	theme: EditorTheme,
	keybindings: KeybindingsManager,
) => EditorComponent;
type EventHandler = (...args: unknown[]) => unknown;

const FRAME_TAG = Symbol.for("pi-tui-shell-frame");
const HISTORY_INSTANCE = Symbol.for("pi-history/editor-instance");
const VIMIFY_TAG = Symbol.for("vimify.editor");
const WIDTH = 40;
const LEADING_SGR = /^(?:\x1b\[[0-9;:]*m)+/;

/** The escape sequences that start `line`, which give its color. */
function openingSgr(line: string | undefined): string {
	return LEADING_SGR.exec(line ?? "")?.[0] ?? "";
}

/** Let timers that were started with no delay run. */
function tick(): Promise<void> {
	return new Promise((resolve) => setTimeout(resolve, 0));
}

function emit(
	handlers: Map<string, EventHandler[]>,
	event: string,
	...args: unknown[]
): void {
	for (const handler of handlers.get(event) ?? []) handler(...args);
}

function fakeTui(): TUI {
	return {
		terminal: { rows: 24, columns: WIDTH },
		requestRender() {},
		getPrimaryScrollView: () => undefined,
	} as unknown as TUI;
}

/**
 * Pi's editor slot, with the shell and the real pi-vimify prompt installed in
 * the order that Pi gives them.
 *
 * pi-vimify is a package, so its `session_start` handler runs first. The
 * handler starts a timer, and the prompt is installed when the timer fires,
 * after the `session_start` handlers of the local extensions. Pi does not
 * sort those, so `historyFirst` picks their order.
 *
 * @param options.before - A factory that another extension installed earlier.
 * @param options.history - When given, pi-history is loaded with these
 *   dependencies.
 */
async function compose(
	options: {
		before?: EditorFactory;
		history?: PiHistoryDependencies;
		historyFirst?: boolean;
	} = {},
) {
	const { before, history, historyFirst = false } = options;
	let configured: EditorFactory | undefined = before;
	const ui = {
		setEditorComponent(factory: EditorFactory | undefined) {
			configured = factory;
		},
		getEditorComponent: () => configured,
		setWorkingVisible() {},
		setFooter() {},
		setWidget() {},
		notify() {},
		theme,
	};
	const ctx = {
		mode: "tui",
		cwd: "/repo",
		ui,
		model: undefined,
		getContextUsage: () => undefined,
		sessionManager: {
			getCwd: () => "/repo",
			getSessionDir: () => `/tmp/pi-vimify-composition-${process.pid}-missing`,
			getSessionFile: () => undefined,
			getSessionName: () => undefined,
			getSessionId: () => "composition",
			getLeafId: () => null,
			getEntryCount: () => 0,
			getEntries: () => [],
			getBranch: () => [],
		},
	} as unknown as ExtensionContext;

	const on =
		(handlers: Map<string, EventHandler[]>) =>
		(event: string, handler: EventHandler) => {
			handlers.set(event, [...(handlers.get(event) ?? []), handler]);
		};
	const shellHandlers = new Map<string, EventHandler[]>();
	piTuiShell({
		on: on(shellHandlers),
		getThinkingLevel: () => "off",
	} as unknown as ExtensionAPI);
	const historyHandlers = new Map<string, EventHandler[]>();
	if (history !== undefined) {
		piHistory(
			{
				on: on(historyHandlers),
				registerCommand() {},
			} as unknown as ExtensionAPI,
			history,
		);
	}
	const local = historyFirst
		? [historyHandlers, shellHandlers]
		: [shellHandlers, historyHandlers];

	// What pi-vimify's `session_start` handler does, with its default settings.
	const config = vimifyConfig.readConfig({});
	setTimeout(() => {
		vimifyPrompt.installPromptEntry(ui, () => {}, {
			keys: config.keys.prompt,
			shiftwidth: config.shiftwidth,
			textwidth: config.textwidth,
			autowrap: config.autowrap,
			smartcase: config.smartcase,
			style: vimifyRows.themed(theme),
			borderTop: vimifyPrompt.borderPaint(theme, "top", config.insertBorder.top),
			borderBottom: vimifyPrompt.borderPaint(
				theme,
				"bottom",
				config.insertBorder.bottom,
			),
		});
	}, 0);
	// The local handlers are not awaited: their editor layers must be in place
	// before their first await.
	for (const handlers of local) {
		emit(handlers, "session_start", { type: "session_start" }, ctx);
	}
	await tick();
	emit(shellHandlers, "resources_discover", { type: "resources_discover" }, ctx);

	/**
	 * Build the editor as Pi does: Pi copies the `editorPaddingX` setting,
	 * 0 by default, into a custom editor.
	 */
	const build = (paddingX = 0) => {
		const factory = configured;
		assert.ok(factory);
		const editor = factory(fakeTui(), getEditorTheme(), new KeybindingsManager());
		(editor as EditorComponent & { setPaddingX?(padding: number): void })
			.setPaddingX?.(paddingX);
		return editor;
	};
	return {
		ui,
		config,
		configured: () => configured,
		build,
		shutdown: () => {
			for (const handlers of local) {
				emit(handlers, "session_shutdown", { type: "session_shutdown" }, ctx);
			}
		},
	};
}

function type(editor: EditorComponent, text: string): void {
	for (const character of text) editor.handleInput(character);
}

/**
 * The column of the first cell that `open` paints in `row`, and the text of
 * all cells that it paints before `close`. Both are SGR or APC sequences.
 */
function painted(
	row: string,
	open: string,
	close: string,
): { column: number; text: string } {
	let active = false;
	let column = -1;
	let text = "";
	let cell = 0;
	for (const [, sequence, character] of row.matchAll(
		/(\x1b\[[0-9;:]*m|\x1b_[^\x07]*\x07)|([^\x1b])/gu,
	)) {
		if (sequence !== undefined) {
			if (sequence === open) active = true;
			else if (sequence === close) active = false;
			continue;
		}
		if (active) {
			if (column < 0) column = cell;
			text += character;
		}
		cell += visibleWidth(character ?? "");
	}
	return { column, text };
}

function frameRows(rows: string[]): string[] {
	return rows.filter((row) => /[╭╮╰╯]/.test(stripTerminalSequences(row)));
}

function click(x: number, y: number, height: number): TuiMouseEvent {
	return {
		type: "click",
		button: "left",
		x,
		y,
		screenX: x,
		screenY: 20 + y,
		width: WIDTH,
		height,
		shift: false,
		alt: false,
		ctrl: false,
	} as TuiMouseEvent;
}

test("the shell frames the vimify prompt once, as the outermost layer", async () => {
	const composition = await compose();

	// The getter reports the logical factory: vimify's, never the frame.
	const logical = composition.ui.getEditorComponent();
	assert.equal(typeof logical, "function");
	assert.equal(VIMIFY_TAG in (logical as object), true);
	assert.equal(FRAME_TAG in (logical as object), false);
	assert.equal(FRAME_TAG in (composition.configured() as object), true);

	const editor = composition.build();
	// Both layers patch Pi's editor in place, so Pi's layout holds the editor.
	assert.equal(editor instanceof CustomEditor, true);
	const rows = editor.render(WIDTH);
	assert.equal(frameRows(rows).length, 2);
	assert.match(stripTerminalSequences(rows[0] ?? ""), /^ ╭─/);
	assert.match(stripTerminalSequences(rows.at(-1) ?? ""), /^ ╰─/);
	for (const row of rows) assert.equal(visibleWidth(row), WIDTH);

	// Installing the logical factory again keeps a single frame.
	composition.ui.setEditorComponent(composition.ui.getEditorComponent());
	assert.equal(frameRows(composition.build().render(WIDTH)).length, 2);

	composition.shutdown();
});

test("an earlier factory stays the base under vimify and the frame", async () => {
	let built: EditorComponent | undefined;
	// A factory that reuses its editor must not gain a second frame.
	const before: EditorFactory = (tui, editorTheme, keybindings) => {
		built ??= new CustomEditor(tui, editorTheme, keybindings);
		return built;
	};
	const composition = await compose({ before });

	const editor = composition.build();
	assert.equal(editor, built);
	assert.equal(composition.build(), built);
	assert.equal(frameRows(editor.render(WIDTH)).length, 2);

	composition.shutdown();
});

test("the frame takes vimify's INSERT border color and the theme's in NORMAL", async () => {
	const composition = await compose();
	const editor = composition.build();
	const insertTop = openingSgr(
		vimifyPrompt.borderPaint(
			theme,
			"top",
			composition.config.insertBorder.top,
		)("─"),
	);
	const insertBottom = openingSgr(
		vimifyPrompt.borderPaint(
			theme,
			"bottom",
			composition.config.insertBorder.bottom,
		)("─"),
	);
	const border = openingSgr(theme.fg("border", "─"));
	assert.notEqual(insertTop, border);

	// The prompt starts in INSERT.
	const inserting = editor.render(WIDTH);
	assert.equal(openingSgr(inserting[0]?.trimStart()), insertTop);
	assert.equal(openingSgr(inserting[1]?.trimStart()), insertTop);
	assert.equal(openingSgr(inserting.at(-1)?.trimStart()), insertBottom);

	editor.handleInput("\x1b");
	const normal = editor.render(WIDTH);
	assert.equal(openingSgr(normal[0]?.trimStart()), border);
	assert.equal(openingSgr(normal.at(-1)?.trimStart()), border);

	composition.shutdown();
});

for (const paddingX of [0, 1]) {
	// The outer margin and the frame edge, then Pi's left padding.
	const textColumn = 2 + paddingX;

	test(`a Visual selection is painted on the framed text it covers (padding ${paddingX})`, async () => {
		const composition = await compose();
		const editor = composition.build(paddingX);
		type(editor, "hello world");
		editor.handleInput("\x1b");
		// Select "hello". The cursor stays on its last character, which keeps
		// the selection paint under Pi's fake cursor.
		type(editor, "0vllll");

		const rows = editor.render(WIDTH);
		const row = rows.find((line) =>
			stripTerminalSequences(line).includes("hello"),
		);
		assert.ok(row);
		const plain = stripTerminalSequences(row);
		assert.equal(visibleWidth(plain.slice(0, plain.indexOf("hello"))), textColumn);
		assert.deepEqual(
			painted(row, theme.getBgAnsi("selectedBg"), "\x1b[49m"),
			{ column: textColumn, text: "hello" },
		);
		assert.deepEqual(painted(row, "\x1b_pi:fc\x07", "\x1b_pi:/fc\x07"), {
			column: textColumn + 4,
			text: "o",
		});

		composition.shutdown();
	});

	test(`a click on the framed prompt moves the caret to the cell under it (padding ${paddingX})`, async () => {
		const composition = await compose();
		const editor = composition.build(paddingX) as EditorComponent & {
			handleMouse(event: TuiMouseEvent): unknown;
			getCursor(): { line: number; col: number };
		};
		type(editor, "hello world");
		editor.handleInput("\x1b");
		const rows = editor.render(WIDTH);

		// "w" is the seventh character.
		editor.handleMouse(click(textColumn + 6, 1, rows.length));
		assert.deepEqual(editor.getCursor(), { line: 0, col: 6 });

		composition.shutdown();
	});
}

test("a click on an autocomplete row above the frame picks that item", async () => {
	const composition = await compose();
	const editor = composition.build() as EditorComponent & {
		handleMouse(event: TuiMouseEvent): unknown;
		setAutocompleteProvider(provider: AutocompleteProvider): void;
		isShowingAutocomplete(): boolean;
	};
	const items = ["alpha", "beta", "gamma"].map((value) => ({
		value,
		label: value,
	}));
	editor.setAutocompleteProvider({
		async getSuggestions(lines, line, col) {
			const before = (lines[line] ?? "").slice(0, col);
			return before.startsWith("/") ? { items, prefix: before } : null;
		},
		applyCompletion(_lines, _line, _col, item) {
			const text = `/${item.value} `;
			return { lines: [text], cursorLine: 0, cursorCol: text.length };
		},
	});
	type(editor, "/");
	await tick();
	assert.equal(editor.isShowingAutocomplete(), true);

	const rows = editor.render(WIDTH);
	const top = rows.findIndex((row) => stripTerminalSequences(row).includes("╭"));
	// The list, then one blank row, then the frame.
	assert.ok(top >= items.length + 1);
	const betaRow = rows.findIndex((row) =>
		stripTerminalSequences(row).includes("beta"),
	);
	assert.ok(betaRow >= 0 && betaRow < top - 1);

	editor.handleMouse(click(4, betaRow, rows.length));
	assert.equal(editor.getText(), "/beta ");
	assert.equal(editor.isShowingAutocomplete(), false);

	composition.shutdown();
});

/** Prompt history and stashes in memory. */
class MemoryStore implements PiHistoryStoreLike {
	readonly stashed: string[] = [];
	private readonly stashes: PromptItem[] = [];

	insertStash(text: string, cwd: string): number {
		this.stashed.push(text);
		const id = this.stashed.length;
		this.stashes.unshift({ kind: "stash", id, text, cwd, timestamp: id });
		return id;
	}
	listStashes(cwd: string): PromptItem[] {
		return this.stashes.filter((item) => item.cwd === cwd);
	}
	deleteStash(): boolean {
		return true;
	}
	mutateForApply() {
		return { autoStashed: false, popped: false };
	}
	listHistory(cwd: string): PromptItem[] {
		return [{ kind: "history", id: "h", text: "from history", cwd, timestamp: 1 }];
	}
	getIndexState() {
		return { active: false, warnings: [], productive: false };
	}
	subscribe() {
		return () => {};
	}
	refreshHistory(): Promise<void> {
		return Promise.resolve();
	}
	close(): Promise<void> {
		return Promise.resolve();
	}
}

for (const historyFirst of [false, true]) {
	test(`pi-history sits under vimify, which decides who gets ctrl+r (${historyFirst ? "history" : "shell"} first)`, async () => {
		// Record each layer that replaces the editor's input handler.
		const layers: Array<(data: string) => void> = [];
		const before: EditorFactory = (tui, editorTheme, keybindings) => {
			const editor = new CustomEditor(tui, editorTheme, keybindings);
			let current = editor.handleInput.bind(editor);
			Object.defineProperty(editor, "handleInput", {
				configurable: true,
				get: () => current,
				set: (next: (data: string) => void) => {
					layers.push(next);
					current = next;
				},
			});
			return editor;
		};
		const store = new MemoryStore();
		let historyPickers = 0;
		const composition = await compose({
			before,
			historyFirst,
			history: {
				createStore: () => store,
				openStashPicker: async () => null,
				openHistoryPicker: async (_ctx, query) => {
					historyPickers += 1;
					return { item: query()[0]!, action: "apply" };
				},
			},
		});
		const editor = composition.build() as EditorComponent & {
			[HISTORY_INSTANCE]?: { handleInput: (data: string) => void };
		};

		// One pi-history layer, then one vimify layer over it.
		assert.equal(layers.length, 2);
		assert.equal(layers[0], editor[HISTORY_INSTANCE]?.handleInput);
		assert.equal(layers[1], editor.handleInput);
		assert.equal(VIMIFY_TAG in (composition.ui.getEditorComponent() as object), true);

		// NORMAL: ctrl+r is vimify redo, and the picker stays closed.
		type(editor, "abc");
		editor.handleInput("\x1b");
		editor.handleInput("u");
		assert.equal(editor.getText(), "");
		editor.handleInput("\x12");
		await tick();
		assert.equal(editor.getText(), "abc");
		assert.equal(historyPickers, 0);

		// ctrl+s stashes in NORMAL.
		editor.handleInput("\x13");
		await tick();
		assert.deepEqual(store.stashed, ["abc"]);
		assert.equal(editor.getText(), "");

		// ctrl+s stashes in INSERT.
		editor.handleInput("i");
		type(editor, "xyz");
		editor.handleInput("\x13");
		await tick();
		assert.deepEqual(store.stashed, ["abc", "xyz"]);
		assert.equal(editor.getText(), "");

		// INSERT: ctrl+r reaches pi-history and opens the picker.
		editor.handleInput("\x12");
		await tick();
		assert.equal(historyPickers, 1);
		assert.equal(editor.getText(), "from history");

		// REPLACE passes ctrl+r on too.
		editor.handleInput("\x1b");
		editor.handleInput("R");
		editor.handleInput("\x12");
		await tick();
		assert.equal(historyPickers, 2);

		composition.shutdown();
	});
}
