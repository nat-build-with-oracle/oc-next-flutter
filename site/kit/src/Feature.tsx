import type { ReactNode } from 'react'

/** Words beside the picture that proves them. */
export function Feature({ title, children, shot, isTurned }: { title: string; children: ReactNode; shot: ReactNode; isTurned?: boolean }) {
  return (
    <article className="grid items-center gap-8 md:grid-cols-2 md:gap-16">
      <div className={isTurned ? 'md:order-2' : ''}>
        <h3 className="text-2xl font-semibold text-balance md:text-3xl">{title}</h3>
        <div className="mt-3 max-w-[46ch] space-y-3 text-lg text-quiet">{children}</div>
      </div>
      <div className="flex justify-center">{shot}</div>
    </article>
  )
}
