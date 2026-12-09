import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { createCatalog, createDeploymentCommands, createLifecycleContent } from '../scripts/build.mjs';
import { guides } from '../guides.js';
import { scenarioIdFromSearch } from '../scenario-navigation.js';
import { architectureConnections, connectionPath } from '../architecture.js';

const source = await readFile(new URL('../../docs/DEMO-SCENARIOS.md', import.meta.url), 'utf8');
const catalog = createCatalog(source);

test('scenario deep links preserve zero and resolve only documented IDs', () => {
  for (const [search, expected] of [
    ['?scenario=0', 0],
    ['?scenario=81', 81],
    ['', 1],
    ['?scenario=', 1],
    ['?scenario=-1', 1],
    ['?scenario=82', 1],
    ['?scenario=invalid', 1]
  ]) {
    assert.equal(scenarioIdFromSearch(search, catalog), expected, search);
  }
});

test('every documented scenario is addressable and classified', () => {
  assert.equal(catalog.length, 82);
  for (const [id, scenario] of catalog.entries()) {
    assert.equal(scenario.id, id);
    assert.ok(scenario.title);
    assert.ok(['workloads', 'collection', 'backplane', 'response', 'health', 'fabric'].includes(scenario.lane));
    assert.match(source, new RegExp(`<a id="s${id}"></a>`));
  }
  assert.equal(catalog.find(({ id }) => id === 74).stage, 'Fabric stage');
  assert.equal(catalog.find(({ id }) => id === 81).stage, 'Health Model Demo stage');
});

test('curated guides have valid scenario and documentation links', async () => {
  for (const [key, guide] of Object.entries(guides)) {
    assert.ok(catalog.some(({ id }) => id === Number(key)));
    assert.ok(guide.intro && guide.before.length && guide.steps.length && guide.verify && guide.after);
    for (const step of [...guide.before, ...guide.steps]) assert.ok(step.trim());
    for (const doc of guide.docs) {
      assert.match(doc.href, /^https:\/\/github\.com\/Azure-Samples\/azure-monitor-lab\/blob\/main\//);
      const relativePath = doc.href.split('/blob/main/')[1].split('#')[0];
      await assert.doesNotReject(readFile(new URL(`../../${relativePath}`, import.meta.url)));
    }
  }
});

test('build emits matching catalog for Pages', async () => {
  const built = JSON.parse(await readFile(new URL('../../_site/catalog.json', import.meta.url), 'utf8'));
  assert.deepEqual(built, catalog);
});

const [readme, bicep, terraform, html, costGuide] = await Promise.all([
  readFile(new URL('../../README.md', import.meta.url), 'utf8'),
  readFile(new URL('../../docs/DEPLOY-BICEP-STEP-BY-STEP.md', import.meta.url), 'utf8'),
  readFile(new URL('../../docs/DEPLOY-TERRAFORM-STEP-BY-STEP.md', import.meta.url), 'utf8'),
  readFile(new URL('../../_site/index.html', import.meta.url), 'utf8'),
  readFile(new URL('../../docs/COST-GUIDE.md', import.meta.url), 'utf8')
]);
const commands = createDeploymentCommands(readme, bicep, terraform);
const lifecycle = createLifecycleContent(readme, costGuide);
test('Azure Health Model has a dedicated lane for workload health, SLIs, and user flows', () => {
  assert.deepEqual(catalog.filter(({ lane }) => lane === 'health').map(({ id }) => id), [45, 46, 81]);
  assert.match(html, /data-lane="health" aria-pressed="false"[^>]*>[\s\S]*?Azure Health Model<\/button>/);
  const architecture = html.match(/<section class="architecture-section"[\s\S]*?<\/section>/)?.[0];
  assert.ok(architecture);
  assert.doesNotMatch(architecture, /preview/i);
});
const decode = (value) => value.replace(/&(amp|lt|gt|quot|#39);/g, (_, entity) => ({
  amp: '&', lt: '<', gt: '>', quot: '"', '#39': "'"
})[entity]);

