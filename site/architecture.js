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

export function connectionPath(from, to, obstacles = []) {
  const fromX = (from.left + from.right) / 2;
  const fromY = (from.top + from.bottom) / 2;
  const toX = (to.left + to.right) / 2;
  const toY = (to.top + to.bottom) / 2;
  const others = obstacles.filter((rect) => rect !== from && rect !== to);
  if (from.scope === 'azure' && to.scope === 'fabric') {
    const gapY = (from.scopeBounds.bottom + to.scopeBounds.top) / 2;
    const firstCardLeft = Math.min(to.left, ...others.filter((rect) => rect.scope === 'fabric').map((rect) => rect.left));
    const gutter = (to.scopeBounds.left + firstCardLeft) / 2;
    return `M ${from.left} ${fromY} H ${from.left - 10} V ${gapY} H ${gutter} V ${toY} H ${to.left}`;
  }
  if (to.left >= from.right || to.right <= from.left) {
    const direction = to.left >= from.right ? 1 : -1;
    const start = direction === 1 ? from.right : from.left;
    const end = direction === 1 ? to.left : to.right;
    const intervening = others.some((rect) =>
      rect.left < Math.max(start, end) && rect.right > Math.min(start, end)
      && rect.top < Math.max(fromY, toY) && rect.bottom > Math.min(fromY, toY));
    if (intervening) {
      const top = Math.min(from.top, to.top, ...others.filter((rect) => rect.scope === from.scope).map((rect) => rect.top)) - 10;
      return `M ${start} ${fromY} H ${start + direction * 10} V ${top} H ${end - direction * 10} V ${toY} H ${end}`;
    }
    const middle = (start + end) / 2;
    return `M ${start} ${fromY} C ${middle} ${fromY}, ${middle} ${toY}, ${end} ${toY}`;
  }
  const start = to.top >= from.bottom ? from.bottom : from.top;
  const end = to.top >= from.bottom ? to.top : to.bottom;
  const intervening = others.filter((rect) =>
    rect.left < Math.max(fromX, toX) && rect.right > Math.min(fromX, toX)
    && rect.top < Math.max(start, end) && rect.bottom > Math.min(start, end));
  if (intervening.length) {
    const gutter = Math.max(from.right, to.right, ...intervening.map((rect) => rect.right)) + 10;
    return `M ${from.right} ${fromY} H ${gutter} V ${toY} H ${to.right}`;
  }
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
      const relativeRect = (element) => {
        const rect = element.getBoundingClientRect();
        return {
          left: rect.left - bounds.left, right: rect.right - bounds.left,
          top: rect.top - bounds.top, bottom: rect.bottom - bounds.top
        };
      };
      const scopes = {
        azure: relativeRect(map.querySelector('.azure-boundary')),
        fabric: relativeRect(map.querySelector('.fabric-band'))
      };
      const rectangles = new Map([...nodes].map(([id, node]) => {
        const scope = node.closest('.fabric-band') ? 'fabric' : 'azure';
        return [id, { ...relativeRect(node), scope, scopeBounds: scopes[scope] }];
      }));
      const obstacles = [...rectangles.values()];
      paths.forEach((path) => path.setAttribute('d', connectionPath(
        rectangles.get(path.dataset.from), rectangles.get(path.dataset.to), obstacles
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
    if (!node.matches('button, a')) return;
    node.addEventListener('pointerenter', () => { hovered = id; highlightConnections(); });
    node.addEventListener('pointerleave', () => { hovered = null; highlightConnections(); });
    node.addEventListener('focus', () => { focused = id; highlightConnections(); });
    node.addEventListener('blur', () => { focused = null; highlightConnections(); });
  });
  new ResizeObserver(scheduleDrawing).observe(map);
  document.fonts.ready.then(scheduleDrawing);
  scheduleDrawing();
}
