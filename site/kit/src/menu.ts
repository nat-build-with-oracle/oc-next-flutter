import type { Both } from './words'

/** One menu for the head, the phone and the foot: they cannot drift apart. */
export type MenuItem = { to: string; words: Both; panel?: PanelGroup[] }
/** What opens under an item in the head of a wide window. [soon]: being made; its way leads to where that can be read. */
export type PanelGroup = { words: Both; sign: 'computer' | 'phone' | 'browser' | 'tv'; items: { name: Both; to: string; soon?: boolean }[] }
export type Menu = { home: MenuItem; items: MenuItem[]; source: MenuItem }
