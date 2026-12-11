"""The Arachnid site: arrange and flash the chip, read every patch, and rate it.

Choosing what goes on the chip meant editing the Makefile's PATCHES line,
building the bank, and running ch341eeprom by hand, and the patch notes lived
in separate pages. This server is one site with two tabs. Flash has eight
slots to drag patches into and a Flash button. It lists every patch by
category, and each patch has a menu that puts it in a slot, so no patch has
to be dragged up the page. On the chip shows the eight patches on the chip,
in Mode order. Every patch card carries a 1 to 5 star rating and a notes box,
saved to notes.json, so each card shows the same notes. git ignores
notes.json, so the notes stay private. Every
card also plays a clip through the patch at the knob settings chosen on it,
rendered by tools/listen.py.

Flashing builds the bank with the Makefile's own rule, probes the chip,
writes it, verifies it and reads it back. Only a flash that reads back right
becomes the new PATCHES line, and the patch sheet in docs/ is rewritten to
match.

Run it with `make gui`. It listens on localhost only.
"""
import html
import json
import os
import subprocess
import sys
import tempfile
import webbrowser
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'tools'))
import guide
import listen

PORT = 8737
HOSTS = {'localhost:%d' % PORT, '127.0.0.1:%d' % PORT}
BANK = Path('build/bank.bin')
NOTES = Path('notes.json')
NOTE_MAX = 2000


class FlashError(Exception):
    pass


def sh(*cmd):
    """Run a command and return the last line it printed."""
    try:
        r = subprocess.run(cmd, capture_output=True, text=True)
    except FileNotFoundError:
        raise FlashError('%s is not installed. See the README.' % cmd[0])
    lines = (r.stdout + r.stderr).replace('\r', '\n').strip().splitlines()
    last = lines[-1].strip() if lines else ''
    if r.returncode:
        raise FlashError('%s failed: %s' % (cmd[0], last or 'exit code %d' % r.returncode))
    return last


def flash(keys):
    sh('make', '-B', str(BANK), 'PATCHES=' + ' '.join(keys))
    log = ['Built %s: %s' % (BANK, ' '.join(keys))]
    with tempfile.TemporaryDirectory() as tmp:
        # With no chip in the clip, the programmer reads one byte value over
        # and over. A blank chip reads the same, so neither gets written.
        before = Path(tmp, 'before.bin')
        sh('ch341eeprom', '-s', '24c32', '-r', str(before))
        if len(set(before.read_bytes())) == 1:
            raise FlashError('The chip reads as one repeated byte, so it is missing, badly seated, or blank. '
                             'Nothing was written.')
        log.append(sh('ch341eeprom', '-s', '24c32', '-w', str(BANK)))
        log.append(sh('ch341eeprom', '-s', '24c32', '-V', str(BANK)))
        after = Path(tmp, 'after.bin')
        sh('ch341eeprom', '-s', '24c32', '-r', str(after))
        if after.read_bytes() != BANK.read_bytes():
            raise FlashError('The chip does not read back as written. Flash it again.')
    log.append('Read back %d bytes, identical to %s' % (len(BANK.read_bytes()), BANK))
    guide.set_mode_order(keys)
    guide.main()
    return log


def read_notes():
    try:
        return json.loads(NOTES.read_text())
    except FileNotFoundError:
        return {}


def save_note(key, stars, note):
    notes = read_notes()
    if stars or note.strip():
        notes[key] = {'stars': stars, 'note': note}
    else:
        notes.pop(key, None)
    # Write a new file and move it into place, so a crash never leaves half a file.
    # notes.json can be a link to a file kept outside the repo. Replacing the link's
    # target keeps the link.
    target = NOTES.resolve()
    tmp = target.with_suffix('.tmp')
    tmp.write_text(json.dumps(notes, indent=2, sort_keys=True, ensure_ascii=False) + '\n')
    tmp.replace(target)


