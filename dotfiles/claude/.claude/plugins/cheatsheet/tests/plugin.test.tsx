import { describe, expect, mock, test } from 'claude-code/testing'
import type { Engine, MockClock } from 'claude-code/testing'
import type { CommandRunInput, On, PaneOpenArgs, RenderPropsOf } from 'claude-code'

import { register } from '../hooks/register'
import { CHORD } from '../hooks/rows'
import { cells } from '../hooks/theme'

const FILE = '/home/test/.claude/keybindings.json'

type World = {
  files: Map<string, string>
  store: Map<string, unknown>
  env: Record<string, string | undefined>
  editorMode: string
  failRead: boolean
  failStore: boolean
  isPlaced: boolean
  opened: PaneOpenArgs[]
  closed: string[]
  toasts: string[]
  logs: string[]
  commands: string[]
  clock: MockClock
}

const setup = (on: On): World => {
  const values = new Map<string, { value: unknown; version: number }>()
  const open = new Set<string>()
  const world: World = {
    files: new Map(), store: new Map(), env: { HOME: '/home/test' }, editorMode: 'vim',
    failRead: false, failStore: false, isPlaced: true,
    opened: [], closed: [], toasts: [], logs: [], commands: [], clock: mock.clock(on, { now: 1000 }),
  }
  on('state.get', (_$, e) => {
    const held = values.get(e.key)
    return { value: { value: held?.value, version: held?.version ?? 0 } }
  })
  on('state.set', (_$, e) => {
    const version = values.get(e.key)?.version ?? 0
    if (e.ifVersion !== undefined && e.ifVersion !== version) return { value: { isSet: false, version } }
    values.set(e.key, { value: e.value, version: version + 1 })
    return { value: { isSet: true, version: version + 1 } }
  })
  on('store.get', (_$, e) => {
    if (world.failStore) return { deny: 'store unreadable' }
    return { value: world.store.get(e.key) }
  })
  on('store.set', (_$, e) => {
    if (world.failStore) return { deny: 'store unwritable' }
    world.store.set(e.key, JSON.parse(JSON.stringify(e.value)))
    return { value: undefined }
  })
  on('env.get', (_$, e) => ({ value: world.env[e.name] }))
  on('settings.read', () => ({ value: { editorMode: world.editorMode } }))
  on('fs.exists', (_$, e) => ({ value: world.files.has(e.path) }))
  on('fs.read', (_$, e) => {
    if (world.failRead) return { deny: 'permission denied' }
    return { value: world.files.get(e.path) ?? '' }
  })
  on('session.start', (_$, e) => ({ cwd: e.cwd }))
  on('command.register', (_$, e) => {
    world.commands.push(e.name)
    return { value: { command: e.name } }
  })
  on('ui.open', (_$, e) => {
    world.opened.push(e)
    open.add(e.id)
    return { value: world.isPlaced ? { isPlaced: true } : { isPlaced: false, reason: 'narrow' } }
  })
  on('ui.close', (_$, e) => {
    world.closed.push(e.id)
    open.delete(e.id)
    return { value: undefined }
  })
  on('ui.panes', () => ({
    value: [...open].map(id => ({ id, title: 'keys', isShown: true, isFocused: true, isPlaced: world.isPlaced })),
  }))
  on('ui.toast', (_$, e) => {
    world.toasts.push(String(e.text))
    return { value: undefined }
  })
  on('ui.log', (_$, e) => {
    world.logs.push(e.text)
    return { value: undefined }
  })
  return world
}

const start = async ($: Engine, world: World): Promise<void> => {
  await $.session.start({ cwd: '/', surface: 'terminal', isInteractive: true })
  await world.clock.advance(0)
}

const command = (): CommandRunInput => ({
  command: 'cheatsheet', args: '', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 100 },
})

const run = async ($: Engine, world: World): Promise<string | undefined> => {
  const result = await $.command.run(command())
  await world.clock.advance(0)
  return 'text' in result ? result.text : undefined
}

const paneProps = (columns: number): RenderPropsOf['Pane'] => ({
  title: 'keys', isFocused: true, bodyColumns: columns,
  placement: 'dock', scroll: { offset: 0, bodyRows: 60 }, view: {},
})

const mountPane = ($: Engine, columns: number) => $.ui.mount({
  plugin: 'cheatsheet', surface: 'terminal', component: 'Pane', requestId: 'cheatsheet',
  props: paneProps(columns), viewport: { columns: columns + 2, rows: 64, isFullscreen: true },
})

type Pane = Awaited<ReturnType<typeof mountPane>>

