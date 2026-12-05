(() => {
  'use strict';

  // ---------- Setup ----------
  const canvas = document.getElementById('pitch');
  const ctx = canvas.getContext('2d');
  const W = canvas.width, H = canvas.height;
  const TAU = Math.PI * 2;

  // Field geometry (canvas pixels)
  const F = { x: 50, y: 40, w: 1000, h: 620 };
  F.r = F.x + F.w; F.b = F.y + F.h; F.cx = F.x + F.w / 2; F.cy = F.y + F.h / 2;
  const GOAL_W = 170, GOAL_D = 34;
  const GT = F.cy - GOAL_W / 2, GB = F.cy + GOAL_W / 2;
  const BOX_D = 150, BOX_W = 380, SIX_D = 55, SIX_W = 200, SPOT = 110;
  const PR = 15, BR = 8, POST_R = 5;
  const REACH = PR + BR + 9;
  const MATCH_SECONDS = 180;
  const FRICTION = 0.98;

  const DIFF = {
    easy:   { speed: 2.6,  aim: 0.22, react: 0.12, gk: 2.3 },
    normal: { speed: 3.0,  aim: 0.12, react: 0.3,  gk: 2.8 },
    hard:   { speed: 3.35, aim: 0.06, react: 0.6,  gk: 3.2 }
  };
  const TEAMMATE = DIFF.normal;

  const TEAMS = {
    home: { color: '#2f7de1', dark: '#163f7a', gk: '#f2c230', gkDark: '#7a5c00', dir: 1, label: 'Blue' },
    away: { color: '#e5484d', dark: '#7d1d21', gk: '#5fd39c', gkDark: '#1d6b45', dir: -1, label: 'Red' }
  };
  // ax: 0 = own goal line, 1 = opponent goal line. ay: 0 = top, 1 = bottom.
  const FORMATION = [
    { role: 'gk',  ax: 0.03, ay: 0.5 },
    { role: 'def', ax: 0.20, ay: 0.30 },
    { role: 'def', ax: 0.20, ay: 0.70 },
    { role: 'fwd', ax: 0.40, ay: 0.35 },
    { role: 'fwd', ax: 0.40, ay: 0.65 }
  ];
  const HAIR = ['#2b1d14', '#4a2f1b', '#111111', '#c58c4f', '#e6c27a', '#6b3e26'];

  // ---------- Helpers ----------
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const rand = (a, b) => a + Math.random() * (b - a);
  const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
  const angDiff = (a, b) => { let d = (a - b) % TAU; if (d > Math.PI) d -= TAU; if (d < -Math.PI) d += TAU; return d; };
  const unit = (x, y) => { const d = Math.hypot(x, y) || 1; return { x: x / d, y: y / d }; };
  const ownGoalX = team => TEAMS[team].dir === 1 ? F.x : F.r;
  const oppGoalX = team => TEAMS[team].dir === 1 ? F.r : F.x;
  const toX = (team, ax) => TEAMS[team].dir === 1 ? F.x + ax * F.w : F.r - ax * F.w;
  const progress = (team, x) => TEAMS[team].dir === 1 ? (x - F.x) / F.w : (F.r - x) / F.w;
  const r1 = v => Math.round(v * 10) / 10;
  const r2 = v => Math.round(v * 100) / 100;

  // ---------- State ----------
  const players = [];
  const ball = { x: F.cx, y: F.cy, vx: 0, vy: 0, spin: 0, ignore: null, ignoreT: 0 };
  let trail = [];
  let score = { home: 0, away: 0 };
  let timeLeft = MATCH_SECONDS;
  let state = 'kickoff';       // intro | kickoff | play | goal | over
  let stateTimer = 1;
  // demo: AI vs AI behind the menu. single: you vs computer.
  // host: you run the online match for everyone. guest: the host's match drives yours.
  let mode = 'demo';
  let localTeam = 'home';
  let paused = false;
  let difficulty = 'normal';
  let kickoffTeam = 'home';
  let goalTeam = null;
  const chasers = { home: null, away: null };
  const newInput = () => ({ x: 0, y: 0, sprint: false, shoot: false, shootCharge: 0, pass: false, switch: false });
  // Everyone playing, one entry per person: { sid, team, p: the player they control, inp, seq }.
  // sid 0 is the host (or you, in single-player). In 1v1 there are two people; in 2v2 up to four.
  let people = [];
  let mySid = 0;
  const other = team => team === 'home' ? 'away' : 'home';
  const myPerson = () => people.find(h => h.sid === mySid) || null;
  // Nobody controls a player in the demo match behind the menu and lobby
  const controllerOf = p => isDemo() ? null : people.find(h => h.p === p) || null;
  const isDemo = () => mode === 'demo';
  // Kit colours as drawn on this screen: your own team is always blue on your screen.
  const kit = team => TEAMS[localTeam === 'away' ? other(team) : team];
  const isOnline = () => mode === 'host' || mode === 'guest';

  // Stat multipliers: 1 everywhere is the normal game. Your club's cards change them against the computer.
  const NEUTRAL = { pac: 1, sho: 1, pas: 1, def: 1, gk: 1 };
  for (const team of ['home', 'away']) {
    FORMATION.forEach((f, i) => players.push({
      team, role: f.role, ax: f.ax, ay: f.ay, id: team + i,
      x: 0, y: 0, vx: 0, vy: 0, face: 0, cd: 0, stuck: 0, anim: Math.random() * TAU,
      stamina: 1, hair: HAIR[(i * 3 + (team === 'away' ? 2 : 0)) % HAIR.length], m: NEUTRAL
    }));
  }
  for (const p of players) p.hair0 = p.hair;

  // Everyone back to the standard 2-2 with normal stats; with a club lineup, your team uses it instead
  // club: your My Club lineup for the home team. cpu: the computer's formation for the away team.
  function setupTeams(club, cpu) {
    players.forEach(p => {
      const f = FORMATION[players.filter(q => q.team === p.team).indexOf(p)];
      p.role = f.role; p.ax = f.ax; p.ay = f.ay; p.hair = p.hair0; p.m = NEUTRAL;
    });
    if (cpu) players.filter(p => p.team === 'away').forEach((p, i) => {
      const s = cpu.slots[i];
      p.role = s.role; p.ax = s.ax; p.ay = s.ay;
    });
    if (!club) return;
    players.filter(p => p.team === 'home').forEach((p, i) => {
      const s = club.slots[i];
      p.role = s.role; p.ax = s.ax; p.ay = s.ay; p.hair = s.hair; p.m = s.m;
    });
  }

  // ---------- Local input ----------
  const keys = {};
  let charging = false, charge = 0;
  const localEv = { shoot: false, shootCharge: 0, pass: false, switch: false };
  const touchVec = { x: 0, y: 0 };
  const GAME_KEYS = ['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Space'];

  function press(code) {
    if (keys[code]) return;
    keys[code] = true;
    if (!isDemo() && (code === 'Space' || code === 'Enter') && (state === 'intro' || replaying())) { requestSkip(); return; }
    if (code === 'Space') { charging = true; charge = 0; }
    else if (code === 'KeyE' || code === 'KeyX') localEv.pass = true;
    else if (code === 'KeyQ' || code === 'KeyC') localEv.switch = true;
    else if (code === 'Escape' && (Club.escape(closeClub) || Market.escape(closeMarket))) return;
    else if (code === 'KeyP' || code === 'Escape') togglePause();
    else if (code === 'Enter' && isDemo() && !menuPanel.classList.contains('hidden')) startMatch('single');
  }
  function release(code) {
    keys[code] = false;
    if (state === 'intro') { charging = false; charge = 0; }
    if (code === 'Space' && charging) {
      charging = false;
      localEv.shoot = true; localEv.shootCharge = charge;
      charge = 0;
    }
  }
  function clearLocalEv() { localEv.shoot = localEv.pass = localEv.switch = false; }
  function localAxes() {
    let x = (keys.ArrowRight || keys.KeyD ? 1 : 0) - (keys.ArrowLeft || keys.KeyA ? 1 : 0) + touchVec.x;
    let y = (keys.ArrowDown || keys.KeyS ? 1 : 0) - (keys.ArrowUp || keys.KeyW ? 1 : 0) + touchVec.y;
    const m = Math.hypot(x, y);
    if (m > 1) { x /= m; y /= m; }
    return { x, y, sprint: !!(keys.ShiftLeft || keys.ShiftRight) };
  }

  addEventListener('keydown', e => {
    if (e.target && e.target.tagName === 'INPUT') return;   // typing a join code
    if (GAME_KEYS.includes(e.code)) e.preventDefault();
    press(e.code);
  });
  addEventListener('keyup', e => release(e.code));
  addEventListener('blur', () => {
    for (const k in keys) keys[k] = false;
    charging = false;
    if (mode === 'single' && !paused && state !== 'over') togglePause();
  });

  // Touch: joystick + buttons
  const stick = document.getElementById('stick'), knob = document.getElementById('knob');
  let stickId = null;
  function moveStick(e) {
    const r = stick.getBoundingClientRect();
    let dx = e.clientX - (r.left + r.width / 2), dy = e.clientY - (r.top + r.height / 2);
    const max = r.width / 2, d = Math.hypot(dx, dy);
    if (d > max) { dx *= max / d; dy *= max / d; }
    knob.style.transform = `translate(${dx}px, ${dy}px)`;
    touchVec.x = dx / max; touchVec.y = dy / max;
    if (Math.hypot(touchVec.x, touchVec.y) < 0.15) touchVec.x = touchVec.y = 0;
  }
  stick.addEventListener('pointerdown', e => { stickId = e.pointerId; stick.setPointerCapture(e.pointerId); moveStick(e); });
  stick.addEventListener('pointermove', e => { if (e.pointerId === stickId) moveStick(e); });
  const endStick = e => { if (e.pointerId === stickId) { stickId = null; touchVec.x = touchVec.y = 0; knob.style.transform = ''; } };
  stick.addEventListener('pointerup', endStick);
  stick.addEventListener('pointercancel', endStick);
  function bindHold(id, code) {
    const b = document.getElementById(id);
    b.addEventListener('pointerdown', e => { e.preventDefault(); b.setPointerCapture(e.pointerId); press(code); });
    const up = () => release(code);
    b.addEventListener('pointerup', up);
    b.addEventListener('pointercancel', up);
  }
  canvas.addEventListener('pointerdown', () => { if (!isDemo() && (state === 'intro' || replaying())) requestSkip(); });
  bindHold('tShoot', 'Space');
  bindHold('tPass', 'KeyE');
  bindHold('tSwitch', 'KeyQ');
  bindHold('tSprint', 'ShiftLeft');

  // ---------- Match flow ----------
  // Who takes the kick-off: a forward, or with none (e.g. four defenders) a midfielder, then the furthest-up defender
  const RANK = { fwd: 0, mid: 1, def: 2 };
  const takerOf = kickTeam => players.filter(p => p.team === kickTeam && p.role !== 'gk')
    .sort((a, b) => RANK[a.role] - RANK[b.role] || b.ax - a.ax)[0];
  // Where a player stands for a kick-off
  function kickoffSpot(p, kickTeam) {
    if (p === takerOf(kickTeam)) return { x: F.cx - TEAMS[kickTeam].dir * (PR + BR + 2), y: F.cy };
    return { x: toX(p.team, p.role === 'fwd' ? 0.38 : p.ax), y: F.y + p.ay * F.h };
  }
  function resetPositions(kickTeam) {
    ball.x = F.cx; ball.y = F.cy; ball.vx = ball.vy = 0; ball.ignore = null; trail = []; tape = [];
    for (const p of players) {
      const s = kickoffSpot(p, kickTeam);
      p.x = s.x; p.y = s.y;
      p.vx = p.vy = 0; p.cd = 0; p.stuck = 0;
      p.face = TEAMS[p.team].dir === 1 ? 0 : Math.PI;
    }
    const taker = takerOf(kickTeam);
    // Give each person a player: the kick-off taker first, then the other forward, then defenders
    for (const team of ['home', 'away']) {
      const order = players.filter(p => p.team === team && p.role !== 'gk')
        .sort((a, b) => (b === taker) - (a === taker) || (a.role === 'fwd' ? 0 : 1) - (b.role === 'fwd' ? 0 : 1));
      people.filter(h => h.team === team).sort((a, b) => a.sid - b.sid).forEach((h, i) => { h.p = order[i] || null; });
    }
    for (const h of people) { const q = h.seq || 0; h.inp = newInput(); h.seq = q; }
    charging = false; charge = 0;
  }

  function startMatch(newMode) {
    mode = newMode; paused = false;
    if (newMode === 'single') { people = [{ sid: 0, team: 'home', p: null, inp: newInput(), seq: 0 }]; mySid = 0; }
    // Your club (formation, players, stats) only plays against the computer
    // Against the computer: your club, and a random formation for the computer every game
    setupTeams(newMode === 'single' ? Club.lineup() : null, newMode === 'single' ? Club.randomFormation() : null);
    lastReward = null;
    localTeam = myPerson() ? myPerson().team : 'home';
    score = { home: 0, away: 0 };
    timeLeft = MATCH_SECONDS;
    kickoffTeam = Math.random() < 0.5 ? 'home' : 'away';   // the coin toss in the intro
    for (const p of players) p.stamina = 1;
    resetPositions(kickoffTeam);
    startIntro();
    showPanel(null);
    setTeamNames();
    updateHUD(true);
  }

  // ---------- Intro: walk-out, line-up, coin toss, take positions ----------
  // Times (seconds since the intro began) for each part of the cut-scene.
  const INTRO = { lineup: 3.6, toss: 6.6, flip: 7.4, result: 8.2, run: 8.6, end: 11.2 };
  const LINE_Y = F.b - 80;          // where the teams line up, facing the main stand
  const TUNNEL_Y = H + 24;          // the tunnel is under the bottom touchline
  // stateTimer counts down from INTRO.end during the intro, so the time since it began is end - stateTimer
  const introT = () => INTRO.end - stateTimer;

  // Walk-out order inside each team: a forward leads as captain, the keeper is second
  function introOrder(team) {
    const t = players.filter(p => p.team === team);
    return [t[3], t[0], t[1], t[2], t[4]];
  }
  function introSlot(p) {
    const i = introOrder(p.team).indexOf(p), side = p.team === 'home' ? -1 : 1;
    return {
      tunnel: { x: F.cx + side * 18, y: TUNNEL_Y + i * 36 },
      line: { x: F.cx + side * (46 + i * 44), y: LINE_Y }
    };
  }
  // The referee walks out first with the ball, goes to the centre spot for the toss, then jogs off to the touchline
  function refPos(t) {
    const ease = v => { v = clamp(v, 0, 1); return v * v * (3 - 2 * v); };
    const out = ease(t / 3), mid = ease((t - INTRO.toss) / (INTRO.flip - INTRO.toss));
    const off = ease((t - INTRO.run) / (INTRO.end - INTRO.run - 0.4));
    const y0 = TUNNEL_Y - 30, y1 = LINE_Y - 34, y2 = F.cy + 40;
    return {
      x: F.cx + 170 * off,
      y: y0 + (y1 - y0) * out + (y2 - y1) * mid + (F.b - 24 - y2) * off,
      walking: (t > 0 && t < 3) || (t > INTRO.toss && t < INTRO.flip) || (t > INTRO.run && t < INTRO.end - 0.4)
    };
  }

  function startIntro() {
    state = 'intro'; stateTimer = INTRO.end;
    for (const p of players) {
      const s = introSlot(p).tunnel;
      p.x = s.x; p.y = s.y; p.vx = p.vy = 0; p.face = -Math.PI / 2;
    }
    const r = refPos(0);
    ball.x = r.x + 10; ball.y = r.y; ball.vx = ball.vy = 0; trail = [];
  }

  function introStep(dt) {
    stateTimer -= dt;
    const t = introT();
    if (stateTimer <= 0) return endIntro();

    for (const p of players) {
      if (t < INTRO.run) {
        const s = introSlot(p).line;
        moveToward(p, s.x, s.y, 1.9);
        if (t > INTRO.lineup - 0.4 && Math.hypot(p.vx, p.vy) < 0.4) p.face = Math.PI / 2;   // face the main stand
      } else {
        const s = kickoffSpot(p, kickoffTeam);
        moveToward(p, s.x, s.y, 3.2);
      }
      p.x += p.vx; p.y += p.vy;
      p.anim += Math.hypot(p.vx, p.vy) * 0.22;
    }
    // The ball stays with the referee until it goes on the centre spot
    const r = refPos(t);
    if (t < INTRO.flip) { ball.x = r.x + 10; ball.y = r.y - 4; }
    else { ball.x += (F.cx - ball.x) * 0.15; ball.y += (F.cy - ball.y) * 0.15; }
    updateHUD();
  }

  function endIntro() {
    resetPositions(kickoffTeam);
    state = 'kickoff'; stateTimer = 1.2;
    updateHUD(true);
  }

  // Space, Enter or a tap skips the intro. A friend's skip goes to the host, who runs the match.
  // Skip the intro, or a goal replay once it's playing
  function requestSkip() {
    const inReplay = state === 'goal' && !isDemo() && stateTimer <= REPLAY_TIME;
    if (state !== 'intro' && !inReplay) return;
    if (mode === 'guest') send({ t: 'skip' });
    else if (state === 'intro') endIntro();
    else stateTimer = 0;   // the next step goes on to the kick-off
  }

  function enterMenu() {
    mode = 'demo'; paused = false;
    people = []; mySid = 0; localTeam = 'home';
    setupTeams(null);
    score = { home: 0, away: 0 };
    resetPositions('home');
    state = 'kickoff'; stateTimer = 1;
    showPanel('menu');
    setTeamNames();
    updateHUD(true);
  }

  let lastReward = null;
  function endMatch() {
    state = 'over';
    charging = false;
    if (mode === 'single') lastReward = Club.reward(score.home, score.away);
    showResult();
  }

  function showResult() {
    const mine = score[localTeam], theirs = score[localTeam === 'home' ? 'away' : 'home'];
    document.getElementById('resultTitle').textContent = mine > theirs ? 'You win!' : mine < theirs ? 'You lose' : 'Draw';
    document.getElementById('resultScore').textContent = `${score.home} : ${score.away}`;
    const again = document.getElementById('againBtn');
    again.textContent = 'Play again';
    again.disabled = false;
    const rw = document.getElementById('rewardLine');
    rw.classList.toggle('hidden', !(mode === 'single' && lastReward));
    if (mode === 'single' && lastReward) {
      rw.textContent = `+${lastReward.gain} pts · ${lastReward.total} pts in total` +
        (lastReward.canBuy ? ' · You can open a pack in My Club!' : '') +
        (lastReward.saved ? '' : " (this browser isn't saving them)");
    }
    showPanel('over');
  }

  // ---------- Goal replays ----------
  // The last few seconds of play are kept on a "tape". After the GOAL! celebration they play again in
  // slow motion. Each player films their own screen, and the host's goal timer keeps everyone in step.
  const CELEBRATE = 2.4;                          // seconds of GOAL! before the replay
  const REPLAY_SPAN = 3.2;                        // seconds of play shown again
  const REPLAY_SPEED = 0.5;                       // slow motion
  const REPLAY_TIME = REPLAY_SPAN / REPLAY_SPEED; // seconds the replay is on screen
  const AFTER_GOAL = 0.5;                         // keep filming a moment after the ball goes in
  const TAPE_LEN = Math.round(REPLAY_SPAN * 60);
  let tape = [];        // recent frames: { p: [[x, y, face, anim], ...], b: [x, y, spin] }
  let replay = null;    // the frames being replayed for this goal
  const goalLength = () => isDemo() ? CELEBRATE : CELEBRATE + REPLAY_TIME;
  const replaying = () => state === 'goal' && !isDemo() && !!replay && stateTimer <= REPLAY_TIME;

  // Called after every game step
  function film() {
    if (state !== 'goal') replay = null;
    if (isDemo() || paused) return;
    if (state === 'goal' && !replay && stateTimer <= REPLAY_TIME) replay = tape.length > 20 ? tape : null;
    const filming = state === 'play' || (state === 'goal' && goalLength() - stateTimer < AFTER_GOAL);
    if (!filming) return;
    const g = mode === 'guest';   // a guest sees everything eased: film what's on screen
    tape.push({
      p: players.map(q => [q.x + (g ? q.ox || 0 : 0), q.y + (g ? q.oy || 0 : 0), q.face, q.anim]),
      b: [ball.x + (g ? ball.ox || 0 : 0), ball.y + (g ? ball.oy || 0 : 0), ball.spin]
    });
    if (tape.length > TAPE_LEN) tape.shift();
  }

  // Put the replay's frame into the world for drawing; returns what to put back afterwards
  function swapInReplay() {
    const saved = { p: players.map(q => [q.x, q.y, q.face, q.anim]), b: [ball.x, ball.y, ball.spin], trail };
    // Which moment of the tape: the clip ends at the tape's end, and a short tape starts on a pause
    const at = (1 - stateTimer / REPLAY_TIME) * TAPE_LEN - (TAPE_LEN - replay.length);
    const i = clamp(Math.floor(at), 0, replay.length - 1), j = Math.min(i + 1, replay.length - 1);
    const k = clamp(at - i, 0, 1), A = replay[i], B = replay[j];
    const mix = (a, b) => a + (b - a) * k;
    players.forEach((q, n) => {
      const a = A.p[n], b = B.p[n];
      if (!a || !b) return;
      q.x = mix(a[0], b[0]); q.y = mix(a[1], b[1]); q.face = a[2]; q.anim = mix(a[3], b[3]);
    });
    ball.x = mix(A.b[0], B.b[0]); ball.y = mix(A.b[1], B.b[1]); ball.spin = mix(A.b[2], B.b[2]);
    // The ball's streak behind it when it's moving fast
    trail = [];
    for (let n = Math.max(1, i - 9); n <= i; n++) {
      const f = replay[n], e = replay[n - 1];
      if (Math.hypot(f.b[0] - e.b[0], f.b[1] - e.b[1]) > 7) trail.push({ x: f.b[0], y: f.b[1] });
    }
    return saved;
  }

  function putBack(saved) {
    players.forEach((q, n) => { [q.x, q.y, q.face, q.anim] = saved.p[n]; });
    [ball.x, ball.y, ball.spin] = saved.b;
    trail = saved.trail;
  }

  function drawReplayOverlay(now) {
    const t = REPLAY_TIME - stateTimer;
    ctx.save();
    // TV-style bars, a REPLAY badge with a blinking red dot, and how to skip
    ctx.fillStyle = 'rgba(0,0,0,0.6)';
    ctx.fillRect(0, 0, W, 34); ctx.fillRect(0, H - 34, W, 34);
    ctx.textBaseline = 'middle';
    if (Math.floor(now / 500) % 2 === 0) { ctx.fillStyle = '#e5484d'; ctx.beginPath(); ctx.arc(24, 17, 7, 0, TAU); ctx.fill(); }
    ctx.fillStyle = '#fff'; ctx.textAlign = 'left';
    ctx.font = '700 30px Teko, Impact, sans-serif';
    ctx.fillText('REPLAY', 40, 19);
    const x = 40 + ctx.measureText('REPLAY').width + 18;
    ctx.font = '600 24px Teko, Impact, sans-serif';
    ctx.fillStyle = 'rgba(255,255,255,0.85)';
    ctx.fillText(`${teamName('home')} ${score.home}-${score.away} ${teamName('away')}`.toUpperCase(), x, 19);
    ctx.font = '600 15px Barlow, system-ui, sans-serif';
    ctx.textAlign = 'right'; ctx.fillStyle = 'rgba(255,255,255,0.75)';
    ctx.fillText('Space or tap to skip', W - 16, H - 17);
    // A quick white flash as the replay starts
    if (t < 0.25) { ctx.fillStyle = `rgba(255,255,255,${(1 - t / 0.25) * 0.7})`; ctx.fillRect(0, 0, W, H); }
    ctx.restore();
  }

  function onGoal(team) {
    state = 'goal'; stateTimer = goalLength(); goalTeam = team;
    kickoffTeam = team === 'home' ? 'away' : 'home';
    if (!isDemo()) { score[team]++; updateHUD(true); }
    charging = false;
  }

  function togglePause() {
    if (mode !== 'single' || state === 'over') return;   // online matches can't pause
    paused = !paused;
    for (const k in keys) keys[k] = false;
    charging = false;
    showPanel(paused ? 'pause' : null);
  }

  // ---------- Kicking ----------
  const inRange = p => dist(p, ball) <= REACH;

  function kick(p, ang, power) {
    const c = Math.cos(ang), s = Math.sin(ang);
    ball.x = p.x + c * (PR + BR + 1);
    ball.y = p.y + s * (PR + BR + 1);
    ball.vx = c * power + p.vx * 0.2;
    ball.vy = s * power + p.vy * 0.2;
    ball.ignore = p; ball.ignoreT = 8;
    p.face = ang;
    p.cd = 18;
  }

  function passTo(p, t) {
    const tx = t.x + t.vx * 18, ty = t.y + t.vy * 18;
    const d = Math.hypot(tx - p.x, ty - p.y);
    const wobble = Math.max(0, 1.05 - p.m.pas) * 0.3 * rand(-1, 1);   // weaker passers are less accurate
    kick(p, Math.atan2(ty - p.y, tx - p.x) + wobble, Math.min(16, 2.2 + d / 48));
  }

  // Your pass: teammate most in line with where you face (goalkeeper included)
  function aimedTeammate(p) {
    let best = null, bs = Infinity;
    for (const t of players) {
      if (t.team !== p.team || t === p) continue;
      const diff = Math.abs(angDiff(Math.atan2(t.y - p.y, t.x - p.x), p.face));
      if (diff > 1.3) continue;
      const s = diff * 250 + dist(p, t) * 0.4;
      if (s < bs) { bs = s; best = t; }
    }
    if (!best) {
      for (const t of players) {
        if (t.team !== p.team || t === p) continue;
        const d = dist(p, t);
        if (d < bs) { bs = d; best = t; }
      }
    }
    return best;
  }

  // AI pass: most advanced open teammate
  function openTeammate(p) {
    let best = null, bp = -1;
    for (const t of players) {
      if (t.team !== p.team || t === p || t.role === 'gk') continue;
      const d = dist(p, t);
      if (d < 90 || d > 460) continue;
      if (!players.every(o => o.team === t.team || dist(o, t) > 70)) continue;
      const pr = progress(t.team, t.x);
      if (pr > bp) { bp = pr; best = t; }
    }
    return best;
  }

  // Q: take over the teammate nearest the ball (goalkeeper included), skipping any a teammate controls
  function switchCtrl(h) {
    let best = null, bd = Infinity;
    for (const p of players) {
      if (p.team !== h.team || controllerOf(p)) continue;
      const d = dist(p, ball);
      if (d < bd) { bd = d; best = p; }
    }
    if (best) h.p = best;
  }

  // ---------- Movement ----------
  function movePlayer(p, tvx, tvy, accel = 0.18) {
    p.vx += (tvx - p.vx) * accel;
    p.vy += (tvy - p.vy) * accel;
    if (Math.hypot(tvx, tvy) > 0.3) p.face = Math.atan2(tvy, tvx);
  }
  function moveToward(p, tx, ty, speed) {
    const dx = tx - p.x, dy = ty - p.y, d = Math.hypot(dx, dy);
    if (d < 2) return movePlayer(p, 0, 0);
    const s = speed * Math.min(1, d / 30);
    movePlayer(p, dx / d * s, dy / d * s);
  }

  // Moves a person-controlled player from their input (your keys, or a friend's over the network)
  function controlPlayer(p, h) {
    const inp = h.inp;
    const mag = Math.hypot(inp.x, inp.y);
    const sprinting = inp.sprint && mag > 0.1 && p.stamina > 0.02;
    let speed = 3.4 * p.m.pac;
    if (sprinting) { speed = 4.6 * p.m.pac; p.stamina = Math.max(0, p.stamina - 0.007 / p.m.def); }
    else p.stamina = Math.min(1, p.stamina + 0.0035);
    movePlayer(p, inp.x * speed, inp.y * speed, 0.2);

    // Each press is used up here, so a newly controlled player can't act on it again this frame
    if (inp.shoot) {
      inp.shoot = false;
      if (inRange(p) && p.cd <= 0) kick(p, p.face, (7 + clamp(inp.shootCharge, 0, 1) * 12) * p.m.sho);
    }
    if (inp.pass) {
      inp.pass = false;
      const t = inRange(p) && p.cd <= 0 ? aimedTeammate(p) : null;
      if (t) { passTo(p, t); if (!controllerOf(t)) h.p = t; }   // a teammate's player stays theirs
    }
    if (inp.switch) { inp.switch = false; switchCtrl(h); }
  }

  // ---------- AI ----------
  function computeChasers() {
    const px = ball.x + ball.vx * 8, py = ball.y + ball.vy * 8;
    for (const team of ['home', 'away']) {
      let best = null, bd = Infinity;
      for (const p of players) {
        // A person-controlled keeper counts: if they're nearest, no AI teammate runs in to take the ball
        if (p.team !== team || (p.role === 'gk' && !controllerOf(p))) continue;
        const d = Math.hypot(p.x - px, p.y - py);
        if (d < bd) { bd = d; best = p; }
      }
      chasers[team] = best;
    }
  }

  function aiField(p, cfg) {
    if (chasers[p.team] === p) return aiChase(p, cfg);
    // Hold shape, sliding with the ball
    const bp = progress(p.team, ball.x);
    let ax = p.ax + (bp - 0.45) * 0.55;
    ax = p.role === 'def' ? clamp(ax, 0.08, 0.6) : p.role === 'mid' ? clamp(ax, 0.18, 0.75) : clamp(ax, 0.28, 0.88);
    let ty = F.y + p.ay * F.h;
    ty += (ball.y - ty) * 0.3;
    moveToward(p, toX(p.team, ax), ty, cfg.speed * 0.85);
  }

  function aiChase(p, cfg) {
    const goalX = oppGoalX(p.team);
    const d = dist(p, ball);
    const ug = unit(goalX - ball.x, F.cy - ball.y);
    const behind = (ball.x - p.x) * ug.x + (ball.y - p.y) * ug.y > 0;

    if (d <= REACH) p.stuck = behind ? 0 : p.stuck + 1; else p.stuck = 0;

    if (d <= REACH && p.cd <= 0 && Math.random() < cfg.react) {
      const toGoal = Math.hypot(goalX - ball.x, F.cy - ball.y);
      if (toGoal < 340 && (behind || p.stuck > 40)) {
        const ty = F.cy + rand(-1, 1) * (GOAL_W / 2 - 22);
        kick(p, Math.atan2(ty - p.y, goalX - p.x) + rand(-1, 1) * cfg.aim, rand(14, 17) * p.m.sho);
        return;
      }
      const dir = TEAMS[p.team].dir;
      const pressured = players.some(o => o.team !== p.team && dist(o, p) < 60 && (o.x - p.x) * dir > 0);
      if (pressured || Math.random() < 0.12) {
        const t = openTeammate(p);
        if (t && progress(t.team, t.x) >= progress(p.team, p.x) - 0.1) { passTo(p, t); return; }
      }
      if (behind || p.stuck > 40) {
        // Dribble tap toward goal, steering round a blocker
        let ang = Math.atan2(F.cy - ball.y, goalX - ball.x);
        for (const o of players) {
          if (o.team === p.team) continue;
          const ox = o.x - ball.x, oy = o.y - ball.y;
          const fwd = ox * Math.cos(ang) + oy * Math.sin(ang);
          const lat = -ox * Math.sin(ang) + oy * Math.cos(ang);
          if (fwd > 0 && fwd < 90 && Math.abs(lat) < 32) { ang += lat > 0 ? -0.65 : 0.65; break; }
        }
        kick(p, ang, cfg.speed + 1.3);
        p.cd = 14; p.stuck = 0;
        return;
      }
    }

    // Get behind the ball, relative to the goal
    const bx = ball.x + ball.vx * 6, by = ball.y + ball.vy * 6;
    const u = unit(goalX - bx, F.cy - by);
    let tx = bx - u.x * (PR + BR - 2), ty = by - u.y * (PR + BR - 2);
    const ahead = (p.x - bx) * u.x + (p.y - by) * u.y;
    if (ahead > -6 && Math.hypot(p.x - bx, p.y - by) < 70) {
      const px = -u.y, py = u.x;
      const side = ((p.x - bx) * px + (p.y - by) * py) >= 0 ? 1 : -1;
      tx += px * side * 30 - u.x * 12;
      ty += py * side * 30 - u.y * 12;
    }
    const tdx = tx - p.x, tdy = ty - p.y, td = Math.hypot(tdx, tdy) || 1;
    movePlayer(p, tdx / td * cfg.speed, tdy / td * cfg.speed);
  }

  function aiGK(p, cfg) {
    const dir = TEAMS[p.team].dir, gx = ownGoalX(p.team);
    const lineX = gx + dir * 22;
    const d = dist(p, ball);
    const inBox = Math.abs(ball.x - gx) < BOX_D && Math.abs(ball.y - F.cy) < BOX_W / 2;
    const speed = Math.hypot(ball.vx, ball.vy);

    if (d <= REACH && p.cd <= 0 && Math.random() < 0.5) {
      const ang = (dir === 1 ? 0 : Math.PI) + (ball.y < F.cy ? -1 : 1) * dir * rand(0.2, 0.7);
      kick(p, ang, rand(13, 15.5) * p.m.sho);
      return;
    }
    if (inBox && (d < 130 || speed < 1.5)) {
      moveToward(p, ball.x, ball.y, cfg.gk * 1.15);
    } else {
      let ty = ball.y;
      if (ball.vx * dir < -0.5) {
        const t = (lineX - ball.x) / ball.vx;
        if (t > 0 && t < 80) ty = ball.y + ball.vy * t;
      }
      ty = clamp(ty, GT + 12, GB - 12);
      moveToward(p, lineX, F.cy + (ty - F.cy) * 0.9, cfg.gk * 1.2);
    }
  }

  // ---------- Physics ----------
  function collidePlayers() {
    for (let i = 0; i < players.length; i++) {
      for (let j = i + 1; j < players.length; j++) {
        const a = players[i], b = players[j];
        const dx = b.x - a.x, dy = b.y - a.y, d = Math.hypot(dx, dy), m = PR * 2;
        if (d >= m || d === 0) continue;
        const o = m - d, nx = dx / d, ny = dy / d;
        const wa = a.m.def / (a.m.def + b.m.def);      // the stronger player (DEF) gets pushed less
        a.x -= nx * o * (1 - wa); a.y -= ny * o * (1 - wa); b.x += nx * o * wa; b.y += ny * o * wa;
      }
    }
  }

  function clampPlayer(p) {
    p.x = clamp(p.x, F.x + PR * 0.5, F.r - PR * 0.5);
    p.y = clamp(p.y, F.y + PR * 0.5, F.b - PR * 0.5);
    if (p.role === 'gk') {
      p.x = TEAMS[p.team].dir === 1 ? clamp(p.x, F.x + 8, F.x + BOX_D) : clamp(p.x, F.r - BOX_D, F.r - 8);
      p.y = clamp(p.y, F.cy - BOX_W / 2, F.cy + BOX_W / 2);
    }
  }
  function clampPlayers() { for (const p of players) clampPlayer(p); }

  function collideBall(p) {
    if (ball.ignore === p && ball.ignoreT > 0) return;
    const dx = ball.x - p.x, dy = ball.y - p.y, d = Math.hypot(dx, dy), m = PR + BR;
    if (d >= m || d === 0) return;
    const nx = dx / d, ny = dy / d;
    ball.x = p.x + nx * m; ball.y = p.y + ny * m;
    const vrel = (ball.vx - p.vx) * nx + (ball.vy - p.vy) * ny;
    if (vrel < 0) {
      const e = vrel < -6 ? 0.35 : 0.05;   // fast balls bounce off, slow ones are dribbled
      ball.vx -= (1 + e) * vrel * nx;
      ball.vy -= (1 + e) * vrel * ny;
    }
  }

  // Dribble assist: the ball sticks lightly to the feet of a person-controlled player
  function dribbleAssist(p) {
    if (!p || state !== 'play' || p.cd > 0) return;
    if (ball.ignore === p && ball.ignoreT > 0) return;
    const dx = ball.x - p.x, dy = ball.y - p.y, d = Math.hypot(dx, dy);
    if (d > PR + BR + 12) return;
    if (Math.hypot(ball.vx - p.vx, ball.vy - p.vy) > 11) return; // very hard balls still bounce off
    const cur = Math.atan2(dy, dx);
    const a = cur + clamp(angDiff(p.face, cur), -0.22, 0.22);  // swing the ball round to where you face
    const r = d + (PR + BR + 2 - d) * 0.35;                       // pull it in close to your feet
    ball.x = p.x + Math.cos(a) * r;
    ball.y = p.y + Math.sin(a) * r;
    ball.vx += (p.vx - ball.vx) * 0.6;                            // and carry it at your speed
    ball.vy += (p.vy - ball.vy) * 0.6;
  }

  function sideWall(lx, s) {
    const past = (lx - ball.x) * s;        // > 0: ball centre behind the goal line
    if (past + BR <= 0) return;
    const inMouth = ball.y > GT && ball.y < GB;
    if (inMouth) {
      if (past > 0) {                       // inside the net
        const back = lx - s * GOAL_D;
        if ((back - ball.x) * s + BR > 0) { ball.x = back + s * BR; ball.vx = s * Math.abs(ball.vx) * 0.25; }
        if (ball.y - BR < GT) { ball.y = GT + BR; ball.vy = Math.abs(ball.vy) * 0.3; }
        if (ball.y + BR > GB) { ball.y = GB - BR; ball.vy = -Math.abs(ball.vy) * 0.3; }
      }
    } else {
      ball.x = lx + s * BR;
      ball.vx = s * Math.abs(ball.vx) * 0.7;
    }
  }

  function walls() {
    if (ball.y - BR < F.y) { ball.y = F.y + BR; ball.vy = Math.abs(ball.vy) * 0.7; }
    if (ball.y + BR > F.b) { ball.y = F.b - BR; ball.vy = -Math.abs(ball.vy) * 0.7; }
    sideWall(F.x, 1);
    sideWall(F.r, -1);
    for (const px of [F.x, F.r]) {
      for (const py of [GT, GB]) {
        const dx = ball.x - px, dy = ball.y - py, d = Math.hypot(dx, dy), m = POST_R + BR;
        if (d >= m || d === 0) continue;
        const nx = dx / d, ny = dy / d;
        ball.x = px + nx * m; ball.y = py + ny * m;
        const vn = ball.vx * nx + ball.vy * ny;
        if (vn < 0) {
          ball.vx -= 1.75 * vn * nx; ball.vy -= 1.75 * vn * ny;
        }
      }
    }
  }

  function updateTrail() {
    const sp = Math.hypot(ball.vx, ball.vy);
    if (sp > 7) { trail.push({ x: ball.x, y: ball.y }); if (trail.length > 10) trail.shift(); }
    else if (trail.length) trail.shift();
  }

  function updateBall() {
    ball.x += ball.vx; ball.y += ball.vy;
    ball.vx *= FRICTION; ball.vy *= FRICTION;
    const sp = Math.hypot(ball.vx, ball.vy);
    if (sp < 0.03) ball.vx = ball.vy = 0;
    ball.spin += sp / BR;
    if (ball.ignoreT > 0) ball.ignoreT--;
    walls();
    updateTrail();
  }

  // ---------- Main step (fixed 60 Hz) ----------
  function clearInputEvents() {
    clearLocalEv();
    for (const h of people) { if (h.inp) h.inp.shoot = h.inp.pass = h.inp.switch = false; }
  }

  function step() {
    if (mode === 'guest') return guestStep();
    if (paused || state === 'over') return;
    const dt = 1 / 60;
    if (charging) charge = Math.min(1, charge + 1 / 45);

    if (state === 'intro') {
      introStep(dt);
      clearInputEvents(); clearLocalEv();
      return;
    }
    if (state === 'kickoff') {
      stateTimer -= dt;
      if (stateTimer <= 0) state = 'play';
      clearInputEvents(); clearLocalEv();
      return;
    }

    if (state === 'play' && !isDemo()) {
      timeLeft -= dt;
      if (timeLeft <= 0) { timeLeft = 0; updateHUD(); endMatch(); return; }
    }
    if (state === 'goal') {
      clearInputEvents();
      stateTimer -= dt;
      if (stateTimer <= 0) {
        if (!isDemo() && timeLeft <= 0) { endMatch(); return; }
        resetPositions(kickoffTeam);
        state = 'kickoff'; stateTimer = 1;
        return;
      }
    }

    // Your own keys feed your team's input; a friend's arrive over the network
    const mine = myPerson();
    if (!isDemo() && mine) {
      const li = mine.inp, a = localAxes();
      li.x = a.x; li.y = a.y; li.sprint = a.sprint;
      if (localEv.shoot) { li.shoot = true; li.shootCharge = localEv.shootCharge; }
      if (localEv.pass) li.pass = true;
      if (localEv.switch) li.switch = true;
    }
    clearLocalEv();

    computeChasers();
    for (const p of players) {
      if (p.cd > 0) p.cd--;
      const h = controllerOf(p);
      if (!h) p.stamina = Math.min(1, p.stamina + 0.0035);
      if (state === 'goal') { movePlayer(p, 0, 0, 0.08); continue; }
      let cfg = p.team === 'away' && mode === 'single' ? DIFF[difficulty] : TEAMMATE;
      if (p.m !== NEUTRAL) cfg = { speed: cfg.speed * p.m.pac, aim: cfg.aim * clamp(2 - p.m.sho, 0.5, 1.6),
        react: clamp(cfg.react * p.m.pas, 0.05, 1), gk: cfg.gk * p.m.gk };
      if (h) controlPlayer(p, h);
      else if (p.role === 'gk') aiGK(p, cfg);
      else aiField(p, cfg);
    }

    for (const p of players) {
      p.x += p.vx; p.y += p.vy;
      p.anim += Math.hypot(p.vx, p.vy) * 0.22;
    }
    collidePlayers();
    clampPlayers();
    updateBall();
    for (const p of players) collideBall(p);
    if (!isDemo()) for (const h of people) dribbleAssist(h.p);
    walls();

    if (state === 'play') {
      const inMouth = ball.y > GT && ball.y < GB;
      if (inMouth && ball.x < F.x - BR) onGoal('away');
      else if (inMouth && ball.x > F.r + BR) onGoal('home');
    }
    updateHUD();
  }

  // ---------- Online play (PeerJS) ----------
  // The host runs the match and sends snapshots to everyone; each guest sends its controls and draws
  // what it receives. 1v1: one friend joins and the match starts. 2v2: friends gather in a lobby first.
  const ID_PREFIX = 'tdsoccer-7q2v-';
  const CODE_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const PEER_OPTS = window.PEER_OPTIONS || {};
  const TIMEOUT_MS = 10000;
  let peer = null, joinTimer = null;
  let room = null;                 // { role: 'host' | 'guest', size: 2 | 4, code }
  let guests = [];                 // host: [{ conn, sid, lastHeard }]
  let nextSid = 1;
  let hostConn = null, hostHeard = 0;   // guest: connection to the host
  let sendTick = 0;
  let inSeq = 0, history = [];     // guest: inputs the host hasn't confirmed yet
  let toast = null;                // { text, until } message shown on the pitch

  const $net = document.getElementById('netStatus');
  const $hostBox = document.getElementById('hostBox');
  const $joinRow = document.querySelector('.join');   // hidden while you host: hosts don't type a code
  const $hostCode = document.getElementById('hostCode');
  const $codeInput = document.getElementById('codeInput');

  const netMsg = (text, bad) => { $net.textContent = text; $net.classList.toggle('bad', !!bad); };
  const makeCode = () => Array.from({ length: 5 }, () => CODE_CHARS[Math.floor(Math.random() * CODE_CHARS.length)]).join('');
  const showToast = text => { toast = { text, until: performance.now() + 3500 }; };
  const nameOf = sid => sid === mySid ? 'You' : sid === 0 ? 'Host' : `Player ${sid + 1}`;
  const teamCount = team => people.filter(h => h.team === team).length;

  function peerError(err) {
    const t = err && err.type;
    if (t === 'peer-unavailable') return 'No game found with that code. Check it and try again.';
    if (t === 'network' || t === 'server-error' || t === 'socket-error' || t === 'socket-closed')
      return "Couldn't reach the PeerJS server. Online play needs an internet connection.";
    if (t === 'browser-incompatible') return "This browser doesn't support online play.";
    return 'Connection problem' + (t ? ` (${t})` : '') + '. Try again.';
  }

  function peerReady() {
    if (window.Peer) return true;
    netMsg("PeerJS didn't load, so online play is unavailable. Check your internet connection.", true);
    return false;
  }

  function sendTo(c, m) {
    if (!c || !c.open) return;
    try { c.send(m); } catch (e) { /* channel closing */ }
  }
  const broadcast = m => { for (const g of guests) sendTo(g.conn, m); };
  const send = m => sendTo(hostConn, m);    // guest -> host

  function leaveOnline() {
    clearTimeout(joinTimer);
    const conns = [...guests.map(g => g.conn), hostConn].filter(Boolean);
    const p = peer;
    guests = []; hostConn = null; peer = null; room = null;   // cleared first, so close events are ignored
    setHostBusy(null);
    for (const c of conns) { sendTo(c, { t: 'bye' }); try { c.close(); } catch (e) { /* closed */ } }
    try { if (p) p.destroy(); } catch (e) { /* already gone */ }
    $hostBox.classList.add('hidden');
    $joinRow.classList.remove('hidden');
  }

  // ----- Hosting -----
  // Host buttons say "Creating…" while connecting, so a click always shows something happening
  const hostBtns = [document.getElementById('hostBtn'), document.getElementById('host2Btn')];
  for (const b of hostBtns) b.dataset.label = b.textContent;
  function setHostBusy(btn) {
    for (const b of hostBtns) { b.disabled = !!btn; b.textContent = b === btn ? 'Creating…' : b.dataset.label; }
  }

  function hostGame(size) {
    if (!peerReady()) return;
    leaveOnline();
    const code = makeCode();
    const p = peer = new Peer(ID_PREFIX + code, PEER_OPTS);
    setHostBusy(hostBtns[size === 4 ? 1 : 0]);
    $joinRow.classList.add('hidden');
    netMsg('Creating a game…');
    joinTimer = setTimeout(() => {
      if (p === peer && !room) { netMsg("Couldn't reach the PeerJS server. Check your internet connection and try again.", true); leaveOnline(); }
    }, 15000);
    p.on('open', () => {
      if (p !== peer) return;
      clearTimeout(joinTimer);
      setHostBusy(null);
      room = { role: 'host', size, code };
      mySid = 0; nextSid = 1;
      people = [{ sid: 0, team: 'home', p: null, inp: newInput(), seq: 0 }];
      if (size === 2) {
        $hostCode.textContent = code;
        $hostBox.classList.remove('hidden');
        netMsg('Send this code to your friend. Waiting for them to join…');
      } else {
        netMsg('');
        renderLobby();
        showPanel('lobby');
      }
    });
    p.on('connection', c => { if (p === peer) acceptGuest(c); });
    p.on('error', err => {
      if (p !== peer) return;
      if (err.type === 'unavailable-id') return hostGame(size);   // code already taken: make another
      if (guests.length && err.type !== 'peer-unavailable') return; // signalling hiccup mid-game: keep playing
      netMsg(peerError(err), true);
      leaveOnline(); enterMenu();
    });
  }

  function acceptGuest(c) {
    c.on('open', () => {
      if (!room || room.role !== 'host') { sendTo(c, { t: 'full', why: 'gone' }); return; }
      if (mode === 'host' || people.length >= room.size) {
        sendTo(c, { t: 'full', why: mode === 'host' ? 'started' : 'full' });
        setTimeout(() => { try { c.close(); } catch (e) { /* closed */ } }, 300);
        return;
      }
      const g = { conn: c, sid: nextSid++, lastHeard: performance.now() };
      const team = teamCount('home') <= teamCount('away') && room.size === 4 ? 'home' : 'away';
      guests.push(g);
      people.push({ sid: g.sid, team: room.size === 2 ? 'away' : team, p: null, inp: newInput(), seq: 0 });
      sendTo(c, { t: 'welcome', sid: g.sid, size: room.size });
      if (room.size === 2) {
        $hostBox.classList.add('hidden'); netMsg('');
        startMatch('host');
      } else {
        lobbyChanged();
      }
    });
    c.on('data', m => { const g = guests.find(x => x.conn === c); if (g) fromGuest(g, m); });
    c.on('close', () => { const g = guests.find(x => x.conn === c); if (g) dropGuest(g); });
    c.on('error', () => { const g = guests.find(x => x.conn === c); if (g) dropGuest(g); });
  }

  function fromGuest(g, m) {
    if (!m || typeof m !== 'object') return;
    g.lastHeard = performance.now();
    if (m.t === 'bye') return dropGuest(g);
    const h = people.find(x => x.sid === g.sid);
    if (!h) return;
    if (m.t === 'in') {
      const q = +m.q || 0;
      if (q >= (h.seq || 0)) {               // ignore an older movement that arrives late
        h.seq = q;
        h.inp.x = clamp(+m.x || 0, -1, 1); h.inp.y = clamp(+m.y || 0, -1, 1); h.inp.sprint = !!m.s;
      }
      if (m.sh !== undefined) { h.inp.shoot = true; h.inp.shootCharge = +m.sh || 0; }
      if (m.pa) h.inp.pass = true;
      if (m.sw) h.inp.switch = true;
    } else if (m.t === 'team' && mode !== 'host') {
      switchTeam(h);
    } else if (m.t === 'skip' && mode === 'host') {
      requestSkip();
    } else if (m.t === 'again' && mode === 'host' && state === 'over') {
      startMatch('host');
    }
  }

  function dropGuest(g) {
    if (!guests.includes(g)) return;
    guests = guests.filter(x => x !== g);
    people = people.filter(h => h.sid !== g.sid);
    try { g.conn.close(); } catch (e) { /* closed */ }
    if (!guests.length && (mode === 'host' || room.size === 2)) {
      const size = room.size;
      leaveOnline(); enterMenu();
      netMsg(size === 4 ? 'Everyone left the game.' : 'Your friend left the game.', true);
      return;
    }
    if (mode === 'host') {
      const text = `${nameOf(g.sid)} left. The computer takes over their player.`;
      showToast(text); broadcast({ t: 'note', text });
    } else lobbyChanged();
  }

  function switchTeam(h) {
    if (teamCount(other(h.team)) >= 2) return;   // that team is full
    h.team = other(h.team);
    lobbyChanged();
  }

  function lobbyChanged() {
    broadcast({ t: 'lobby', people: people.map(h => [h.sid, h.team === 'away' ? 1 : 0]), code: room.code });
    renderLobby();
  }

  // ----- Lobby panel (2v2) -----
  const $lobbyCode = document.getElementById('lobbyCode');
  const $lobbyMine = document.getElementById('lobbyMine');
  const $lobbyThem = document.getElementById('lobbyThem');
  const $lobbyNote = document.getElementById('lobbyNote');
  const $lobbyStart = document.getElementById('lobbyStart');

  function renderLobby() {
    if (!room) return;
    const me = myPerson();
    localTeam = me ? me.team : 'home';
    $lobbyCode.textContent = room.code || '-----';
    const fill = (el, team) => {
      const list = people.filter(h => h.team === team).sort((a, b) => a.sid - b.sid);
      const rows = [0, 1].map(i => {
        const h = list[i];
        const li = document.createElement('li');
        li.textContent = h ? nameOf(h.sid) : 'Computer';
        li.className = h ? (h.sid === mySid ? 'me' : '') : 'cpu';
        return li;
      });
      el.replaceChildren(...rows);
    };
    fill($lobbyMine, localTeam);
    fill($lobbyThem, other(localTeam));
    document.querySelector('.tcol.mine').style.setProperty('--kit', kit(localTeam).color);
    document.querySelector('.tcol.them').style.setProperty('--kit', kit(other(localTeam)).color);
    const isHost = room.role === 'host';
    $lobbyStart.classList.toggle('hidden', !isHost);
    $lobbyStart.disabled = guests.length === 0;
    document.getElementById('lobbySwitch').disabled = teamCount(other(localTeam)) >= 2;
    $lobbyNote.textContent = isHost
      ? (guests.length ? 'Start when everyone is in. Empty spots are played by the computer.'
                       : 'Send the code to up to three friends.')
      : 'Waiting for the host to start the match…';
  }

  document.getElementById('lobbySwitch').addEventListener('click', () => {
    if (!room) return;
    if (room.role === 'host') switchTeam(myPerson());
    else send({ t: 'team' });
  });
  $lobbyStart.addEventListener('click', () => { if (room && room.role === 'host' && guests.length) startMatch('host'); });
  document.getElementById('lobbyLeave').addEventListener('click', () => { leaveOnline(); enterMenu(); netMsg(''); });
  document.getElementById('lobbyCopy').addEventListener('click', e => copyCode(room ? room.code : '', e.currentTarget));

  // ----- Joining -----
  function joinGame() {
    const code = $codeInput.value.toUpperCase().replace(/[^A-Z0-9]/g, '');
    if (code.length < 5) { netMsg('Enter the 5-character code your friend sent you.', true); return; }
    if (!peerReady()) return;
    leaveOnline();
    const p = peer = new Peer(PEER_OPTS);
    netMsg('Connecting…');
    p.on('open', () => {
      if (p !== peer) return;
      const c = hostConn = p.connect(ID_PREFIX + code, { reliable: true, serialization: 'json' });
      c.on('open', () => { if (c === hostConn) hostHeard = performance.now(); });
      c.on('data', m => { if (c === hostConn) fromHost(m); });
      c.on('close', () => { if (c === hostConn) hostLost(); });
      c.on('error', () => { if (c === hostConn) hostLost(); });
      joinTimer = setTimeout(() => {
        if (p === peer && !room) { netMsg("Couldn't connect to that game. Check the code and try again.", true); leaveOnline(); }
      }, 15000);
    });
    p.on('error', err => {
      if (p !== peer) return;
      if (room && err.type !== 'peer-unavailable') return;
      netMsg(peerError(err), true);
      leaveOnline();
    });
  }

  function hostLost() {
    const size = room ? room.size : 2;
    leaveOnline(); enterMenu();
    netMsg(size === 2 ? 'Your friend left the game.' : 'The host left the game.', true);
  }

  function fromHost(m) {
    if (!m || typeof m !== 'object') return;
    hostHeard = performance.now();
    if (m.t === 'bye') return hostLost();
    if (m.t === 'full') {
      leaveOnline(); enterMenu();
      netMsg(m.why === 'started' ? 'That game has already started.' : 'That game is full.', true);
      return;
    }
    if (m.t === 'welcome') {
      clearTimeout(joinTimer);
      netMsg('');
      mySid = +m.sid || 0;
      room = { role: 'guest', size: m.size === 4 ? 4 : 2, code: '' };
      inSeq = 0; history = [];
      if (room.size === 2) startGuest();      // 1v1: the match starts straight away
      return;
    }
    if (!room) return;
    if (m.t === 'lobby' && Array.isArray(m.people)) {
      people = m.people.map(([sid, t]) => ({ sid: +sid, team: t ? 'away' : 'home', p: null }));
      room.code = String(m.code || '');
      if (mode !== 'guest') { renderLobby(); showPanel('lobby'); }
    } else if (m.t === 's') {
      if (mode !== 'guest') startGuest();
      applySnapshot(m);
    } else if (m.t === 'note') {
      showToast(String(m.text || ''));
    }
  }

  function startGuest() {
    mode = 'guest'; paused = false;
    charging = false; charge = 0; clearLocalEv();
    const me = myPerson();
    localTeam = me ? me.team : 'away';
    setupTeams(null);
    showPanel(null);
    setTeamNames();
  }

  function snapshot() {
    const m = {
      t: 's',
      p: players.map(p => [r1(p.x), r1(p.y), r2(p.vx), r2(p.vy), r2(p.face), r2(p.stamina)]),
      b: [r1(ball.x), r1(ball.y), r2(ball.vx), r2(ball.vy), r2(ball.spin)],
      st: state, tm: r2(stateTimer), tl: r2(timeLeft),
      sc: [score.home, score.away], g: goalTeam, ko: kickoffTeam,
      // each person: [sid, team, player they control, last input of theirs the host has used]
      h: people.map(h => [h.sid, h.team === 'away' ? 1 : 0, players.indexOf(h.p), h.seq || 0])
    };
    return m;
  }

  function hostTick() {
    sendTick++;
    const every = state === 'over' ? 20 : 2;       // ~30 snapshots a second while playing
    if (sendTick % every === 0) broadcast(snapshot());
  }

  // Guest: move your own player straight away from your keys, instead of waiting for the host
  function predictMove(p, x, y, sprint) {
    const mag = Math.hypot(x, y);
    const speed = sprint && mag > 0.1 && p.stamina > 0.02 ? 4.6 : 3.4;
    movePlayer(p, x * speed, y * speed, 0.2);
    p.x += p.vx; p.y += p.vy;
    clampPlayer(p);
  }

  function applySnapshot(m) {
    if (!Array.isArray(m.p) || m.p.length !== players.length || !Array.isArray(m.b)) return;
    const oldP = players.map(p => [p.x, p.y]), oldB = [ball.x, ball.y];
    m.p.forEach((a, i) => {
      const p = players[i];
      [p.x, p.y, p.vx, p.vy, p.face, p.stamina] = a.map(Number);
    });
    [ball.x, ball.y, ball.vx, ball.vy, ball.spin] = m.b.map(Number);
    const prev = state;
    state = ['intro', 'kickoff', 'play', 'goal', 'over'].includes(m.st) ? m.st : state;
    if (m.ko === 'home' || m.ko === 'away') kickoffTeam = m.ko;
    stateTimer = +m.tm || 0;
    timeLeft = +m.tl || 0;
    if (Array.isArray(m.sc)) { score.home = +m.sc[0] || 0; score.away = +m.sc[1] || 0; }
    goalTeam = m.g === 'home' || m.g === 'away' ? m.g : null;
    let ack = 0;
    if (Array.isArray(m.h)) {
      people = m.h.map(([sid, t, pi, q]) => ({ sid: +sid, team: t ? 'away' : 'home', p: players[pi] || null }));
      const mine = m.h.find(e => +e[0] === mySid);
      if (mine) ack = +mine[3] || 0;
    }
    const me = myPerson();
    if (me && me.team !== localTeam) { localTeam = me.team; setTeamNames(); }

    // Replay the moves the host hasn't seen yet, so your player stays where your keys put it
    history = history.filter(h => h.q > ack);
    const mp = me && me.p;
    if (mp && state === 'play') {
      const sx = mp.x, sy = mp.y;
      const atFeet = Math.hypot(ball.x - sx, ball.y - sy) < PR + BR + 14;
      for (const h of history) predictMove(mp, h.x, h.y, h.s);
      if (atFeet) { ball.x += mp.x - sx; ball.y += mp.y - sy; }   // the ball you're dribbling comes too
    } else history = [];

    // Hide small corrections by easing from where things were drawn; big ones (kickoff) just jump
    players.forEach((p, i) => {
      let ox = (p.ox || 0) + oldP[i][0] - p.x, oy = (p.oy || 0) + oldP[i][1] - p.y;
      if (Math.hypot(ox, oy) > 60) ox = oy = 0;
      p.ox = ox; p.oy = oy;
    });
    let bx = (ball.ox || 0) + oldB[0] - ball.x, by = (ball.oy || 0) + oldB[1] - ball.y;
    if (Math.hypot(bx, by) > 60) bx = by = 0;
    ball.ox = bx; ball.oy = by;

    if (state === 'over' && prev !== 'over') showResult();
    if (state !== 'over' && prev === 'over') showPanel(null);
    if (state === 'kickoff' && prev !== 'kickoff') { trail = []; charging = false; charge = 0; }
    updateHUD();
  }

  function guestStep() {
    if (charging) charge = Math.min(1, charge + 1 / 45);
    // Send your controls every step, numbered, so the host can say which ones it has used
    const a = localAxes();
    const msg = { t: 'in', q: ++inSeq, x: r2(a.x), y: r2(a.y), s: a.sprint ? 1 : 0 };
    if (localEv.shoot) msg.sh = r2(localEv.shootCharge);
    if (localEv.pass) msg.pa = 1;
    if (localEv.switch) msg.sw = 1;
    send(msg);
    clearLocalEv();

    const me = myPerson() && myPerson().p;
    if (state === 'play' && me) {
      history.push({ q: inSeq, x: msg.x, y: msg.y, s: a.sprint });
      if (history.length > 180) history.shift();
    }

    // Between snapshots: your player follows your keys, everything else glides at its last known speed
    if (state === 'intro') {
      for (const p of players) { p.x += p.vx; p.y += p.vy; p.anim += Math.hypot(p.vx, p.vy) * 0.22; }
    } else if (state === 'play' || state === 'goal') {
      const prevMe = me ? [me.x, me.y] : null;
      for (const p of players) {
        if (p === me && state === 'play') predictMove(p, msg.x, msg.y, a.sprint);
        else { p.x += p.vx; p.y += p.vy; }
        p.anim += Math.hypot(p.vx, p.vy) * 0.22;
      }
      const atFeet = me && state === 'play' && Math.hypot(ball.x - prevMe[0], ball.y - prevMe[1]) < PR + BR + 14;
      if (atFeet) { ball.x += me.x - prevMe[0]; ball.y += me.y - prevMe[1]; }
      else { ball.x += ball.vx; ball.y += ball.vy; }
      ball.vx *= FRICTION; ball.vy *= FRICTION;
      ball.spin += Math.hypot(ball.vx, ball.vy) / BR;
      walls();
      updateTrail();
    }
    for (const p of players) { p.ox = (p.ox || 0) * 0.8; p.oy = (p.oy || 0) * 0.8; }
    ball.ox = (ball.ox || 0) * 0.8; ball.oy = (ball.oy || 0) * 0.8;
    if (state === 'kickoff' || state === 'goal' || state === 'intro') stateTimer -= 1 / 60;
  }

  function copyCode(code, btn) {
    const done = ok => { btn.textContent = ok ? 'Copied' : 'Copy it by hand'; setTimeout(() => { btn.textContent = 'Copy'; }, 1600); };
    try { navigator.clipboard.writeText(code).then(() => done(true), () => done(false)); } catch (e) { done(false); }
  }

  document.getElementById('hostBtn').addEventListener('click', () => hostGame(2));
  document.getElementById('host2Btn').addEventListener('click', () => hostGame(4));
  document.getElementById('joinBtn').addEventListener('click', joinGame);
  $codeInput.addEventListener('keydown', e => { if (e.key === 'Enter') joinGame(); });
  $codeInput.addEventListener('input', () => {
    const v = $codeInput.value.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 5);
    if (v !== $codeInput.value) $codeInput.value = v;
  });
  document.getElementById('cancelHostBtn').addEventListener('click', () => { leaveOnline(); enterMenu(); netMsg(''); });
  document.getElementById('copyBtn').addEventListener('click', e => copyCode($hostCode.textContent, e.currentTarget));

  // ---------- HUD & panels ----------
  const $scoreHome = document.getElementById('scoreHome');
  const $scoreAway = document.getElementById('scoreAway');
  const $clock = document.getElementById('clock');
  const overlay = document.getElementById('overlay');
  const menuPanel = document.getElementById('menuPanel');
  const pausePanel = document.getElementById('pausePanel');
  const overPanel = document.getElementById('overPanel');
  const lobbyPanel = document.getElementById('lobbyPanel');
  let hudKey = '';

  function updateHUD(force) {
    const t = Math.ceil(timeLeft);
    const clock = isDemo() ? 'Demo' : `${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}`;
    const key = `${score.home}|${score.away}|${clock}`;
    if (!force && key === hudKey) return;
    hudKey = key;
    $scoreHome.textContent = score.home;
    $scoreAway.textContent = score.away;
    $clock.textContent = clock;
    $clock.classList.toggle('low', !isDemo() && t <= 10);
  }

  function teamName(team) {
    if (mode === 'single') return team === 'home' ? Club.name() : 'Computer';
    if (!isOnline()) return team === 'home' ? 'Home' : 'Away';
    if (room && room.size === 4) return team === localTeam ? 'Your team' : 'Opponents';
    return team === localTeam ? 'You' : 'Friend';
  }
  function setTeamNames() {
    // No scoreboard on the menus: it only shows during a real match
    document.getElementById('hud').classList.toggle('hidden', isDemo());
    document.querySelector('.team.home .name').textContent = teamName('home');
    document.querySelector('.team.away .name').textContent = teamName('away');
    document.querySelector('.team.home .kit').style.background = kit('home').color;
    document.querySelector('.team.away .kit').style.background = kit('away').color;
  }

  function showPanel(name) {
    menuPanel.classList.toggle('hidden', name !== 'menu');
    pausePanel.classList.toggle('hidden', name !== 'pause');
    overPanel.classList.toggle('hidden', name !== 'over');
    lobbyPanel.classList.toggle('hidden', name !== 'lobby');
    document.getElementById('clubPanel').classList.toggle('hidden', name !== 'club');
    if (name !== 'market') Market.close();
    document.getElementById('marketPanel').classList.toggle('hidden', name !== 'market');
    overlay.classList.toggle('hidden', !name);
    const focus = { menu: 'startBtn', pause: 'resumeBtn', over: 'againBtn', club: 'clubBack', market: 'mktBack' }[name];
    if (focus) document.getElementById(focus).focus({ preventScroll: true });
    else if (document.activeElement) document.activeElement.blur();
  }

  document.querySelectorAll('.diff button').forEach(b => b.addEventListener('click', () => {
    difficulty = b.dataset.diff;
    document.querySelectorAll('.diff button').forEach(x => x.classList.toggle('active', x === b));
  }));
  document.getElementById('startBtn').addEventListener('click', () => { leaveOnline(); netMsg(''); startMatch('single'); });
  document.getElementById('againBtn').addEventListener('click', () => {
    if (mode === 'guest') {
      send({ t: 'again' });
      const b = document.getElementById('againBtn');
      b.textContent = 'Waiting for host…'; b.disabled = true;
    } else startMatch(mode === 'host' ? 'host' : 'single');
  });
  function closeClub() { showPanel('menu'); document.getElementById('clubBtn').focus({ preventScroll: true }); }
  Club.init(closeClub);
  document.getElementById('clubBtn').addEventListener('click', () => { Club.open(); showPanel('club'); });
  function closeMarket() { showPanel('menu'); document.getElementById('marketBtn').focus({ preventScroll: true }); }
  Market.init(closeMarket);
  document.getElementById('marketBtn').addEventListener('click', () => { showPanel('market'); Market.open(); });
  document.getElementById('resumeBtn').addEventListener('click', togglePause);
  document.getElementById('quitBtn').addEventListener('click', enterMenu);
  document.getElementById('menuBtn').addEventListener('click', () => { leaveOnline(); enterMenu(); netMsg(''); });

  // ---------- Rendering ----------
  const pitch = document.createElement('canvas');
  pitch.width = W; pitch.height = H;
  (function drawPitch() {
    const g = pitch.getContext('2d');
    g.fillStyle = '#2d6f38'; g.fillRect(0, 0, W, H);
    const stripes = 14, sw = W / stripes;
    for (let i = 0; i < stripes; i++) {
      g.fillStyle = i % 2 ? '#3d9549' : '#45a352';
      g.fillRect(i * sw, F.y, sw + 1, F.h);
    }
    // Apron shading
    g.fillStyle = 'rgba(0,0,0,0.18)';
    g.fillRect(0, 0, W, F.y); g.fillRect(0, F.b, W, H - F.b);
    g.fillRect(0, F.y, F.x, F.h); g.fillRect(F.r, F.y, W - F.r, F.h);

    g.strokeStyle = 'rgba(255,255,255,0.9)'; g.lineWidth = 3;
    g.strokeRect(F.x, F.y, F.w, F.h);
    g.beginPath(); g.moveTo(F.cx, F.y); g.lineTo(F.cx, F.b); g.stroke();
    g.beginPath(); g.arc(F.cx, F.cy, 85, 0, TAU); g.stroke();
    g.fillStyle = '#fff';
    g.beginPath(); g.arc(F.cx, F.cy, 4, 0, TAU); g.fill();
    for (const [lx, s] of [[F.x, 1], [F.r, -1]]) {
      g.strokeRect(s === 1 ? lx : lx - BOX_D, F.cy - BOX_W / 2, BOX_D, BOX_W);
      g.strokeRect(s === 1 ? lx : lx - SIX_D, F.cy - SIX_W / 2, SIX_D, SIX_W);
      g.beginPath(); g.arc(lx + s * SPOT, F.cy, 3.5, 0, TAU); g.fill();
      g.beginPath();
      if (s === 1) g.arc(lx + SPOT, F.cy, 85, -1.08, 1.08);
      else g.arc(lx - SPOT, F.cy, 85, Math.PI - 1.08, Math.PI + 1.08);
      g.stroke();
    }
    for (const [cx, cy, a] of [[F.x, F.y, 0], [F.r, F.y, Math.PI / 2], [F.r, F.b, Math.PI], [F.x, F.b, -Math.PI / 2]]) {
      g.beginPath(); g.arc(cx, cy, 12, a, a + Math.PI / 2); g.stroke();
    }
  })();

  function ellipse(x, y, rx, ry, fill) {
    ctx.fillStyle = fill;
    ctx.beginPath(); ctx.ellipse(x, y, rx, ry, 0, 0, TAU); ctx.fill();
  }

  function drawPlayer(p, now) {
    const T = kit(p.team);
    const body = p.role === 'gk' ? T.gk : T.color;
    const edge = p.role === 'gk' ? T.gkDark : T.dark;
    const h = controllerOf(p);
    if (h) {
      // Yellow ring: you. Light blue: a teammate. White: an opponent.
      const mine = h.sid === mySid, mate = !mine && h.team === localTeam;
      const pulse = 1 + Math.sin(now / 160) * 0.08;
      ctx.strokeStyle = mine ? '#ffe066' : mate ? '#8fd3ff' : 'rgba(255,255,255,0.85)';
      ctx.lineWidth = mine ? 3 : 2;
      ctx.beginPath(); ctx.arc(p.x, p.y, (PR + 7) * (mine ? pulse : 1), 0, TAU); ctx.stroke();
    }
    ellipse(p.x + 4, p.y + 5, PR, PR * 0.8, 'rgba(0,0,0,0.28)');
    ctx.save();
    ctx.translate(p.x, p.y);
    ctx.rotate(p.face);
    const step = Math.sin(p.anim) * 7;
    ellipse(step, -6, 4.5, 3.2, '#1b1b1b');
    ellipse(-step, 6, 4.5, 3.2, '#1b1b1b');
    ctx.fillStyle = body; ctx.strokeStyle = edge; ctx.lineWidth = 2.5;
    ctx.beginPath(); ctx.ellipse(0, 0, 9, PR, 0, 0, TAU); ctx.fill(); ctx.stroke();
    ellipse(1, 0, 6.5, 6.5, p.hair);
    ctx.restore();
  }

  function drawLocalUI(p) {
    // Marker arrow
    ctx.fillStyle = '#ffe066';
    ctx.beginPath();
    ctx.moveTo(p.x, p.y - PR - 8); ctx.lineTo(p.x - 7, p.y - PR - 18); ctx.lineTo(p.x + 7, p.y - PR - 18);
    ctx.closePath(); ctx.fill();
    // Shot power
    if (charging) {
      const w = 40, x = p.x - w / 2, y = p.y - PR - 30;
      ctx.fillStyle = 'rgba(0,0,0,0.55)'; ctx.fillRect(x - 1, y - 1, w + 2, 8);
      ctx.fillStyle = charge < 0.5 ? '#7ee081' : charge < 0.85 ? '#ffd84a' : '#ff6b4a';
      ctx.fillRect(x, y, w * charge, 6);
    }
    // Stamina
    if (p.stamina < 0.999) {
      const w = 30, x = p.x - w / 2, y = p.y + PR + 9;
      ctx.fillStyle = 'rgba(0,0,0,0.5)'; ctx.fillRect(x - 1, y - 1, w + 2, 5);
      ctx.fillStyle = p.stamina > 0.25 ? '#9be7ff' : '#ff8a7a';
      ctx.fillRect(x, y, w * p.stamina, 3);
    }
  }

  function drawBall() {
    for (let i = 0; i < trail.length; i++) {
      ctx.fillStyle = `rgba(255,255,255,${(i / trail.length) * 0.25})`;
      ctx.beginPath(); ctx.arc(trail[i].x, trail[i].y, BR * (i / trail.length), 0, TAU); ctx.fill();
    }
    ellipse(ball.x + 3, ball.y + 4, BR, BR * 0.8, 'rgba(0,0,0,0.3)');
    ctx.save();
    ctx.translate(ball.x, ball.y);
    ctx.fillStyle = '#fff'; ctx.strokeStyle = '#2a2a2a'; ctx.lineWidth = 1.2;
    ctx.beginPath(); ctx.arc(0, 0, BR, 0, TAU); ctx.fill(); ctx.stroke();
    ctx.rotate(ball.spin * 0.6);
    ctx.fillStyle = '#222';
    for (let i = 0; i < 3; i++) {
      const a = i * TAU / 3;
      ctx.beginPath(); ctx.arc(Math.cos(a) * 4.2, Math.sin(a) * 4.2, 2.1, 0, TAU); ctx.fill();
    }
    ctx.restore();
  }

  function drawGoal(lx, s) {
    const back = lx - s * GOAL_D, x0 = Math.min(lx, back);
    ctx.fillStyle = 'rgba(255,255,255,0.10)';
    ctx.fillRect(x0, GT, GOAL_D, GOAL_W);
    ctx.strokeStyle = 'rgba(255,255,255,0.35)'; ctx.lineWidth = 1;
    ctx.beginPath();
    for (let x = x0; x <= x0 + GOAL_D; x += 8) { ctx.moveTo(x, GT); ctx.lineTo(x, GB); }
    for (let y = GT; y <= GB; y += 8) { ctx.moveTo(x0, y); ctx.lineTo(x0 + GOAL_D, y); }
    ctx.stroke();
    ctx.strokeStyle = '#fff'; ctx.lineWidth = 4;
    ctx.beginPath(); ctx.moveTo(lx, GT); ctx.lineTo(back, GT); ctx.lineTo(back, GB); ctx.lineTo(lx, GB); ctx.stroke();
    ctx.fillStyle = '#fff';
    for (const py of [GT, GB]) { ctx.beginPath(); ctx.arc(lx, py, POST_R, 0, TAU); ctx.fill(); }
  }

  function banner(text, sub, color, t) {
    const scale = 1 + Math.max(0, 0.3 - t) * 1.5;
    ctx.save();
    ctx.translate(F.cx, F.cy);
    ctx.scale(scale, scale);
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.font = '700 120px Teko, Impact, sans-serif';
    ctx.lineWidth = 8; ctx.strokeStyle = 'rgba(0,0,0,0.55)';
    ctx.strokeText(text, 0, 0);
    ctx.fillStyle = color; ctx.fillText(text, 0, 0);
    if (sub) {
      ctx.font = '600 34px Teko, Impact, sans-serif';
      ctx.lineWidth = 5; ctx.strokeText(sub, 0, 70);
      ctx.fillStyle = '#fff'; ctx.fillText(sub, 0, 70);
    }
    ctx.restore();
  }

  // ---------- Intro drawing ----------
  function drawTunnel() {
    ctx.fillStyle = '#0b0f0d';
    ctx.fillRect(F.cx - 52, F.b + 10, 104, H - F.b - 10);
    ctx.fillStyle = '#26302b';
    ctx.fillRect(F.cx - 58, F.b + 6, 6, H - F.b - 6);
    ctx.fillRect(F.cx + 52, F.b + 6, 6, H - F.b - 6);
  }

  function drawReferee(t) {
    const r = refPos(t);
    const face = t > INTRO.run ? Math.atan2(F.b - 24 - F.cy - 40, 170) : t > INTRO.lineup && t < INTRO.toss ? Math.PI / 2 : -Math.PI / 2;
    const stepA = r.walking ? Math.sin(t * 11) * 7 : 0;
    ellipse(r.x + 4, r.y + 5, PR, PR * 0.8, 'rgba(0,0,0,0.28)');
    ctx.save();
    ctx.translate(r.x, r.y); ctx.rotate(face);
    ellipse(stepA, -6, 4.5, 3.2, '#1b1b1b');
    ellipse(-stepA, 6, 4.5, 3.2, '#1b1b1b');
    ctx.fillStyle = '#16181a'; ctx.strokeStyle = '#000'; ctx.lineWidth = 2.5;
    ctx.beginPath(); ctx.ellipse(0, 0, 9, PR, 0, 0, TAU); ctx.fill(); ctx.stroke();
    ellipse(1, 0, 6.5, 6.5, '#3a2a1e');
    ctx.restore();
    // The coin: spins up above the referee's head and lands
    if (t > INTRO.flip && t < INTRO.run + 1) {
      const k = clamp((t - INTRO.flip) / (INTRO.result - INTRO.flip), 0, 1);
      const lift = Math.sin(k * Math.PI) * 70;
      const squash = k < 1 ? Math.abs(Math.cos(k * 28)) : 1;
      const done = k >= 1;
      ctx.save();
      ctx.translate(r.x + 22, r.y - 18 - lift);
      ctx.fillStyle = done ? kit(kickoffTeam).color : '#f2c230';
      ctx.strokeStyle = '#7a5c00'; ctx.lineWidth = 2;
      ctx.beginPath(); ctx.ellipse(0, 0, 9, Math.max(1.5, 9 * squash), 0, 0, TAU); ctx.fill(); ctx.stroke();
      ctx.restore();
    }
  }

  let flashes = [];
  function drawFlashes(t) {
    // Camera flashes in the crowd, busiest while the teams line up
    const busy = t > INTRO.lineup - 1 && t < INTRO.toss + 0.5 ? 0.45 : 0.12;
    if (Math.random() < busy) {
      const top = Math.random() < 0.5;
      flashes.push({ x: rand(20, W - 20), y: top ? rand(4, F.y - 6) : rand(F.b + 6, H - 4), life: 1 });
    }
    for (const f of flashes) {
      ctx.fillStyle = `rgba(255,255,255,${f.life})`;
      ctx.beginPath(); ctx.arc(f.x, f.y, 2 + f.life * 5, 0, TAU); ctx.fill();
      f.life -= 0.12;
    }
    flashes = flashes.filter(f => f.life > 0);
  }

  function introCaption(text, t0, t1, t) {
    if (t < t0 || t > t1) return;
    const a = clamp(Math.min(t - t0, t1 - t) / 0.3, 0, 1);
    ctx.save();
    ctx.globalAlpha = a;
    ctx.font = '600 22px Barlow, system-ui, sans-serif';
    ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
    const w = ctx.measureText(text).width + 40, x = F.x + 14, y = F.b - 62;
    ctx.fillStyle = 'rgba(8,16,12,0.85)'; ctx.fillRect(x, y, w, 40);
    ctx.fillStyle = '#ffd84a'; ctx.fillRect(x, y, 5, 40);
    ctx.fillStyle = '#fff'; ctx.fillText(text, x + 20, y + 21);
    ctx.restore();
  }

  function drawIntroOverlay(t) {
    // Cinema bars slide in at the start and out at the end
    const bar = 30 * clamp(Math.min(t / 0.5, (INTRO.end - t) / 0.5), 0, 1);
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, W, bar); ctx.fillRect(0, H - bar, W, bar);

    // Line-up title card
    if (t > INTRO.lineup && t < INTRO.toss + 0.4) {
      const k = t - INTRO.lineup;
      const a = clamp(Math.min(k / 0.4, (INTRO.toss + 0.4 - t) / 0.4), 0, 1);
      ctx.save();
      ctx.globalAlpha = a;
      ctx.translate(F.cx, F.y + 130);
      const s = 1 + Math.max(0, 0.3 - k) * 1.2;
      ctx.scale(s, s);
      ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.font = '700 96px Teko, Impact, sans-serif';
      ctx.lineWidth = 8; ctx.strokeStyle = 'rgba(0,0,0,0.55)';
      ctx.strokeText('SCHOOL SOCCER', 0, 0);
      ctx.fillStyle = '#ffd84a'; ctx.fillText('SCHOOL SOCCER', 0, 0);
      ctx.font = '600 40px Teko, Impact, sans-serif';
      const home = teamName('home').toUpperCase(), away = teamName('away').toUpperCase();
      const gap = 34;
      ctx.lineWidth = 5;
      ctx.textAlign = 'right';
      ctx.strokeText(home, -gap, 66); ctx.fillStyle = kit('home').color; ctx.fillText(home, -gap, 66);
      ctx.textAlign = 'center';
      ctx.strokeText('VS', 0, 66); ctx.fillStyle = '#fff'; ctx.fillText('VS', 0, 66);
      ctx.textAlign = 'left';
      ctx.strokeText(away, gap, 66); ctx.fillStyle = kit('away').color; ctx.fillText(away, gap, 66);
      ctx.restore();
    }

    introCaption('The teams walk out of the tunnel…', 0.4, INTRO.lineup - 0.2, t);
    introCaption('The referee tosses the coin…', INTRO.toss, INTRO.result, t);
    introCaption(`${kickoffName()} · take your positions`, INTRO.result, INTRO.end - 0.4, t);

    // Skip hint
    ctx.save();
    ctx.font = '600 15px Barlow, system-ui, sans-serif';
    ctx.textAlign = 'right'; ctx.textBaseline = 'middle';
    ctx.fillStyle = 'rgba(255,255,255,0.75)';
    ctx.fillText(mode === 'guest' ? 'Space or tap: skip intro' : 'Space or tap to skip', W - 16, H - 15);
    ctx.restore();
  }

  function kickoffName() {
    const ours = kickoffTeam === localTeam;
    if (!isOnline()) return `${kit(kickoffTeam).label} kicks off`;
    if (room && room.size === 4) return ours ? 'Your team kicks off' : 'Opponents kick off';
    return ours ? 'You kick off' : 'Your friend kicks off';
  }

  // Guest: draw everything nudged by its easing offset, then put the real positions back
  function shiftDrawn(sign) {
    for (const p of players) { p.x += sign * (p.ox || 0); p.y += sign * (p.oy || 0); }
    ball.x += sign * (ball.ox || 0); ball.y += sign * (ball.oy || 0);
  }

  function render(now) {
    const showReplay = replaying();
    const eased = mode === 'guest' && !showReplay;   // replay frames were filmed already eased
    if (eased) shiftDrawn(1);
    const live = showReplay ? swapInReplay() : null;
    ctx.drawImage(pitch, 0, 0);
    const intro = state === 'intro' && !isDemo();
    if (intro) { drawTunnel(); drawFlashes(introT()); drawReferee(introT()); }
    for (const p of players) drawPlayer(p, now);
    drawBall();
    drawGoal(F.x, 1);
    drawGoal(F.r, -1);
    const me = myPerson() && myPerson().p;
    if (me && !isDemo() && !intro && !showReplay) drawLocalUI(me);
    if (intro) drawIntroOverlay(introT());

    if (showReplay) drawReplayOverlay(now);
    else if (state === 'goal' && !isDemo() && goalTeam) {
      const big = room && room.size === 4, ours = goalTeam === localTeam;
      const who = !isOnline() ? `${kit(goalTeam).label} scores`
        : big ? (ours ? 'Your team scores' : 'Opponents score')
        : (ours ? 'You score' : 'Your friend scores');
      banner('GOAL!', who, kit(goalTeam).color, goalLength() - stateTimer);
    } else if (state === 'kickoff' && !isDemo()) {
      ctx.globalAlpha = clamp(stateTimer, 0, 1);
      banner('', isOnline() ? `Kick off · you're ${kit(localTeam).label}` : 'Kick off', '#fff', 1);
      ctx.globalAlpha = 1;
    }
    if (toast && performance.now() < toast.until) {
      ctx.save();
      ctx.font = '600 22px Barlow, system-ui, sans-serif';
      ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      const w = ctx.measureText(toast.text).width + 36;
      ctx.fillStyle = 'rgba(8,16,12,0.82)';
      ctx.beginPath();
      if (ctx.roundRect) ctx.roundRect(F.cx - w / 2, F.y + 14, w, 40, 10);   // older browsers lack roundRect
      else ctx.rect(F.cx - w / 2, F.y + 14, w, 40);
      ctx.fill();
      ctx.fillStyle = '#fff'; ctx.fillText(toast.text, F.cx, F.y + 34);
      ctx.restore();
    }
    if (live) putBack(live);
    if (eased) shiftDrawn(-1);
  }

  // ---------- Loop ----------
  let last = performance.now(), acc = 0, lastBeat = 0;
  // Runs the fixed 60 Hz game steps for however much time has passed
  function advance() {
    const now = performance.now();
    acc += Math.min(0.25, Math.max(0, now - last) / 1000);
    last = now;
    let n = 0;
    while (acc >= 1 / 60 && n++ < 20) {
      step();
      film();
      if (mode === 'host') hostTick();
      acc -= 1 / 60;
    }
    if (acc > 1 / 60) acc = 0;     // too far behind: skip ahead rather than spiral
  }
  function frame(now) {
    advance();
    render(now);
    requestAnimationFrame(frame);
  }

  // Online matches must keep running when the tab is in the background (browsers stop drawing hidden
  // tabs and slow their timers right down), or your friend's game freezes. A worker's timer keeps going.
  function onlineTick() {
    if (!room) return;
    advance();
    const now = performance.now();
    if (now - lastBeat < 1000) return;
    lastBeat = now;
    if (room.role === 'host') {
      broadcast({ t: 'hb' });
      for (const g of [...guests]) if (now - g.lastHeard > TIMEOUT_MS) dropGuest(g);
    } else if (hostConn) {
      send({ t: 'hb' });
      if (hostHeard && now - hostHeard > TIMEOUT_MS) hostLost();
    }
  }
  try {
    const src = 'setInterval(function () { postMessage(0); }, 16);';
    const ticker = new Worker(URL.createObjectURL(new Blob([src], { type: 'text/javascript' })));
    ticker.onmessage = onlineTick;
  } catch (e) {
    setInterval(onlineTick, 16);   // no workers here: a plain timer still helps
  }

  addEventListener('beforeunload', leaveOnline);
  enterMenu();
  requestAnimationFrame(frame);
})();
