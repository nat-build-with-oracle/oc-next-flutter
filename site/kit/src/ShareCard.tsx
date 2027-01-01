import type { ReactNode } from 'react'

/** What a chat or a feed shows of a link: 1200 by 630, often no wider than a thumb. So few words, and large ones. */
export function ShareCard({ icon, name, lines, note, picture }: { icon: string; name: string; lines: string[]; note: string; picture: ReactNode }) {
  return (
    <div className="relative h-[630px] w-[1200px] overflow-hidden bg-base-200 text-base-content">
      <div className="flex h-full w-[800px] flex-col justify-between py-14 pl-16">
        <p className="flex items-center gap-5 text-4xl font-semibold"><img src={icon} width={76} height={76} alt="" />{name}</p>
        <p className="share-lines font-semibold">{lines.map(l => <span key={l} className="block whitespace-nowrap">{l}</span>)}</p>
        <p className="text-3xl text-quiet">{note}</p>
      </div>
      <div className="absolute top-14 right-16 w-[330px]">{picture}</div>
    </div>
  )
}
