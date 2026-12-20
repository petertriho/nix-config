import type { Sheet, SheetKey, SheetRow, SheetSection } from '../types'
import { OMITTED, TEMPLATE } from './defaults'
import { ALIASES, CHORD, COMMANDS, CONTEXT_SECTIONS, EVERYDAY_SECTIONS, PROMPT_CONTEXTS, ROWS, VIM_SECTIONS } from './rows'
import type { Part, RowSpec } from './rows'

const MODIFIERS: Readonly<Record<string, string>> = {
  ctrl: 'ctrl', control: 'ctrl',
  alt: 'meta', opt: 'meta', option: 'meta', meta: 'meta',
  shift: 'shift',
  cmd: 'cmd', command: 'cmd', super: 'cmd', win: 'cmd',
}
const MODIFIER_ORDER = ['ctrl', 'meta', 'shift', 'cmd'] as const
const SHORT_MODIFIERS: Readonly<Record<string, string>> = { ctrl: 'C-', meta: 'M-', shift: 'S-', cmd: 'Cmd-' }
const KEY_ALIASES: Readonly<Record<string, string>> = { esc: 'escape', return: 'enter' }
const SHORT_KEYS: Readonly<Record<string, string>> = {
  escape: 'Esc', enter: 'Enter', tab: 'Tab', space: 'Space', backspace: 'Bksp', delete: 'Del',
  up: '↑', down: '↓', left: '←', right: '→',
  pageup: 'PgUp', pagedown: 'PgDn', home: 'Home', end: 'End', wheelup: 'Wheel↑', wheeldown: 'Wheel↓',
}

// Claude Code always reads these as Enter, Escape, Tab, or Backspace, or never gets them.
const NEVER_BOUND = new Set(['ctrl+m', 'ctrl+[', 'ctrl+i', 'ctrl+h', 'capslock'])
// Interrupt and exit are built in. An entry for them in the Global context has no effect.
const BUILT_IN = new Set(['ctrl+c', 'ctrl+d'])

const splitStep = (step: string): { names: string[]; key: string } => {
  // The key itself can be a plus sign, as in ctrl++.
  const cut = step.endsWith('+') ? step.length - 1 : step.lastIndexOf('+') + 1
  return { names: cut === 0 ? [] : step.slice(0, cut - 1).split('+'), key: step.slice(cut) }
}

/** One spelling for each key. Undefined when a modifier is misspelled: Claude Code ignores that entry. */
export const normalizeKey = (raw: string): string | undefined => {
  const steps = raw.trim().toLowerCase().split(/\s+/).map(step => {
    const { names, key } = splitStep(step)
    const modifiers = names.map(name => MODIFIERS[name])
    if (key === '' || modifiers.includes(undefined)) return undefined
    return [...MODIFIER_ORDER.filter(name => modifiers.includes(name)), KEY_ALIASES[key] ?? key].join('+')
  })
  return steps.includes(undefined) ? undefined : steps.join(' ')
}

/** The tmux notation of a normalized key: C-x C-k, M-p, S-Tab, G. */
export const shortKey = (normalized: string): string =>
  normalized.split(' ').map(step => {
    const { names, key } = splitStep(step)
    if (names.length === 1 && names[0] === 'shift' && /^[a-z]$/.test(key)) return key.toUpperCase()
    return names.map(name => SHORT_MODIFIERS[name] ?? '').join('') + (SHORT_KEYS[key] ?? key)
  }).join(' ')

/** Key to action, for each context. */
type Keymap = Map<string, Map<string, string>>

const contextOf = (keymap: Keymap, context: string): Map<string, string> => {
  const found = keymap.get(context) ?? new Map<string, string>()
  keymap.set(context, found)
  return found
}

const defaultKeymap = (): Keymap => {
  const keymap: Keymap = new Map()
  for (const bindings of [TEMPLATE, OMITTED]) {
    for (const [context, keys] of Object.entries(bindings)) {
      for (const [key, action] of Object.entries(keys)) contextOf(keymap, context).set(normalizeKey(key) ?? key, action)
    }
  }
  return keymap
}

const DEFAULTS: Keymap = defaultKeymap()

const isCommand = (action: string): boolean => /^command:./.test(action)

