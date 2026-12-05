// My Club: your squad of player cards, formations, points and packs.
// Only used for matches against the computer. Everything is saved in this browser (localStorage).
window.Club = (() => {
  'use strict';

  const KEY = 'schoolsoccer.club.v1';
  const PACK_PRICE = 500;
  const PACK_SIZE = 3;
  const MAX_PLAYERS = 100;   // club size limit: a pack needs room for all its players
  const REWARD = { win: 250, draw: 150, loss: 100 };

  // ---------- Formations ----------
  // Slot 0 is always the keeper. ax: 0 = own goal line, 0.5 = halfway. ay: 0 = top, 1 = bottom.
  const FORMATIONS = {
    '2-2':   [['GK', 0.03, 0.5], ['DEF', 0.20, 0.30], ['DEF', 0.20, 0.70], ['FWD', 0.40, 0.35], ['FWD', 0.40, 0.65]],
    '1-2-1': [['GK', 0.03, 0.5], ['DEF', 0.17, 0.50], ['MID', 0.29, 0.24], ['MID', 0.29, 0.76], ['FWD', 0.42, 0.50]],
    '2-1-1': [['GK', 0.03, 0.5], ['DEF', 0.18, 0.30], ['DEF', 0.18, 0.70], ['MID', 0.30, 0.50], ['FWD', 0.42, 0.50]],
    '1-1-2': [['GK', 0.03, 0.5], ['DEF', 0.17, 0.50], ['MID', 0.29, 0.50], ['FWD', 0.40, 0.30], ['FWD', 0.40, 0.70]],
    '3-1':   [['GK', 0.03, 0.5], ['DEF', 0.20, 0.17], ['DEF', 0.13, 0.50], ['DEF', 0.20, 0.83], ['FWD', 0.42, 0.50]],
    '1-3':   [['GK', 0.03, 0.5], ['DEF', 0.17, 0.50], ['FWD', 0.38, 0.15], ['FWD', 0.43, 0.50], ['FWD', 0.38, 0.85]],
    // One straight line from your goal to the attack: defender, midfielder, midfielder, forward
    '1-1-1-1': [['GK', 0.03, 0.5], ['DEF', 0.12, 0.50], ['MID', 0.21, 0.50], ['MID', 0.31, 0.50], ['FWD', 0.42, 0.50]],
    // A flat back four straight across the pitch
    '4':     [['GK', 0.03, 0.5], ['DEF', 0.18, 0.10], ['DEF', 0.18, 0.37], ['DEF', 0.18, 0.63], ['DEF', 0.18, 0.90]]
  };
  // Listed in this order (Object.keys would put '4' first, because it looks like a number)
  const FORMATION_NAMES = ['2-2', '1-2-1', '2-1-1', '1-1-2', '3-1', '1-3', '1-1-1-1', '4'];

  // ---------- Cards ----------
  const RARITY = {
    bronze: { min: 48, max: 64, sell: 25, label: 'Bronze' },
    silver: { min: 65, max: 74, sell: 50, label: 'Silver' },
    gold:   { min: 75, max: 84, sell: 100, label: 'Gold' },
    hero:   { min: 85, max: 94, sell: 200, label: 'Hero' }
  };
  const RARITY_ORDER = ['bronze', 'silver', 'gold', 'hero'];
  const rarityOf = ovr => ovr >= 85 ? 'hero' : ovr >= 75 ? 'gold' : ovr >= 65 ? 'silver' : 'bronze';
  // Stat names per card type: outfield cards and keeper cards
  const STAT_NAMES = { field: ['PAC', 'SHO', 'PAS', 'DEF'], GK: ['DIV', 'REF', 'POS', 'KIC'] };
  // How far each stat sits from the card's rating, by position
  const STAT_BIAS = { FWD: [3, 7, -2, -16], MID: [0, -1, 7, -4], DEF: [-2, -15, -2, 8], GK: [2, 3, 0, -9] };
  const POS_WEIGHT = { GK: 0.15, DEF: 0.3, MID: 0.25, FWD: 0.3 };
  const FIRST = ['Alex', 'Sam', 'Jordan', 'Riley', 'Casey', 'Max', 'Leo', 'Noah', 'Eli', 'Theo', 'Kai', 'Milo', 'Ezra', 'Jude',
    'Ava', 'Mia', 'Zoe', 'Ivy', 'Nia', 'Ella', 'Ruby', 'Lena', 'Maya', 'Sofia', 'Omar', 'Ravi', 'Tariq', 'Kenji', 'Mateo',
    'Luca', 'Finn', 'Owen', 'Remy', 'Ari', 'Dani', 'Jamie', 'Rowan', 'Sasha', 'Tomas', 'Yusuf'];
  const LAST = ['Hart', 'Brooks', 'Reed', 'Lane', 'Stone', 'Fox', 'Wells', 'Price', 'Hayes', 'Cole', 'Ford', 'West', 'Banks',
    'Shaw', 'Grant', 'Mills', 'Ward', 'Hale', 'Quinn', 'Rhodes', 'Okafor', 'Silva', 'Nakamura', 'Patel', 'Novak', 'Moreno',
    'Kowal', 'Larsen', 'Duarte', 'Mensah', 'Rossi', 'Byrne', 'Kim', 'Haddad', 'Ortiz', 'Achebe', 'Lindqvist', 'Costa',
    'Petrov', 'Adeyemi'];
  const HAIR = ['#2b1d14', '#4a2f1b', '#111111', '#c58c4f', '#e6c27a', '#6b3e26', '#8a4b2a', '#d9d2c5'];
  const SKIN = ['#f2d0b1', '#e0ac7e', '#c68a5a', '#9c6a45', '#6f4a30', '#4b3020'];

  const ri = (a, b) => a + Math.floor(Math.random() * (b - a + 1));
  const pick = a => a[Math.floor(Math.random() * a.length)];
  const clampN = (v, a, b) => Math.max(a, Math.min(b, v));

  function randomPos() {
    let r = Math.random();
    for (const [pos, w] of Object.entries(POS_WEIGHT)) { if ((r -= w) < 0) return pos; }
    return 'FWD';
  }

  function makeCard(ovr, pos) {
    pos = pos || randomPos();
    const st = STAT_BIAS[pos].map(b => clampN(ovr + b + ri(-5, 5), 25, 99));
    return { id: data.nextId++, name: `${pick(FIRST)} ${pick(LAST)}`, pos, ovr, st, hair: pick(HAIR), skin: pick(SKIN) };
  }

  // Each card in a pack: mostly bronze and silver, sometimes gold, rarely a hero
  function rollOvr() {
    const r = Math.random();
    const tier = r < 0.03 ? 'hero' : r < 0.18 ? 'gold' : r < 0.55 ? 'silver' : 'bronze';
    const t = RARITY[tier];
    // Lower ratings in a tier are more common than higher ones
    return t.min + Math.floor(Math.pow(Math.random(), 1.6) * (t.max - t.min + 1));
  }

  // ---------- Save data ----------
  let data = null;

  // Secret: name your club "opensesame" for 1,000,000 pts to spend. It's a separate balance: rename the
  // club and your real points come back untouched; use the name again and it's a fresh 1,000,000.
  const CHEAT_NAME = 'opensesame', CHEAT_PTS = 1000000;
  const cheatOn = () => data.name.trim().toLowerCase() === CHEAT_NAME;
  const pts = () => cheatOn() ? data.cheatPts : data.pts;
  function addPts(n) {
    if (cheatOn()) data.cheatPts = Math.max(0, data.cheatPts + n);
    else data.pts = Math.max(0, data.pts + n);
  }
  function setName(name) {
    const was = cheatOn();
    data.name = name;
    if (cheatOn() && !was) data.cheatPts = CHEAT_PTS;
    if (!cheatOn()) delete data.cheatPts;
  }
  const fmt = n => n.toLocaleString('en-US');

  function fresh() {
    data = { v: 1, name: 'My Club', pts: 0, record: { w: 0, d: 0, l: 0 }, packsOpened: 0, nextId: 1, cards: [], formation: '2-2', squad: [] };
    const starters = [makeCard(58, 'GK'), makeCard(55, 'DEF'), makeCard(56, 'DEF'), makeCard(60, 'FWD'), makeCard(57, 'FWD')];
    data.cards = starters;
    data.squad = starters.map(c => c.id);
  }

  function valid(d) {
    return d && typeof d === 'object' && Array.isArray(d.cards) && Array.isArray(d.squad) && d.squad.length === 5 &&
      d.cards.every(c => c && typeof c.id === 'number' && typeof c.ovr === 'number' && STAT_BIAS[c.pos] && Array.isArray(c.st)) &&
      d.squad.every(id => d.cards.some(c => c.id === id)) && new Set(d.squad).size === 5;
  }

  function load() {
    try {
      const d = JSON.parse(localStorage.getItem(KEY));
      if (valid(d)) {
        data = d;
        if (!FORMATIONS[data.formation]) data.formation = '2-2';
        data.pts = Math.max(0, Math.floor(+data.pts || 0));
        if (typeof data.name !== 'string') data.name = 'My Club';
        if (cheatOn() && typeof data.cheatPts !== 'number') data.cheatPts = CHEAT_PTS;
        data.record = data.record || { w: 0, d: 0, l: 0 };
        data.nextId = Math.max(+data.nextId || 0, ...data.cards.map(c => c.id + 1));
        return;
      }
    } catch (e) { /* no save yet, or it couldn't be read */ }
    fresh();
    save();
  }

  let saveFailed = false;
  function save() {
    try { localStorage.setItem(KEY, JSON.stringify(data)); saveFailed = false; }
    catch (e) { saveFailed = true; }   // private browsing or storage full: the club works but won't be kept
  }

  // Another tab changed the save: use its copy
  addEventListener('storage', e => {
    if (e.key !== KEY) return;
    try { const d = JSON.parse(e.newValue); if (valid(d)) { data = d; if (isOpen()) render(); refreshMenu(); } } catch (err) { /* ignore */ }
  });

  // ---------- Ratings ----------
  const cardById = id => data.cards.find(c => c.id === id);
  const slotsOf = f => FORMATIONS[f].map(([pos, ax, ay]) => ({ pos, ax, ay }));

  // How much a player loses out of position
  function penalty(cardPos, slotPos) {
    if (cardPos === slotPos) return 0;
    if (cardPos === 'GK' || slotPos === 'GK') return 25;
    if ((cardPos === 'DEF' && slotPos === 'FWD') || (cardPos === 'FWD' && slotPos === 'DEF')) return 10;
    return 5;
  }
  const effOvr = (c, slotPos) => Math.max(1, c.ovr - penalty(c.pos, slotPos));

  function teamOvr() {
    const slots = slotsOf(data.formation);
    const sum = data.squad.reduce((s, id, i) => s + effOvr(cardById(id), slots[i].pos), 0);
    return Math.round(sum / 5);
  }

  // A rating of 75 plays like the normal game; each point above or below changes things by half a percent
  const factor = v => 1 + (v - 75) * 0.005;

  // What the match needs for your team: each slot's role, spot and stat multipliers
  function lineup() {
    const slots = slotsOf(data.formation);
    return {
      name: data.name,
      slots: slots.map((s, i) => {
        const c = cardById(data.squad[i]);
        const pen = penalty(c.pos, s.pos), e = effOvr(c, s.pos);
        let m;
        if (pen >= 25) {
          const f = factor(e);
          m = { pac: f, sho: f, pas: f, def: f, gk: f };
        } else if (c.pos === 'GK') {
          const [div, ref, pos, kic] = c.st;
          m = { gk: factor((div + ref + pos) / 3), pac: factor((div + pos) / 2), sho: factor(kic), pas: factor(kic), def: 1 };
        } else {
          const k = 1 - pen * 0.006;
          const [pac, sho, pas, def] = c.st;
          m = { pac: factor(pac) * k, sho: factor(sho) * k, pas: factor(pas) * k, def: factor(def) * k, gk: factor(e) };
        }
        return { role: s.pos.toLowerCase(), ax: s.ax, ay: s.ay, hair: c.hair, name: c.name, m };
      })
    };
  }

  // After a finished match against the computer
  function reward(mine, theirs) {
    const result = mine > theirs ? 'win' : mine < theirs ? 'loss' : 'draw';
    const gain = REWARD[result];
    addPts(gain);
    data.record[result[0]]++;
    save();
    refreshMenu();
    return { gain, total: fmt(pts()), canBuy: pts() >= PACK_PRICE, saved: !saveFailed };
  }

  // ---------- Card drawing ----------
  const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };

  function face(c) {
    // A little top-down head like the players on the pitch
    const f = el('span', 'cface');
    f.style.setProperty('--skin', c.skin || '#e0ac7e');
    f.style.setProperty('--hair', c.hair);
    return f;
  }

  // size: 'big' (pack reveal), 'tile' (club list), 'mini' (on the formation pitch)
  function cardEl(c, size, slotPos) {
    const r = rarityOf(c.ovr);
    const card = el('div', `card ${size} r-${r}`);
    const shown = slotPos ? effOvr(c, slotPos) : c.ovr;
    const top = el('div', 'ctop');
    top.append(el('b', 'covr', String(shown)), el('span', 'cpos', c.pos));
    card.append(top, face(c), el('div', 'cname', size === 'mini' ? c.name.split(' ').slice(-1)[0] : c.name));
    if (size !== 'mini') {
      const stats = el('div', 'cstats');
      (c.pos === 'GK' ? STAT_NAMES.GK : STAT_NAMES.field).forEach((n, i) => {
        const s = el('span'); s.append(el('b', '', String(c.st[i])), document.createTextNode(n)); stats.append(s);
      });
      card.append(stats);
    }
    if (slotPos && penalty(c.pos, slotPos)) {
      card.classList.add('oop');
      card.title = `${c.pos} playing ${slotPos}: ${c.ovr} → ${shown}`;
    }
    card.setAttribute('aria-label', `${c.name}, ${c.pos}, rated ${shown}`);
    return card;
  }

  // ---------- Club screen ----------
  const $ = id => document.getElementById(id);
  let sel = null;          // { slot: i } or { card: id }
  let confirmSell = null;  // id of the card whose Sell button was pressed once

  const isOpen = () => !$('clubPanel').classList.contains('hidden');

  function setHint(text, bad) { const h = $('clubHint'); h.textContent = text; h.classList.toggle('bad', !!bad); }
  // Nothing shows under the buttons until you do something, unless the browser can't save
  const defaultHint = () => saveFailed
    ? "This browser isn't letting the game save, so your club will reset when you close the tab." : '';
  const hasRoom = () => data.cards.length + PACK_SIZE <= MAX_PLAYERS;

  function render() {
    $('clubName').value = data.name;
    $('clubPts').textContent = fmt(pts());
    $('clubRecord').textContent = `W${data.record.w} D${data.record.d} L${data.record.l}`;
    $('clubOvr').textContent = teamOvr();
    $('clubCount').textContent = `${data.cards.length}/${MAX_PLAYERS}`;
    $('clubCount').parentElement.classList.toggle('full', !hasRoom());
    const buy = $('buyPack');
    buy.disabled = pts() < PACK_PRICE || !hasRoom();
    buy.textContent = !hasRoom() ? 'Club full: sell players'
      : pts() < PACK_PRICE ? `Need ${PACK_PRICE - pts()} more pts` : `Open pack · ${PACK_PRICE} pts`;

    // Formation buttons
    // One scrolling row; keep where it was scrolled to when the screen redraws
    const fr = $('formRow'), scrolled = fr.scrollLeft;
    fr.replaceChildren(...FORMATION_NAMES.map(f => {
      const b = el('button', f === data.formation ? 'active' : '', f);
      b.type = 'button';
      b.setAttribute('aria-pressed', f === data.formation);
      b.addEventListener('click', () => { data.formation = f; save(); sel = null; render(); });
      return b;
    }));
    fr.scrollLeft = scrolled;

    // Players on the mini pitch
    const pitch = $('miniPitch');
    const slots = slotsOf(data.formation);
    pitch.replaceChildren(...slots.map((s, i) => {
      const c = cardById(data.squad[i]);
      const b = el('button', 'slot');
      b.type = 'button';
      b.style.left = `${12 + (s.ax / 0.45) * 74}%`;
      b.style.top = `${8 + s.ay * 84}%`;
      b.append(el('span', 'slotpos', s.pos), cardEl(c, 'mini', s.pos));
      if (sel && sel.slot === i) b.classList.add('sel');
      b.addEventListener('click', () => clickSlot(i));
      return b;
    }));

    // Your club: squad players first, then the best cards
    const inSquad = new Set(data.squad);
    const list = $('cardList');
    const cards = [...data.cards].sort((a, b) => inSquad.has(b.id) - inSquad.has(a.id) || b.ovr - a.ovr);
    list.replaceChildren(...cards.map(c => {
      const wrap = el('div', 'tilewrap');
      const b = el('button', 'tilebtn');
      b.type = 'button';
      b.append(cardEl(c, 'tile'));
      if (inSquad.has(c.id)) wrap.classList.add('insquad');
      if (sel && sel.card === c.id) wrap.classList.add('sel');
      b.addEventListener('click', () => clickCard(c.id));
      wrap.append(b);
      if (inSquad.has(c.id)) wrap.append(el('span', 'tag', 'In team'));
      else {
        const price = RARITY[rarityOf(c.ovr)].sell;
        const sell = el('button', 'sell', confirmSell === c.id ? `Sure? +${price}` : `Sell ${price}`);
        sell.type = 'button';
        sell.addEventListener('click', () => {
          if (confirmSell !== c.id) { confirmSell = c.id; render(); return; }
          data.cards = data.cards.filter(x => x.id !== c.id);
          addPts(price); confirmSell = null; save();
          setHint(`Sold ${c.name} for ${price} pts.`);
          render(); refreshMenu();
        });
        wrap.append(sell);
      }
      return wrap;
    }));
  }

  function clickSlot(i) {
    confirmSell = null;
    if (sel && sel.slot !== undefined) {
      if (sel.slot !== i) { const s = data.squad; [s[i], s[sel.slot]] = [s[sel.slot], s[i]]; save(); setHint('Swapped.'); }
      sel = null;
    } else if (sel && sel.card !== undefined) {
      putIn(sel.card, i); sel = null;
    } else {
      sel = { slot: i };
      setHint(`Now click a card below to bring them on, or another player to swap places.`);
    }
    render();
  }

  function clickCard(id) {
    confirmSell = null;
    const at = data.squad.indexOf(id);
    if (sel && sel.slot !== undefined) {
      if (at >= 0) { const s = data.squad; [s[at], s[sel.slot]] = [s[sel.slot], s[at]]; save(); setHint('Swapped.'); }
      else putIn(id, sel.slot);
      sel = null;
    } else if (at >= 0) {
      sel = { slot: at };
      setHint('Now click a card to bring them on, or another player to swap places.');
    } else {
      sel = sel && sel.card === id ? null : { card: id };
      setHint(sel ? 'Now click the player on the pitch to replace.' : defaultHint());
    }
    render();
  }

  function putIn(id, slot) {
    const c = cardById(id), out = cardById(data.squad[slot]);
    data.squad[slot] = id;
    save();
    const pos = slotsOf(data.formation)[slot].pos;
    setHint(`${c.name} in for ${out.name}.` + (penalty(c.pos, pos) ? ` ${c.pos} playing ${pos}: rated ${effOvr(c, pos)} there.` : ''));
  }

  // Equip best: the five cards that give the highest team OVR in the current formation.
  // Only the top five cards of each position can be in the best team, so try every way of placing those.
  function equipBest() {
    const slots = slotsOf(data.formation), before = teamOvr();
    const cand = [];
    for (const pos of Object.keys(STAT_BIAS)) cand.push(...data.cards.filter(c => c.pos === pos).sort((a, b) => b.ovr - a.ovr).slice(0, 5));
    // Current players first, so a tie keeps the team you already have
    cand.sort((a, b) => data.squad.includes(b.id) - data.squad.includes(a.id));
    const top = Math.max(...cand.map(c => c.ovr));
    let best = -1, bestPick = null;
    const pick = [], used = new Set();
    (function place(i, sum) {
      if (sum + (5 - i) * top <= best) return;           // can't beat the best found so far
      if (i === 5) { best = sum; bestPick = [...pick]; return; }
      for (const c of cand) {
        if (used.has(c)) continue;
        used.add(c); pick.push(c);
        place(i + 1, sum + effOvr(c, slots[i].pos));
        pick.pop(); used.delete(c);
      }
    })(0, 0);
    const ids = bestPick.map(c => c.id);
    const same = ids.every((id, i) => id === data.squad[i]);
    data.squad = ids;
    save(); sel = null; confirmSell = null;
    render(); refreshMenu();
    setHint(same ? 'Your best team is already playing.' : `Best team picked: Team OVR ${before} → ${teamOvr()}.`);
  }

  // Reset club: asks once, then starts over with a new squad, 0 pts and no record
  let resetTimer = null;
  function resetClub() {
    const b = $('resetClub');
    if (!b.classList.contains('armed')) {
      b.classList.add('armed');
      b.textContent = 'Sure? Click to delete all';
      clearTimeout(resetTimer);
      resetTimer = setTimeout(() => { b.classList.remove('armed'); b.textContent = 'Reset club'; }, 4000);
      return;
    }
    clearTimeout(resetTimer);
    b.classList.remove('armed'); b.textContent = 'Reset club';
    fresh(); save();
    sel = null; confirmSell = null;
    render(); refreshMenu();
    setHint('Your club was reset. New squad, 0 pts, a clean record.');
  }

  function open() {
    sel = null; confirmSell = null; setHint(defaultHint(), saveFailed); render();
    // Scroll the formation row so the one you're using is in view
    const fr = $('formRow'), act = fr.querySelector('.active');
    if (act) fr.scrollLeft = act.offsetLeft - (fr.clientWidth - act.offsetWidth) / 2;
  }

  function refreshMenu() {
    const b = $('clubBtnSub');
    if (b) b.textContent = `${fmt(pts())} pts · Team OVR ${teamOvr()}`;
  }

  // ---------- Pack opening ----------
  let timers = [], packCards = [], packOnClose = null;
  const later = (ms, fn) => timers.push(setTimeout(fn, ms));
  const packOpen = () => !$('packScene').classList.contains('hidden');

  function buyPack() {
    if (pts() < PACK_PRICE || !hasRoom()) return;
    addPts(-PACK_PRICE);
    packCards = Array.from({ length: PACK_SIZE }, () => makeCard(rollOvr())).sort((a, b) => b.ovr - a.ovr);
    // The cards are yours as soon as you pay, even if the tab closes during the cut-scene
    data.cards.push(...packCards);
    data.packsOpened++;
    save();
    playPack();
  }

  function playPack() {
    const best = packCards[0], r = rarityOf(best.ovr), big = r === 'gold' || r === 'hero';
    const scene = $('packScene');
    timers.forEach(clearTimeout); timers = [];
    scene.className = `r-${r}`;
    $('packClue').replaceChildren();
    $('packReveal').replaceChildren();
    $('packDone').classList.add('hidden');
    $('packBox').classList.remove('gone', 'shake');
    $('packSkip').classList.remove('hidden');
    $('packSkip').focus({ preventScroll: true });

    // 1. The pack shakes
    later(250, () => { $('packBox').classList.add('shake'); });
    // 2. It bursts: light floods in, coloured by the best card's rarity
    later(1300, () => { $('packBox').classList.add('gone'); scene.classList.add('lit'); });
    // 3. Clues, one at a time: position, then rating
    later(2300, () => clue('Position', best.pos));
    later(3500, () => clue('Rating', best.ovr, true));
    // 4. The card itself
    later(4900, () => {
      $('packClue').replaceChildren();
      const c = cardEl(best, 'big');
      c.classList.add('flipin');
      $('packReveal').replaceChildren(c);
      scene.classList.add('revealed');
      if (big) confetti();
    });
    // 5. Everything in the pack
    later(7600, showPackDone);
  }

  function clue(label, value, count) {
    const box = el('div', 'clueitem');
    const v = el('b', '', count ? '0' : String(value));
    box.append(el('span', '', label), v);
    $('packClue').replaceChildren(box);
    if (count) {
      const t0 = performance.now();
      const run = now => {
        const k = Math.min(1, (now - t0) / 900);
        v.textContent = String(Math.round(value * (1 - Math.pow(1 - k, 3))));
        if (k < 1 && packOpen()) requestAnimationFrame(run);
      };
      requestAnimationFrame(run);
    }
  }

  function confetti() {
    const box = $('packReveal');
    const colors = ['#ffd84a', '#ffffff', '#2f7de1', '#e5484d', '#7ee081', '#c9a2ff'];
    for (let i = 0; i < 60; i++) {
      const bit = el('i', 'confetti');
      bit.style.left = `${Math.random() * 100}%`;
      bit.style.background = pick(colors);
      bit.style.animationDelay = `${Math.random() * 0.6}s`;
      bit.style.setProperty('--drift', `${ri(-80, 80)}px`);
      box.append(bit);
    }
  }

  function showPackDone() {
    timers.forEach(clearTimeout); timers = [];
    const scene = $('packScene');
    scene.classList.add('lit', 'done');
    $('packBox').classList.add('gone');
    $('packClue').replaceChildren();
    $('packReveal').replaceChildren();
    $('packSkip').classList.add('hidden');
    $('packCards').replaceChildren(...packCards.map(c => cardEl(c, 'tile')));
    $('packDone').classList.remove('hidden');
    $('packAdd').focus({ preventScroll: true });
  }

  function closePack() {
    timers.forEach(clearTimeout); timers = [];
    $('packScene').className = 'hidden';
    setHint(`${packCards.length} new players joined your club. Put them in your team from the list.`);
    render(); refreshMenu();
    if (packOnClose) packOnClose();
  }

  // ---------- Wiring ----------
  function init(onBack) {
    load();
    $('clubBack').addEventListener('click', onBack);
    $('buyPack').addEventListener('click', buyPack);
    $('packSkip').addEventListener('click', showPackDone);
    $('packAdd').addEventListener('click', closePack);
    $('clubName').addEventListener('input', e => {
      const before = cheatOn();
      setName(e.target.value.replace(/\s+/g, ' ').slice(0, 18) || 'My Club');
      save(); refreshMenu();
      if (before !== cheatOn()) {
        render();
        setHint(cheatOn() ? 'Open sesame! You have 1,000,000 pts to spend.' : 'Back to your real points.');
      }
    });
    $('equipBest').addEventListener('click', equipBest);
    // A mouse wheel scrolls the formation row sideways
    $('formRow').addEventListener('wheel', e => {
      const fr = e.currentTarget;
      if (fr.scrollWidth <= fr.clientWidth || Math.abs(e.deltaX) > Math.abs(e.deltaY)) return;
      fr.scrollLeft += e.deltaY; e.preventDefault();
    }, { passive: false });
    $('resetClub').addEventListener('click', resetClub);
    $('clubName').addEventListener('blur', e => { e.target.value = data.name; });
    refreshMenu();
    packOnClose = () => $('buyPack').focus({ preventScroll: true });
  }

  // Escape: skip the pack cut-scene, close it, or leave the club screen
  function escape(onBack) {
    if (packOpen()) { if ($('packDone').classList.contains('hidden')) showPackDone(); else closePack(); return true; }
    if (isOpen()) { onBack(); return true; }
    return false;
  }

  return { init, open, render, lineup, reward, teamOvr, escape, isOpen, packOpen, PACK_PRICE, name: () => data.name };
})();
