import type { Elements, RenderSurface } from 'claude-code'

import type { Sheet, SheetChoices } from '../types'
import { VERSION } from './defaults'
import { gridColumns, layoutSheet } from './layout'
import type { Line } from './layout'
import { ERROR, RARE, cells, wrap } from './theme'

export type Ui = Elements[RenderSurface]

export type Actions = {
  toggleRare: () => void
  toggleList: () => void
}

const TITLE = 'Claude Code keys'
const CONTROL_GAP = 2

const lineView = (ui: Ui, line: Line, key: string) => {
  const { Text } = ui
  return (
    <Text key={key} wrap="truncate-end">
      {line.map((span, index) => {
        const { text, ...style } = span
        return Object.keys(style).length === 0 ? text : <Text key={`${key}:${index}`} {...style}>{text}</Text>
      })}
    </Text>
  )
}

const headerView = (ui: Ui, choices: SheetChoices, columns: number, actions: Actions) => {
  const { Box, Button, Text } = ui
  const rareLabel = choices.showRare ? 'hide rare' : 'show all'
  const listLabel = choices.isList ? 'grid' : 'list'
  const hasGrid = gridColumns(columns) > 1
  // A plain button with a hotkey draws as "m: show all".
  const controls = cells(`m: ${rareLabel}`) + (hasGrid ? CONTROL_GAP + cells(`l: ${listLabel}`) : 0)
  const fits = cells(TITLE) + CONTROL_GAP + controls <= columns
  return (
    <Box flexDirection={fits ? 'row' : 'column'} justifyContent="space-between">
      <Text bold>{TITLE}</Text>
      <Box flexDirection="row" columnGap={CONTROL_GAP}>
        <Button key="cheatsheet-rare" plain dimColor hotkey="m" label={rareLabel} onPress={actions.toggleRare} />
        {hasGrid ? (
          <Button key="cheatsheet-list" plain dimColor hotkey="l" label={listLabel} onPress={actions.toggleList} />
        ) : null}
      </Box>
    </Box>
  )
}

/** The header, the sections in one or more columns, and the version of the defaults. */
export const paneView = (
  ui: Ui,
  sheet: Sheet,
  choices: SheetChoices,
  options: { columns: number; actions: Actions },
) => {
  const { Box, Text } = ui
  const columns = Math.max(16, Math.floor(options.columns))
  const layout = layoutSheet(sheet, choices, columns)
  return (
    <Box flexDirection="column" rowGap={1}>
      {headerView(ui, choices, columns, options.actions)}
      {sheet.error !== null ? (
        <Text key="cheatsheet-error" color={ERROR} wrap="truncate-end">{sheet.error}</Text>
      ) : null}
      <Box flexDirection="row" columnGap={3}>
        {layout.columns.map((blocks, column) => (
          <Box key={`cheatsheet-column:${column}`} flexDirection="column" rowGap={1} width={layout.width}>
            {blocks.map(block => (
              <Box key={`cheatsheet-section:${block.title}`} flexDirection="column">
                {block.lines.map((line, index) => lineView(ui, line, `${block.title}:${index}`))}
              </Box>
            ))}
          </Box>
        ))}
      </Box>
      <Text key="cheatsheet-version" color={RARE}>{wrap(`defaults from ${VERSION}`, columns).join('\n')}</Text>
    </Box>
  )
}
