// Live demo of the home-screen widget. Demo data only (no network):
// prices drift a little and the reload button behaves like the real one.
// Number and time formats copy lib/format (German locale).
(() => {
  const ROWS = [
    { name: 'NVDA', price: 149.3, change: -3.91 },
    { name: 'msci world', price: 72.97, change: -2.28 },
    { name: 'DAX', price: 24702.13, change: -1.26 },
    { name: 'BTC-EUR', price: 54896.39, change: 0.6 },
    { name: 'S&P 500', price: 6812.44, change: 0.42 },
    { name: 'ETH-EUR', price: 2711.08, change: 1.84 },
    { name: 'Apple', price: 238.15, change: 0.73 },
    { name: 'SAP', price: 241.6, change: -0.35 },
  ];
  const WEEKDAYS = ['So.', 'Mo.', 'Di.', 'Mi.', 'Do.', 'Fr.', 'Sa.'];
  const fmt = (v) => v.toLocaleString('de-DE', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const fmtChange = (v) => (v > 0 ? '+' : '') + fmt(v) + ' %';
  const two = (n) => String(n).padStart(2, '0');
  const label = (d) => `${two(d.getHours())}:${two(d.getMinutes())} ${WEEKDAYS[d.getDay()]}`;
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  for (const widget of document.querySelectorAll('[data-widget]')) {
    const rows = ROWS.slice(0, Number(widget.dataset.rows || ROWS.length)).map((r) => ({ ...r }));
    const cols = widget.querySelector('.widget-cols');
    const head = widget.querySelector('.widget-head span');
    const reload = widget.querySelector('.reload');
    const perCol = Math.ceil(rows.length / (widget.classList.contains('one') ? rows.length : 2));

    const render = (flash) => {
      cols.innerHTML = '';
      for (let c = 0; c < rows.length; c += perCol) {
        const col = document.createElement('div');
        for (const r of rows.slice(c, c + perCol)) {
          const dir = r.change > 0 ? 'up' : r.change < 0 ? 'down' : 'neutral';
          const el = document.createElement('div');
          el.className = `row ${dir}`;
          el.innerHTML = `<span class="n"></span><span class="p"></span><span class="c"></span>`;
          el.querySelector('.n').textContent = r.name;
          const p = el.querySelector('.p');
          p.textContent = fmt(r.price);
          if (flash && r.moved) p.classList.add(r.moved > 0 ? 'flash-up' : 'flash-down');
          el.querySelector('.c').textContent = fmtChange(r.change);
          col.appendChild(el);
        }
        cols.appendChild(col);
      }
    };

    const tick = () => {
      for (const r of rows) {
        const step = (Math.random() - 0.5) * 0.24;
        r.change = Math.round((r.change + step) * 100) / 100;
        const before = r.price;
        r.price = Math.round(r.price * (1 + step / 100) * 100) / 100;
        r.moved = Math.sign(r.price - before);
      }
    };

    const refresh = () => {
      if (reload.classList.contains('spin')) return;
      reload.classList.add('spin');
      head.textContent = 'Aktualisiere …';
      setTimeout(() => {
        tick();
        render(true);
        head.textContent = 'Letzter Abruf: ' + label(new Date());
        reload.classList.remove('spin');
      }, 900);
    };

    head.textContent = 'Letzter Abruf: ' + label(new Date());
    render(false);
    reload.addEventListener('click', refresh);
    if (!reduced && widget.dataset.auto !== 'off') setInterval(refresh, 6000);
  }
})();
