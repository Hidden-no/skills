(() => {
  const ID = 'pr-media-cursor';
  const el = (css) => {
    const e = document.createElement('div');
    e.setAttribute('aria-hidden', 'true');
    e.style.cssText = css;
    return e;
  };
  const root = () => {
    let r = document.getElementById(ID);
    if (r) return r;
    r = el('position:fixed;left:0;top:0;z-index:2147483647;pointer-events:none;width:0;height:0');
    r.id = ID;
    const make = (tag, attrs) => {
      const e = document.createElementNS('http://www.w3.org/2000/svg', tag);
      for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v);
      return e;
    };
    const svg = make('svg', { width: 34, height: 34, viewBox: '0 0 24 24' });
    svg.style.cssText = 'position:absolute;left:-4px;top:-3px;filter:drop-shadow(0 1px 2px rgba(0,0,0,.45))';
    svg.append(make('path', { d: 'M3 2l0 17 4.6-4.2 3 6.6 3-1.3-3-6.5 6.2-.4z', fill: '#111', stroke: '#fff', 'stroke-width': 1.5, 'stroke-linejoin': 'round' }));
    r.append(svg);
    document.documentElement.append(r);
    return r;
  };
  window.prMediaCursor = {
    move(x, y, ms = 600) {
      const r = root();
      r.style.transition = `transform ${ms}ms ease-in-out`;
      r.getBoundingClientRect();
      r.style.transform = `translate(${x}px, ${y}px)`;
    },
    click() {
      const ring = el('position:absolute;left:-30px;top:-30px;width:60px;height:60px;box-sizing:border-box;border-radius:50%;border:5px solid #e11d48;background:rgba(225,29,72,.25)');
      root().prepend(ring);
      ring.animate([{ transform: 'scale(.3)', opacity: 1 }, { transform: 'scale(1)', opacity: 1, offset: 0.5 }, { transform: 'scale(1.15)', opacity: 0 }], { duration: 900 }).onfinish = () => ring.remove();
    },
    key(text, ms = 800) {
      const key = el('position:fixed;left:50vw;bottom:24px;z-index:2147483647;pointer-events:none;transform:translateX(-50%);padding:10px 20px;border-radius:10px;background:#111;color:#fff;font:600 24px sans-serif;white-space:nowrap');
      key.textContent = text;
      document.documentElement.append(key);
      setTimeout(() => key.remove(), ms);
    },
    hide() { document.getElementById(ID)?.remove(); },
  };
})();
