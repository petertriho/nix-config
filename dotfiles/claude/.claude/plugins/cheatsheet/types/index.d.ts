/** One way to press a key, in the short notation. A rare key shows only with the rare keys. */
export type SheetKey = { text: string; rare: boolean }

export type SheetRow = {
  keys: SheetKey[]
  text: string
  rare: boolean
  /** The text is an action name, because the table does not describe the action. */
  italic: boolean
}

export type SheetSection = { title: string; rows: SheetRow[] }

export type Sheet = {
  sections: SheetSection[]
  /** Why keybindings.json was not used. The sections then show the defaults. */
  error: string | null
}

/** What the m and l controls change. Plugin storage keeps it for the next session. */
export type SheetChoices = { showRare: boolean; isList: boolean }

declare module 'claude-code' {
  interface PluginState {
    cheatsheet: {
      sheet: Shaped<Sheet>
      choices: SheetChoices
    }
  }
}
