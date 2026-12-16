import {test, expect} from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';
import {readFile} from 'node:fs/promises';
import {prepareIndex, searchIndex} from '../../site-assets/js/search-core.js';
import dsvFormat from '../../site-assets/js/vendor/d3-dsv/dsv.js';
const raw = JSON.parse(await readFile('site-data/search-index.json', 'utf8'));
const prepared = prepareIndex(raw);
const submit = async page => page.getByRole('button', {name:'Search data', exact:true}).click();
const ready = async page => expect(page.locator('#search-status')).toContainText('found.');

test('home actions, no eager data, search submission and download', async ({page, baseURL}) => {
  const dataRequests = [];
  page.on('request', req => { if (/site-data\/(search-index|observations)/.test(req.url())) dataRequests.push(req.url()); });
  await page.goto(baseURL);
  for (const action of ['Access data','Explore data','Download data','Add data','Use the R package','Report corrections']) {
    await expect(page.getByRole('link',{name:action,exact:true}).first()).toBeVisible();
  }
  expect(dataRequests).toEqual([]);
  await page.locator('form input[name=query]').fill('photosynthesis');
  await page.locator('form button[type=submit]').click();
  await ready(page);
  expect(page.url()).toContain('search.html?query=photosynthesis');
  await expect(page.locator('#observation-total')).toHaveText(searchIndex(prepared,{query:'photosynthesis'}).observations.length.toLocaleString());
  expect(dataRequests).toHaveLength(1);
  expect(dataRequests[0]).toBe(new URL('site-data/search-index.json',baseURL).href);
  const download = page.waitForEvent('download');
  await page.getByRole('link',{name:'Download all public observations (CSV)',exact:true}).click();
  expect((await download).suggestedFilename()).toBe('observations.csv');
});

test('blank, combined filters, pagination, history, and cached requests', async ({page,baseURL}) => {
  let requests=0;
  page.on('request', req => {if(req.url().endsWith('/search-index.json')) requests++;});
  await page.goto(new URL('search.html',baseURL).href);
  await expect(page.locator('#search-results')).toBeHidden();
  await submit(page);
  await expect(page.locator('#search-status')).toContainText('Enter a keyword');
  expect(requests).toBe(0);
  await page.locator('#variable').fill('yield');
  await page.locator('#species').fill('Panicum');
  await submit(page); await ready(page);
  const result=searchIndex(prepared,{variable:'yield',species:'Panicum'});
  await expect(page.locator('#observation-total')).toHaveText(result.observations.length.toLocaleString());
  await expect(page.locator('#observation-body tr')).toHaveCount(25);
  await page.locator('#observation-next').click();
  await expect(page.locator('#observation-page')).toContainText('Page 2');
  await page.locator('#author').fill('no-such-author-xyz'); await submit(page); await ready(page);
  await expect(page.locator('#observation-empty')).toBeVisible();
  await expect(page.locator('#variable-body tr')).not.toHaveCount(0);
  await page.goBack(); await ready(page);
  await expect(page.locator('#author')).toHaveValue('');
  await expect(page.locator('#observation-page')).toContainText('Page 1');
  await page.goForward(); await ready(page);
  await expect(page.locator('#author')).toHaveValue('no-such-author-xyz');
  expect(requests).toBe(1);
});

test('package landing page groups installation, quick start, and vignettes', async ({page, baseURL}, testInfo) => {
  await page.goto(baseURL);
  await expect(page.getByRole('heading', {level: 1})).toHaveText('BETYdb plant traits and yields database');
  await expect(page.getByRole('link', {name: 'PEcAn project'})).toHaveAttribute('href', 'https://pecanproject.org/');
  await page.getByRole('link', {name: 'Use the R package', exact: true}).click();
  await expect(page).toHaveURL(new URL('package.html', baseURL).href);
  for (const name of ['Installation', 'Quick start', 'Vignettes']) {
    await expect(page.getByRole('heading', {name, level: 2})).toBeVisible();
  }
  await expect(page.locator('main a[href*="vignettes/"]')).toHaveCount(4);
  await page.screenshot({path: testInfo.outputPath('package-desktop.png'), fullPage: true});
  await page.getByRole('link', {name: 'Getting Started', exact: true}).click();
  await page.locator('.navbar-brand').click();
  await expect(page.getByRole('heading', {level: 1})).toHaveText('BETYdb plant traits and yields database');
});

