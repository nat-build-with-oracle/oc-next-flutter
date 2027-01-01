/** The cat and the robot of the icon, who talk with each other. Their own ground melts into the page's green. */
export function Friends({ src, alt, width, height }: { src: string; alt: string; width: number; height: number }) {
  return <img className="friends" src={src} alt={alt} width={width} height={height} loading="eager" fetchPriority="high" decoding="async" />
}
