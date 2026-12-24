(() => {
  const el = (css) => {
    const e = document.createElement('div');
    e.setAttribute('aria-hidden', 'true');
    e.style.cssText = css;
    return e;
  };
  const NS = 'http://www.w3.org/2000/svg';
  let root, cursor, at = { x: 640, y: 420 };

  const draw = () => {
    root = el('all:initial;position:fixed;inset:0;width:100%;height:100%;margin:0;padding:0;border:0;background:none;overflow:hidden;pointer-events:none;z-index:2147483647');
    root.setAttribute('popover', 'manual');
    cursor = el('position:absolute;left:0;top:0;width:38px;height:38px');
    const svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.style.cssText = 'position:absolute;left:-5px;top:-3px;width:38px;height:38px;filter:drop-shadow(0 1px 2px rgba(0,0,0,.4))';
    const arrow = document.createElementNS(NS, 'path');
    for (const [k, v] of Object.entries({ d: 'M3 2l0 17 4.6-4.2 3 6.6 3-1.3-3-6.5 6.2-.4z', fill: '#111', stroke: '#fff', 'stroke-width': '1.5', 'stroke-linejoin': 'round' })) arrow.setAttribute(k, v);
    svg.append(arrow);
    cursor.append(svg);
    root.append(cursor);
    document.documentElement.append(root);
  };

  const front = () => {
    if (!root?.isConnected) draw();
    if (root.matches(':popover-open') && !document.querySelector(':modal')) return;
    if (root.matches(':popover-open')) root.hidePopover();
    root.showPopover();
    root.style.display = 'block';
  };

  window.manualOverlay = {
    place(x, y) {
      front();
      at = { x, y };
      cursor.style.transition = 'none';
      cursor.style.transform = `translate(${x}px,${y}px)`;
    },
    move(x, y, ms) {
      front();
      cursor.getBoundingClientRect();
      cursor.style.transition = `transform ${ms}ms cubic-bezier(.4,0,.2,1)`;
      cursor.getBoundingClientRect();
      at = { x, y };
      cursor.style.transform = `translate(${x}px,${y}px)`;
    },
    click() {
      front();
      const ring = el(`position:absolute;left:${at.x - 24}px;top:${at.y - 24}px;width:48px;height:48px;box-sizing:border-box;border-radius:50%;border:4px solid #e0533d;background:rgba(224,83,61,.2)`);
      root.prepend(ring);
      ring.animate([{ transform: 'scale(.3)', opacity: 1 }, { transform: 'scale(1)', opacity: 1, offset: 0.6 }, { transform: 'scale(1.1)', opacity: 0 }], { duration: 700 }).onfinish = () => ring.remove();
    },
    frame(box) {
      const old = root?.querySelector('[data-frame]');
      if (!box) {
        if (!old) return;
        delete old.dataset.frame;
        old.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 300, fill: 'forwards' }).onfinish = () => old.remove();
        return;
      }
      front();
      const frame = old || el('position:absolute;box-sizing:border-box;border-radius:10px;border:3px solid #e0533d;box-shadow:0 0 0 4000px rgba(15,23,42,.38);transition:left .4s,top .4s,width .4s,height .4s');
      Object.assign(frame.style, { left: `${box.x - 6}px`, top: `${box.y - 6}px`, width: `${box.width + 12}px`, height: `${box.height + 12}px` });
      if (old) return;
      frame.dataset.frame = '';
      root.prepend(frame);
      frame.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 300 });
    },
  };
})();