test('matching download includes every submitted match and all CSV columns', async ({page, baseURL}, testInfo) => {
  await page.goto(new URL('search.html', baseURL).href);
  const matching = page.getByRole('button', {name: 'Download matching observations'});
  await expect(matching).toBeHidden();
  await page.locator('#species').fill('switchgrass');
  await page.locator('#author').fill('Heaton');
  await submit(page);
  await ready(page);
  await page.screenshot({path: testInfo.outputPath('matching-download.png')});
  await page.locator('#observation-next').click();
  // Editing a field does not change which observations the submitted search found.
  await page.locator('#species').fill('no-such-species');
  const downloaded = page.waitForEvent('download');
  await matching.click();
  const file = await downloaded;
  expect(file.suggestedFilename()).toBe('matching-observations.csv');
  const csv = dsvFormat(',');
  const actual = csv.parseRows(await readFile(await file.path(), 'utf8'));
  const [header, ...all] = csv.parseRows(await readFile('site-data/observations.csv', 'utf8'));
  const author = header.indexOf('author'), species = header.indexOf('commonname');
  const expected = all.filter(row => row[species].toLowerCase().includes('switchgrass') &&
    row[author].toLowerCase().includes('heaton'));
  expect(expected.length).toBeGreaterThan(25);
  expect(actual).toEqual([header, ...expected]);
  await submit(page);
  await ready(page);
  const emptyDownload = page.waitForEvent('download');
  await matching.click();
  const empty = await emptyDownload;
  expect(csv.parseRows(await readFile(await empty.path(), 'utf8'))).toEqual([header]);
});

test('Amax download preserves matching observation IDs and multiline notes', async ({page, baseURL}) => {
  await page.goto(new URL('search.html?query=Amax', baseURL).href);
  await ready(page);
  const matches = searchIndex(prepared, {query: 'Amax'}).observations;
  const count = matches.length;
  await expect(page.locator('#observation-total')).toHaveText(count.toLocaleString());
  const downloaded = page.waitForEvent('download');
  await page.getByRole('button', {name: 'Download matching observations'}).click();
  const text = await readFile(await (await downloaded).path(), 'utf8');
  const csv = dsvFormat(',');
  const rows = csv.parse(text);
  expect(rows).toHaveLength(count);
  expect(rows.map(row => [row.result_type, row.id])).toEqual(
    matches.map(([type, id]) => [type, String(id)])
  );
  const all = csv.parse(await readFile('site-data/observations.csv', 'utf8'));
  const notes = new Map(all.map(row => [`${row.result_type}:${row.id}`, row.notes]));
  expect(rows.some(row => row.notes.includes('\n'))).toBe(true);
  for (const row of rows) expect(row.notes).toBe(notes.get(`${row.result_type}:${row.id}`));
  await expect(page.locator('#download-status')).toContainText(`${count.toLocaleString()} matching observations`);
});

