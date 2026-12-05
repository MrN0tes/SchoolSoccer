// Market: players sold from My Club are listed here for everyone to buy with their points.
// Listings live in Firebase (Cloud Firestore), set up in firebase-config.js. The seller gets the
// points when someone buys: straight away if their game is open, or the next time they open it.
window.Market = (() => {
  'use strict';

  const SDK = 'https://www.gstatic.com/firebasejs/10.14.1/';
  const UID_KEY = 'schoolsoccer.uid';
  const LIMIT = 500;   // most listings shown at once
  const MAX_LISTED = 10;   // most players one club can have for sale at once

  // Fixed price from the rating: every point of OVR costs about 7.5% more.
  // 48 → 25 pts, 65 → 85, 74 → 164, 75 → 176, 85 → 363, 94 → 696
  const price = ovr => Math.round(25 * Math.pow(1.075, ovr - 48));

  const $ = id => document.getElementById(id);
  const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
  const C = () => Club.api;
  const D = () => Club.api.data();

  // ---------- Who you are ----------
  // A random id kept in this browser: it marks your listings so the points come back to you
  function uid() {
    let id = null;
    try { id = localStorage.getItem(UID_KEY); } catch (e) { /* storage blocked */ }
    if (!id || !/^[A-Za-z0-9]{20}$/.test(id)) {
      const abc = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
      const r = crypto.getRandomValues(new Uint8Array(20));
      id = Array.from(r, n => abc[n % abc.length]).join('');
      try { localStorage.setItem(UID_KEY, id); } catch (e) { /* storage blocked */ }
    }
    return id;
  }
  const me = uid();

  // ---------- Connecting ----------
  let db = null;
  let problem = 'Connecting to the Market…';
  let connecting = null;

  function loadScript(src) {
    return new Promise((ok, fail) => {
      const s = document.createElement('script');
      s.src = src; s.onload = ok; s.onerror = fail;
      document.head.append(s);
    });
  }

  function connect() {
    if (connecting) return connecting;
    const cfg = window.SCHOOL_SOCCER_FIREBASE;
    if (!cfg || !cfg.projectId) {
      problem = "The Market isn't switched on yet.";
      return (connecting = Promise.resolve(false));
    }
    const base = cfg.sdkBase || SDK;
    connecting = loadScript(base + 'firebase-app-compat.js')
      .then(() => loadScript(base + 'firebase-firestore-compat.js'))
      .then(() => {
        const app = firebase.apps.length ? firebase.app() : firebase.initializeApp(cfg);
        db = app.firestore();
        if (cfg.emulator) { const [h, p] = cfg.emulator.split(':'); db.useEmulator(h, +p); }
        problem = '';
        startWatching();
        reconcile();
        return true;
      })
      .catch(() => {
        db = null;
        problem = "Can't load the Market. Your internet (or school network) might be blocking it.";
        render();
        return false;
      });
    return connecting;
  }

  const listings = () => db.collection('listings');

  // ---------- Toast messages ----------
  let toastTimer = null;
  function toast(text, good) {
    const t = $('toast');
    t.textContent = text;
    t.className = good ? 'good' : '';
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => t.classList.add('hidden'), 3600);
  }

  // ---------- Selling ----------
  const busy = new Set();   // listing ids with a request on the way

  // Take a player out of your club and put them up for sale
  async function sell(cardId) {
    if (!db) { toast(problem); return; }
    let d = D();
    const card = d.cards.find(c => c.id === cardId);
    if (!card || d.squad.includes(cardId)) return;
    if (d.listed.length >= MAX_LISTED) { toast(`You already have ${MAX_LISTED} players for sale. Wait for one to sell, or cancel one.`); return; }
    const ref = listings().doc();
    const { id, ...plain } = card;
    const entry = { id: ref.id, card: plain, price: price(card.ovr), at: Date.now() };
    // Off your club right away, so the same player can't be listed twice or played meanwhile
    d.cards = d.cards.filter(c => c.id !== cardId);
    d.listed.push(entry);
    busy.add(entry.id);
    C().save(); C().changed(); render();
    try {
      await ref.set({ card: plain, price: entry.price, seller: me, sellerName: d.name, status: 'open', created: entry.at });
      busy.delete(entry.id);
      toast(`${plain.name} is on the Market for ${C().fmt(entry.price)} pts`, true);
    } catch (e) {
      busy.delete(entry.id);
      d = D();
      if (d.listed.some(x => x.id === entry.id)) {
        d.listed = d.listed.filter(x => x.id !== entry.id);
        d.cards.push({ ...plain, id: card.id });
        C().save();
      }
      toast("Couldn't reach the Market. Your player is back in your club.");
    }
    C().changed(); render();
  }

  // Take your own listing back
  async function cancel(entryId) {
    if (!db || busy.has(entryId)) return;
    busy.add(entryId); render();
    const ref = listings().doc(entryId);
    let outcome;
    try {
      outcome = await db.runTransaction(async t => {
        const snap = await t.get(ref);
        if (!snap.exists) return 'missing';
        if (snap.data().status !== 'open') return 'sold';
        t.delete(ref);
        return 'cancelled';
      });
    } catch (e) { outcome = 'error'; }
    busy.delete(entryId);
    if (outcome === 'cancelled' || outcome === 'missing') {
      const entry = D().listed.find(x => x.id === entryId);
      if (entry) {
        const d = D();
        d.listed = d.listed.filter(x => x.id !== entryId);
        C().give(entry.card);
        C().save();
        toast(`${entry.card.name} is back in your club`, true);
      }
    } else if (outcome === 'sold') toast('Too late: someone just bought that player!');
    else toast("Couldn't reach the Market. Try again.");
    C().changed(); render();
  }

  // After a club reset: take its old listings off the Market (best effort)
  function withdraw(entries) {
    if (!db || !entries) return;
    for (const e of entries) {
      const ref = listings().doc(e.id);
      db.runTransaction(async t => {
        const snap = await t.get(ref);
        if (snap.exists && snap.data().status === 'open') t.delete(ref);
      }).catch(() => {});
    }
  }

  // Renaming your club: your players for sale show the new name too
  function rename(id) {
    if (db) listings().doc(id).update({ sellerName: D().name }).catch(() => {});   // already sold: nothing to change
  }
  let renameTimer = null;
  function renamed() {
    clearTimeout(renameTimer);
    // Wait until you stop typing, then update each listing once
    renameTimer = setTimeout(() => { for (const e of D().listed) if (!busy.has(e.id)) rename(e.id); }, 1200);
  }

  // Someone bought one of yours: the points are yours now
  function collect(id) {
    const d = D();
    const entry = d.listed.find(x => x.id === id);
    if (entry) {
      d.listed = d.listed.filter(x => x.id !== id);
      C().earn(entry.price);
      C().save();
      toast(`Sold! ${entry.card.name} went for ${C().fmt(entry.price)} pts`, true);
      C().changed(); render();
    }
    listings().doc(id).update({ status: 'paid' }).catch(() => {});
  }

  // ---------- Buying ----------
  async function buy(item) {
    if (!db) { toast(problem); return; }
    const d = D();
    if (d.pendingBuy || busy.has(item.id)) return;
    if (item.seller === me) return;
    if (C().pts() < item.price) { toast(`You need ${C().fmt(item.price - C().pts())} more pts`); return; }
    if (d.cards.length >= C().MAX_PLAYERS) { toast(`Your club is full (${C().MAX_PLAYERS} players). Sell some first.`); return; }
    // Pay first and remember the purchase, so closing the tab mid-way can't lose the points or the player
    const cheat = C().spend(item.price);
    d.pendingBuy = { id: item.id, price: item.price, card: item.card, cheat };
    busy.add(item.id);
    C().save(); C().changed(); render();
    const ref = listings().doc(item.id);
    let outcome;
    try {
      outcome = await db.runTransaction(async t => {
        const snap = await t.get(ref);
        if (!snap.exists || snap.data().status !== 'open') return 'gone';
        t.update(ref, { status: 'sold', buyer: me, buyerName: D().name, sold: Date.now() });
        return 'bought';
      });
    } catch (e) {
      // Losing a race to another buyer can also end here: check whether the player is still for sale
      outcome = 'error';
      try { const snap = await ref.get(); if (!snap.exists || snap.data().status !== 'open') outcome = 'gone'; } catch (e2) { /* offline */ }
    }
    busy.delete(item.id);
    finishBuy(outcome === 'bought');
    if (outcome === 'bought') toast(`${item.card.name} joined your club!`, true);
    else if (outcome === 'gone') toast('Someone else bought that player first. Your points are back.');
    else toast("Couldn't reach the Market. Your points are back.");
  }

  function finishBuy(got) {
    const d = D(), p = d.pendingBuy;
    if (!p) return;
    if (got) C().give(p.card);
    else C().refund(p.price, p.cheat);
    d.pendingBuy = null;
    C().save(); C().changed(); render();
  }

  // ---------- Catching up after the game was closed ----------
  async function reconcile() {
    const d = D();
    // A purchase that was still going when the tab closed
    if (d.pendingBuy) {
      try {
        const snap = await listings().doc(d.pendingBuy.id).get();
        const x = snap.exists ? snap.data() : null;
        finishBuy(!!x && x.buyer === me && (x.status === 'sold' || x.status === 'paid'));
      } catch (e) { /* try again next time */ }
    }
    // Listings that never reached the Market come back to your club
    for (const entry of [...D().listed]) {
      if (busy.has(entry.id)) continue;
      try {
        const snap = await listings().doc(entry.id).get();
        if (busy.has(entry.id)) continue;
        if (!snap.exists) {
          const dd = D();
          if (dd.listed.some(x => x.id === entry.id)) {
            dd.listed = dd.listed.filter(x => x.id !== entry.id);
            C().give(entry.card); C().save(); C().changed(); render();
          }
        } else if (snap.data().status === 'sold' || snap.data().status === 'paid') collect(entry.id);
        else if (snap.data().sellerName !== D().name) rename(entry.id);   // renamed while away
      } catch (e) { /* try again next time */ }
    }
  }

  // Your sold listings, live: you get paid even while you're playing
  function startWatching() {
    listings().where('seller', '==', me).where('status', '==', 'sold')
      .onSnapshot(snap => snap.docs.forEach(doc => collect(doc.id)), () => {});
  }

  // ---------- The Market screen ----------
  let items = [];          // open listings from other players
  let loaded = false, failed = false;
  let stopList = null;
  let filter = 'ALL', sort = 'ovr';

  const isOpen = () => !$('marketPanel').classList.contains('hidden');

  function open() {
    render();
    connect().then(ok => {
      if (!ok || !isOpen() || stopList) return;
      stopList = listings().where('status', '==', 'open').limit(LIMIT).onSnapshot(snap => {
        items = snap.docs.map(doc => ({ id: doc.id, ...doc.data() }))
          .filter(x => x.card && typeof x.card.ovr === 'number' && typeof x.price === 'number');
        loaded = true; failed = false;
        render();
      }, () => { failed = true; render(); });
    });
  }

  function close() {
    if (stopList) { stopList(); stopList = null; }
    loaded = false;
  }

  function tile(card, extra) {
    const wrap = el('div', 'tilewrap');
    wrap.append(C().cardEl({ id: 0, ...card }, 'tile'), ...extra);
    return wrap;
  }

  function render() {
    if (!Club.api || !$('marketPanel')) return;
    const d = D();
    $('mktPts').textContent = C().fmt(C().pts());
    const full = d.cards.length >= C().MAX_PLAYERS;
    $('mktCount').textContent = `${d.cards.length}/${C().MAX_PLAYERS}`;
    $('mktCount').parentElement.classList.toggle('full', full);

    const msg = !db ? problem : failed ? "Can't reach the Market right now. Check your internet." : !loaded ? 'Loading players…' : '';
    $('mktMsg').textContent = msg;
    $('mktMsg').classList.toggle('hidden', !msg);

    // Your listings
    const mine = d.listed;
    $('mktMineCount').textContent = `${mine.length}/${MAX_LISTED}`;
    $('mktMineCount').parentElement.classList.toggle('full', mine.length >= MAX_LISTED);
    $('mktMine').replaceChildren(...(mine.length ? [...mine].sort((a, b) => b.at - a.at).map(e => {
      const b = el('button', 'sell', busy.has(e.id) ? 'Wait…' : 'Cancel');
      b.type = 'button';
      b.disabled = busy.has(e.id) || !db;
      b.title = 'Take this player off the Market';
      b.addEventListener('click', () => cancel(e.id));
      return tile(e.card, [el('span', 'tag', `${C().fmt(e.price)} pts`), b]);
    }) : [el('p', 'empty', 'Sell players in My Club to list them here.')]));

    // Everyone else's
    const shown = items
      .filter(x => x.seller !== me && (filter === 'ALL' || x.card.pos === filter))
      .sort(sort === 'price' ? (a, b) => a.price - b.price || b.card.ovr - a.card.ovr
        : sort === 'new' ? (a, b) => (b.created || 0) - (a.created || 0)
        : (a, b) => b.card.ovr - a.card.ovr || a.price - b.price);
    const have = C().pts(), waiting = !!d.pendingBuy;
    $('mktList').replaceChildren(...(shown.length ? shown.map(x => {
      const afford = have >= x.price;
      const b = el('button', 'buy', busy.has(x.id) ? 'Buying…' : `Buy ${C().fmt(x.price)}`);
      b.type = 'button';
      b.disabled = !afford || full || waiting;
      b.title = full ? 'Your club is full' : afford ? `Buy for ${C().fmt(x.price)} pts` : `You need ${C().fmt(x.price - have)} more pts`;
      b.addEventListener('click', () => buy(x));
      const from = el('span', 'from', `from ${String(x.sellerName || 'a club').slice(0, 18)}`);
      return tile(x.card, [from, b]);
    }) : loaded ? [el('p', 'empty', filter === 'ALL' ? 'Nobody is selling right now. Check back later!' : `No ${filter} players for sale right now.`)] : []));

    document.querySelectorAll('#mktFilter button').forEach(b => {
      b.classList.toggle('active', b.dataset.pos === filter);
      b.setAttribute('aria-pressed', b.dataset.pos === filter);
    });
  }

  function init(onBack) {
    $('mktBack').addEventListener('click', onBack);
    document.querySelectorAll('#mktFilter button').forEach(b => b.addEventListener('click', () => { filter = b.dataset.pos; render(); }));
    $('mktSort').addEventListener('change', e => { sort = e.target.value; render(); });
    // Connect in the background so sales made while you were away get paid
    connect();
  }

  function escape(onBack) {
    if (isOpen()) { onBack(); return true; }
    return false;
  }

  return { init, open, close, render, escape, isOpen, sell, withdraw, renamed, price, MAX_LISTED };
})();
