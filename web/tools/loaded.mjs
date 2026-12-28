/** Waits for the page's first button; if it never comes, says what was still missing. */
export async function loaded(page, bad = []) {
  await page.waitForSelector('#walk:not([hidden])', { timeout: 60000 }).catch(async e => {
    const now = await Promise.race([page.evaluate(() => JSON.stringify({ engine: !!window.winter, ...window.winter?.loading(), errors: window.winter?.errors, status: document.querySelector('#status')?.textContent, seen: document.visibilityState, asked: performance.getEntriesByType('resource').length })), new Promise(r => setTimeout(() => r('the page does not answer'), 5000))]).catch(String)
    throw new Error(`the first button never came: ${now} ${bad.slice(0, 4).join(' | ')} (${e.message})`)
  })
}
