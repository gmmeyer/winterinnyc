// What the visitor chose, kept in the browser, and what suits this device when they haven't.
export const TIERS = ['phone', 'medium', 'high', 'ultra']
export const touchFirst = matchMedia('(pointer: coarse)').matches
export const phone = touchFirst && Math.min(screen.width, screen.height) < 900

export type Prefs = { quality: string; res: number; sens: number; volume: number; view: 'first' | 'third' }
const DEFAULTS: Prefs = { quality: 'auto', res: 1, sens: 1, volume: 0.8, view: 'first' }

export function loadPrefs(): Prefs {
  try { return { ...DEFAULTS, ...JSON.parse(localStorage.getItem('winter.settings') ?? '{}') } } catch { return { ...DEFAULTS } }
}
export function savePrefs(prefs: Prefs) {
  try { localStorage.setItem('winter.settings', JSON.stringify(prefs)) } catch { /* private browsing */ }
}

// Ultra is never picked for anyone: it has to be asked for.
export function autoTier() {
  if (phone) return 0
  const memory = (navigator as any).deviceMemory ?? 8
  return touchFirst || memory <= 4 || navigator.hardwareConcurrency <= 4 ? 1 : 2
}

// Where we were, kept across the reload a change of quality needs.
export type Place = { x: number; z: number; yaw: number; hour: number; weather: number; riding?: boolean }
export function keepPlace(place: Place) { try { sessionStorage.setItem('winter.place', JSON.stringify(place)) } catch { /* private browsing */ } }
export function takePlace(): Place | undefined {
  try {
    const kept = sessionStorage.getItem('winter.place')
    sessionStorage.removeItem('winter.place')
    return kept ? JSON.parse(kept) : undefined
  } catch { return undefined }
}

/** Photographs taken in the game, the newest first: small pictures that never leave this browser. */
export type Photo = { day: number; src: string }
const PHOTOS = 3
export const savedPhotos = (): Photo[] => {
  try {
    const all = JSON.parse(localStorage.getItem('winter.photos') ?? '[]')
    return Array.isArray(all) ? all.filter(p => p && Number.isFinite(p.day) && typeof p.src === 'string' && p.src.startsWith('data:image/')).slice(0, PHOTOS) : []
  } catch { return [] }
}
export function savePhoto(photo: Photo) {
  // Full (a browser gives a page some 5 MB): let the oldest go.
  for (let keep = PHOTOS - 1; keep >= 0; keep--) {
    try { return localStorage.setItem('winter.photos', JSON.stringify([photo, ...savedPhotos().slice(0, keep)])) } catch { /* try with fewer; none in a private window */ }
  }
}
/** Today by the visitor's own calendar, as days since 1970. */
export const today = () => Math.floor((Date.now() - new Date().getTimezoneOffset() * 60000) / 86400000)

/** How far quests have come: the engine's own words (blood/quests.blood), kept as they are. `&eve` in the address is for looking
 *  at how it all ends: every quest done, and nothing of it remembered. */
const eve = new URLSearchParams(location.search).has('eve')
export const savedQuests = () => { try { return eve ? 'eve:1' : localStorage.getItem('winter.quests') ?? '' } catch { return '' } }
export const saveQuests = (kept: string) => { try { if (!eve) localStorage.setItem('winter.quests', kept) } catch { /* private window */ } }
