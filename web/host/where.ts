// The nearest street corner (public/corners.json, made by tools/winter/make_corners.py), the clock and the
import { get } from './net'
// temperature, and the places one can go to.

/// pitch: degrees up. Each is where one sees the thing itself (`node tools/places.mjs` takes a picture of every one).
export type Spot = { name: string; x: number; z: number; yaw: number; pitch?: number }
// A spot in the street, facing the thing (yaw in degrees: 0 north, positive turns left).
const facing = (name: string, x: number, z: number, tx: number, tz: number): Spot =>
  ({ name, x, z, yaw: Math.round(Math.atan2(x - tx, z - tz) * 180 / Math.PI) })
export const PLACES: Spot[] = [
  // (The foot of the stoop on W 78th St: home.blood's HOUSE.)
  { name: 'Home', x: 653.05, z: -2675.93, yaw: -29.2 },
  { name: 'Times Square', x: 13, z: -67, yaw: 160 },
  { name: 'Rockefeller Center', x: 634, z: -51, yaw: 61, pitch: 7 },
  { name: 'Bryant Park', x: 186.35, z: 492.18, yaw: -62.9 },
  { name: 'Grand Central', x: 632, z: 636, yaw: -58, pitch: 12 },
  // (Up Fifth Avenue from 29th Street: nearer by, the houses across the street hide it.)
  { name: 'Empire State Building', x: -121, z: 1441, yaw: -15, pitch: 14 },
  { name: 'Flatiron', x: -291, z: 1711, yaw: 167 },
  { name: 'Washington Square', x: -968.4, z: 2959, yaw: 140, pitch: 8 },
  facing('Union Square', -429, 2571, -450, 2530),
  facing('Columbus Circle', 317, -1170, 375, -1160),
  { name: 'Bethesda Fountain', x: 1230.2, z: -1792.2, yaw: -17, pitch: 7 },
  { name: 'Wollman Rink', x: 905, z: -1050, yaw: -50, pitch: -2 },
  { name: 'Gracie Mansion', x: 3615, z: -2022, yaw: 112, pitch: 4 },
  // (The Stock Exchange; Trinity Church shows on turning right.)
  { name: 'Wall Street', x: -2114.8, z: 5657.1, yaw: 117.4, pitch: 16 },
]

// Whether that's in the apartment on W 78th St (home.blood's HOUSE, home_room.blood's walls): nobody can be there but indoors.
export function atHome(x: number, z: number) {
  const dx = x - 654.99, dz = z + 2679.405, c = Math.cos(-0.5088), s = Math.sin(-0.5088)
  const across = c * dx - s * dz, deep = s * dx + c * dz
  return across > -1.02 && across < 4.86 && deep > -16.4 && deep < -0.3
}

type CornerFile = { names: string[]; at: number[] }
export class Corners {
  private data?: CornerFile
  private current = -1
  constructor(url: string) { get(url).then(r => r.json()).then(d => { this.data = d }).catch(() => {}) }

  /** The two streets that meet nearest to (x, z), whatever was named before. */
  at(x: number, z: number): string[] {
    const d = this.data
    let best = -1, near = 500 ** 2
    if (d) for (let k = 0; k < d.at.length; k += 4) {
      const away = (d.at[k] - x) ** 2 + (d.at[k + 1] - z) ** 2
      if (away < near) { near = away; best = k }
    }
    return d && best >= 0 ? [d.names[d.at[best + 2]], d.names[d.at[best + 3]]] : []
  }
  // The two streets to name at (x, z): [] when there's nothing to say.
  near(x: number, z: number): string[] {
    const d = this.data
    if (!d) return []
    let best = -1, near = Infinity
    for (let k = 0; k < d.at.length; k += 4) {
      const away = (d.at[k] - x) ** 2 + (d.at[k + 1] - z) ** 2
      if (away < near) { near = away; best = k }
    }
    near = Math.sqrt(near)
    if (near > 90 && inCentralPark(x, z)) return ['Central Park']
    if (near > 500) return []
    // Stay with the corner we named until another is clearly nearer.
    const held = this.current < 0 ? Infinity : Math.hypot(d.at[this.current] - x, d.at[this.current + 1] - z)
    if (held > near + 8) this.current = best
    return [d.names[d.at[this.current + 2]], d.names[d.at[this.current + 3]]]
  }
}
// Along the grid (29 degrees off north), from 59th Street at Fifth Avenue (audio.blood has the same).
function inCentralPark(x: number, z: number) {
  const dx = x - 1051, dz = z + 714
  const up = dx * 0.485 - dz * 0.875, west = -dx * 0.875 - dz * 0.485
  return up > 10 && up < 4090 && west > 15 && west < 830
}

export function clock(hour: number) {
  const minutes = Math.floor(hour * 60) % 1440, h = Math.floor(minutes / 60)
  return `${h % 12 || 12}:${String(minutes % 60).padStart(2, '0')} ${h < 12 ? 'am' : 'pm'}`
}
// A January day in New York, degrees Fahrenheit: by the weather, warmest at two in the afternoon.
export function temperature(hour: number, weather: number) {
  return Math.round([24, 27, 29, 21][weather] + 4 * Math.cos((hour - 14) / 24 * 2 * Math.PI))
}
