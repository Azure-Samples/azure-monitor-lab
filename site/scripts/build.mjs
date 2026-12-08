import { cp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const output = path.join(root, '_site');
const source = path.join(root, 'docs', 'DEMO-SCENARIOS.md');

const laneForCategory = (category) => {
  if (category.includes('Fabric')) return 'fabric';
  if (category.includes('Health Models')) return 'health';
  if (/App Service|AKS|Azure VMs|VMSS|Networking|Platform resources|customer PaaS|customer dependencies|GenAI observability/i.test(category)) return 'workloads';
  if (/Cost & data routing|Platform foundations/i.test(category)) return 'backplane';
  if (/Control Center|GitHub Copilot CLI/i.test(category)) return 'collection';
  return 'response';
};

const optionalStages = new Map([
  [38, 'SIEM webhook configuration'],
  [41, 'Log Analytics replication'],
  [43, 'Microsoft Sentinel'],
  [46, 'Manual preview SLI setup'],
  [51, 'Platform Logs DCR'],
  [52, 'Metrics Export DCR'],
  ...[53].map((id) => [id, 'AI stage']),
  ...[54, 55, 56, 57, 58, 59].map((id) => [id, 'SRE Agent stage']),
  ...[61, 62, 63, 64, 65, 66, 67].map((id) => [id, 'Observability Agent stage']),
  [71, 'Customer application / slot'],
  [73, 'Customer dependencies'],
  ...[74, 75, 76, 77, 78, 79, 80].map((id) => [id, 'Fabric stage']),
  [81, 'Health Model Demo stage']
]);

export function createCatalog(markdown) {
  const categories = new Map();
  for (const line of markdown.split('\n')) {
    const row = line.match(/^\| \*\*(.+?)\*\* \| (.+) \|$/);
    if (!row) continue;
    for (const [, number] of row[2].matchAll(/\[(\d+)\]\(#s\d+\)/g)) {
      const id = Number(number);
      if (!categories.has(id)) categories.set(id, []);
      if (!categories.get(id).includes(row[1])) categories.get(id).push(row[1]);
    }
  }

  const sections = [...markdown.matchAll(/^<a id="s(\d+)"><\/a>\r?\n## \1 [·-] (.+)$/gm)];
  const scenarios = sections.map((match, index) => {
    const id = Number(match[1]);
    const body = markdown.slice(match.index + match[0].length, sections[index + 1]?.index ?? markdown.length);
    const story = body.match(/^### Story\s*\r?\n+([\s\S]*?)(?=\r?\n(?:### |---\s*$|<a id=)|$)/m)?.[1]
      ?.split(/\r?\n\s*\r?\n/)[0]
      ?.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')
      ?.replace(/[`*_>#]/g, '')
      ?.replace(/\s+/g, ' ')
      ?.trim() ?? '';
    const title = match[2].trim();
    const tags = categories.get(id) ?? (id === 10 ? ['Platform foundations'] : []);
    return {
      id,
      title,
      summary: story.length > 205 ? `${story.slice(0, 202).trimEnd()}…` : story,
      categories: tags,
      lane: id >= 74 && id <= 80 ? 'fabric' : laneForCategory(tags[0] ?? ''),
      stage: optionalStages.get(id) ?? null,
      time: body.match(/^\*\*Time:\*\*\s*([^\r\n]+)/m)?.[1].trim() ?? null
    };
  });

  if (scenarios.length !== 82 || scenarios.some((scenario, id) => scenario.id !== id || (id > 0 && !scenario.categories.length))) {
    throw new Error('Scenario catalog has changed: expected numbered, categorized scenarios 0-81. Update the manual before publishing.');
  }
  return scenarios;
}

function commandBlocks(markdown, start, end, expected) {
  const from = markdown.indexOf(start);
  const to = markdown.indexOf(end, from + start.length);
  if (from < 0 || to < 0) throw new Error(`Deployment guide section missing: ${start}`);
  const blocks = [...markdown.slice(from, to).matchAll(/```powershell\r?\n([\s\S]*?)\r?\n```/g)]
    .map((match) => match[1].replace(/\r\n/g, '\n'));
  if (blocks.length !== expected) throw new Error(`Deployment commands changed in ${start}; update the site before publishing.`);
  return blocks;
}

export function createDeploymentCommands(readme, bicep, terraform) {
  const portal = commandBlocks(readme, '### Option 1:', '### Option 2:', 2);
  const scripted = commandBlocks(readme, '### Option 2:', '<details>', 1);
  const staged = commandBlocks(bicep, '### Clone the repository', '### Stage B deploy', 4);
  const tf = commandBlocks(terraform, '### Step 2 -', '### Step 6 -', 4);
  return {
    portal: [
      { label: '1. Prepare missing Network Watcher', command: portal[0] },
      { label: '2. Complete the portal deployment', command: portal[1] }
    ],
    scripted: [{ label: 'Clone, configure and deploy', command: scripted[0] }],
    bicep: [
      { label: '1. Prepare, then edit lab.config.json in your editor', command: `${staged[0]}\n${staged[1]}` },
      { label: '2. Bootstrap stage inputs after saving config', command: staged[2] },
      { label: '3. Preview and deploy Stage A', command: staged[3] }
    ],
    terraform: [
      { label: '1. Prepare, select only Stage A, save and sync config', command: `${staged[0]}\n${tf[0]}` },
      { label: '2. Verify the Azure account and create the resource group', command: tf[1] },
      { label: '3. Initialize, validate, plan and apply Stage A', command: `${tf[2]}\n${tf[3]}` }
    ]
  };
}

const escapeHtml = (value) => value.replace(/[&<>"']/g, (character) => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
})[character]);

export function createLifecycleContent(readme, costGuide) {
  const estimate = readme.match(/^> \*\*Ballpark:\*\* (.+)$/m)?.[1]?.trim();
  const priceCheckDate = costGuide.match(/\*\*Price check date:\*\* ([^\r\n]+)/)?.[1]?.trim();
  if (!estimate || !priceCheckDate) throw new Error('Cost planning reference changed; update the site before publishing.');
  const cleanup = commandBlocks(readme, '## Cost and lifecycle', '## Documentation', 1);
  return {
    estimate: estimate.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1').replace(/\*\*/g, ''),
    priceCheckDate: priceCheckDate.replace(/\.$/, ''),
    commands: [{ label: 'Teardown commands', command: cleanup[0] }]
  };
}

function renderCommandBlocks(prefix, blocks) {
  return blocks.map(({ label, command }, index) => {
    const id = `${prefix}-${index}`;
    return `<div class="command-block"><div class="command-heading"><h4>${escapeHtml(label)}</h4>
      <button type="button" data-copy-command="${id}" aria-label="${escapeHtml(`Copy commands: ${label}`)}">Copy commands</button></div>
      <pre tabindex="0" aria-label="${escapeHtml(label)}"><code id="${id}">${escapeHtml(command)}</code></pre></div>`;
  }).join('\n');
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [markdown, readme, bicep, terraform, template, logo, costGuide] = await Promise.all([
    readFile(source, 'utf8'),
    readFile(path.join(root, 'README.md'), 'utf8'),
    readFile(path.join(root, 'docs', 'DEPLOY-BICEP-STEP-BY-STEP.md'), 'utf8'),
    readFile(path.join(root, 'docs', 'DEPLOY-TERRAFORM-STEP-BY-STEP.md'), 'utf8'),
    readFile(path.join(root, 'site', 'index.html'), 'utf8'),
    readFile(path.join(root, 'docs', 'azure-observability-lab-logo.svg'), 'utf8'),
    readFile(path.join(root, 'docs', 'COST-GUIDE.md'), 'utf8')
  ]);
  const catalog = createCatalog(markdown);
  const commands = createDeploymentCommands(readme, bicep, terraform);
  const lifecycle = createLifecycleContent(readme, costGuide);
  const logoViewBox = logo.match(/\bviewBox="0 0 (\d+) (\d+)"/);
  if (!logoViewBox) throw new Error('Lab logo viewport changed; update the square hero mark before publishing.');
  const logoMark = logo.replace(logoViewBox[0], `viewBox="0 0 ${logoViewBox[2]} ${logoViewBox[2]}"`)
    .replace(/<text\b[\s\S]*?<\/text>/g, '');
  const html = template.replace(/<img class="brand-logo"[^>]+>/, () => logo.replace('<svg ', '<svg class="brand-logo" '))
    .replace(/<div data-deployment-commands="(portal|scripted|bicep|terraform)"><\/div>/g, (_, route) =>
      renderCommandBlocks(`deploy-${route}`, commands[route]))
    .replace('<span data-price-check-date></span>', `<span>${escapeHtml(lifecycle.priceCheckDate)}</span>`)
    .replace('<p class="cost-estimate" data-cost-estimate></p>', `<p class="cost-estimate">${escapeHtml(lifecycle.estimate)}</p>`)
    .replace('<div data-cleanup-commands></div>', renderCommandBlocks('cleanup', lifecycle.commands));
  await rm(output, { recursive: true, force: true });
  await mkdir(path.join(output, 'assets'), { recursive: true });
  await Promise.all([
    ...['styles.css', 'app.js', 'guides.js', 'scenario-navigation.js', 'architecture.js'].map((file) => cp(path.join(root, 'site', file), path.join(output, file))),
    writeFile(path.join(output, 'index.html'), html),
    cp(path.join(root, 'docs', 'architecture-overview-sre.svg'), path.join(output, 'assets', 'architecture.svg')),
    cp(path.join(root, 'docs', 'azure-observability-lab-logo.svg'), path.join(output, 'assets', 'logo.svg')),
    writeFile(path.join(output, 'assets', 'logo-mark.svg'), logoMark),
    cp(path.join(root, 'docs', 'icons'), path.join(output, 'assets', 'icons'), { recursive: true }),
    writeFile(path.join(output, 'catalog.json'), `${JSON.stringify(catalog, null, 2)}\n`)
  ]);
  console.log(`Built ${catalog.length} scenario entries in _site`);
}
