import type { ReactNode } from 'react'

/** One of several, without a script: daisyUI's tabs are radio buttons, so arrows and a screen reader know them. */
export function Pick({ name, label, items }: { name: string; label: string; items: { words: string; body: ReactNode }[] }) {
  return (
    <div className="tabs tabs-box tabs-lg justify-center bg-transparent p-0 shadow-none" role="radiogroup" aria-label={label}>
      {items.map((it, i) => [
        <input key={`i${i}`} type="radio" name={name} className="tab rounded-full px-5" aria-label={it.words} defaultChecked={i === 0} />,
        <div key={`b${i}`} className="tab-content pt-10">{it.body}</div>,
      ])}
    </div>
  )
}
