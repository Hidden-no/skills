const { chromium } = require('playwright');

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  await page.goto(process.env.APP_URL ?? 'http://localhost:4310/');
  await page.fill('#text', '電池を買う');
  await page.click('text=追加');
  await page.waitForSelector('li:has-text("電池を買う")');
  await browser.close();
  console.log('ok');
})();
