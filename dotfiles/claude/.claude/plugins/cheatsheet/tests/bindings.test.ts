import { describe, expect, test } from 'claude-code/testing'

import { buildSheet } from '../hooks/bindings'
import type { Sheet, SheetRow } from '../types'

const file = (...blocks: [string, Record<string, unknown>][]): string =>
  JSON.stringify({ bindings: blocks.map(([context, bindings]) => ({ context, bindings })) })

const sheetOf = (text: string | null, isVim = false): Sheet => buildSheet(text, { isVim })

const rowsOf = (sheet: Sheet, section: string): SheetRow[] =>
  sheet.sections.find(one => one.title === section)?.rows ?? []

const keysOf = (sheet: Sheet, section: string, text: string): string[] =>
  rowsOf(sheet, section).filter(row => row.text === text).flatMap(row => row.keys.map(key => key.text))

const everyday = (sheet: Sheet): string[] =>
  sheet.sections.flatMap(section => section.rows.flatMap(row =>
    row.keys.filter(key => !key.rare).map(key => `${section.title}: ${key.text} ${row.text}`)))

const EDITOR = 'edit draft in $EDITOR'

// The entries of an older /keybindings file that 2.1.353 does not have, and one entry of the person.
const OLD_FILE = file(
  ['Confirmation', { y: 'confirm:yes', n: 'confirm:no', 'ctrl+e': 'confirm:toggleExplanation' }],
  ['Footer', { backspace: 'footer:dismiss', delete: 'footer:dismiss' }],
  ['MessageSelector', {
    up: 'messageSelector:up', down: 'messageSelector:down', k: 'messageSelector:up', j: 'messageSelector:down',
    'ctrl+p': 'messageSelector:up', 'ctrl+n': 'messageSelector:down',
    'ctrl+up': 'messageSelector:top', 'shift+up': 'messageSelector:top', 'meta+up': 'messageSelector:top',
    'shift+k': 'messageSelector:top', 'ctrl+down': 'messageSelector:bottom', 'shift+down': 'messageSelector:bottom',
    'meta+down': 'messageSelector:bottom', 'shift+j': 'messageSelector:bottom', enter: 'messageSelector:select',
  }],
  ['DiffDialog', { enter: 'diff:viewDetails' }],
  ['Chat', { 'ctrl+alt+g': 'command:orca-agent-view' }],
)

