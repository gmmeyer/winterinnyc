// The little pictures printed on the map, all our own: one for each famous place (by its name in where.ts), 32 across, the middle at 0, 0.
// [what's green, what's cut out of it in white, what's lit].
export const PICTURES: Record<string, [string, string?, string?]> = {
  // The tower with the ball that comes down at New Year's.
  'Times Square': ['M-5 15V-1H5V15ZM-3.5-2V-6H3.5V-2ZM-.8-7V-15H.8V-7Z', 'M-3 2H3V5H-3ZM-3 7H3V10H-3Z', 'M0-15.5a3.4 3.4 0 1 1-.01 0Z'],
  // The big tree.
  'Rockefeller Center': ['M0-12 6-3H3.4L8.6 4H5L11 12H1.6V15.5H-1.6V12H-11L-5 4H-8.6L-3.4-3H-6Z', 'M-4.5-2.6Q0 0 4-3L4.8-1.6Q0 1.6-5.4-1.2ZM-7 5Q0 8.4 6.8 4.4L7.8 6Q0 10.4-8.2 6.6Z', 'M0-16.5 1.2-13.4 4.4-13.2 2-11.2 2.8-8 0-9.8-2.8-8-2-11.2-4.4-13.2-1.2-13.4Z'],
  // A stall of the market.
  'Bryant Park': ['M-12-10H12L14.5-2.5Q14 .8 11.2 1V14H-11.2V1Q-14 .8-14.5-2.5Z', 'M-8.6 2H8.6V7.4H-8.6ZM-7.6-9-9-1.4H-4.6L-3.6-9ZM.9-9 .6-1.4H5.4L4.6-9Z'],
  // The clock and the three tall windows.
  'Grand Central': ['M-15 14V-5H-6V-8H6V-5H15V14ZM0-15.5a5 5 0 1 1-.01 0Z', 'M-11.5 14V3a2.6 2.6 0 0 1 5.2 0V14ZM-2.6 14V3a2.6 2.6 0 0 1 5.2 0V14ZM6.3 14V3a2.6 2.6 0 0 1 5.2 0V14ZM-.7-13.6H.7V-10.8L2.6-9.4 1.8-8.4-.7-10.2Z'],
  'Empire State Building': ['M-9 15.5V7H-7V-2H-5V-7H-2.6V-10H-.9V-17H.9V-10H2.6V-7H5V-2H7V7H9V15.5Z', 'M-3.4-4H-2V13H-3.4ZM-.7-4H.7V13H-.7ZM2-4H3.4V13H2Z'],
  // The wedge, seen from its thin end.
  Flatiron: ['M-10-9 0-14.5 10-9V13.5L0 16-10 13.5Z', 'M-.9-9.5H.9V13.4H-.9ZM-8-6.4-2.6-8V-6L-8-4.4ZM8-6.4 2.6-8V-6L8-4.4ZM-8-.6-2.6-1.6V.4L-8 1.4ZM8-.6 2.6-1.6V.4L8 1.4ZM-8 5-2.6 4.6V6.6L-8 7ZM8 5 2.6 4.6V6.6L8 7Z'],
  'Washington Square': ['M-13-13H13V-9.5H12V15H-12V-9.5H-13Z', 'M-5.6 15V1.4a5.6 5.6 0 0 1 11.2 0V15ZM-9.6-7.4H9.6V-6H-9.6Z'],
  // George, on his horse.
  'Union Square': ['M-7 15.5V8H7V15.5ZM-5.4 7-4.6 1-7-2-6-5.6-3-6.4-1.8-9.4-2.4-12.4a2.3 2.3 0 1 1 3.6 0L1.6-7 4.6-5.4 8-9.4 11.4-7.4 9.4-5.6 7.4-1.4 6.4 1 7 7H4.8L3.6 2-2.4 2-3.4 7Z', 'M-4.6 10.4H4.6V12.6H-4.6Z'],
  // Columbus up on his column.
  'Columbus Circle': ['M-8 15.5V12H-4.6V9H-2.2V-6.4H-3.6V-8.4H3.6V-6.4H2.2V9H4.6V12H8V15.5ZM-1.8-9.2-1.4-13a2 2 0 1 1 2.8 0L1.8-9.2Z', 'M-1.4-3H1.4V-1.8H-1.4ZM-1.4 3H1.4V4.2H-1.4Z'],
  // The angel over the water.
  'Bethesda Fountain': ['M-14 9H14Q11.6 15.5 0 15.5T-14 9ZM-1.5 8V3.6H-6.4Q-5.4 1-1.5.8L-1.8-4Q-6-1.6-11.4-3.4-7.4-5.4-6.2-9.6-3.6-10-1.4-7.6-2.6-9.4-1.6-11a2.2 2.2 0 1 1 3.2 0Q2.6-9.4 1.4-7.6 3.6-10 6.2-9.6 7.4-5.4 11.4-3.4 6-1.6 1.8-4L1.5.8Q5.4 1 6.4 3.6H1.5V8Z', 'M-8.6 10.8Q0 13 8.6 10.8L8.2 12Q0 14-8.2 12Z'],
  // A skate.
  'Wollman Rink': ['M-7.5-14H.6V-4.6Q3.6-1.6 9.4-.6 12 0 12 5.4H-9Q-9-4-7.5-14ZM-7 6.6H-4.8V10H6.8V6.6H9V10H12.6Q14 10 14.2 8L16 8.6Q15.4 12.4 12.6 12.4H-11.4V10H-7Z', 'M-4.4-10.6H.6V-9.2H-4.4ZM-4.4-7.4H.6V-6H-4.4ZM-3.2-4 1.4-3.8 2.4-2.6-3.2-2.6Z'],
  // A yellow house by the river, with a porch.
  'Gracie Mansion': ['M-14-4.6 0-13 14-4.6V-2H12V14H-12V-2H-14ZM6-14H9V-9L6-10.8Z', 'M-9.6 1H-7V6H-9.6ZM-5 1H-2.4V6H-5ZM2.4 1H5V6H2.4ZM7 1H9.6V6H7ZM-1.6 8H1.6V14H-1.6ZM-2-6.4a2 2 0 0 1 4 0V-4.6H-2Z'],
  // The Exchange: a temple.
  'Wall Street': ['M0-13.5 15-5V-2.6H13V10H15V14H-15V10H-13V-2.6H-15V-5Z', 'M-10.6-1.4H-7.8V10H-10.6ZM-5.2-1.4H-2.4V10H-5.2ZM2.4-1.4H5.2V10H2.4ZM7.8-1.4H10.6V10H7.8ZM0-10.6 7-6.4H-7Z'],
}
/** Drawn by hand, in ink or pencil: strokes, no fill. */
export const HOUSE = 'M-10-1 0-10.5 10.6-.6M-7.4-2.6-7.8 9.6 7.6 9.2 7.4-3M-2 9.4-2.2 3 2 2.8 2.2 9.4M4.6-7.2 4.8-10.6 7-10.4 6.8-4.6'
export const BIKE = 'M-7.6 7.6a4.7 4.7 0 1 1 .1-9.4 4.7 4.7 0 0 1-.2 9.4M7.8 7.6a4.7 4.7 0 1 1 .1-9.4 4.7 4.7 0 0 1-.2 9.4M-7.6 2.8-3.4-4.6 4.8-4.8-.2 3-7.6 2.8M-.2 3-4.4-7.2M-6.6-7.4-2-7.6M7.8 2.8 4.4-8 7.6-8.6'
export const STAR = 'M-.4-9.6 2.6-3 9.4-2.6 4 1.8 6.2 8.8-.2 5-6.6 8.6-4 1.6-9.4-3-2.4-3.2.4-9.8'
/** Round something, twice, as one does with a pencil. */
export const RING = 'M-14.5 4.6C-19-6-9.4-17.4 3.4-16.6 15.6-15.8 20.4-4.6 15.4 5.6 10.6 15.4-4.4 18.6-12.4 10.4-19.4 3-16.4-9.6-6-14.4 3-18.2 13.2-14.4 16.4-6.8'
export const FIR = 'M0-7 3.4-1.8H1.9L4.6 3H.8V5H-.8V3H-4.6L-1.9-1.8H-3.4Z'
