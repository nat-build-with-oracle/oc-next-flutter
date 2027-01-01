/** A real picture of the app, in the plain shape of its device. */
export type ShotProps = { src: string; alt: string; width: number; height: number; kind: 'phone' | 'tablet' | 'desk'; eager?: boolean; className?: string }

export function Shot({ src, alt, width, height, kind, eager, className = '' }: ShotProps) {
  return <img className={`shot shot-${kind} ${className}`} src={src} alt={alt} width={width} height={height} loading={eager ? 'eager' : 'lazy'} fetchPriority={eager ? 'high' : undefined} decoding="async" />
}
