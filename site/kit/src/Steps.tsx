import type { ReactNode } from 'react'

/** Things that are done one after the other, on one line. */
export function Steps({ items }: { items: { title: string; body: ReactNode }[] }) {
  return (
    <ol className="steps-line">
      {items.map((it, i) => (
        <li key={i}><span aria-hidden>{i + 1}</span><div><h3 className="text-2xl">{it.title}</h3><div className="mt-2 max-w-[60ch] text-quiet">{it.body}</div></div></li>
      ))}
    </ol>
  )
}