const has = async (pane: Pane, text: string | RegExp): Promise<boolean> =>
  (await pane.find({ type: 'Text', text })) !== undefined

describe('cheatsheet', () => {
  test('the command opens and closes the pane', async ($, on) => {
    const world = setup(on)
    await start($, world)
    expect(world.commands).toEqual(['cheatsheet'])
    expect(await run($, world)).toBe('Opened the cheat sheet.')
    expect(world.opened).toEqual([
      expect.objectContaining({ id: 'cheatsheet', focus: true, closeOnEscape: true, rows: 24, columns: 48 }),
    ])
    expect(await run($, world)).toBe('Closed the cheat sheet.')
    expect(world.closed).toEqual(['cheatsheet'])
    expect(world.logs).toEqual([])
  })

  // The test engine cannot raise ui.key, so this test runs the registered hook itself.
  test('the chord opens and closes the pane, and no other key or tool call has a hook', async () => {
    const hooks: { event: string; matcher: unknown; hook: (...args: unknown[]) => unknown }[] = []
    const on = (event: string, ...rest: unknown[]): void => {
      hooks.push({ event, matcher: rest.length > 1 ? rest[0] : undefined, hook: rest.at(-1) as (typeof hooks)[number]['hook'] })
    }
    register(on as unknown as On, {})
    expect(hooks.map(one => one.event).filter(event => event.startsWith('tool.'))).toEqual([])
    const keys = hooks.filter(one => one.event === 'ui.key')
    // No component in the matcher: the hook hears the chord at the prompt and in the pane.
    expect(keys.map(one => one.matcher)).toEqual([{ key: CHORD }])

    const calls: string[] = []
    const ui = {
      panes: async () => (calls.filter(call => call === 'open').length > calls.filter(call => call === 'close').length
        ? [{ id: 'cheatsheet' }]
        : []),
      open: async () => {
        calls.push('open')
        return { isPlaced: true }
      },
      close: async () => {
        calls.push('close')
      },
      log: () => undefined,
    }
    // The file and the store never answer: the open must not wait for them, or the key goes on after 50 ms.
    const never = (): Promise<never> => new Promise(() => undefined)
    const $ = { ui, settings: { read: never }, store: { get: never } }
    for (const expected of [['open'], ['open', 'close'], ['open', 'close', 'open']]) {
      expect(await keys[0]?.hook($, { key: CHORD })).toEqual({})
      expect(calls).toEqual(expected)
    }
  })

  test('a pane without room says so', async ($, on) => {
    const world = setup(on)
    world.isPlaced = false
    await start($, world)
    await run($, world)
    expect(world.toasts).toEqual(['The cheat sheet waits for a terminal with more room.'])
  })

  test('each open reads keybindings.json again', async ($, on) => {
    const world = setup(on)
    await start($, world)
    await run($, world)
    let pane = await mountPane($, 48)
    expect(await has(pane, /C-g {2}edit draft/)).toBe(true)
    await pane.unmount()
    await run($, world)

    world.files.set(FILE, JSON.stringify({ bindings: [{ context: 'Chat', bindings: { 'ctrl+g': null, 'meta+e': 'chat:externalEditor' } }] }))
    await run($, world)
    pane = await mountPane($, 48)
    expect(await has(pane, /M-e {2}edit draft/)).toBe(true)
    expect(await has(pane, /C-g {2}edit draft/)).toBe(false)
    await pane.unmount()
  })

  test('CLAUDE_CONFIG_DIR sets the folder of the file', async ($, on) => {
    const world = setup(on)
    world.env.CLAUDE_CONFIG_DIR = '/config'
    world.files.set('/config/keybindings.json', JSON.stringify({ bindings: [{ context: 'Chat', bindings: { 'meta+g': 'command:compact' } }] }))
    await start($, world)
    await run($, world)
    const pane = await mountPane($, 48)
    expect(await has(pane, /M-g {2}\/compact/)).toBe(true)
    await pane.unmount()
  })

  test('the Vim section follows editorMode', async ($, on) => {
    const world = setup(on)
    await start($, world)
    for (const [mode, isShown] of [['vim', true], ['normal', false]] as const) {
      world.editorMode = mode
      await run($, world)
      const pane = await mountPane($, 48)
      expect(await has(pane, /^Vim ─+$/)).toBe(isShown)
      await pane.unmount()
      await run($, world)
    }
  })

  test('m and l change the view, and the next session keeps the choices', async ($, on) => {
    const world = setup(on)
    await start($, world)
    await run($, world)
    let pane = await mountPane($, 120)
    const columns = async (): Promise<number> =>
      (await pane.findAll({ type: 'Box' })).filter(box => box.key?.startsWith('cheatsheet-column:')).length
    expect(await has(pane, /suspend to the shell/)).toBe(false)
    expect(await columns()).toBe(3)
    expect((await pane.find({ key: 'cheatsheet-rare' }))?.props.hotkey).toBe('m')
    expect((await pane.find({ key: 'cheatsheet-list' }))?.props.hotkey).toBe('l')
    await pane.press({ key: 'cheatsheet-rare' })
    await pane.press({ key: 'cheatsheet-list' })
    await pane.unmount()
    pane = await mountPane($, 120)
    expect(await has(pane, /suspend to the shell/)).toBe(true)
    expect(await columns()).toBe(1)
    await pane.unmount()
    expect(world.store.get('choices')).toEqual({ showRare: true, isList: true })
  })

  test('saved choices apply at the first open of a session', async ($, on) => {
    const world = setup(on)
    world.store.set('choices', { showRare: true, isList: 'sideways' })
    await start($, world)
    await run($, world)
    const pane = await mountPane($, 120)
    expect(await has(pane, /suspend to the shell/)).toBe(true)
    expect((await pane.findAll({ type: 'Box' })).filter(box => box.key?.startsWith('cheatsheet-column:'))).toHaveLength(3)
    await pane.unmount()
  })

  test('a narrow pane has no grid control', async ($, on) => {
    const world = setup(on)
    await start($, world)
    await run($, world)
    const pane = await mountPane($, 48)
    expect(await pane.find({ key: 'cheatsheet-rare' })).toBeDefined()
    expect(await pane.find({ key: 'cheatsheet-list' })).toBeUndefined()
    await pane.unmount()
  })

  test('a broken file shows one red line above the defaults', async ($, on) => {
    const world = setup(on)
    world.files.set(FILE, '{ "bindings": [')
    await start($, world)
    await run($, world)
    const pane = await mountPane($, 48)
    const texts = await pane.findAll({ type: 'Text' })
    const red = texts.filter(text => text.text.startsWith('keybindings.json'))
    expect(texts.findIndex(text => text.text.startsWith('keybindings.json')))
      .toBeLessThan(texts.findIndex(text => /^Prompt ─+$/.test(text.text)))
    expect(red).toHaveLength(1)
    expect(red[0]?.props.color).toBe('error')
    expect(red[0]?.text).toMatch(/^keybindings\.json: /)
    expect(await has(pane, /Enter {2}send prompt/)).toBe(true)
    await pane.unmount()
    expect(world.logs).toHaveLength(1)
  })

  test('a read failure or a storage failure logs one line and still opens the sheet', async ($, on) => {
    const world = setup(on)
    world.files.set(FILE, '{ "bindings": [] }')
    world.failRead = true
    await start($, world)
    await run($, world)
    expect(world.logs).toEqual([expect.stringMatching(/permission denied/)])
    let pane = await mountPane($, 48)
    expect(await has(pane, /^keybindings\.json: .*permission denied/)).toBe(true)
    expect(await has(pane, /Enter {2}send prompt/)).toBe(true)
    await pane.unmount()
    await run($, world)

    world.failRead = false
    world.failStore = true
    world.logs.length = 0
    await run($, world)
    expect(world.logs).toEqual([expect.stringMatching(/store unreadable/)])
    pane = await mountPane($, 48)
    expect(await has(pane, /Enter {2}send prompt/)).toBe(true)
    await pane.press({ key: 'cheatsheet-rare' })
    await pane.unmount()
    expect(world.logs).toEqual([expect.stringMatching(/store unreadable/), expect.stringMatching(/store unwritable/)])
    pane = await mountPane($, 48)
    expect(await has(pane, /suspend to the shell/)).toBe(true)
    await pane.unmount()
  })

  test('the drawn sheet fits each width and ends with the version', async ($, on) => {
    const world = setup(on)
    world.store.set('choices', { showRare: true, isList: false })
    world.files.set(FILE, '{ "bindings": [')
    await start($, world)
    await run($, world)
    for (const width of [24, 32, 48, 80, 120, 200]) {
      const pane = await mountPane($, width)
      const texts = await pane.findAll({ type: 'Text' })
      expect(texts.at(-1)?.text).toBe('defaults from 2.1.353')
      for (const text of texts) {
        // The error line can be longer than the pane. The terminal cuts it.
        if (text.text.startsWith('keybindings.json')) expect(text.props.wrap).toBe('truncate-end')
        else expect(cells(text.text)).toBeLessThanOrEqual(width)
      }
      await pane.unmount()
    }
  })
})