test('masthead, phone first screen, and historical sponsor footer', async ({page, baseURL}, testInfo) => {
  await page.goto(baseURL);
  const brand = page.locator('.navbar-brand');
  await expect(brand.locator('.wordmark-bety')).toHaveText('BETY');
  await expect(brand.locator('.wordmark-db')).toHaveText('db');
  const colors = await page.evaluate(() => ({
    masthead: getComputedStyle(document.querySelector('.navbar-brand-container')).backgroundColor,
    nav: getComputedStyle(document.querySelector('.navbar')).backgroundColor,
    sponsors: getComputedStyle(document.querySelector('.sponsor-footer')).backgroundColor,
  }));
  expect(colors).toEqual({masthead: 'rgb(223, 223, 223)', nav: 'rgb(80, 80, 80)', sponsors: 'rgb(239, 239, 239)'});
  const sponsorImages = () => page.locator('.sponsor-footer img').evaluateAll(images => images.map(img => {
    const box = img.getBoundingClientRect();
    return {src: img.getAttribute('src'), width: box.width, height: box.height, ratio: box.width / box.height,
      natural: img.naturalWidth / img.naturalHeight, naturalWidth: img.naturalWidth};
  }));
  await page.locator('.sponsor-footer').scrollIntoViewIfNeeded();
  await expect.poll(async () => (await sponsorImages()).every(image => image.naturalWidth > 0)).toBe(true);
  const desktop = await sponsorImages();
  for (const image of desktop) expect(Math.abs(image.ratio - image.natural)).toBeLessThan(0.03);
  expect(desktop.find(image => image.src.endsWith('logo-ebi.png'))).toMatchObject({width: 38, height: 50});
  const partnerCenters = await page.locator('.sponsor-partners li').evaluateAll(items => items.map(item => {
    const box = item.getBoundingClientRect();
    return Math.round(box.top + box.height / 2);
  }));
  expect(new Set(partnerCenters).size).toBe(1);

  await page.setViewportSize({width: 375, height: 667});
  await page.goto(baseURL);
  await expect(brand.locator('.wordmark-bety')).toBeVisible();
  for (const selector of ['.navbar-title', 'h1.hero-title', '.hero-intro', '#home-query', '.home-search button[type=submit]']) {
    const box = await page.locator(selector).boundingBox();
    expect(box.y + box.height, selector).toBeLessThanOrEqual(667);
  }
  await page.screenshot({path: testInfo.outputPath('homepage-phone-first-screen.png')});
  await page.locator('.sponsor-footer').scrollIntoViewIfNeeded();
  await expect.poll(async () => (await sponsorImages()).every(image => image.naturalWidth > 0)).toBe(true);
  for (const image of await sponsorImages()) expect(Math.abs(image.ratio - image.natural)).toBeLessThan(0.03);
  const rows = await page.locator('.sponsor-partners li').evaluateAll(items => items.map(item => {
    const box = item.getBoundingClientRect();
    return Math.round(box.top + box.height / 2);
  }));
  expect(new Set(rows).size).toBe(2);
  expect(rows[0]).toBe(rows[1]);
  expect(rows[2]).toBe(rows[3]);
});

test('a failed matching download can be retried', async ({page, baseURL}) => {
  await page.goto(new URL('search.html?query=photosynthesis', baseURL).href);
  await ready(page);
  const matching = page.getByRole('button', {name: 'Download matching observations'});
  await page.route('**/site-data/observations.csv', route => route.abort());
  await matching.click();
  await expect(page.locator('#download-status')).toContainText('try the download again');
  await page.unroute('**/site-data/observations.csv');
  const download = page.waitForEvent('download');
  await matching.click();
  expect((await download).suggestedFilename()).toBe('matching-observations.csv');
});

for (const failure of ['missing','corrupt','offline']) {
  test(`${failure} index reports error and retries`, async ({page,baseURL}) => {
    await page.route('**/site-data/search-index.json', route => failure==='offline' ? route.abort('internetdisconnected') :
      route.fulfill({status:failure==='missing'?404:200,contentType:'application/json',body:'{"version":999}'}));
    await page.goto(new URL('search.html?query=photosynthesis',baseURL).href);
    await expect(page.locator('#search-retry')).toBeVisible();
    await expect(page.locator('#search-results')).toBeHidden();
    await page.unroute('**/site-data/search-index.json');
    await page.locator('#search-retry').click(); await ready(page);
  });
}

test('latest submission wins while index is in flight', async ({page,baseURL}) => {
  let release;
  const gate = new Promise(resolve => { release=resolve; });
  await page.route('**/site-data/search-index.json', async route => {await gate; await route.continue();});
  await page.goto(new URL('search.html?query=photosynthesis',baseURL).href);
  await page.locator('#query').fill('nonexistentword-xyz'); await submit(page);
  release(); await ready(page);
  await expect(page.locator('#observation-total')).toHaveText('0');
  await expect(page.locator('#variable-total')).toHaveText('0');
});