/** The parts of the table for each action. */
const PARTS = new Map<string, Part[]>()
for (const part of ROWS.flatMap(row => row.parts)) {
  if (part.action !== undefined) PARTS.set(part.action, [...(PARTS.get(part.action) ?? []), part])
}

const partsOf = (action: string): readonly Part[] => PARTS.get(action) ?? []

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value)

type Entry = { context: string; key: string; action: string | null }

const parseEntries = (text: string): Entry[] => {
  const parsed: unknown = JSON.parse(text)
  const blocks = isRecord(parsed) ? parsed.bindings : undefined
  if (!Array.isArray(blocks)) throw new Error('"bindings" is not an array')
  return blocks.flatMap((block: unknown): Entry[] => {
    if (!isRecord(block) || typeof block.context !== 'string' || !isRecord(block.bindings)) return []
    const context = block.context
    return Object.entries(block.bindings).flatMap(([raw, action]): Entry[] => {
      const key = normalizeKey(raw)
      if (key === undefined || NEVER_BOUND.has(key) || (context === 'Global' && BUILT_IN.has(key))) return []
      return typeof action === 'string' || action === null ? [{ context, key, action }] : []
    })
  })
}

type Merged = {
  keymap: Keymap
  /** Entries with an action that the table does not know. Claude Code can ignore them, so the default stays too. */
  unknown: Keymap
}

const merge = (entries: readonly Entry[]): Merged => {
  const keymap = defaultKeymap()
  const unknown: Keymap = new Map()
  for (const { context, key, action } of entries) {
    contextOf(unknown, context).delete(key)
    if (action === null) contextOf(keymap, context).delete(key)
    else if (PARTS.has(action) || isCommand(action)) contextOf(keymap, context).set(key, action)
    else contextOf(unknown, context).set(key, action)
  }
  return { keymap, unknown }
}

const isDefault = (context: string, key: string, action: string): boolean =>
  DEFAULTS.get(context)?.get(key) === action

const isPromptContext = (context: string): boolean => PROMPT_CONTEXTS.includes(context)

const hasPart = (context: string, action: string): boolean =>
  partsOf(action).some(part => part.context === context)

/** True when an entry for this context belongs on the row of this part. */
const isOnPart = (part: Part, context: string, action: string): boolean => {
  if (part.action !== action || part.context === undefined) return false
  if (part.context === context) return true
  // The prompt contexts are active together, so chat:stash in Global goes on the row of Chat.
  return isPromptContext(context) && isPromptContext(part.context) && !hasPart(context, action)
}

/** Fixed keys give way to an entry of the person at the prompt. */
const isFree = (keymap: Keymap, key: string): boolean => {
  if (key === normalizeKey(CHORD)) {
    // The engine hands over an unbound chord only while another chord starts with the same key.
    const keys = [...keymap.values()].flatMap(bindings => [...bindings.keys()])
    return !keys.includes(key) && keys.some(one => one.startsWith(`${key.split(' ')[0]} `))
  }
  return ['Chat', 'Global'].every(context => {
    const action = keymap.get(context)?.get(key)
    return action === undefined || isDefault(context, key, action)
  })
}

/** The bindings of each action, in the order of the keymap. */
type Index = Map<string, { context: string; key: string }[]>

const indexOf = (keymap: Keymap): Index => {
  const index: Index = new Map()
  for (const [context, bindings] of keymap) {
    for (const [key, action] of bindings) {
      const found = index.get(action) ?? []
      found.push({ context, key })
      index.set(action, found)
    }
  }
  return index
}

const keysOfPart = (part: Part, isRare: boolean, keymap: Keymap, index: Index): SheetKey[] => {
  if (part.typed !== undefined) return part.typed.map(text => ({ text, rare: isRare }))
  if (part.fixed !== undefined) {
    return part.fixed
      .map(key => normalizeKey(key) ?? key)
      .filter(key => isFree(keymap, key))
      .map(key => ({ text: shortKey(key), rare: isRare }))
  }
  const action = part.action ?? ''
  const found = (index.get(action) ?? [])
    .filter(({ context }) => isOnPart(part, context, action))
    .map(({ context, key }) => ({
      text: shortKey(key),
      isAlias: isDefault(context, key, action) && (ALIASES[context]?.includes(key) ?? false),
    }))
  // Without its main key, an action shows its other keys as everyday keys.
  const hasMain = found.some(key => !key.isAlias)
  return found
    .map(key => ({ text: key.text, rare: isRare || (hasMain && key.isAlias) }))
    .sort((a, b) => Number(a.rare) - Number(b.rare))
}

