import { describe, expect, test } from 'claude-code/testing'

import { normalizeKey, shortKey } from '../hooks/bindings'
import { OMITTED, TEMPLATE } from '../hooks/defaults'
import { ALIASES, CHORD, CONTEXT_SECTIONS, EVERYDAY_SECTIONS, ROWS } from '../hooks/rows'

const defaults = [TEMPLATE, OMITTED].flatMap(bindings =>
  Object.entries(bindings).flatMap(([context, keys]) =>
    Object.entries(keys).map(([key, action]) => ({ context, key, action }))))

describe('the key table', () => {
  test('each default binding belongs to exactly one row', () => {
    expect(defaults.length).toBe(242)
    const wrong = defaults.filter(({ context, action }) =>
      ROWS.filter(row => row.parts.some(part => part.context === context && part.action === action)).length !== 1)
    expect(wrong).toEqual([])
  })

  test('each row has a section, a description, and keys or an action', () => {
    const sections = new Set<string>([...EVERYDAY_SECTIONS, ...Object.values(CONTEXT_SECTIONS)])
    for (const row of ROWS) {
      expect(sections.has(row.section)).toBe(true)
      expect(row.text).not.toBe('')
      expect(row.parts.length === 1 || row.parts.length === 2).toBe(true)
      for (const part of row.parts) {
        expect(part.text).not.toBe('')
        expect([part.action, part.fixed, part.typed].filter(one => one !== undefined)).toHaveLength(1)
      }
    }
  })

  test('the everyday rows have the approved sections in order', () => {
    const sections = [...new Set(ROWS.filter(row => !row.rare).map(row => row.section))]
    // Commands has no row in the table: its rows come from keybindings.json.
    expect(sections).toEqual(['Prompt', 'Session', 'View', 'Panes', 'Transcript', 'Editing', 'Vim'])
    expect(EVERYDAY_SECTIONS.filter(section => sections.includes(section) || section === 'Commands'))
      .toEqual([...sections, 'Commands'])
  })

  test('each alias is a default, and the chord is free', () => {
    for (const [context, keys] of Object.entries(ALIASES)) {
      for (const key of keys) {
        expect(defaults.some(one => one.context === context && one.key === key)).toBe(true)
      }
    }
    expect(defaults.filter(one => one.key === CHORD)).toEqual([])
  })
})

describe('key names', () => {
  test('aliases, case, and the modifier order give one key', () => {
    expect(['alt+p', 'opt+p', 'option+p', 'meta+P'].map(normalizeKey)).toEqual(Array(4).fill('meta+p'))
    expect(normalizeKey('esc')).toBe(normalizeKey('escape'))
    expect(normalizeKey('return')).toBe('enter')
    expect(normalizeKey('shift+ctrl+b')).toBe('ctrl+shift+b')
    expect(normalizeKey('ctrl++')).toBe('ctrl++')
    expect(normalizeKey('ctl+k')).toBeUndefined()
    expect(normalizeKey('ctrl+ k')).toBeUndefined()
  })

  test('the short notation follows tmux', () => {
    const short = (key: string): string => shortKey(normalizeKey(key) ?? '')
    expect(short('ctrl+x ctrl+k')).toBe('C-x C-k')
    expect(short('meta+p')).toBe('M-p')
    expect(short('shift+tab')).toBe('S-Tab')
    expect(short('ctrl+alt+g')).toBe('C-M-g')
    expect(short('shift+g')).toBe('G')
    expect(short('ctrl+shift+-')).toBe('C-S--')
    expect(short('ctrl+x left')).toBe('C-x ←')
    expect(short('pageup')).toBe('PgUp')
  })
})
