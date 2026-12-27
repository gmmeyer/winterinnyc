// The photograph (blood/photo.blood): the frame of somebody's camera over the view, the picture itself cut from the canvas, and the
// print in the album. It's kept in this browser and never sent anywhere.
import { savePhoto, today } from './prefs'

/** The same rule as the engine's (photo.blood, HIGH and WIDE), and the picture's own size. */
const HIGH = .8, WIDE = .92, W = 600, H = 900

export function makePhoto(hud: HTMLElement) {
  const box = document.createElement('div')
  box.id = 'finder'; box.hidden = true; box.setAttribute('aria-hidden', 'true')
  box.innerHTML = '<i></i><i></i><i></i><i></i><b></b>'
  const print = document.createElement('figure')
  print.id = 'print'; print.hidden = true
  hud.append(box, print)
  let due = -1, best = -1, taken = '', fade = 0
  const put_away = () => { print.classList.remove('up'); clearTimeout(fade); fade = window.setTimeout(() => { print.hidden = true }, 700) }
  return {
    /** "up|1" (everybody's in it), "take|2" (how good), "print", "keep", "left", "". */
    show(value: string) {
      const [what, how] = value.split('|')
      box.hidden = what !== 'up'
      box.classList.toggle('all', how === '1')
      if (what === 'up') { put_away() }
      else if (what === 'take') due = Number(how)
      else if (what !== 'print') {
        if (what === 'keep' && taken) savePhoto({ day: today(), src: taken })
        // ('' between pictures too: what's taken stays until the camera is given back.)
        if (what) { taken = ''; best = -1 }
        put_away()
      }
    },
    /** Right after a frame was drawn, while it's still on the canvas. */
    develop(canvas: HTMLCanvasElement) {
      if (due < 0) return
      const good = due
      due = -1
      const h = Math.min(HIGH * canvas.height, WIDE * canvas.width * 1.5), w = h / 1.5
      const paper = document.createElement('canvas')
      paper.width = W; paper.height = H
      const g = paper.getContext('2d')!
      g.imageSmoothingQuality = 'high'
      g.drawImage(canvas, (canvas.width - w) / 2, (canvas.height - h) / 2, w, h, 0, 0, W, H)
      const src = paper.toDataURL('image/jpeg', .86)
      // The best of them is the one they keep; of two as good, the later.
      if (good >= best) { best = good; taken = src }
      clearTimeout(fade)
      print.innerHTML = ''
      const img = document.createElement('img')
      img.src = src; img.alt = 'The picture you just took'
      print.append(img)
      print.hidden = false
      document.body.classList.remove('flash'); void print.offsetWidth; document.body.classList.add('flash')
      print.classList.add('up')
    },
  }
}
