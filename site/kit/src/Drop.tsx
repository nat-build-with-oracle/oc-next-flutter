import type { ReactNode } from 'react'

/** Words above a picture, and a line that falls from them onto the very spot they speak of. */
export function Drop({ title, children, shot, x, y }: { title: string; children: ReactNode; shot: ReactNode; x: number; y: number }) {
  return (
    <article className="drop">
      <div className="drop-words"><h3 className="text-2xl">{title}</h3><div className="mt-2 text-quiet">{children}</div></div>
      <div className="drop-shot">{shot}<span aria-hidden className="drop-line" style={{ left: `${x}%`, height: `calc(${y}% + 1rem + var(--lift))` }} /></div>
    </article>
  )
}
