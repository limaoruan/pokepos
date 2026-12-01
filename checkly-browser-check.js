import { test, expect } from '@playwright/test'

test('PokéPOS consulta o Supabase sem expor dados', async ({ page }) => {
  const resposta = page.waitForResponse(r =>
    r.url().includes('/rest/v1/rpc/pos_keepalive'))
  await page.goto('https://limaoruan.github.io/pokepos/?keepalive=1')
  const r = await resposta
  expect(r.status()).toBe(200)
  expect(await r.json()).toBe('ok')
  console.log('Status: ' + r.status() + ' · keepalive: ok')
})
