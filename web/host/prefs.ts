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
export type Place = { x: number; z: number; yaw: number; hour: number; weather: number }
export function keepPlace(place: Place) { try { sessionStorage.setItem('winter.place', JSON.stringify(place)) } catch { /* private browsing */ } }
export function takePlace(): Place | undefined {
  try {
    const kept = sessionStorage.getItem('winter.place')
    sessionStorage.removeItem('winter.place')
    return kept ? JSON.parse(kept) : undefined
  } catch { return undefined }
}

/** How far quests have come: the engine's own words (blood/quests.blood), kept as they are. `&eve` in the address is for looking
 *  at how it all ends: every quest done, and nothing of it remembered. */
const eve = new URLSearchParams(location.search).has('eve')
export const savedQuests = () => { try { return eve ? 'eve:1' : localStorage.getItem('winter.quests') ?? '' } catch { return '' } }
export const saveQuests = (kept: string) => { try { if (!eve) localStorage.setItem('winter.quests', kept) } catch { /* private window */ } }