describe('the keys in effect', () => {
  test('an entry adds a key, and null removes a default', () => {
    const sheet = sheetOf(file(['Chat', { 'ctrl+g': null, 'ctrl+e': 'chat:externalEditor' }]))
    expect(keysOf(sheet, 'Prompt', EDITOR)).toEqual(['C-e', 'C-x C-e'])
    // The fixed key for the end of the line gives way to the entry.
    expect(keysOf(sheet, 'Editing', 'end of line')).toEqual([])
    expect(keysOf(sheet, 'Editing', 'start of line')).toEqual(['C-a'])
    expect(everyday(sheet)).toContain(`Prompt: C-e ${EDITOR}`)
    expect(everyday(sheet)).not.toContain(`Prompt: C-x C-e ${EDITOR}`)
  })

  test('an action without its main key shows its other keys as everyday keys', () => {
    const sheet = sheetOf(file(['Chat', { 'ctrl+g': null }]))
    expect(everyday(sheet)).toContain(`Prompt: C-x C-e ${EDITOR}`)
  })

  test('an action without keys has no row', () => {
    const sheet = sheetOf(file(['Chat', { 'ctrl+s': null }]))
    expect(rowsOf(sheet, 'Prompt').some(row => row.text === 'stash / restore draft')).toBe(false)
  })

  test('a joined row falls apart when one part loses its key', () => {
    const sheet = sheetOf(file(['Chat', { down: null }]))
    expect(keysOf(sheet, 'Prompt', 'prev prompt')).toEqual(['↑'])
    expect(rowsOf(sheet, 'Prompt').some(row => /next prompt/.test(row.text))).toBe(false)
  })

  test('a later block wins, and key aliases name the same key', () => {
    const sheet = sheetOf(file(['Chat', { 'alt+p': null }], ['Chat', { 'OPT+P': 'chat:fastMode' }]))
    expect(keysOf(sheet, 'Session', 'switch model')).toEqual([])
    expect(keysOf(sheet, 'Session', 'fast mode on / off')).toEqual(['M-o', 'M-p'])
  })

  test('a prompt action in another prompt context goes on its everyday row', () => {
    const sheet = sheetOf(file(['Global', { 'meta+s': 'chat:stash' }]))
    expect(everyday(sheet)).toContain('Prompt: M-s stash / restore draft')
  })

  test('a known action in another context is a rare row of that context', () => {
    const [row] = rowsOf(sheetOf(file(['MessageSelector', { o: 'select:accept' }])), 'Rewind list')
    expect(row).toEqual({ keys: [{ text: 'o', rare: true }], text: 'choose item', rare: true, italic: false })
  })

  test('old defaults are rare, and a command is everyday', () => {
    const before = everyday(sheetOf(null, true))
    const added = everyday(sheetOf(OLD_FILE, true)).filter(key => !before.includes(key))
    expect(added).toEqual(['Commands: C-M-g /orca-agent-view'])
    const count = (sheet: Sheet): number => sheet.sections.flatMap(section => section.rows.flatMap(row =>
      // A joined pair holds two keys. Chords count twice, but the same on both sides.
      row.keys.flatMap(key => key.text.split(' ')))).length
    expect(count(sheetOf(OLD_FILE, true)) - count(sheetOf(null, true))).toBe(22)
  })

  test('an unknown action shows its name in italics and keeps the default', () => {
    const sheet = sheetOf(file(['Chat', { 'ctrl+s': 'chat:newThing' }]))
    expect(rowsOf(sheet, 'Other keys')).toEqual([
      { keys: [{ text: 'C-s', rare: true }], text: 'chat:newThing', rare: true, italic: true },
    ])
    expect(keysOf(sheet, 'Prompt', 'stash / restore draft')).toEqual(['C-s'])
  })

  test('entries that Claude Code ignores change nothing', () => {
    const ignored = file(
      ['Global', { 'ctrl+c': null, 'ctrl+d': 'chat:stash' }],
      ['Chat', { 'ctl+s': 'chat:stash', 'ctrl+m': 'chat:stash', 'ctrl+q': 7 }],
    )
    expect(sheetOf(ignored)).toEqual(sheetOf(null))
  })
})

describe('the file', () => {
  test('a missing file gives the defaults without an error', () => {
    const sheet = sheetOf(null)
    expect(sheet.error).toBeNull()
    expect(keysOf(sheet, 'Prompt', 'send prompt')).toEqual(['Enter'])
  })

  test('a broken file gives the defaults and an error', () => {
    for (const text of ['{ "bindings": [', '{ "bindings": {} }', '[]', '']) {
      const sheet = sheetOf(text)
      expect(sheet.error).toMatch(/^keybindings\.json: ./)
      expect(sheet.sections).toEqual(sheetOf(null).sections)
    }
  })
})

describe('fixed keys', () => {
  test('the prompt prefixes and the editing keys show', () => {
    const keys = everyday(sheetOf(null))
    for (const key of ['Prompt: / command or skill', 'Prompt: ! shell mode', 'Prompt: @ mention a file', 'Editing: C-w delete word back']) {
      expect(keys).toContain(key)
    }
  })

  test('the Vim sections show only in vim mode', () => {
    const vim = (isVim: boolean): string[] =>
      sheetOf(null, isVim).sections.map(section => section.title).filter(title => title.startsWith('Vim'))
    expect(vim(true)).toEqual(['Vim', 'Vim text objects', 'Vim visual mode'])
    expect(vim(false)).toEqual([])
  })

  test('the chord shows only while the plugin gets it', () => {
    expect(keysOf(sheetOf(null), 'Panes', 'this cheat sheet')).toEqual(['C-x g'])
    for (const context of ['Chat', 'Select']) {
      expect(keysOf(sheetOf(file([context, { 'ctrl+x g': 'app:toggleTodos' }])), 'Panes', 'this cheat sheet')).toEqual([])
    }
  })
})