test('HTML-like content stays text; duplicate definitions have explicit shared counts', async ({page,baseURL}) => {
  const data={version:1,columns:raw.columns,rows:[['traits',1,'<img src=x onerror=alert(1)>','desc',1,'m','plant',null,'author',2020,null,0]],
    variables:[1,2].map(id=>({id,name:'<img src=x onerror=alert(1)>',description:'desc',units:'m'}))};
  await page.route('**/site-data/search-index.json',route=>route.fulfill({json:data}));
  await page.goto(new URL('search.html?query=desc',baseURL).href); await ready(page);
  await expect(page.locator('#observation-body img')).toHaveCount(0);
  await expect(page.locator('#observation-body')).toContainText('<img');
  await expect(page.locator('#variable-body tr')).toHaveCount(2);
  await expect(page.locator('#variable-body')).toContainText('1 (shared name)');
});

test('accessibility, keyboard, mobile and zoomed layouts', async ({page,baseURL},testInfo) => {
  for (const path of ['index.html','access.html','CONTRIBUTING.html','about.html','package.html','search.html','search.html?query=photosynthesis']) {
    await page.goto(new URL(path,baseURL).href);
    if(path.includes('?')) await ready(page);
    const scan=await new AxeBuilder({page}).withTags(['wcag2a','wcag2aa','wcag21aa']).analyze();
    expect(scan.violations, JSON.stringify(scan.violations,null,2)).toEqual([]);
  }
  await page.locator('#query').focus(); await page.locator('#query').fill('yield'); await page.keyboard.press('Enter'); await ready(page);
  await expect(page.locator('#query')).toBeFocused();
  for(const viewport of [{width:375,height:812},{width:720,height:500}]) {
    await page.setViewportSize(viewport);
    expect(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth+1)).toBe(true);
  }
  await page.setViewportSize({width:1440,height:1000});
  await page.evaluate(()=>{document.documentElement.style.zoom='2';});
  expect(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth+1)).toBe(true);
  await page.evaluate(()=>{document.documentElement.style.zoom='';});
  await page.setViewportSize({width:375,height:812});
  await page.screenshot({path:testInfo.outputPath('search-mobile.png'),fullPage:true});
  await page.setViewportSize({width:1440,height:1000});
  await page.goto(baseURL); await page.screenshot({path:testInfo.outputPath('homepage-desktop.png'),fullPage:true});
  await page.setViewportSize({width:375,height:812});
  await page.screenshot({path:testInfo.outputPath('homepage-mobile.png'),fullPage:true});
  expect(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth+1)).toBe(true);
});

test('CSV route and guidance remain usable without JavaScript', async ({browser,baseURL}) => {
  const context=await browser.newContext({javaScriptEnabled:false});const page=await context.newPage();
  await page.goto(new URL('search.html',baseURL).href);
  await expect(page.locator('noscript p')).toBeVisible();
  await expect(page.locator('noscript p')).toContainText('Interactive search requires JavaScript.');
  const response=await context.request.get(new URL('site-data/observations.csv',baseURL).href);
  expect(response.status()).toBe(200);expect((await response.text()).split('\n')[0]).toContain('result_type');
  await context.close();
});

test('performance budget at four-times CPU throttling', async ({page,baseURL},testInfo) => {
  const cdp=await page.context().newCDPSession(page);await cdp.send('Emulation.setCPUThrottlingRate',{rate:4});
  const start=Date.now();await page.goto(new URL('search.html?query=photosynthesis',baseURL).href);await ready(page);
  const firstSearchMs=Date.now()-start;
  const measurements=await page.evaluate(async base=>{
    const {prepareIndex,searchIndex}=await import(new URL('site-assets/js/search-core.js',base));
    const data=await (await fetch(new URL('site-data/search-index.json',base))).json();const index=prepareIndex(data);
    const times=[];for(const q of ['yield','photosynthesis','switchgrass','smith','leaf area']){
      const t=performance.now();searchIndex(index,{query:q});times.push(performance.now()-t);
    }return times;
  },baseURL);
  await testInfo.attach('performance',{body:JSON.stringify({firstSearchMs,cachedSearchMs:measurements,cpuThrottle:4,network:'local HTTP, uncompressed'},null,2),contentType:'application/json'});
  expect(Math.max(...measurements)).toBeLessThan(200);
});