def page():
    e = html.escape
    every = guide.patches()[::-1]  # newest first
    modes = ''.join('<option value="%d"></option>' % i for i in range(8))  # renderTiles() labels them
    tiles = ''.join(
        '<h3 class="label">%s</h3><div class="tiles">%s</div>' % (e(g), ''.join(
            '<div class="tile" data-key="%s"><button class="pick" type="button" draggable="true">'
            '<b>%s</b><span>%s</span><span class="rate"></span></button>'
            '<select aria-label="Mode for %s"><option value="">Not on chip</option>%s</select></div>'
            % (e(p['key']), e(p['name']), e(p['kind']), e(p['name']), modes)
            for p in every if p['group'] == g))
        for g in guide.GROUPS)
    slots = ''.join(
        '<li class="slot" data-slot="%d" tabindex="0"><span class="label">Mode %d</span>'
        '<b class="slot-name"></b><span class="slot-kind"></span>'
        '<button class="clear" type="button" aria-label="Empty Mode %d">&times;</button></li>' % (i, i + 1, i + 1)
        for i in range(8))
    data = json.dumps({
        'patches': {p['key']: {'name': p['name'], 'kind': p['kind'],
                               'card': guide.card(p, None, 'shelved'),
                               'presets': [[n, guide.knob(r), guide.knob(t), guide.knob(a), guide.knob(m)]
                                           for n, r, a, t, m in p['presets']]}
                    for p in every},
        'clips': listen.clips(),
        'chip': guide.mode_order(),
        'notes': read_notes(),
    }).replace('</', '<\\/')
    head = guide.HEAD.replace('<meta name="claude:viewport-fit-sides" content="cover">\n', '')
    return (TEMPLATE.replace('{head}', head).replace('{recipe}', guide.RECIPE).replace('{slots}', slots)
            .replace('{tiles}', tiles).replace('{data}', data))


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, kind, body):
        self.send_response(code)
        self.send_header('Content-Type', kind)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        self.wfile.write(body)

    def answer(self, ok, message, log=()):
        self.reply(200, 'application/json', json.dumps({'ok': ok, 'message': message, 'log': list(log)}).encode())

    def do_GET(self):
        if self.headers.get('Host') not in HOSTS:
            return self.reply(403, 'text/plain', b'forbidden')
        if self.path == '/':
            self.reply(200, 'text/html; charset=utf-8', page().encode())
        elif self.path == '/guide.css':
            self.reply(200, 'text/css', Path('docs/guide.css').read_bytes())
        else:
            self.reply(404, 'text/plain', b'not found')

    def do_POST(self):
        # A JSON body needs a CORS preflight from any other origin, and this
        # server never answers one, so only its own page can post. The Host
        # check stops a rebound DNS name from posting as that page.
        if (self.path not in ('/flash', '/notes', '/listen') or self.headers.get('Host') not in HOSTS
                or self.headers.get('Content-Type') != 'application/json'):
            return self.reply(403, 'text/plain', b'forbidden')
        try:
            body = json.loads(self.rfile.read(int(self.headers.get('Content-Length', 0))))
        except ValueError:
            return self.answer(False, 'The request was not understood.')
        known = {p['key'] for p in guide.patches()}
        if self.path == '/notes':
            key, stars, note = body.get('key'), body.get('stars'), body.get('note')
            if (key not in known or type(stars) is not int or not 0 <= stars <= 5
                    or not isinstance(note, str) or len(note) > NOTE_MAX):
                return self.answer(False, 'Not saved: the note was not understood.')
            save_note(key, stars, note)
            return self.answer(True, 'Saved')
        if self.path == '/listen':
            key, clip, knobs = body.get('key'), body.get('clip'), body.get('knobs')
            if (key not in known or clip not in listen.clips() or not isinstance(knobs, list) or len(knobs) != 4
                    or not all(type(k) in (int, float) and 0 <= k <= 1 for k in knobs)):
                return self.answer(False, 'The clip was not understood.')
            try:
                wav = listen.render(key, clip, *knobs)
            except (ValueError, subprocess.CalledProcessError) as err:
                return self.answer(False, str(err))
            return self.reply(200, 'audio/wav', wav)
        keys = body.get('patches') if isinstance(body, dict) else None
        if not isinstance(keys, list) or len(keys) != 8 or not all(isinstance(k, str) and k in known for k in keys):
            return self.answer(False, 'Fill all eight slots first.')
        try:
            log = flash(keys)
        except FlashError as err:
            return self.answer(False, str(err))
        self.answer(True, 'Flashed and verified. Move the chip back to the pedal.', log)

    def log_message(self, *args):
        pass


