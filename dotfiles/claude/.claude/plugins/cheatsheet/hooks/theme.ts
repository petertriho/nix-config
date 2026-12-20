import type { Color, ThemeKey } from 'claude-code'

// Theme keys follow the theme of the person. An ANSI theme has six hues for them, so Editing
// shares the blue of Prompt: both act on the draft. In such a theme, claude and error are one red.
const SECTION_COLORS: Readonly<Record<string, ThemeKey>> = {
  Prompt: 'suggestion',
  Session: 'success',
  View: 'merged',
  Panes: 'planMode',
  Transcript: 'warning',
  Editing: 'suggestion',
  Vim: 'error',
  'Vim text objects': 'error',
  'Vim visual mode': 'error',
}

/** A raw color: in an ANSI theme, inactive and dimColor can be the color of normal text. */
export const RARE: Color = 'gray'
export const ERROR: ThemeKey = 'error'

export const colorOf = (section: string): ThemeKey => SECTION_COLORS[section] ?? 'text'

// Words in descriptions that take the color of a section, in lowercase.
const TERMS: Readonly<Record<string, readonly string[]>> = {
  Prompt: ['prompt', 'prompts', 'draft'],
  Session: ['session', 'sessions', 'agents', 'model', 'effort'],
  View: ['tasks', 'task', 'artifact'],
  Panes: ['pane', 'panes', 'band'],
  Transcript: ['transcript'],
  Editing: ['line', 'lines', 'word', 'text'],
}

const TERM_COLORS = new Map(
  Object.entries(TERMS).flatMap(([section, words]) => words.map(word => [word, colorOf(section)] as const)),
)

export const termColor = (word: string): ThemeKey | undefined => TERM_COLORS.get(word.toLowerCase())

// East Asian wide letters and emoji take two terminal cells, combining marks none.
const WIDE = /[\u{1100}-\u{115f}\u{2e80}-\u{303e}\u{3041}-\u{33ff}\u{3400}-\u{4dbf}\u{4e00}-\u{9fff}\u{a000}-\u{a4cf}\u{ac00}-\u{d7a3}\u{f900}-\u{faff}\u{fe30}-\u{fe4f}\u{ff00}-\u{ff60}\u{ffe0}-\u{ffe6}\u{20000}-\u{3fffd}]|\p{Emoji_Presentation}/u
const ZERO = /[\p{Mn}\p{Me}\u{200b}-\u{200f}\u{fe00}-\u{fe0f}]/u

const cellOf = (char: string): number => (ZERO.test(char) ? 0 : WIDE.test(char) ? 2 : 1)

/** The terminal cells a text takes. */
export const cells = (text: string): number =>
  [...text].reduce((total, char) => total + cellOf(char), 0)

/** The text in pieces of at most a number of cells. */
const chop = (text: string, columns: number): string[] => {
  const pieces: string[] = []
  let piece = ''
  for (const char of text) {
    if (piece !== '' && cells(piece) + cellOf(char) > columns) {
      pieces.push(piece)
      piece = ''
    }
    piece += char
  }
  return piece === '' ? pieces : [...pieces, piece]
}

/** The words of a text in lines of at most a number of cells. A longer word breaks. */
export const wrap = (text: string, columns: number): string[] => {
  const limit = Math.max(2, Math.floor(columns))
  const value = text.replace(/[\x00-\x1f\x7f-\x9f]/g, ' ')
  const lines: string[] = []
  for (const word of value.split(' ').filter(one => one !== '').flatMap(one => chop(one, limit))) {
    const last = lines.at(-1)
    if (last !== undefined && cells(last) + 1 + cells(word) <= limit) lines[lines.length - 1] = `${last} ${word}`
    else lines.push(word)
  }
  return lines
}