test('deployment UI includes every documented starter command with its own copy target', () => {
  assert.equal((html.match(/data-deployment-option=/g) ?? []).length, 3);
  for (const [route, blocks] of Object.entries(commands)) {
    for (const [index, { command }] of blocks.entries()) {
      const id = `deploy-${route}-${index}`;
      const code = html.match(new RegExp(`<code id="${id}">([\\s\\S]*?)</code>`));
      assert.ok(code, `Missing command block ${id}`);
      assert.equal(decode(code[1]), command);
      assert.match(html, new RegExp(`data-copy-command="${id}"`));
    }
  }
  assert.doesNotMatch(html, /data-deployment-commands=/);
  assert.match(commands.portal[1].command, /post-cloud-shell-deploy\.ps1 -TenantId/);
  assert.match(commands.bicep[1].command, /Subscription or tenant mismatch/);
  assert.match(commands.bicep[2].command, /--confirm-with-what-if/);
  assert.match(commands.terraform[1].command, /Subscription or tenant mismatch/);
  assert.match(commands.terraform[2].command, /terraform -chdir=terraform apply -var-file stages\.tfvars/);
});

test('portal deployment opens the exact README wizard, including its UI definition', () => {
  const url = readme.match(/\]\((https:\/\/portal\.azure\.com\/#create\/[^)]+)\)/)?.[1];
  assert.ok(url);
  const link = html.match(/<a class="button button-primary portal-deploy" ([^>]+)>/);
  assert.ok(link);
  assert.ok(link[1].includes(`href="${url}"`));
  assert.match(link[1], /target="_blank" rel="noopener noreferrer"/);
  assert.match(html, /<img src="\.\/assets\/icons\/azure\/Deploy_To_Azure\.svg" alt="Deploy to Azure"/);
});

test('architecture components replace letter placeholders with labeled decorative icons', () => {
  const components = [...html.matchAll(/<(button|a|div) [^>]*data-architecture-node="([^"]+)"[^>]*>([\s\S]*?)<\/\1>/g)];
  assert.ok(components.length);
  for (const [, , name, body] of components) {
    assert.match(body, /<span class="component-icon[^"]*" aria-hidden="true"><img /, name);
    assert.match(body, /<img [^>]*alt=""/, name);
    assert.match(body, /<\/span><span>[^<]+/, name);
  }
  assert.match(html, /class="fabric-icon" aria-hidden="true"><img [^>]*Fabric\.png/);
});

test('interactive architecture covers every README node and connection', async () => {
  const reference = await readFile(new URL('../../docs/architecture-overview-sre.svg', import.meta.url), 'utf8');
  const nodes = [...html.matchAll(/data-architecture-node="([^"]+)"/g)].map(([, id]) => id);
  const expectedNodes = [...reference.matchAll(/id=["']node-([^"']+)["']/g)].map(([, id]) => id);
  assert.equal(new Set(nodes).size, nodes.length, 'Architecture node identifiers must be unique');
  assert.deepEqual(new Set(nodes), new Set([...expectedNodes, 'CONTROL']));
  const connections = architectureConnections.map(([from, to]) => `${from}-${to}`);
  assert.equal(new Set(connections).size, connections.length);
  for (const [, edge] of reference.matchAll(/id=["']edge-([^"']+)["']/g)) {
    assert.ok(connections.includes(edge), `Missing README connection: ${edge}`);
  }
  for (const [from, to] of architectureConnections) {
    assert.ok(nodes.includes(from) && nodes.includes(to), `Unknown endpoint: ${from} -> ${to}`);
  }
  assert.ok(html.indexOf('data-architecture-node="FAB"') < html.indexOf('class="fabric-band"'));
  assert.ok(html.indexOf('data-architecture-node="DELTA"') > html.indexOf('class="fabric-band"'));
  assert.match(html, /no data copy is created/);
  const published = await readFile(new URL('../../_site/architecture.js', import.meta.url), 'utf8');
  assert.equal(published, await readFile(new URL('../architecture.js', import.meta.url), 'utf8'));
});

test('architecture cards select documented scenarios or explicitly labeled setup documentation', async () => {
  for (const [tag, name] of html.matchAll(/<button [^>]*data-component="([^"]+)"[^>]*>/g)) {
    const ids = tag.match(/data-scenarios="([^"]+)"/)?.[1].split(',').map(Number);
    assert.ok(ids?.length, `${name}: missing scenario selection`);
    assert.equal(new Set(ids).size, ids.length, `${name}: duplicate scenario`);
    const lane = tag.match(/data-component-lane="([^"]+)"/)?.[1];
    for (const id of ids) {
      const scenario = catalog.find((scenario) => scenario.id === id);
      assert.ok(scenario, `${name}: undocumented scenario ${id}`);
      assert.ok(lane === 'all' || lane === scenario.lane, `${name}: scenario ${id} hidden by its lane`);
    }
  }
  for (const [tag, node, body] of html.matchAll(/<a [^>]*data-architecture-node="([^"]+)"[^>]*>([\s\S]*?)<\/a>/g)) {
    assert.match(body, /SETUP DOCS/, node);
    assert.match(tag, /target="_blank" rel="noopener noreferrer"/, node);
    const relative = tag.match(/href="https:\/\/github\.com\/Azure-Samples\/azure-monitor-lab\/blob\/main\/([^"]+)"/)?.[1];
    assert.ok(relative, node);
    const [file, anchor] = relative.split('#');
    const doc = await readFile(new URL(`../../${file}`, import.meta.url), 'utf8');
    if (anchor) assert.ok(doc.includes(`id="${anchor}"`), `${node}: missing documentation anchor`);
  }
});

