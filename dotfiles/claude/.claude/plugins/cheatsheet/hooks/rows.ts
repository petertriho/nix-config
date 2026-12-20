/** One action in one context, or fixed keys that keybindings.json does not know. */
export type Part = {
  text: string
  context?: string
  action?: string
  /** Fixed prompt keys, in the spelling of keybindings.json. An entry of the person can replace them. */
  fixed?: readonly string[]
  /** Keys shown as written, such as the Vim keys. */
  typed?: readonly string[]
}

/** One row of the sheet. A row with more than one part falls apart when its parts do not match. */
export type RowSpec = { section: string; text: string; parts: readonly Part[]; rare: boolean }

type Draft = Omit<RowSpec, 'section' | 'rare'>

/** The chord that the plugin handles itself, in the spelling of keybindings.json. */
export const CHORD = 'ctrl+x g'

export const VIM_SECTIONS: readonly string[] = ['Vim', 'Vim text objects', 'Vim visual mode']

export const COMMANDS = 'Commands'

/** The sections with everyday keys, in order. The Vim helpers show only rare keys. */
export const EVERYDAY_SECTIONS = [
  'Prompt', 'Session', 'View', 'Panes', 'Transcript', 'Editing', ...VIM_SECTIONS, COMMANDS,
] as const

/** The section for each context that has no everyday keys. */
export const CONTEXT_SECTIONS: Readonly<Record<string, string>> = {
  Confirmation: 'Dialogs',
  PermissionPrompt: 'Permission prompt',
  HeldMessage: 'Held message',
  Autocomplete: 'Autocomplete',
  HistorySearch: 'History search',
  Select: 'Lists',
  MessageSelector: 'Rewind list',
  Tabs: 'Tabs',
  Settings: 'Settings',
  ModelPicker: 'Model picker',
  EffortSlider: 'Effort slider',
  ThemePicker: 'Theme picker',
  Plugin: 'Plugins',
  Attachments: 'Attachments',
  Footer: 'Footer',
  Help: 'Help',
  DiffPanel: 'Diff panel',
  DiffDialog: 'Diff viewer',
  Agents: 'Agent view',
  AbovePrompt: 'Band',
  AbovePromptInput: 'Field in band',
  AbovePromptSelect: 'List in band',
  PaneField: 'Field in pane',
  VoiceCall: 'Voice call',
}

/** Contexts that are active together at the prompt. Their actions share the everyday sections. */
export const PROMPT_CONTEXTS: readonly string[] = ['Global', 'Chat', 'Task', 'Scroll']

/** Second ways to press an everyday key. They show with the rare keys. */
export const ALIASES: Readonly<Record<string, readonly string[]>> = {
  Chat: [
    'ctrl+enter', 'ctrl+x ctrl+e', 'ctrl+-', 'ctrl+shift+-', 'ctrl+shift+_',
    'ctrl+x ctrl+=', 'ctrl+x =', 'ctrl+x ctrl+-', 'ctrl+x ctrl+_', 'ctrl+x -',
  ],
  Task: ['ctrl+x ctrl+b'],
  Pane: ['ctrl+x up', 'ctrl+x down'],
  Transcript: ['ctrl+p', 'ctrl+n', 'up', 'down', 'home', 'end', 'escape', 'ctrl+c'],
}

const at = (context: string, action: string, text: string): Draft => ({ text, parts: [{ context, action, text }] })

const pair = (context: string, actions: readonly [string, string], text: string, each: readonly [string, string]): Draft => ({
  text,
  parts: [{ context, action: actions[0], text: each[0] }, { context, action: actions[1], text: each[1] }],
})

const fixed = (keys: readonly string[], text: string): Draft => ({ text, parts: [{ fixed: keys, text }] })

const fixedPair = (keys: readonly [string, string], text: string, each: readonly [string, string]): Draft => ({
  text,
  parts: [{ fixed: [keys[0]], text: each[0] }, { fixed: [keys[1]], text: each[1] }],
})

const typed = (keys: string, text: string): Draft => ({ text, parts: [{ typed: [keys], text }] })

