import type { Both } from './words'

/** One menu for the head, the phone and the foot: they cannot drift apart. */
export type MenuItem = { to: string; words: Both }
export type Menu = { home: MenuItem; items: MenuItem[]; source: MenuItem }
