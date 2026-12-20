import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { Sheet, SheetChoices } from '../types'
import { buildSheet } from './bindings'
import { paneView } from './views'
import type { Actions } from './views'

const PANE = 'cheatsheet'
const STORE_KEY = 'choices'

const sheet = atom({ plugin: 'cheatsheet', key: 'sheet' } as const, { sections: [], error: null } satisfies Sheet as Sheet, {
  shape: 'sheet-1',
})
const choices = atom({ plugin: 'cheatsheet', key: 'choices' } as const, {
  showRare: false, isList: false,
} satisfies SheetChoices as SheetChoices)

const errorText = (error: unknown): string => (error instanceof Error ? error.message : String(error))

const logTo = ($: EngineInterface, what: string) => (error: unknown): void => {
  $.ui.log(`cheatsheet ${what}: ${errorText(error)}`, { to: 'debug' })
}

/** The text of keybindings.json, or null when there is no file. */
const readKeybindings = async ($: EngineInterface): Promise<string | null> => {
  const home = await $.env.get('HOME')
  const folder = (await $.env.get('CLAUDE_CONFIG_DIR')) || (home === undefined ? undefined : `${home}/.claude`)
  if (folder === undefined) return null
  const path = `${folder}/keybindings.json`
  return (await $.fs.exists(path)) ? $.fs.read(path) : null
}

const loadSheet = async ($: EngineInterface): Promise<void> => {
  const editorMode = await $.settings.read({ key: 'editorMode' }).catch(logTo($, 'settings'))
  const isVim = editorMode === 'vim'
  try {
    const next = buildSheet(await readKeybindings($), { isVim })
    if (next.error !== null) $.ui.log(`cheatsheet: ${next.error}`, { to: 'debug' })
    await update($, sheet, () => next)
  } catch (error) {
    logTo($, 'read')(error)
    await update($, sheet, () => ({ ...buildSheet(null, { isVim }), error: `keybindings.json: ${errorText(error)}` }))
  }
}

const loadChoices = async ($: EngineInterface): Promise<void> => {
  const saved = (await $.store.get(STORE_KEY)) as Partial<Record<keyof SheetChoices, unknown>> | null | undefined
  await update($, choices, previous => ({
    showRare: typeof saved?.showRare === 'boolean' ? saved.showRare : previous.showRare,
    isList: typeof saved?.isList === 'boolean' ? saved.isList : previous.isList,
  }))
}

/** Reads the file and the saved choices. Each open does this, so the sheet needs no timer. */
const load = ($: EngineInterface): void => {
  loadSheet($).catch(logTo($, 'sheet'))
  loadChoices($).catch(logTo($, 'choices'))
}

/** Opens the pane, or closes it when it is open. Resolves true when the pane is open after. */
const togglePane = async ($: EngineInterface): Promise<boolean> => {
  if ((await $.ui.panes()).some(pane => pane.id === PANE)) {
    await $.ui.close({ id: PANE })
    return false
  }
  // The open does not wait for the file: a ui.key hook has 50 ms. The pane draws again after the read.
  load($)
  const opened = await $.ui.open({
    id: PANE, title: 'keys', focus: true, closeOnEscape: true, rows: 24, columns: 48,
  })
  if (!opened.isPlaced) $.ui.toast('The cheat sheet waits for a terminal with more room.')
  return true
}

const change = async ($: EngineInterface, key: keyof SheetChoices): Promise<void> => {
  await update($, choices, previous => ({ ...previous, [key]: !previous[key] }))
  await $.store.set(STORE_KEY, await read($, choices))
}

const actionsFor = ($: EngineInterface): Actions => ({
  toggleRare: () => {
    change($, 'showRare').catch(logTo($, 'choices'))
  },
  toggleList: () => {
    change($, 'isList').catch(logTo($, 'choices'))
  },
})

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    const result = await next(e)
    await $.command.register({
      name: 'cheatsheet',
      description: 'Show or hide a cheat sheet of the key bindings.',
      immediate: true,
    }).catch(logTo($, 'start'))
    return result
  })

  on('command.run', { command: 'cheatsheet' }, async $ => {
    const isOpen = await togglePane($)
    return { text: isOpen ? 'Opened the cheat sheet.' : 'Closed the cheat sheet.', isTextDisplayOnly: true }
  })

  // CHORD in rows.ts shows this chord on the sheet. The hook waits for the open: Claude Code places
  // a pane in a narrow terminal only when the open is part of the answer to a key of the person.
  on('ui.key', { key: 'ctrl+x g' }, async $ => {
    await togglePane($).catch(logTo($, 'pane'))
    return {}
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const [current, chosen] = await Promise.all([read($, sheet), read($, choices)])
    return paneView($.ui.resolve(e), current, chosen, { columns: e.props.bodyColumns, actions: actionsFor($) })
  })
}