const everyday = (section: string, drafts: readonly Draft[]): RowSpec[] =>
  drafts.map(draft => ({ ...draft, section, rare: false }))

const rare = (section: string, drafts: readonly Draft[]): RowSpec[] =>
  drafts.map(draft => ({ ...draft, section, rare: true }))

// Descriptions are short and lowercase. The order is the order on the sheet.
export const ROWS: readonly RowSpec[] = [
  ...everyday('Prompt', [
    at('Chat', 'chat:submit', 'send prompt'),
    at('Chat', 'chat:newline', 'new line'),
    at('Chat', 'chat:queueSubmit', 'queue prompt'),
    at('Chat', 'chat:sendNow', 'send queued prompts now'),
    at('Chat', 'chat:stash', 'stash / restore draft'),
    at('Chat', 'chat:externalEditor', 'edit draft in $EDITOR'),
    at('Chat', 'chat:imagePaste', 'paste image'),
    at('Global', 'history:search', 'search prompt history'),
    pair('Chat', ['history:previous', 'history:next'], 'prev / next prompt', ['prev prompt', 'next prompt']),
    at('Chat', 'chat:undo', 'undo edit'),
    typed('/', 'command or skill'),
    typed('!', 'shell mode'),
    typed('@', 'mention a file'),
  ]),
  ...rare('Prompt', [
    typed(':', 'emoji'),
    typed('\\ Enter', 'new line'),
    fixed(['shift+enter'], 'new line (most terminals)'),
    at('Chat', 'voice:pushToTalk', 'dictate, when voice is on'),
    at('Chat', 'chat:workflowKeywordToggle', 'use / ignore ultracode keyword'),
    at('Chat', 'chat:reviewOffer', 'answer the review offer'),
  ]),

  ...everyday('Session', [
    at('Chat', 'chat:cancel', 'interrupt Claude'),
    at('Global', 'app:interrupt', 'interrupt / clear draft'),
    typed('Esc Esc', 'clear draft / rewind session'),
    at('Chat', 'chat:cycleMode', 'next permission mode'),
    at('Chat', 'chat:modelPicker', 'switch model'),
    pair('Chat', ['chat:increaseEffort', 'chat:decreaseEffort'], 'more / less effort', ['more effort', 'less effort']),
    at('Chat', 'chat:thinkingToggle', 'thinking on / off'),
    at('Chat', 'chat:fastMode', 'fast mode on / off'),
    at('Task', 'task:background', 'move task to background'),
    at('Chat', 'chat:killAgents', 'stop all agents (twice)'),
    at('Global', 'app:exit', 'exit session (twice)'),
  ]),
  ...rare('Session', [
    fixed(['ctrl+z'], 'suspend to the shell'),
    typed('←', 'agent view, on empty prompt'),
    at('Chat', 'chat:defaultToNewerModel', 'default to the newer model'),
    at('Global', 'app:closeSession', 'close session'),
  ]),

  ...everyday('View', [
    at('Global', 'app:toggleTranscript', 'show transcript'),
    at('Global', 'app:toggleTodos', 'show tasks'),
    at('Global', 'app:openArtifact', 'open last artifact'),
    pair('Scroll', ['scroll:pageUp', 'scroll:pageDown'], 'page up / down', ['page up', 'page down']),
  ]),
  ...rare('View', [
    pair('Scroll', ['scroll:lineUp', 'scroll:lineDown'], 'scroll up / down', ['scroll up', 'scroll down']),
    pair('Scroll', ['scroll:top', 'scroll:bottom'], 'start / end of conversation',
      ['start of conversation', 'end of conversation']),
    pair('Scroll', ['scroll:halfPageUp', 'scroll:halfPageDown'], 'half a page up / down',
      ['half a page up', 'half a page down']),
    pair('Scroll', ['scroll:fullPageUp', 'scroll:fullPageDown'], 'full page up / down',
      ['full page up', 'full page down']),
    at('Chat', 'chat:clearInput', 'redraw screen'),
    at('Chat', 'chat:clearScreen', 'redraw screen'),
    at('Global', 'app:redraw', 'redraw screen'),
    typed('?', 'built-in help, on empty prompt'),
    at('Global', 'app:toggleBrief', 'brief view on / off'),
    pair('Global', ['app:diffFileListUp', 'app:diffFileListDown'], 'scroll diff files up / down',
      ['scroll diff files up', 'scroll diff files down']),
    at('Global', 'app:toggleReplTab', 'show diff panel'),
    at('Global', 'app:toggleDiffNoiseFilter', 'show test files in diff panel'),
    at('Global', 'app:toggleDiffPreSession', 'show older changes in diff panel'),
    at('Scroll', 'selection:copy', 'copy selection'),
    pair('Scroll', ['selection:extendLeft', 'selection:extendRight'], 'select left / right',
      ['select left', 'select right']),
    pair('Scroll', ['selection:extendUp', 'selection:extendDown'], 'select up / down', ['select up', 'select down']),
    pair('Scroll', ['selection:extendLineStart', 'selection:extendLineEnd'], 'select to start / end of line',
      ['select to start of line', 'select to end of line']),
    at('Scroll', 'selection:openLink', 'open link under cursor'),
    at('Scroll', 'selection:clear', 'clear selection'),
  ]),

  ...everyday('Panes', [
    at('Chat', 'abovePrompt:focus', 'focus band, then panes'),
    pair('Pane', ['pane:grow', 'pane:shrink'], 'grow / shrink pane', ['grow pane', 'shrink pane']),
    at('Pane', 'pane:close', 'close pane'),
    at('Chat', 'abovePrompt:toggle', 'fold band'),
    fixed([CHORD], 'this cheat sheet'),
  ]),
  ...rare('Panes', [
    pair('Pane', ['abovePrompt:next', 'abovePrompt:previous'], 'next / prev control', ['next control', 'prev control']),
    at('Pane', 'abovePrompt:press', 'press control'),
    at('Pane', 'abovePrompt:leave', 'back to prompt'),
    pair('Pane', ['pane:scrollUp', 'pane:scrollDown'], 'scroll pane up / down', ['scroll pane up', 'scroll pane down']),
    pair('Pane', ['pane:pageUp', 'pane:pageDown'], 'page up / down', ['page up', 'page down']),
    pair('Pane', ['pane:top', 'pane:bottom'], 'top / bottom of pane', ['top of pane', 'bottom of pane']),
    pair('Global', ['pane:next', 'pane:previous'], 'next / prev pane', ['next pane', 'prev pane']),
  ]),

  ...everyday('Transcript', [
    pair('Transcript', ['scroll:lineUp', 'scroll:lineDown'], 'scroll up / down', ['scroll up', 'scroll down']),
    pair('Transcript', ['scroll:top', 'scroll:bottom'], 'top / bottom of transcript',
      ['top of transcript', 'bottom of transcript']),
    typed('{ }', 'prev / next prompt'),
    at('Transcript', 'transcript:exit', 'exit transcript'),
  ]),
  ...rare('Transcript', [
    pair('Transcript', ['scroll:halfPageUp', 'scroll:halfPageDown'], 'half a page up / down',
      ['half a page up', 'half a page down']),
    pair('Transcript', ['scroll:fullPageUp', 'scroll:fullPageDown'], 'full page up / down',
      ['full page up', 'full page down']),
    typed('[', 'write transcript to scrollback'),
    typed('v', 'open transcript in $EDITOR'),
    typed('?', 'transcript help'),
    at('Transcript', 'transcript:toggleShowAll', 'show all (classic renderer)'),
  ]),

  ...everyday('Editing', [
    fixedPair(['ctrl+a', 'ctrl+e'], 'start / end of line', ['start of line', 'end of line']),
    fixedPair(['ctrl+u', 'ctrl+k'], 'delete to start / end of line', ['delete to start of line', 'delete to end of line']),
    fixed(['ctrl+w'], 'delete word back'),
    fixed(['ctrl+y'], 'paste deleted text'),
    fixedPair(['alt+b', 'alt+f'], 'back / forward a word', ['back a word', 'forward a word']),
  ]),
  ...rare('Editing', [
    fixed(['alt+d'], 'delete word forward'),
    fixed(['alt+y'], 'older deleted text, after C-y'),
  ]),

  ...everyday('Vim', [
    typed('Esc', 'normal mode'),
    typed('i a', 'insert before / after cursor'),
    typed('I A', 'insert at start / end of line'),
    typed('o O', 'open line below / above'),
    typed('v V', 'select characters / lines'),
    typed('w b', 'next / prev word'),
    typed('0 $', 'start / end of line'),
    typed('gg G', 'first / last line'),
    typed('dd yy', 'delete / copy line'),
    typed('ciw', 'change word'),
    typed('p P', 'paste after / before cursor'),
    typed('u .', 'undo / repeat change'),
  ]),
  ...rare('Vim', [
    typed('h j k l', 'left, down, up, right'),
    typed('e ^', 'end of word / first character'),
    typed('f F', 'to next / prev character x: fx'),
    typed('t T', 'to before next / after prev x'),
    typed('; ,', 'repeat f or t / in reverse'),
    typed('%', 'matching bracket'),
    typed('/', 'search prompt history'),
    typed('x r', 'delete / replace character'),
    typed('D C', 'delete / change to end of line'),
    typed('dw de db', 'delete word / to end / back'),
    typed('cw ce cb', 'change word / to end / back'),
    typed('yw ye yb', 'copy word / to end / back'),
    typed('dj dk', 'delete line and below / above'),
    typed('dgg dG', 'delete to first / last line'),
    typed('df dt', 'delete to / to before character'),
    typed('d0 c0 y0', 'delete, change, copy to start'),
    typed('d% c% y%', 'the same, to matching bracket'),
    typed('cc S', 'change line'),
    typed('s', 'change character'),
    typed('Y', 'copy line'),
    typed('>> <<', 'indent / dedent line'),
    typed('J', 'join lines'),
  ]),
  ...rare('Vim text objects', [
    typed('iw aw', 'inner / around word'),
    typed('iW aW', 'the same, to whitespace'),
    typed('i" a"', 'inner / around double quotes'),
    typed("i' a'", 'inner / around single quotes'),
    typed('i( a(', 'inner / around parentheses'),
    typed('i[ a[', 'inner / around brackets'),
    typed('i{ a{', 'inner / around braces'),
  ]),
  ...rare('Vim visual mode', [
    typed('d x', 'delete selection'),
    typed('y', 'copy selection'),
    typed('c s', 'change selection'),
    typed('p P', 'paste over selection'),
    typed('r', 'replace each character'),
    typed('~ u U', 'toggle / lower / upper case'),
    typed('> <', 'indent / dedent lines'),
    typed('J', 'join lines'),
    typed('o', 'other end of selection'),
    typed('v V', 'characters / lines, or exit'),
  ]),

  ...rare('Dialogs', [
    at('Confirmation', 'confirm:yes', 'confirm'),
    at('Confirmation', 'confirm:no', 'decline'),
    pair('Confirmation', ['confirm:previous', 'confirm:next'], 'prev / next option', ['prev option', 'next option']),
    at('Confirmation', 'confirm:nextField', 'next field'),
    at('Confirmation', 'confirm:toggle', 'toggle option'),
    at('Confirmation', 'confirm:cycleMode', 'allow for the session'),
  ]),
  ...rare('Permission prompt', [
    at('PermissionPrompt', 'permissionPrompt:allowBlocked', 'allow blocked command'),
    at('PermissionPrompt', 'permissionPrompt:allowBlockedOnce', 'allow it once'),
    at('PermissionPrompt', 'permissionPrompt:denyBlocked', 'deny it'),
    at('PermissionPrompt', 'permissionPrompt:reportUnwanted', 'report unwanted prompt'),
  ]),
  ...rare('Held message', [
    at('HeldMessage', 'heldMessage:alwaysDeliver', 'always deliver from this sender'),
  ]),
  ...rare('Autocomplete', [
    at('Autocomplete', 'autocomplete:accept', 'accept suggestion'),
    at('Autocomplete', 'autocomplete:dismiss', 'close list'),
    pair('Autocomplete', ['autocomplete:previous', 'autocomplete:next'], 'prev / next suggestion',
      ['prev suggestion', 'next suggestion']),
  ]),
  ...rare('History search', [
    at('HistorySearch', 'historySearch:next', 'next match'),
    at('HistorySearch', 'historySearch:accept', 'edit match'),
    at('HistorySearch', 'historySearch:execute', 'send match'),
    at('HistorySearch', 'historySearch:cancel', 'cancel search'),
    at('HistorySearch', 'historySearch:cycleScope', 'session, project, all'),
  ]),
  ...rare('Lists', [
    pair('Select', ['select:previous', 'select:next'], 'prev / next item', ['prev item', 'next item']),
    pair('Select', ['select:pageUp', 'select:pageDown'], 'page up / down', ['page up', 'page down']),
    pair('Select', ['select:first', 'select:last'], 'first / last item', ['first item', 'last item']),
    at('Select', 'select:accept', 'choose item'),
    at('Select', 'select:cancel', 'cancel'),
  ]),
  ...rare('Tabs', [
    pair('Tabs', ['tabs:next', 'tabs:previous'], 'next / prev tab', ['next tab', 'prev tab']),
  ]),
  ...rare('Settings', [
    pair('Settings', ['select:previous', 'select:next'], 'prev / next setting', ['prev setting', 'next setting']),
    pair('Settings', ['select:pageUp', 'select:pageDown'], 'page up / down', ['page up', 'page down']),
    pair('Settings', ['scroll:halfPageUp', 'scroll:halfPageDown'], 'half a page up / down',
      ['half a page up', 'half a page down']),
    pair('Settings', ['select:first', 'select:last'], 'first / last setting', ['first setting', 'last setting']),
    at('Settings', 'select:accept', 'change setting'),
    at('Settings', 'settings:search', 'search settings'),
    at('Settings', 'confirm:no', 'close settings'),
    pair('Settings', ['settings:periodDay', 'settings:periodWeek'], 'usage of last day / week',
      ['usage of last day', 'usage of last week']),
    at('Settings', 'settings:fixUsage', 'apply usage advice'),
    at('Settings', 'settings:retry', 'load usage again'),
    at('Settings', 'settings:sortByTokens', 'sort skills by tokens'),
  ]),
  ...rare('Model picker', [
    pair('ModelPicker', ['modelPicker:decreaseEffort', 'modelPicker:increaseEffort'], 'less / more effort',
      ['less effort', 'more effort']),
    at('ModelPicker', 'modelPicker:thisSessionOnly', 'use for this session only'),
  ]),
  ...rare('Effort slider', [
    pair('EffortSlider', ['effortSlider:decreaseEffort', 'effortSlider:increaseEffort'], 'less / more effort',
      ['less effort', 'more effort']),
    at('EffortSlider', 'effortSlider:toggleUltracode', 'ultracode on / off'),
    at('EffortSlider', 'effortSlider:thisSessionOnly', 'use for this session only'),
  ]),
  ...rare('Theme picker', [
    at('ThemePicker', 'theme:toggleSyntaxHighlighting', 'syntax colors on / off'),
    at('ThemePicker', 'theme:editCustom', 'edit custom theme'),
  ]),
  ...rare('Plugins', [
    at('Plugin', 'plugin:toggle', 'select plugin'),
    at('Plugin', 'plugin:install', 'install selected'),
    at('Plugin', 'plugin:favorite', 'mark as favorite'),
    at('Plugin', 'plugin:cycleMarketplace', 'next marketplace'),
  ]),
  ...rare('Attachments', [
    pair('Attachments', ['attachments:previous', 'attachments:next'], 'prev / next attachment',
      ['prev attachment', 'next attachment']),
    at('Attachments', 'attachments:remove', 'remove attachment'),
    at('Attachments', 'attachments:exit', 'leave attachments'),
  ]),
  ...rare('Footer', [
    pair('Footer', ['footer:up', 'footer:down'], 'up / down', ['up', 'down']),
    pair('Footer', ['footer:previous', 'footer:next'], 'prev / next item', ['prev item', 'next item']),
    at('Footer', 'footer:openSelected', 'open item'),
    at('Footer', 'footer:close', 'stop or remove agent'),
    at('Footer', 'footer:clearSelection', 'back to prompt'),
  ]),
  ...rare('Help', [at('Help', 'help:dismiss', 'close help')]),
  ...rare('Diff panel', [at('DiffPanel', 'app:cycleDiffBase', 'next base to compare with')]),
  ...rare('Diff viewer', [
    pair('DiffDialog', ['diff:previousFile', 'diff:nextFile'], 'prev / next file', ['prev file', 'next file']),
    pair('DiffDialog', ['diff:previousSource', 'diff:nextSource'], 'prev / next source', ['prev source', 'next source']),
    pair('DiffDialog', ['scroll:pageUp', 'scroll:pageDown'], 'half a page up / down',
      ['half a page up', 'half a page down']),
    pair('DiffDialog', ['scroll:fullPageUp', 'scroll:fullPageDown'], 'full page up / down',
      ['full page up', 'full page down']),
    pair('DiffDialog', ['scroll:top', 'scroll:bottom'], 'top / bottom', ['top', 'bottom']),
    at('DiffDialog', 'diff:back', 'back to files'),
    at('DiffDialog', 'diff:dismiss', 'close diff'),
  ]),
  ...rare('Agent view', [
    at('Agents', 'agents:find', 'find session'),
    at('Agents', 'agents:rename', 'rename session'),
    at('Agents', 'agents:togglePin', 'pin session'),
    at('Agents', 'agents:switchView', 'group by state / folder'),
    pair('Agents', ['agents:previousGroup', 'agents:nextGroup'], 'prev / next group', ['prev group', 'next group']),
  ]),
  ...rare('Band', [
    pair('AbovePrompt', ['abovePrompt:next', 'abovePrompt:previous'], 'next / prev control',
      ['next control', 'prev control']),
    at('AbovePrompt', 'abovePrompt:press', 'press control'),
    at('AbovePrompt', 'abovePrompt:leave', 'back to prompt'),
    pair('AbovePrompt', ['pane:scrollUp', 'pane:scrollDown'], 'scroll up / down', ['scroll up', 'scroll down']),
    pair('AbovePrompt', ['pane:pageUp', 'pane:pageDown'], 'page up / down', ['page up', 'page down']),
    pair('AbovePrompt', ['pane:top', 'pane:bottom'], 'top / bottom', ['top', 'bottom']),
  ]),
  ...rare('Field in band', [
    pair('AbovePromptInput', ['abovePrompt:next', 'abovePrompt:previous'], 'next / prev control',
      ['next control', 'prev control']),
    at('AbovePromptInput', 'abovePrompt:press', 'submit field'),
    at('AbovePromptInput', 'abovePrompt:leave', 'back to prompt'),
  ]),
  ...rare('List in band', [
    pair('AbovePromptSelect', ['abovePrompt:highlightPrevious', 'abovePrompt:highlightNext'], 'prev / next option',
      ['prev option', 'next option']),
    pair('AbovePromptSelect', ['abovePrompt:next', 'abovePrompt:previous'], 'next / prev control',
      ['next control', 'prev control']),
    at('AbovePromptSelect', 'abovePrompt:press', 'choose option'),
    at('AbovePromptSelect', 'abovePrompt:leave', 'back to prompt'),
  ]),
  ...rare('Field in pane', [
    pair('PaneField', ['pane:pageUp', 'pane:pageDown'], 'page up / down', ['page up', 'page down']),
    at('PaneField', 'pane:close', 'close pane'),
  ]),
  ...rare('Voice call', [
    at('VoiceCall', 'voice:callMute', 'mute'),
    at('VoiceCall', 'voice:callHangUp', 'hang up'),
  ]),
]
