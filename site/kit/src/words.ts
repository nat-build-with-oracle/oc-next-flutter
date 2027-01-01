/** Each sentence stands where it is used, in both languages. */
export type Lang = 'en' | 'th'
export type Both = { en: string; th: string }
export const both = (en: string, th: string): Both => ({ en, th })