test('Pipeline is a visual-only collection card with the same logo as the README diagram', async () => {
  const collection = html.match(/<div class="lane lane-collection">([\s\S]*?)<div class="lane lane-backplane">/)?.[1];
  assert.ok(collection);
  const card = collection.match(/<div class="component component-static" data-architecture-node="PIPELINE"([^>]*)>([\s\S]*?)<\/div>/);
  assert.ok(card);
  assert.doesNotMatch(card[1], /\b(?:data-component|data-scenarios|tabindex|role|onclick)=/);
  assert.match(card[2], /Azure Monitor Pipeline/);
  assert.doesNotMatch(card[2], /<small>|no scenarios|[Vv]isual only/);
  assert.doesNotMatch(card[2], /component-arrow/);
  assert.ok(architectureConnections.every((edge) => !edge.includes('PIPELINE')));
  const reference = await readFile(new URL('../../docs/architecture-overview-sre.svg', import.meta.url), 'utf8');
  const node = reference.match(/<g id='node-PIPELINE'>([\s\S]*?)<\/g>/)?.[1];
  assert.ok(node);
  assert.doesNotMatch(node, /no scenarios|[Vv]isual only/);
  const encoded = node.match(/href='data:image\/svg\+xml;base64,([^']+)'/)?.[1];
  assert.ok(encoded);
  const icon = await readFile(new URL('../../docs/icons/azure/03585-icon-service-Azure-Monitor-Pipeline.svg', import.meta.url));
  assert.deepEqual(Buffer.from(encoded, 'base64'), icon);
  const editable = await readFile(new URL('../../docs/architecture.drawio', import.meta.url), 'utf8');
  const cell = editable.match(/<mxCell id="pipeline"[^>]+>/)?.[0];
  assert.ok(cell);
  const image = new URL(cell.match(/\bimage=([^;"]+)/)?.[1]);
  assert.equal(image.origin, 'https://raw.githubusercontent.com');
  const relative = image.pathname.split('/Azure-Samples/azure-monitor-lab/main/')[1];
  assert.ok(relative, 'Editable diagram must load the logo independently of the editor origin');
  assert.deepEqual(await readFile(new URL(`../../${relative}`, import.meta.url)), icon);
});

test('connection routing ends at card boundaries and takes workspace routes outside headings', () => {
  const from = { left: 100, right: 200, top: 100, bottom: 160 };
  assert.equal(connectionPath(from, { left: 240, right: 340, top: 180, bottom: 240 }),
    'M 200 130 C 220 130, 220 210, 240 210');
  assert.equal(connectionPath(from, { left: 100, right: 200, top: 200, bottom: 260 }),
    'M 150 160 C 150 180, 150 180, 150 200');
  const azure = { ...from, scope: 'azure', scopeBounds: { bottom: 300 } };
  const fabric = { left: 20, right: 120, top: 400, bottom: 460, scope: 'fabric', scopeBounds: { left: 0, top: 320 } };
  assert.equal(connectionPath(azure, fabric), 'M 100 130 H 90 V 310 H 10 V 430 H 20');
});

test('non-adjacent same-column and cross-column routes avoid intervening cards', () => {
  const from = { left: 100, right: 200, top: 100, bottom: 160 };
  const middle = { left: 100, right: 200, top: 180, bottom: 240 };
  const to = { left: 100, right: 200, top: 260, bottom: 320 };
  assert.equal(connectionPath(from, to, [middle]), 'M 200 130 H 210 V 290 H 200');
  assert.equal(connectionPath(to, from, [middle]), 'M 200 290 H 210 V 130 H 200');
  const across = { left: 360, right: 460, top: 100, bottom: 160 };
  const blocker = { left: 230, right: 330, top: 100, bottom: 160 };
  assert.equal(connectionPath(from, across, [blocker]), 'M 200 130 H 210 V 90 H 350 V 130 H 360');
  assert.equal(connectionPath(across, from, [blocker]), 'M 360 130 H 350 V 90 H 210 V 130 H 200');
});

test('flow-log architecture labels match the deployed VNet walkthrough', async () => {
  assert.match(source, /VNet flow logs.*successor to NSG flow logs/);
  for (const content of [
    html,
    await readFile(new URL('../../docs/architecture-overview-sre.svg', import.meta.url), 'utf8'),
    await readFile(new URL('../../docs/architecture.drawio', import.meta.url), 'utf8')
  ]) {
    assert.match(content, /VNet Flow Logs/);
    assert.doesNotMatch(content, /NSG Flow Logs/);
  }
});

test('every local product icon and deployment badge is published byte-for-byte', async () => {
  const images = new Set([...html.matchAll(/<img [^>]*src="\.\/assets\/icons\/([^"]+)"/g)].map(([, file]) => file));
  assert.ok(images.size);
  await Promise.all([...images].map(async (file) => {
    const [original, published] = await Promise.all([
      readFile(new URL(`../../docs/icons/${file}`, import.meta.url)),
      readFile(new URL(`../../_site/assets/icons/${file}`, import.meta.url))
    ]);
    assert.deepEqual(published, original, file);
  }));
});

test('SVG icons without a viewBox retain their native canvas size', async () => {
  for (const [tag, file] of html.matchAll(/<img [^>]*src="\.\/assets\/icons\/([^"]+\.svg)"[^>]*>/g)) {
    const svg = await readFile(new URL(`../../docs/icons/${file}`, import.meta.url), 'utf8');
    const root = svg.match(/<svg\b[^>]*>/)?.[0];
    assert.ok(root, file);
    if (/\bviewBox=/.test(root)) continue;
    for (const dimension of ['width', 'height']) {
      const attribute = new RegExp(`\\b${dimension}="([\\d.]+)"`);
      const native = Number(root.match(attribute)?.[1]);
      assert.ok(Number.isFinite(native) && native > 0, `${file}: missing native ${dimension}`);
      assert.equal(Number(tag.match(attribute)?.[1]), native, `${file}: preserve native ${dimension} without a viewBox`);
    }
  }
});

test('deployment tiles control separate command panels with only the portal initially shown', () => {
  const tiles = [...html.matchAll(/<button [^>]*data-deployment-option="([^"]+)"[^>]*>/g)];
  assert.equal(tiles.length, 3);
  for (const [, route] of tiles) {
    const tile = tiles.find((match) => match[1] === route)[0];
    assert.match(tile, /role="tab"/);
    assert.ok(tile.includes(`aria-controls="deployment-${route}"`));
    assert.ok(tile.includes(`aria-selected="${route === 'portal'}"`));
    const panel = html.match(new RegExp(`<section [^>]*id="deployment-${route}"[^>]*>`));
    assert.ok(panel);
    assert.match(panel[0], /role="tabpanel"/);
    assert.ok(panel[0].includes(`aria-labelledby="deployment-tab-${route}"`));
    assert.equal(/\bhidden\b/.test(panel[0]), route !== 'portal');
  }
});

test('header embeds the official SVG so the wordmark can override its dark-mode fill', async () => {
  const logo = await readFile(new URL('../../docs/azure-observability-lab-logo.svg', import.meta.url), 'utf8');
  assert.ok(html.includes(logo.replace('<svg ', '<svg class="brand-logo" ')));
  assert.doesNotMatch(html, /<img class="brand-logo"/);
  assert.match(html, /<title>Azure Observability Lab/);
  assert.match(logo, /<title id="logo-title">Azure Observability Lab<\/title>/);
  assert.match(logo, />Observability <tspan fill="#0078D4">Lab<\/tspan><\/text>/);
  assert.doesNotMatch(html, /Azure Monitor Lab|>Azure Monitor<\/text>/);
  assert.equal(await readFile(new URL('../../_site/assets/logo.svg', import.meta.url), 'utf8'), logo);
});

test('hero uses the shared lab mark rather than Azure Monitor product branding', async () => {
  const core = html.match(/<div class="graphic-core">([\s\S]*?)<\/div>/)?.[1];
  assert.ok(core);
  assert.match(core, /<img class="hero-lab-logo" src="\.\/assets\/logo-mark\.svg" alt=""/);
  assert.match(core, /<strong>Observability<br>Lab<\/strong>/);
  assert.doesNotMatch(core, /Monitor\.svg|Azure<br>Monitor/);
  const [logo, mark] = await Promise.all([
    readFile(new URL('../../docs/azure-observability-lab-logo.svg', import.meta.url), 'utf8'),
    readFile(new URL('../../_site/assets/logo-mark.svg', import.meta.url), 'utf8')
  ]);
  assert.match(mark, /viewBox="0 0 180 180"/);
  assert.doesNotMatch(mark, /<text\b/);
  const artwork = (svg) => svg.match(/<(?:circle|path)\b[^>]+\/>/g);
  assert.ok(artwork(logo)?.length);
  assert.deepEqual(artwork(mark), artwork(logo));
  assert.equal(mark.match(/<defs>[\s\S]*?<\/defs>/)?.[0], logo.match(/<defs>[\s\S]*?<\/defs>/)?.[0]);
});

test('animated hero has an accessible pause control outside its decorative content', () => {
  const hero = html.match(/<div class="hero-graphic motion-paused">([\s\S]*?)<\/section>/)?.[1];
  assert.ok(hero);
  assert.match(hero, /id="hero-visual" aria-hidden="true"/);
  assert.match(hero, /<\/div>\s*<button type="button" class="hero-motion-toggle" id="hero-motion-toggle" aria-controls="hero-visual" hidden>Pause animation<\/button>/);
  assert.equal((hero.match(/pathLength="100"/g) ?? []).length, 4);
});

test('header GitHub logo opens the main branch with an accessible, safe external link', () => {
  const header = html.match(/<header[\s\S]*?<\/header>/)?.[0];
  assert.ok(header);
  const link = header.match(/<a class="github-link" ([^>]+)>([\s\S]*?)<\/a>/);
  assert.ok(link);
  assert.match(link[1], /href="https:\/\/github\.com\/Azure-Samples\/azure-monitor-lab\/tree\/main"/);
  assert.match(link[1], /target="_blank" rel="noopener noreferrer"/);
  assert.match(link[1], /aria-label="[^"]+main branch[^"]+"/);
  assert.match(link[2], /<img [^>]*src="https:\/\/github\.githubassets\.com\/[^"]+GitHub-Mark\.png"/);
});

test('deployment documentation drift fails the build instead of publishing incomplete instructions', () => {
  assert.throws(() => createDeploymentCommands(readme.replace('### Option 1:', '### Portal:'), bicep, terraform),
    /Deployment guide section missing/);
  assert.throws(() => createDeploymentCommands(readme, bicep, terraform.replace(/(### Step 4 - Init\r?\n\r?\n)```powershell/, '$1```text')),
    /Deployment commands changed/);
});

test('cost guidance uses dated source estimates and sits between deployment and architecture', () => {
  assert.ok(html.indexOf('id="deploy"') < html.indexOf('id="costs"'));
  assert.ok(html.indexOf('id="costs"') < html.indexOf('id="architecture"'));
  assert.equal(decode(html.match(/<p class="cost-estimate">([^]*?)<\/p>/)[1]), lifecycle.estimate);
  assert.ok(costGuide.includes(lifecycle.priceCheckDate));
  assert.ok(html.includes(`<span>${lifecycle.priceCheckDate}</span>`));
  assert.match(html, /Historical planning reference/);
  assert.match(html, /not a current quote/);
  assert.match(html, /daily caps are not total-spend caps/);
  assert.doesNotMatch(html, /data-cost-estimate|data-price-check-date/);
});

test('cleanup shows one always-visible copy box with the two README teardown commands', () => {
  for (const [index, { command }] of lifecycle.commands.entries()) {
    const id = `cleanup-${index}`;
    const code = html.match(new RegExp(`<code id="${id}">([\\s\\S]*?)</code>`));
    assert.ok(code, `Missing cleanup command ${id}`);
    assert.equal(decode(code[1]), command);
    assert.match(html, new RegExp(`data-copy-command="${id}"`));
  }
  const cleanupCard = [...html.matchAll(/<article class="lifecycle-card">([\s\S]*?)<\/article>/g)]
    .find(([, body]) => body.includes('02 / CLEAN UP YOUR LAB'))?.[1];
  assert.ok(cleanupCard);
  assert.doesNotMatch(cleanupCard, /<details|<summary/);
  assert.equal((cleanupCard.match(/data-copy-command=/g) ?? []).length, 1);
  assert.equal(lifecycle.commands[0].command.split('\n').length, 2);
  assert.match(lifecycle.commands[0].command, /^\$rg = "rg-azure-monitor-lab"/);
  assert.match(lifecycle.commands[0].command, /\.\/scripts\/teardown\.ps1 -ResourceGroup \$rg -Force/);
  assert.doesNotMatch(lifecycle.commands[0].command, /-PurgeSoftDeletedResources|-DeleteNetworkWatcherRG|--delete-networkwatcherrg/);
  assert.match(cleanupCard, /skips confirmation/);
  assert.match(cleanupCard, /<code>-Force<\/code> skips confirmation/);
  assert.match(html, /id="costs"[^>]*data-command-section/);
  assert.match(html, /id="lifecycle-status"[^>]*role="status"[^>]*data-command-status/);
  assert.doesNotMatch(html, /data-cleanup-commands/);
});

test('cost and cleanup source drift fails instead of publishing stale or incomplete guidance', () => {
  assert.throws(() => createLifecycleContent(readme.replace('**Ballpark:**', '**Estimate:**'), costGuide),
    /Cost planning reference changed/);
  assert.throws(() => createLifecycleContent(readme, costGuide.replace('**Price check date:**', '**Updated:**')),
    /Cost planning reference changed/);
  assert.throws(() => createLifecycleContent(readme.replace('## Cost and lifecycle', '## Lifecycle'), costGuide),
    /Deployment guide section missing/);
});