TEMPLATE = '''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Arachnid</title>
<link rel="icon" href="data:,">
{head}<style>
main { max-width: 1120px; }
button { font: inherit; color: inherit; }
.tabs { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 4px; border-bottom: 3px solid var(--fg); }
.tabs [role="tab"] { min-height: 48px; padding: 6px 8px; border: 0; border-radius: 6px 6px 0 0; background: transparent; color: var(--muted); font: 800 1.35rem/1 var(--display); text-transform: uppercase; letter-spacing: 0.02em; cursor: pointer; }
.tabs [role="tab"][aria-selected="true"] { background: var(--fg); color: var(--bg); }
[role="tabpanel"] { display: grid; gap: 22px; }
[role="tabpanel"][hidden] { display: none; }
.cards { display: grid; gap: 18px; }
.bank { display: grid; gap: 14px; }
.bank-head { display: flex; flex-wrap: wrap; align-items: center; gap: 10px; }
.bank-head h2 { margin-right: auto; }
.btn { min-height: 44px; padding: 8px 16px; border: 2px solid var(--fg); border-radius: 6px; background: var(--face); font-weight: 700; cursor: pointer; }
.btn.primary { background: var(--fg); color: var(--bg); }
.btn.armed { background: var(--ink-7); border-color: var(--ink-7); color: #fff; }
.btn:disabled { opacity: 0.4; cursor: not-allowed; }
.btn:focus-visible, .close:focus-visible, .pick:focus-visible, .tile select:focus-visible, .slot:focus-visible, .clear:focus-visible, [role="tab"]:focus-visible, .star:focus-visible { outline: 3px solid var(--ink-5); outline-offset: 2px; }
.slots { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 10px; }
.slot { position: relative; min-height: 92px; min-width: 0; padding: 10px 34px 10px 12px; border: 2px dashed var(--line); border-radius: 6px; background: var(--face); display: grid; align-content: start; gap: 3px; }
.slot.filled { border-style: solid; border-color: var(--fg); cursor: grab; }
.slot.changed .label::after { content: " · new"; color: var(--ink-8); }
.slot.over { border-color: var(--ink-5); background: var(--dial); }
.slot-name { font-family: var(--display); font-size: 1.45rem; text-transform: uppercase; line-height: 1; overflow-wrap: anywhere; }
.slot:not(.filled) .slot-name::before { content: "Empty"; color: var(--muted); }
.slot-kind { font-size: 0.82rem; color: var(--muted); }
.clear, .close { position: absolute; top: 6px; right: 6px; width: 28px; height: 28px; border: 0; border-radius: 50%; background: transparent; color: var(--muted); font-size: 1.2rem; line-height: 1; cursor: pointer; }
.clear:hover, .close:hover { background: var(--dial); color: var(--fg); }
.slot:not(.filled) .clear { display: none; }
.status { min-height: 1.5em; font-weight: 700; }
.status.ok { color: var(--ink-1); }
.status.err { color: var(--ink-7); }
.log { margin: 0; padding: 10px 12px; border-radius: 6px; background: var(--face); border: 1px solid var(--line); font: 0.8rem/1.5 var(--mono); white-space: pre-wrap; overflow-wrap: anywhere; }
.library { display: grid; gap: 10px; border-radius: 8px; }
.library.over { outline: 3px dashed var(--ink-5); outline-offset: 6px; }
.hint { color: var(--muted); font-size: 0.92rem; }
.tiles { display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 8px; }
.library h3 { margin-top: 8px; }
.tile { display: grid; gap: 8px; align-content: start; min-width: 0; padding: 10px 12px; border: 1px solid var(--line); border-radius: 6px; background: var(--face); }
.tile.on { border-color: var(--fg); }
.pick { text-align: left; display: grid; gap: 2px; min-width: 0; padding: 0; border: 0; background: transparent; cursor: grab; }
.pick b { font-family: var(--display); font-size: 1.2rem; text-transform: uppercase; line-height: 1.05; }
.pick span { font-size: 0.78rem; color: var(--muted); }
.pick .rate { color: var(--ink-8); font-size: 0.9rem; letter-spacing: 1px; }
.tile select { width: 100%; min-height: 36px; padding: 4px 6px; border: 1px solid var(--line); border-radius: 4px; background: var(--bg); color: var(--fg); font: 0.85rem var(--body); cursor: pointer; }
.tile.on select { border-color: var(--fg); font-weight: 700; }
.sheet { width: min(760px, calc(100% - 32px)); max-width: none; max-height: calc(100% - 32px); padding: 0; border: 0; background: transparent; color: var(--fg); overflow: auto; overscroll-behavior: contain; }
.sheet::backdrop { background: rgb(0 0 0 / 0.6); }
.sheet .close { top: 10px; right: 10px; }
.sheet .head { padding-right: 28px; }
.rating { display: grid; gap: 6px; }
.stars { display: flex; flex-wrap: wrap; gap: 2px; }
.star { min-width: 40px; min-height: 40px; padding: 0; border: 0; border-radius: 6px; background: transparent; color: var(--line); font-size: 1.6rem; line-height: 1; cursor: pointer; }
.star.on { color: var(--ink-8); }
.rating textarea { width: 100%; box-sizing: border-box; min-height: 3.4em; padding: 8px 10px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); font: 0.95rem/1.45 var(--body); resize: vertical; }
.rating textarea:focus-visible { outline: 3px solid var(--ink-5); outline-offset: 1px; }
.saved { min-height: 1.1em; font: 0.72rem var(--mono); color: var(--muted); }
.listen { display: grid; gap: 10px; padding: 12px; border: 1px solid var(--line); border-radius: 6px; background: var(--face); }
.listen-row { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
.listen select { min-height: 36px; padding: 4px 6px; border: 1px solid var(--line); border-radius: 4px; background: var(--bg); color: var(--fg); font: 0.85rem var(--body); }
.btn.small { min-height: 36px; padding: 4px 10px; font-size: 0.85rem; }
.knobs { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 12px; }
.knobs label { display: grid; gap: 2px; min-width: 0; font-size: 0.85rem; font-weight: 700; }
.knobs input { width: 100%; accent-color: var(--fg); }
.knobs output { font: 0.75rem var(--mono); color: var(--muted); }
.listen audio { width: 100%; }
.listen select:focus-visible, .knobs input:focus-visible { outline: 3px solid var(--ink-5); outline-offset: 2px; }
@media (max-width: 820px) {
  .slots, .knobs { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .tabs [role="tab"] { font-size: 1.1rem; }
}
</style>
</head>
<body>
<main>
  <header>
    <span class="label">PedalPCB Arachnid · Spin FV-1 · 24LC32A</span>
    <h1>Arachnid</h1>
  </header>

  <nav class="tabs" role="tablist" aria-label="Views">
    <button role="tab" type="button" id="tab-flash" aria-controls="flash">Flash</button>
    <button role="tab" type="button" id="tab-chip" aria-controls="chip">On the chip</button>
  </nav>

  <section id="flash" role="tabpanel" aria-labelledby="tab-flash">
    <p class="lede">Put patches in the eight Mode slots, then flash. Put the EEPROM in the programmer first.</p>
    <section class="bank" aria-labelledby="bank-h">
      <div class="bank-head">
        <h2 id="bank-h">Slots</h2>
        <button class="btn" id="reset" type="button">Undo changes</button>
        <button class="btn primary" id="flash-btn" type="button">Flash chip</button>
      </div>
      <ol class="slots">{slots}</ol>
      <p class="status" id="status" role="status" aria-live="polite"></p>
      <pre class="log" id="log" hidden></pre>
    </section>
    <section class="library" id="library" aria-labelledby="lib-h">
      <h2 id="lib-h">Patches</h2>
      <p class="hint">Pick a Mode in a patch's menu, or drag the patch onto a slot. Drag a slot back here, or use its &times;, to empty it. Select a patch or a slot to read and rate it.</p>
      {tiles}
    </section>
  </section>

  <section id="chip" role="tabpanel" aria-labelledby="tab-chip" hidden>
    <p class="lede">The eight patches on the chip, in Mode order, as last flashed.</p>
{recipe}    <div class="cards" id="chip-cards"></div>
  </section>

  <dialog class="sheet" id="sheet" aria-label="About the patch">
    <button class="close" type="button" aria-label="Close">&times;</button>
  </dialog>
</main>
<script>
const DATA = {data};
const NOTES = DATA.notes;
const TABS = ['flash', 'chip'];
const slotEls = [...document.querySelectorAll('.slot')];
const tiles = [...document.querySelectorAll('.tile')];
const library = document.getElementById('library');
const sheet = document.getElementById('sheet');
const closeBtn = sheet.querySelector('.close');
const flashBtn = document.getElementById('flash-btn');
const resetBtn = document.getElementById('reset');
const statusEl = document.getElementById('status');
const logEl = document.getElementById('log');
let chip = DATA.chip.slice(0, 8);
while (chip.length < 8) chip.push(null);
let slots = chip.slice();
let armed = null;
let busy = false;
let clipChoice = Object.keys(DATA.clips)[0];
const saveTimers = {};

function name(key) { return DATA.patches[key] ? DATA.patches[key].name : key; }
function note(key) { return NOTES[key] || { stars: 0, note: '' }; }

// A card from the patch sheet, with its Mode badge when it is on the chip,
// and the rating and notes box under its title.
function cardEl(key) {
  const wrap = document.createElement('div');
  wrap.innerHTML = DATA.patches[key].card;
  const card = wrap.firstElementChild;
  const mode = chip.indexOf(key) + 1;
  if (mode) {
    card.classList.replace('shelved', 'p' + mode);
    const badge = card.querySelector('.mode');
    badge.textContent = mode;
    badge.setAttribute('aria-label', 'Mode position ' + mode);
  }
  const rating = ratingEl(key);
  card.querySelector('.head').after(rating);
  rating.after(listenEl(key));
  return card;
}

// A knob position from 0 to 1 as the clock hour it points at, 7:00 to 5:00.
function clock(p) {
  const h = 7 + 10 * p;
  if (Math.abs(h - 12) < 0.01) return 'noon';
  const hour = Math.floor(h);
  return ((hour - 1) % 12 + 1) + ':' + String(Math.round((h - hour) * 60)).padStart(2, '0');
}

function stopAudio() { document.querySelectorAll('audio').forEach(a => a.pause()); }

// Plays the chosen clip through the patch. The server renders it with the
// simulator, which takes about as long as the clip. Mix is applied after the
// patch, so a Mix change on the same settings plays at once.
function listenEl(key) {
  const box = document.createElement('div');
  box.className = 'listen';
  const head = document.createElement('span');
  head.className = 'label';
  head.textContent = 'Listen in the simulator';
  const row = document.createElement('div');
  row.className = 'listen-row';
  const menu = document.createElement('select');
  menu.setAttribute('aria-label', 'Clip for ' + name(key));
  Object.entries(DATA.clips).forEach(([id, label]) => menu.add(new Option(label, id)));
  menu.value = clipChoice;
  menu.addEventListener('change', () => { clipChoice = menu.value; });
  row.append(menu);
  const knobs = document.createElement('div');
  knobs.className = 'knobs';
  const inputs = ['Rate', 'Time', 'Amount', 'Mix'].map(label => {
    const wrap = document.createElement('label');
    const input = document.createElement('input');
    input.type = 'range';
    input.min = 0;
    input.max = 1;
    input.step = 0.05;
    const out = document.createElement('output');
    input.addEventListener('input', () => { out.textContent = clock(Number(input.value)); });
    wrap.append(label, input, out);
    knobs.append(wrap);
    return input;
  });
  function set(values) {
    inputs.forEach((input, i) => { input.value = values[i]; input.dispatchEvent(new Event('input')); });
  }
  DATA.patches[key].presets.forEach(([label, ...values]) => {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'btn small';
    b.textContent = label;
    b.addEventListener('click', () => set(values));
    row.append(b);
  });
  set(DATA.patches[key].presets[0].slice(1));
  const play = document.createElement('button');
  play.type = 'button';
  play.className = 'btn primary small';
  play.textContent = 'Play';
  const msg = document.createElement('span');
  msg.className = 'saved';
  msg.setAttribute('aria-live', 'polite');
  const audio = document.createElement('audio');
  audio.controls = true;
  audio.hidden = true;
  play.addEventListener('click', async () => {
    play.disabled = true;
    msg.textContent = 'Rendering. This takes about as long as the clip.';
    try {
      const r = await fetch('/listen', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ key, clip: menu.value, knobs: inputs.map(i => Number(i.value)) }) });
      if (r.headers.get('Content-Type') === 'audio/wav') {
        if (audio.src) URL.revokeObjectURL(audio.src);
        audio.src = URL.createObjectURL(await r.blob());
        audio.hidden = false;
        stopAudio();
        audio.play();
        msg.textContent = '';
      } else {
        msg.textContent = (await r.json()).message;
      }
    } catch (err) {
      msg.textContent = 'The flasher is not running. Start it again with make gui.';
    }
    play.disabled = false;
  });
  const go = document.createElement('div');
  go.className = 'listen-row';
  go.append(play, msg);
  box.append(head, row, knobs, go, audio);
  return box;
}

function ratingEl(key) {
  const box = document.createElement('div');
  box.className = 'rating';
  box.dataset.key = key;
  const stars = document.createElement('div');
  stars.className = 'stars';
  stars.setAttribute('role', 'radiogroup');
  stars.setAttribute('aria-label', 'Rating for ' + name(key));
  for (let n = 1; n <= 5; n++) {
    const star = document.createElement('button');
    star.type = 'button';
    star.className = 'star';
    star.dataset.n = n;
    star.textContent = '\\u2605';
    star.setAttribute('role', 'radio');
    star.setAttribute('aria-label', n + (n === 1 ? ' star' : ' stars'));
    star.addEventListener('click', () => rate(key, n));
    stars.append(star);
  }
  const text = document.createElement('textarea');
  text.rows = 2;
  text.maxLength = 2000;
  text.placeholder = 'Notes';
  text.setAttribute('aria-label', 'Notes on ' + name(key));
  text.value = note(key).note;
  text.addEventListener('input', () => {
    NOTES[key] = { stars: note(key).stars, note: text.value };
    save(key, 600);
  });
  const saved = document.createElement('span');
  saved.className = 'saved';
  saved.setAttribute('aria-live', 'polite');
  box.append(stars, text, saved);
  paintStars(box, key);
  return box;
}

function paintStars(box, key) {
  const stars = note(key).stars;
  box.querySelectorAll('.star').forEach(b => {
    const n = Number(b.dataset.n);
    b.classList.toggle('on', n <= stars);
    b.setAttribute('aria-checked', String(n === stars));
  });
}

// Selecting the rating a patch already has clears it.
function rate(key, n) {
  NOTES[key] = { stars: note(key).stars === n ? 0 : n, note: note(key).note };
  document.querySelectorAll('.rating[data-key="' + key + '"]').forEach(box => paintStars(box, key));
  renderTiles();
  save(key, 0);
}

function save(key, delay) {
  clearTimeout(saveTimers[key]);
  saveTimers[key] = setTimeout(async () => {
    let text;
    try {
      const r = await fetch('/notes', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ key, stars: note(key).stars, note: note(key).note }) });
      text = (await r.json()).message;
    } catch (err) {
      text = 'Not saved: the flasher is not running.';
    }
    document.querySelectorAll('.rating[data-key="' + key + '"] .saved').forEach(s => { s.textContent = text; });
  }, delay);
}

function showTab(tab) {
  if (!TABS.includes(tab)) tab = 'flash';
  stopAudio();
  TABS.forEach(t => {
    document.getElementById(t).hidden = t !== tab;
    document.getElementById('tab-' + t).setAttribute('aria-selected', String(t === tab));
  });
  if (tab === 'chip') document.getElementById('chip-cards').replaceChildren(...chip.filter(Boolean).map(cardEl));
  history.replaceState(null, '', '#' + tab);
}

// A patch's card opens over the page, so a long card scrolls on its own.
function show(key) {
  stopAudio();
  sheet.replaceChildren(closeBtn, cardEl(key));
  sheet.showModal();
  sheet.scrollTop = 0;
}

function disarm() {
  clearTimeout(armed);
  armed = null;
  flashBtn.classList.remove('armed');
  flashBtn.textContent = 'Flash chip';
}

// Each Mode in a patch's menu names the patch in that slot now.
function renderTiles() {
  const labels = slots.map((k, i) => (i + 1) + ' - ' + (k ? name(k) : 'Empty'));
  tiles.forEach(t => {
    const key = t.dataset.key;
    const i = slots.indexOf(key);
    const stars = note(key).stars;
    const menu = t.querySelector('select');
    labels.forEach((label, j) => { menu.options[j + 1].textContent = label; });
    t.classList.toggle('on', i >= 0);
    menu.value = i >= 0 ? String(i) : '';
    t.querySelector('.rate').textContent = '\\u2605'.repeat(stars);
    t.querySelector('.rate').setAttribute('aria-label', stars ? stars + ' of 5 stars' : '');
  });
}

function render() {
  slotEls.forEach((el, i) => {
    const key = slots[i];
    el.classList.toggle('filled', !!key);
    el.classList.toggle('changed', key !== chip[i]);
    el.draggable = !!key;
    el.querySelector('.slot-name').textContent = key ? name(key) : '';
    el.querySelector('.slot-kind').textContent = key ? DATA.patches[key].kind : 'Drop a patch here';
    el.setAttribute('aria-label', 'Mode ' + (i + 1) + ': ' + (key ? name(key) : 'empty'));
  });
  renderTiles();
  flashBtn.disabled = busy || !slots.every(Boolean);
  resetBtn.disabled = busy || slots.every((key, i) => key === chip[i]);
  disarm();
}

// A patch already in another slot swaps places with the one it replaces.
function place(i, key) {
  const j = slots.indexOf(key);
  if (j >= 0) slots[j] = slots[i];
  slots[i] = key;
  render();
}

function status(text, kind) {
  statusEl.textContent = text;
  statusEl.className = 'status ' + (kind || '');
}

function dragged(e) {
  const [kind, value] = e.dataTransfer.getData('text/plain').split(':');
  return { kind, value };
}

document.querySelectorAll('[role="tab"]').forEach(b => b.addEventListener('click', () => showTab(b.getAttribute('aria-controls'))));

tiles.forEach(t => {
  const key = t.dataset.key;
  const pick = t.querySelector('.pick');
  pick.addEventListener('dragstart', e => {
    e.dataTransfer.setData('text/plain', 'tile:' + key);
    e.dataTransfer.effectAllowed = 'move';
  });
  pick.addEventListener('click', () => show(key));
  t.querySelector('select').addEventListener('change', e => {
    if (e.target.value) return place(Number(e.target.value), key);
    slots[slots.indexOf(key)] = null;
    render();
  });
});

slotEls.forEach((el, i) => {
  el.addEventListener('dragstart', e => {
    if (!slots[i]) return e.preventDefault();
    e.dataTransfer.setData('text/plain', 'slot:' + i);
    e.dataTransfer.effectAllowed = 'move';
  });
  el.addEventListener('dragover', e => { e.preventDefault(); el.classList.add('over'); });
  el.addEventListener('dragleave', () => el.classList.remove('over'));
  el.addEventListener('drop', e => {
    e.preventDefault();
    e.stopPropagation();
    el.classList.remove('over');
    const d = dragged(e);
    if (d.kind === 'tile') place(i, d.value);
    if (d.kind === 'slot') {
      const j = Number(d.value);
      [slots[i], slots[j]] = [slots[j], slots[i]];
      render();
    }
  });
  el.addEventListener('click', e => {
    if (e.target.closest('.clear')) return;
    if (slots[i]) show(slots[i]);
  });
  el.addEventListener('keydown', e => {
    if (e.target !== el || (e.key !== 'Enter' && e.key !== ' ')) return;
    e.preventDefault();
    el.click();
  });
  el.querySelector('.clear').addEventListener('click', () => { slots[i] = null; render(); });
});

library.addEventListener('dragover', e => { e.preventDefault(); library.classList.add('over'); });
library.addEventListener('dragleave', e => { if (!library.contains(e.relatedTarget)) library.classList.remove('over'); });
library.addEventListener('drop', e => {
  e.preventDefault();
  library.classList.remove('over');
  const d = dragged(e);
  if (d.kind === 'slot') { slots[Number(d.value)] = null; render(); }
});

closeBtn.addEventListener('click', () => sheet.close());
sheet.addEventListener('close', stopAudio);
sheet.addEventListener('click', e => { if (e.target === sheet) sheet.close(); });

resetBtn.addEventListener('click', () => { slots = chip.slice(); status(''); render(); });

flashBtn.addEventListener('click', async () => {
  if (!armed) {
    flashBtn.classList.add('armed');
    flashBtn.textContent = 'Click again to flash';
    armed = setTimeout(disarm, 5000);
    return;
  }
  busy = true;
  render();
  status('Flashing. Leave the programmer plugged in.');
  logEl.hidden = true;
  try {
    const r = await fetch('/flash', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ patches: slots }) });
    const res = await r.json();
    if (res.ok) chip = slots.slice();
    status(res.message, res.ok ? 'ok' : 'err');
    logEl.textContent = res.log.join('\\n');
    logEl.hidden = !res.log.length;
  } catch (err) {
    status('The flasher is not running. Start it again with make gui.', 'err');
  }
  busy = false;
  render();
});

render();
showTab(location.hash.slice(1));
</script>
</body>
</html>
'''


def main():
    os.chdir(ROOT)
    server = HTTPServer(('127.0.0.1', PORT), Handler)
    url = 'http://localhost:%d/' % PORT
    print('The Arachnid site is running at %s. Stop it with Ctrl-C.' % url)
    if '--no-browser' not in sys.argv:
        webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == '__main__':
    main()