const zip = (left: readonly SheetKey[], right: readonly SheetKey[]): SheetKey[] =>
  left.map((key, index) => ({ text: `${key.text} ${right[index]?.text ?? ''}`.trim(), rare: key.rare }))

const rowsOfSpec = (spec: RowSpec, keymap: Keymap, index: Index): SheetRow[] => {
  const row = (keys: SheetKey[], text: string): SheetRow[] =>
    keys.length === 0 ? [] : [{ keys, text, rare: spec.rare, italic: false }]
  const keys = spec.parts.map(part => keysOfPart(part, spec.rare, keymap, index))
  const [left, right] = keys
  if (left === undefined) return []
  if (right === undefined) return row(left, spec.text)
  const main = [left, right].map(one => one.filter(key => key.rare === spec.rare)) as [SheetKey[], SheetKey[]]
  const rest = [left, right].map(one => one.filter(key => key.rare !== spec.rare)) as [SheetKey[], SheetKey[]]
  // "n p  next / prev" reads well only when the keys pair up. Otherwise each part gets its own row.
  if (main[0].length !== main[1].length) {
    return spec.parts.flatMap((part, position) => row(keys[position] ?? [], part.text))
  }
  return row([...zip(...main), ...(rest[0].length === rest[1].length ? zip(...rest) : rest.flat())], spec.text)
}

const sectionOf = (context: string): string =>
  CONTEXT_SECTIONS[context]
  ?? (context === 'Pane' ? 'Panes' : isPromptContext(context) ? 'Other keys' : context.replace(/(?<=[a-z])(?=[A-Z])/g, ' '))

type Placed = { section: string; row: SheetRow }

/** Rows for the entries that no row of the table covers. */
const extraRows = ({ keymap, unknown }: Merged): Placed[] => {
  const placed = new Map<string, Placed>()
  const add = (section: string, text: string, key: string, isRare: boolean, italic: boolean): void => {
    const id = `${section}\n${text}`
    const found = placed.get(id) ?? { section, row: { keys: [], text, rare: isRare, italic } }
    found.row.keys.push({ text: shortKey(key), rare: isRare })
    placed.set(id, found)
  }
  for (const [context, bindings] of keymap) {
    for (const [key, action] of bindings) {
      if (isCommand(action)) add(COMMANDS, `/${action.slice('command:'.length)}`, key, false, false)
      else if (!partsOf(action).some(part => isOnPart(part, context, action))) {
        add(sectionOf(context), partsOf(action)[0]?.text ?? action, key, true, false)
      }
    }
  }
  for (const [context, bindings] of unknown) {
    for (const [key, action] of bindings) add(sectionOf(context), action, key, true, true)
  }
  return [...placed.values()]
}

const SECTION_ORDER: readonly string[] = [...EVERYDAY_SECTIONS, 'Other keys', ...Object.values(CONTEXT_SECTIONS)]

const orderOf = (title: string): number => {
  const index = SECTION_ORDER.indexOf(title)
  return index === -1 ? SECTION_ORDER.length : index
}

const errorText = (error: unknown): string => (error instanceof Error ? error.message : String(error))

/** The sheet for the text of keybindings.json. The text is null when there is no file. */
export const buildSheet = (text: string | null, options: { isVim: boolean }): Sheet => {
  let entries: Entry[] = []
  let error: string | null = null
  try {
    entries = text === null ? [] : parseEntries(text)
  } catch (cause) {
    error = `keybindings.json: ${errorText(cause)}`
  }
  const merged = merge(entries)
  const index = indexOf(merged.keymap)
  const placed: Placed[] = [
    ...ROWS
      .filter(spec => options.isVim || !VIM_SECTIONS.includes(spec.section))
      .flatMap(spec => rowsOfSpec(spec, merged.keymap, index).map(row => ({ section: spec.section, row }))),
    ...extraRows(merged),
  ]
  const sections = new Map<string, SheetSection>()
  for (const { section, row } of placed) {
    const found = sections.get(section) ?? { title: section, rows: [] }
    found.rows.push(row)
    sections.set(section, found)
  }
  return { sections: [...sections.values()].sort((a, b) => orderOf(a.title) - orderOf(b.title)), error }
}
