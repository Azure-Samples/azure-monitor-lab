export const architectureConnections = [
  ['VM', 'AMA'], ['VMSS', 'AMA'], ['AKS', 'AMA'], ['NET', 'FLOW'],
  ['AMA', 'LAW'], ['AMA', 'AMW'], ['AMA', 'OTEL'], ['OTEL', 'AMW'],
  ['FLOW', 'PLAT'], ['POL', 'LAW'], ['LAW', 'QUERY'], ['AI', 'LAWAI'],
  ['PLAT', 'LAW'], ['LAW', 'WB'], ['LAWAI', 'WB'], ['AMW', 'GRAF'],
  ['LAW', 'AG'], ['AI', 'AG'], ['AI', 'OBS'], ['AG', 'OBS'],
  ['OAMW', 'OBS'], ['AG', 'SRE'], ['AG', 'LOGIC'], ['LAW', 'SENT'],
  ['LAW', 'HEALTH'], ['LAW', 'COPILOT'], ['ACR', 'JOB'], ['CUSTOMER', 'AI'],
  ['PLAT', 'EVSTR'], ['EVSTR', 'EH'], ['EH', 'RTD'], ['LAW', 'DELTA'],
  ['DELTA', 'EH'],
  ['APP', 'AI'], ['FDRY', 'AI'], ['CONTROL', 'JOB']
];

export function connectionPath(from, to, mirrored = false) {
  const fromX = (from.left + from.right) / 2;
  const fromY = (from.top + from.bottom) / 2;
  const toX = (to.left + to.right) / 2;
  const toY = (to.top + to.bottom) / 2;
  if (mirrored && to.top > from.bottom) {
    return `M ${from.left} ${fromY} H ${from.left - 10} V ${to.top - 10} H ${toX} V ${to.top}`;
  }
  if (to.left >= from.right || to.right <= from.left) {
    const start = to.left >= from.right ? from.right : from.left;
    const end = to.left >= from.right ? to.left : to.right;
    const middle = (start + end) / 2;
    return `M ${start} ${fromY} C ${middle} ${fromY}, ${middle} ${toY}, ${end} ${toY}`;
  }
  const start = to.top >= from.bottom ? from.bottom : from.top;
  const end = to.top >= from.bottom ? to.top : to.bottom;
  const middle = (start + end) / 2;
  return `M ${fromX} ${start} C ${fromX} ${middle}, ${toX} ${middle}, ${toX} ${end}`;
}

export function initialiseArchitecture() {
  const map = document.querySelector('.architecture-map');
  const svg = map.querySelector('.architecture-connections');
  const layer = svg.querySelector('.architecture-routes');
  const nodes = new Map([...map.querySelectorAll('[data-architecture-node]')]
    .map((node) => [node.dataset.architectureNode, node]));
  const paths = architectureConnections.map(([from, to]) => {
    if (!nodes.has(from) || !nodes.has(to)) throw new Error(`Architecture connection has a missing endpoint: ${from} -> ${to}`);
    const path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    path.setAttribute('class', `architecture-route${from === 'DELTA' || to === 'DELTA' ? ' route-mirrored' : ''}${from === 'CONTROL' ? ' route-operation' : ''}`);
    path.setAttribute('marker-end', 'url(#architecture-arrow)');
    path.dataset.from = from;
    path.dataset.to = to;
    layer.append(path);
    return path;
  });

  let scheduled = false;
  function scheduleDrawing() {
    if (scheduled) return;
    scheduled = true;
    requestAnimationFrame(() => {
      scheduled = false;
      const bounds = map.getBoundingClientRect();
      svg.setAttribute('viewBox', `0 0 ${bounds.width} ${bounds.height}`);
      const rectangles = new Map([...nodes].map(([id, node]) => {
        const rect = node.getBoundingClientRect();
        return [id, {
          left: rect.left - bounds.left, right: rect.right - bounds.left,
          top: rect.top - bounds.top, bottom: rect.bottom - bounds.top
        }];
      }));
      paths.forEach((path) => path.setAttribute('d', connectionPath(
        rectangles.get(path.dataset.from), rectangles.get(path.dataset.to), path.dataset.to === 'DELTA'
      )));
    });
  }

  let hovered = null;
  let focused = null;
  function highlightConnections() {
    const selected = hovered ?? focused;
    svg.classList.toggle('has-highlight', selected !== null);
    paths.forEach((path) => path.classList.toggle('route-highlight',
      path.dataset.from === selected || path.dataset.to === selected));
  }
  nodes.forEach((node, id) => {
    node.addEventListener('pointerenter', () => { hovered = id; highlightConnections(); });
    node.addEventListener('pointerleave', () => { hovered = null; highlightConnections(); });
    node.addEventListener('focus', () => { focused = id; highlightConnections(); });
    node.addEventListener('blur', () => { focused = null; highlightConnections(); });
  });
  new ResizeObserver(scheduleDrawing).observe(map);
  document.fonts.ready.then(scheduleDrawing);
  scheduleDrawing();
}
