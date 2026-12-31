const TEAL = '#0D9488';
const INK = '#12312d';

// Coloured ground behind the captions, down to the bottom of the frame.
function ground(s, icon) {
  s.camera(s.short.drift({ zoom: 1.015 }));
  s.draw({ at: -1 }, (ctx) => {
    const { w, bottom } = s.full;
    const y = 1290;
    ctx.fillStyle = TEAL;
    ctx.beginPath();
    ctx.moveTo(-60, y + 60);
    ctx.quadraticCurveTo(w / 2, y - 70, w + 60, y + 60);
    ctx.lineTo(w + 60, bottom + 60);
    ctx.lineTo(-60, bottom + 60);
    ctx.fill();
  });
  s.icon(icon, { x: s.full.w / 2, y: 1500, size: 250, weight: 1.5, color: '#bfe8e2', at: -1, float: 6 });
}

function head(s, text, at = -1, opts = {}) {
  return s.text(text, { x: s.cx, y: s.safe.top + 66, size: 68, weight: 800, color: INK, maxWidth: s.safe.w, at, ...opts });
}

export default {
  hook(s) {
    ground(s, 'utensils');
    s.short.hook('Can I *eat* this?', { y: s.safe.top + 150, size: 116, width: 840 });
    s.icon('stethoscope', { x: s.cx - 230, y: 740, size: 210, color: 'teal', label: 'Diagnosis', labelSize: 52, at: -1 });
    s.annotate({ x: s.cx - 230, y: 906, w: 250, h: 30 }, { type: 'underline', color: 'teal', at: 'diagnosis' });
    s.icon('cooking-pot', { x: s.cx + 230, y: 740, size: 210, color: 'orange', label: 'Dinner', labelSize: 52, at: -1 });
    s.icon('circle-question-mark', { x: s.cx, y: 960, size: 130, color: 'red', at: '#ask' });
  },

  app(s) {
    ground(s, 'smartphone');
    const pick = s.time('#pick');
    const kid = s.time('#kidney');
    const tgt = s.time('#targets');
    s.image('assets/icon.png', { x: s.cx, y: 590, w: 300, radius: 66, at: 0, out: pick - 0.35 });
    s.text('NutraVision', { x: s.cx, y: 840, size: 112, weight: 800, color: INK, at: 0.1, out: pick - 0.35 });
    s.text('A food diary for health conditions', { x: s.cx, y: 950, size: 48, color: 'muted', at: 'diary', out: pick - 0.35 });
    head(s, 'Pick your *condition*', pick, { out: tgt - 0.3 });
    s.image('assets/15-onboarding-conditions.png', { x: s.cx, y: 735, w: 850, crop: [56, 925, 1094, 872], frame: 'card', at: pick, out: kid - 0.2 });
    s.image('assets/15-onboarding-conditions.png', { x: s.cx, y: 735, w: 850, crop: [56, 2110, 1094, 500], frame: 'card', at: kid, out: tgt - 0.3 });
    s.annotate({ x: s.cx, y: 518, w: 780, h: 150 }, { type: 'box', color: 'orange', padding: 6, at: 'type', out: s.time('high') - 0.3 });
    s.annotate({ x: s.cx, y: 964, w: 780, h: 150 }, { type: 'box', color: 'orange', padding: 6, at: 'high', out: kid - 0.2 });
    head(s, 'Get daily *targets*', tgt);
    s.image('assets/16-onboarding-targets.png', { x: s.cx, y: 735, w: 780, crop: [56, 495, 1094, 905], frame: 'card', at: tgt });
  },

  verdict(s) {
    ground(s, 'soup');
    head(s, 'Same soup, *different* answer', -1, { size: 58, y: s.safe.top + 50 });
    s.box('Soup: 900 mg sodium', { id: 'soup', x: s.cx, y: 455, w: 800, size: 52, h: 120, maxWidth: 860, at: '#soup' });
    const card = (y, who, verdict, color, at) => {
      s.box({ x: s.cx, y, w: 800, h: 200, fill: '#ffffff', stroke: color, width: 5, radius: 32, at });
      s.text(who, { x: s.cx, y: y - 45, size: 46, color: 'muted', at });
      s.text(verdict, { x: s.cx, y: y + 32, size: 66, weight: 800, color, at });
    };
    card(665, 'No condition', 'Good fit', '#15803d', '#good');
    card(890, 'High blood pressure', 'Not recommended', '#c62828', '#bad');
    s.text('High sodium: 60% of the daily limit', { x: s.cx, y: 1034, size: 46, weight: 700, color: INK, maxWidth: s.safe.w, at: '#why' });
  },

  log(s) {
    ground(s, 'plus');
    const bar = s.time('#barcode');
    const ph = s.time('#photo');
    head(s, 'Log it *your* way');
    s.image('assets/25-patient-food-search.png', { x: s.cx, y: 735, w: 800, crop: [20, 470, 1166, 960], frame: 'card', at: '#search', out: bar - 0.25 });
    s.icon('scan-barcode', { x: s.cx, y: 680, size: 380, color: 'teal', label: 'Scan the barcode', labelSize: 60, at: bar, out: ph - 0.25 });
    s.icon('camera', { x: s.cx, y: 640, size: 330, color: 'teal', label: 'Take a photo', labelSize: 60, at: ph });
    s.box('AI estimates the meal', { x: s.cx, y: 990, size: 50, h: 120, maxWidth: 860, color: 'orange', at: 'estimate' });
  },

  glasses(s) {
    ground(s, 'glasses');
    head(s, 'Log it by *voice*');
    s.icon('glasses', { x: s.cx, y: 495, size: 190, color: INK, at: '#glasses' });
    const { left, right } = s.safe;
    s.box('“Scan this”', { x: left + 210, y: 670, w: 400, size: 52, h: 120, maxWidth: 860, color: 'teal', at: 'scan' });
    s.box('Calories + verdict', { x: right - 280, y: 835, w: 540, size: 50, h: 120, maxWidth: 860, color: 'orange', at: '#hear' });
    s.box('“Add it”', { x: left + 210, y: 1000, w: 400, size: 52, h: 120, maxWidth: 860, color: 'teal', at: 'add' });
  },

  doctor(s) {
    ground(s, 'stethoscope');
    const list = s.time('#list');
    const send = s.time('#send');
    head(s, 'Keep your *doctor* in the loop', -1, { size: 54, y: s.safe.top + 40 });
    s.icon('user', { x: s.cx - 260, y: 690, size: 210, color: 'teal', label: 'You', labelSize: 56, id: 'you', at: -1, out: list - 0.25 });
    s.icon('stethoscope', { x: s.cx + 260, y: 690, size: 210, color: 'orange', label: 'Your doctor', labelSize: 56, id: 'doc', at: '#link', out: list - 0.25 });
    s.icon('circle-check', { x: s.cx, y: 690, size: 130, color: 'green', at: 'accept#1', out: list - 0.25 });
    s.image('assets/30-doctor-patients.png', { x: s.cx, y: 690, w: 760, crop: [56, 700, 1094, 885], frame: 'card', at: list, out: send - 0.25 });
    s.text('Demo patients', { x: s.cx, y: 1052, size: 40, color: 'muted', at: list, out: send - 0.25 });
    s.box('New sodium target', { x: s.cx, y: 650, w: 760, size: 64, h: 160, maxWidth: 860, color: 'orange', at: send });
    s.box('Accept', { x: s.cx - 195, y: 870, w: 360, size: 60, h: 130, maxWidth: 860, color: 'green', at: '#choose' });
    s.box('Decline', { x: s.cx + 195, y: 870, w: 360, size: 60, h: 130, maxWidth: 860, color: 'gray', at: s.time('#choose') + 0.35 });
  },

  end(s) {
    ground(s, 'leaf');
    s.image('assets/icon.png', { x: s.cx, y: 400, w: 220, radius: 56, at: -1 });
    s.text('NutraVision', { x: s.cx, y: 590, size: 108, weight: 800, color: INK, at: -1 });
    s.text('*Coming soon* to iPhone', { x: s.cx, y: 705, size: 60, weight: 700, color: INK, at: 'coming' });
    s.text('Not medical advice', { x: s.cx, y: 800, size: 46, color: 'muted', at: '#advice' });
    s.box('Follow for the launch', { x: s.cx, y: 955, w: 760, size: 60, h: 130, maxWidth: 860, color: 'teal', at: '#follow' });
  },
};
