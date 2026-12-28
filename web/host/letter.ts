// Lorraine's letter, by the album on the parlor's table, and the card that comes when Christmas Eve is over (blood/home_story.blood says when
// they're picked up). In the game's own hand, wrapped to the width of the paper; the plain words go to whoever has the page read aloud.
import { write } from './handwriting'

type Setup = { before: () => void; after: () => void; may: () => boolean }
type Page = { title: string; lines: string[]; sign: string; after?: string }
const LETTER: Page = {
  title: 'A letter',
  lines: [
    'Dear whoever has the key now,',
    'I had these rooms for fifty winters, and now I have gone to live where it is warm. My knees voted.',
    'People will tell you the city is cold. It is only a stranger, and it stays one until you do it a favor, or let it do you one. So I said yes to people. Carry this, hold that, have you seen a mitten. It filled an album every winter.',
    'I left you a new one, and the box by the window. There was an ornament in it from each of them. Those came with me. Now there is only plain glass, and plenty of room.',
    'Come home with something for the tree.',
  ],
  sign: 'Lorraine',
  after: "P.S. There is no tree. See Luc, on Broadway at 78th. Tell him it's for the front window.",
}
const CARD: Page = {
  title: 'A card from Lorraine',
  lines: [
    'Eighty degrees here, and not one flake.',
    'Luc called. The window is lit, he says, and half the neighborhood was on the stairs. So you said yes to somebody.',
    'Keep the album. There is always another winter.',
  ],
  sign: 'Lorraine',
}

export function makeLetter({ before, after, may }: Setup) {
  const dialog = document.querySelector<HTMLDialogElement>('#letter')!, sheet = dialog.querySelector<HTMLElement>('#paper')!
  const back = dialog.querySelector<HTMLButtonElement>('#letter-back')!, other = dialog.querySelector<HTMLButtonElement>('#letter-other')!
  let page = LETTER, openedAt = 0
  // The foot of it fades while there's more below.
  const roll = sheet.parentElement!, more = () => { roll.classList.toggle('more', roll.scrollTop + roll.clientHeight < roll.scrollHeight - 12) }
  roll.addEventListener('scroll', more, { passive: true })

  function draw() {
    const wide = sheet.clientWidth
    if (!wide) return
    const size = wide < 420 ? .84 : wide < 560 ? .92 : 1.04, margin = wide < 420 ? 20 : 44, step = 31 * size, paths: string[] = []
    let y = margin + 16 * size, seed = 11
    const put = (words: string, x: number, big = size) => { for (const d of write(words, x, y, big, seed++).strokes) paths.push(`<path d="${d}"/>`) }
    const wrap = (words: string) => {
      let line = ''
      for (const word of words.split(' ')) {
        const more = line ? `${line} ${word}` : word
        if (line && write(more, 0, 0, size, 1).width > wide - margin * 2) { put(line, margin); y += step; line = word } else line = more
      }
      put(line, margin); y += step * 1.55
    }
    page.lines.forEach(wrap)
    put(page.sign, wide * .56, size * 1.4)
    y += step * 1.5
    if (page.after) wrap(page.after)
    const tall = Math.ceil(y - step + margin * .7)
    sheet.innerHTML = `<svg viewBox="0 0 ${wide} ${tall}" width="${wide}" height="${tall}" aria-hidden="true">${paths.join('')}</svg>`
    const spoken = document.createElement('div')
    spoken.className = 'spoken'
    for (const words of [...page.lines, page.sign, page.after ?? '']) if (words) { const p = document.createElement('p'); p.textContent = words; spoken.append(p) }
    sheet.append(spoken)
    more()
  }
  function show(what: Page) {
    page = what
    dialog.setAttribute('aria-label', what.title)
    dialog.classList.toggle('card', what === CARD)
    other.hidden = what !== CARD
    draw()
    roll.scrollTop = 0
    more()
  }
  function open(card: boolean) {
    if (dialog.open || !may()) return
    before()
    openedAt = performance.now()
    dialog.showModal()
    show(card ? CARD : LETTER)
    back.focus({ preventScroll: true })
  }
  const close = () => { if (dialog.open) dialog.close() }
  dialog.addEventListener('close', after)
  // (The Esc that freed the mouse mustn't also put it back.)
  dialog.addEventListener('cancel', e => { if (performance.now() - openedAt < 200) e.preventDefault() })
  dialog.addEventListener('click', e => { if (!(e.target as Element).closest('#paper, button')) close() })
  back.addEventListener('click', close)
  other.addEventListener('click', () => { show(LETTER); back.focus({ preventScroll: true }) })
  dialog.addEventListener('keydown', e => {
    if (e.code === 'KeyE' && !e.repeat) { close(); e.preventDefault() }
    e.stopPropagation()
  })
  addEventListener('resize', () => { if (dialog.open) draw() })
  return { open, close, isOpen: () => dialog.open }
}
