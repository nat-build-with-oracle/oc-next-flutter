export type State = 'works' | 'waits' | 'free' | 'sleeps'

const palette = ['#C9A227', '#3F8F6B', '#4A6FD0', '#B5702A', '#8A4F9D', '#B23A48', '#2F7F8E', '#6B7A2F', '#C2577A', '#5B6472']

/** The same colour for the same name as in the app: UTF-8, seed 7, times 31. */
export function colorOf(name: string): string {
  let h = 7
  for (const b of new TextEncoder().encode(name)) h = (Math.imul(h, 31) + b) >>> 0
  return palette[h % palette.length]!
}
const letters = (name: string) => (name.includes(' ') ? name.split(' ').map(w => w[0]).join('').slice(0, 2) : name.slice(0, 2))

/** An oracle as the app draws it: a ring that turns while it works, a dot when it waits for the person, paler asleep. */
export function Face({ name, state = 'free', size = 44, says }: { name: string; state?: State; size?: number; says?: string }) {
  return (
    <span className={`face face-${state}`} style={{ width: size, height: size }} role={says ? 'img' : undefined} aria-label={says} aria-hidden={says ? undefined : true}>
      <span className="face-body" style={{ background: colorOf(name), fontSize: size * 0.36 }}>{letters(name)}</span>
      {state === 'works' && <svg className="face-ring" viewBox="0 0 54 54" style={{ color: colorOf(name) }}><circle cx="27" cy="27" r="25.5" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeDasharray="105 56" /></svg>}
      {state === 'waits' && <span className="face-dot" />}
    </span>
  )
}
