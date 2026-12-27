// The nearest street corner (public/corners.json, made by tools/winter/make_corners.py), the clock and the
import { get } from './net'
// temperature, and the places one can go to.

export type Spot = { name: string; x: number; z: number; yaw: number }
// A spot in the street, facing the thing (yaw in degrees: 0 north, positive turns left).
const facing = (name: string, x: number, z: number, tx: number, tz: number): Spot =>
  ({ name, x, z, yaw: Math.round(Math.atan2(x - tx, z - tz) * 180 / Math.PI) })
export const PLACES: Spot[] = [
  { name: 'Times Square', x: 13, z: -67, yaw: 160 },
  facing('Rockefeller Center', 650, 10, 585, -78),
  facing('Bryant Park', 117, 349, 165, 471),
  facing('Grand Central', 525, 577, 652, 658),
  facing('Empire State Building', -38, 1250, -10, 1110),
  { name: 'Flatiron', x: -291, z: 1711, yaw: 167 },
  facing('Washington Square', -960, 2951, -985, 3000),
  facing('Union Square', -429, 2571, -450, 2530),
  facing('Columbus Circle', 317, -1170, 375, -1160),
  facing('Wollman Rink', 955, -1035, 931, -1086),
  facing('City Hall', -1571, 4970, -1735, 5120),
  facing('Wall Street', -2135, 5648, -2300, 5700),
]

type CornerFile = { names: string[]; at: number[] }
export class Corners {
  private data?: CornerFile
  private current = -1
  constructor(url: string) { get(url).then(r => r.json()).then(d => { this.data = d }).catch(() => {}) }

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
