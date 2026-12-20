import type { Color } from 'claude-code'

import type { Sheet, SheetChoices, SheetKey, SheetRow, SheetSection } from '../types'
import { RARE, cells, colorOf, termColor, wrap } from './theme'

export type Span = { text: string; color?: Color; bold?: true; italic?: true }
export type Line = Span[]
export type Block = { title: string; lines: Line[] }

const COLUMN_GAP = 3
const COLUMN_MIN = 38
const COLUMNS_MAX = 4
/** The widest pair of chords, C-x ← C-x →, takes 11 cells. */
const KEY_MAX = 11
const KEY_GAP = 2

/** How many columns a grid can have in this width. */
export const gridColumns = (width: number): number =>
  Math.max(1, Math.min(COLUMNS_MAX, Math.floor((width + COLUMN_GAP) / (COLUMN_MIN + COLUMN_GAP))))

const visibleKeys = (row: SheetRow, showRare: boolean): SheetKey[] =>
  row.keys.filter(key => showRare || !key.rare)

/** The keys of one row in lines. Single keys share a line, and a chord or a pair has its own. */
const keyLines = (keys: readonly SheetKey[], width: number): SheetKey[] => {
  const lines: SheetKey[] = []
  for (const key of keys) {
    const last = lines.at(-1)
    const canShare = last !== undefined && last.rare === key.rare && !key.text.includes(' ')
      && !keys.some(one => one.text.includes(' '))
    if (canShare && cells(last.text) + 1 + cells(key.text) <= width) {
      lines[lines.length - 1] = { ...last, text: `${last.text} ${key.text}` }
    } else lines.push(...wrap(key.text, width).map(text => ({ text, rare: key.rare })))
  }
  return lines
}

/** The text, gray when it is rare, with the section words in the color of their section. */
const textSpans = (text: string, isRare: boolean): Line =>
  text.split(/([A-Za-z]+)/).filter(part => part !== '').reduce<Line>((spans, part) => {
    const color = termColor(part) ?? (isRare ? RARE : undefined)
    const last = spans.at(-1)
    if (last !== undefined && last.color === color) last.text += part
    else spans.push(color === undefined ? { text: part } : { text: part, color })
    return spans
  }, [])

const rowLines = (row: SheetRow, section: string, width: number, keyWidth: number, showRare: boolean): Line[] => {
  const keys = keyLines(visibleKeys(row, showRare), keyWidth)
  const texts = wrap(row.text, width - keyWidth - KEY_GAP)
  return Array.from({ length: Math.max(keys.length, texts.length) }, (_, index): Line => {
    const key = keys[index]
    const text = texts[index]
    const line: Line = [{ text: ' '.repeat(keyWidth - cells(key?.text ?? '')) }]
    // A rare row keeps the color on its keys, as in tmux-cheatsheet. A gray key is a second way
    // to do what an everyday row describes.
    if (key !== undefined) line.push({ text: key.text, color: key.rare && !row.rare ? RARE : colorOf(section), bold: true })
    if (text === undefined) return line
    line.push({ text: ' '.repeat(KEY_GAP) })
    if (row.italic) line.push({ text, color: RARE, italic: true })
    else line.push(...textSpans(text, row.rare))
    return line
  })
}

const headingLine = (title: string, width: number): Line => {
  const name = wrap(title, width)[0] ?? ''
  const rule = width - cells(name) - 1
  const color = colorOf(title)
  return [{ text: name, color, bold: true }, ...(rule > 0 ? [{ text: ` ${'─'.repeat(rule)}`, color }] : [])]
}

/** The lines of a section, with a blank line between the everyday rows and the rare rows. */
const sectionLines = (section: SheetSection, width: number, keyWidth: number, showRare: boolean): Line[] => {
  const linesOf = (rows: readonly SheetRow[]): Line[] =>
    rows.flatMap(row => rowLines(row, section.title, width, keyWidth, showRare))
  const everyday = linesOf(section.rows.filter(row => !row.rare))
  const rare = linesOf(section.rows.filter(row => row.rare))
  const gap: Line[] = everyday.length > 0 && rare.length > 0 ? [[{ text: ' ' }]] : []
  return [headingLine(section.title, width), ...everyday, ...gap, ...rare]
}

const visibleSections = (sheet: Sheet, showRare: boolean): SheetSection[] =>
  sheet.sections
    .map(section => ({ ...section, rows: section.rows.filter(row => showRare || !row.rare) }))
    .filter(section => section.rows.length > 0)

const heightOf = (blocks: readonly Block[]): number =>
  blocks.reduce((total, block) => total + block.lines.length, 0) + Math.max(0, blocks.length - 1)

/** The blocks in order in columns of at most a height. A block stays whole. */
const fill = (blocks: readonly Block[], height: number): Block[][] =>
  blocks.reduce<Block[][]>((columns, block) => {
    const last = columns.at(-1)
    if (last !== undefined && heightOf([...last, block]) <= height) last.push(block)
    else columns.push([block])
    return columns
  }, [])

/** The lowest columns that hold all blocks in order. */
const balance = (blocks: readonly Block[], count: number): Block[][] => {
  let height = Math.max(0, ...blocks.map(block => block.lines.length))
  let columns = fill(blocks, height)
  while (columns.length > count) {
    height += 1
    columns = fill(blocks, height)
  }
  return columns
}

/** The columns of the sheet for a pane width. */
export const layoutSheet = (sheet: Sheet, choices: SheetChoices, width: number): { width: number; columns: Block[][] } => {
  const count = choices.isList ? 1 : gridColumns(width)
  const columnWidth = Math.floor((width - COLUMN_GAP * (count - 1)) / count)
  const sections = visibleSections(sheet, choices.showRare)
  // Every section has the same key column, so that the descriptions line up.
  const keyLimit = Math.min(KEY_MAX, Math.floor(columnWidth * 0.4))
  const keyWidth = Math.max(1, ...sections.flatMap(section => section.rows.flatMap(row =>
    keyLines(visibleKeys(row, choices.showRare), keyLimit).map(line => cells(line.text)))))
  const blocks = sections.map((section): Block => ({
    title: section.title,
    lines: sectionLines(section, columnWidth, keyWidth, choices.showRare),
  }))
  return { width: columnWidth, columns: balance(blocks, count) }
}
