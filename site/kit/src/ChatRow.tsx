import { Face, type State } from './Face'

/** A line of the list, as in the app. */
export function ChatRow({ name, place, line, state, time, isNew }: { name: string; place: string; line: string; state: State; time: string; isNew?: boolean }) {
  return (
    <li className="flex items-center gap-4 px-4 py-3">
      <Face name={name} state={state} />
      <div className="min-w-0 flex-1">
        <p className="flex items-baseline gap-2">
          <b className="font-semibold">{name}</b>
          <span className="truncate text-sm text-quiet">{place}</span>
          <span className="ml-auto shrink-0 text-sm text-quiet tabular-nums">{time}</span>
        </p>
        <p className={`flex items-center gap-2 ${state === 'waits' ? 'text-waits' : isNew ? '' : 'text-quiet'}`}>
          <span className="truncate">{line}</span>
          {isNew && <span className="ml-auto size-2.5 shrink-0 rounded-full bg-primary" />}
        </p>
      </div>
    </li>
  )
}
