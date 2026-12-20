import { describe, expect, test } from 'claude-code/testing'

import { buildSheet } from '../hooks/bindings'
import { layoutSheet } from '../hooks/layout'
import type { Line } from '../hooks/layout'
import { cells, colorOf, wrap } from '../hooks/theme'
import type { SheetChoices } from '../types'

const WIDTHS = [24, 32, 48, 80, 120, 200]
const LONG = JSON.stringify({ bindings: [{
  context: 'Chat',
  bindings: { 'ctrl+alt+shift+pagedown ctrl+alt+shift+pageup': 'command:a-command-with-a-very-long-name-that-must-break' },
}] })
const sheet = buildSheet(LONG, { isVim: true })
const everyday: SheetChoices = { showRare: false, isList: false }
const all: SheetChoices = { showRare: true, isList: false }

const widthOf = (line: Line): number => line.reduce((total, span) => total + cells(span.text), 0)
const textOf = (line: Line): string => line.map(span => span.text).join('')
const linesOf = (choices: SheetChoices, width: number): Line[] =>
  layoutSheet(sheet, choices, width).columns.flat().flatMap(block => block.lines)
const rowWith = (choices: SheetChoices, text: string): Line => {
  const found = linesOf(choices, 48).find(line => textOf(line).endsWith(text))
  if (found === undefined) throw new Error(`no row ends with ${text}`)
  return found
}

describe('the layout', () => {
  test('no row is wider than the pane', () => {
    for (const choices of [everyday, all, { ...all, isList: true }]) {
      for (const width of WIDTHS) {
        const layout = layoutSheet(sheet, choices, width)
        expect(layout.width * layout.columns.length + 3 * (layout.columns.length - 1)).toBeLessThanOrEqual(width)
        for (const line of layout.columns.flat().flatMap(block => block.lines)) {
          expect(widthOf(line)).toBeLessThanOrEqual(layout.width)
        }
      }
    }
  })

  test('the width and the list choice set the number of columns', () => {
    const count = (choices: SheetChoices, width: number): number => layoutSheet(sheet, choices, width).columns.length
    for (const choices of [everyday, all]) {
      expect(count(choices, 48)).toBe(1)
      expect(count(choices, 80)).toBeGreaterThanOrEqual(2)
      expect(count(choices, 120)).toBe(3)
      expect(count(choices, 200)).toBe(4)
      expect(count({ ...choices, isList: true }, 200)).toBe(1)
    }
  })

  test('the columns keep the order of the sections and have about the same height', () => {
    const { columns } = layoutSheet(sheet, all, 120)
    expect(columns.flat().map(block => block.title)).toEqual(sheet.sections.map(section => section.title))
    const heights = columns.map(blocks => blocks.reduce((total, block) => total + block.lines.length + 1, -1))
    const tallest = Math.max(...columns.flat().map(block => block.lines.length))
    expect(Math.max(...heights) - Math.min(...heights)).toBeLessThanOrEqual(tallest)
  })

  test('a heading is bold, has the color of its section, and has a rule to the end of the column', () => {
    for (const block of layoutSheet(sheet, all, 48).columns.flat()) {
      const [heading] = block.lines
      expect(heading?.[0]).toEqual({ text: block.title, color: colorOf(block.title), bold: true })
      expect(heading?.[1]?.color).toBe(colorOf(block.title))
      expect(heading?.[1]?.text).toMatch(/^ ─+$/)
      expect(widthOf(heading ?? [])).toBe(48)
    }
  })

  test('keys are bold, right-aligned, and in the color of the section', () => {
    const ends = new Set(linesOf(everyday, 48)
      .filter(line => line[1]?.bold === true && /^ *$/.test(line[0]?.text ?? ''))
      .map(line => widthOf(line.slice(0, 2))))
    expect(ends.size).toBe(1)
    expect(rowWith(everyday, 'stash / restore draft')[1]).toEqual({ text: 'C-s', color: colorOf('Prompt'), bold: true })
  })

  test('a section word in a description has the color of its section', () => {
    expect(rowWith(everyday, 'delete / copy line').at(-1)).toEqual({ text: 'line', color: colorOf('Editing') })
    expect(rowWith(everyday, 'focus band, then panes').at(-1)).toEqual({ text: 'panes', color: colorOf('Panes') })
  })

  test('rare keys show only with m, with a gray description after a blank line', () => {
    const has = (choices: SheetChoices, text: string): boolean =>
      linesOf(choices, 48).some(line => textOf(line).includes(text))
    for (const text of ['suspend to the shell', 'C-x C-e', 'Dialogs']) {
      expect(has(everyday, text)).toBe(false)
      expect(has(all, text)).toBe(true)
    }
    expect(rowWith(all, 'suspend to the shell').slice(1).filter(span => span.text.trim() !== '')).toEqual([
      { text: 'C-z', color: colorOf('Session'), bold: true }, { text: 'suspend to the shell', color: 'gray' },
    ])
  })

  test('a second way to press an everyday key is gray', () => {
    const lines = layoutSheet(sheet, all, 48).columns.flat().find(block => block.title === 'Prompt')?.lines ?? []
    const main = lines.findIndex(line => textOf(line).endsWith('edit draft in $EDITOR'))
    expect(lines[main]?.[1]).toEqual({ text: 'C-g', color: colorOf('Prompt'), bold: true })
    expect(lines[main + 1]?.[1]).toEqual({ text: 'C-x C-e', color: 'gray', bold: true })
    const firstRare = lines.findIndex(line => textOf(line).endsWith('emoji'))
    expect(textOf(lines[firstRare - 1] ?? []).trim()).toBe('')
  })

  test('each key on the sheet is in the rows with the rare keys', () => {
    const drawn = linesOf(all, 200).map(textOf).join('\n').replace(/\s+/g, ' ')
    const missing = sheet.sections.flatMap(section => section.rows.flatMap(row => row.keys.map(key => key.text)))
      .filter(text => cells(text) <= 11 && !drawn.includes(text))
    expect(missing).toEqual([])
  })

  test('a long word breaks', () => {
    expect(wrap('/orca-agent-view', 8)).toEqual(['/orca-ag', 'ent-view'])
    expect(wrap('a bc def', 4)).toEqual(['a bc', 'def'])
  })
})
