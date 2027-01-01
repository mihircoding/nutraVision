// The app's screens at 402 x 874 points, drawn from the SwiftUI code (same words, order and colours).
// Real simulator screenshots are used where the repo has one: shot('15-…').
const real = (file) => `<img class="real" src="../nutravision-explainer/assets/${file}.png">`;
const i = (name, cls = '') => `<span class="ic ${cls}">${window.ICONS[name]}</span>`;

const status = `<div class="status"><b>9:41</b><span>${i('signal')}${i('wifi')}${i('battery-full')}</span></div>`;
const tabs = (on) => `<div class="tabs">${[['house', 'Dashboard'], ['book-open', 'Diary'], ['circle-plus', 'Add'],
  ['chart-line', 'Progress'], ['ellipsis', 'More']]
  .map(([icon, name]) => `<div class="tab ${name === on ? 'on' : ''}" data-id="tab${name}">${i(icon)}<small>${name}</small></div>`).join('')}</div>`;
const page = (title, body, { tab, back } = {}) => `${status}${back ? `<div class="back">${i('chevron-left')}</div>` : ''}
  <h1 class="${back ? 'low' : ''}">${title}</h1><div class="body ${back ? 'low' : ''}">${body}</div>${tab ? tabs(tab) : ''}`;
const sheet = (title, left, body, right = '') => `<div class="dim"></div><div class="sheet"><div class="bar"><span class="pill">${left}</span>
  <b>${title}</b><span class="pill" ${right ? '' : 'style="visibility:hidden"'} data-id="right">${right}</span></div>${body}</div>`;
const card = (rows) => `<div class="card">${rows.join('')}</div>`;
const row = (text, { id = '', right = '', chevron = true, cls = '' } = {}) =>
  `<div class="row ${cls}" data-id="${id}"><span>${text}</span><span class="r">${right}${chevron ? i('chevron-right', 'chev') : ''}</span></div>`;
const macro = (name, value, target, unit, warn = false) => {
  const over = warn && value > target;
  return `<div class="macro" data-id="${name}"><small>${name}</small><b class="${over ? 'bad' : ''}">${value} ${unit}</b>
    <div class="meter"><i class="${over ? 'badbg' : ''}" style="width:${Math.min(value / target, 1) * 100}%"></i></div><em>of ${target} ${unit}</em></div>`;
};
const badge = (level, text, why = '') => `<div class="badge ${level}"><b><u></u>${text}</b>${why ? `<span data-id="why-${level}">${why}</span>` : ''}</div>`;
const btn = (text, id = '', cls = '') => `<div class="btn ${cls}" data-id="${id}">${text}</div>`;
const camera = (inner) => `<div class="camera">${inner}</div>`;
const plate = `<div class="plate"><p class="rice"></p><p class="chicken"></p><p class="greens"></p></div>`;
const meal = [['Grilled chicken', 198, 120], ['White rice', 195, 150], ['Broccoli', 28, 80]];
const scanRows = meal.map(([name, kcal, g]) => `<div class="scan"><span><b>${name}</b><small>${kcal} kcal · high confidence</small></span>
  <span class="grams">${g}</span><small>g</small>${i('circle-x')}</div>`).join('');
const result = `${scanRows}<div class="scan total"><b>Total</b><b>421 kcal</b></div>${badge('good', 'Good fit')}`;

const listening = (said, reply, extra = '') => `${status}<div class="hands ${extra ? 'found' : ''}"><div class="top"><span class="link">Exit</span><span class="chip">${extra ? 'Add it or skip?' : 'Listening'}</span></div>
  ${camera(plate)}<p class="said" data-id="said">${said}</p><p class="mic">${i('mic')}Listening through iPhone</p>${reply ? `<p class="reply">${reply}</p>` : ''}
  ${extra ? `<div class="list">${scanRows}<div class="scan total"><b>Total</b><b>421 kcal</b></div></div>` : ''}<div class="three">${extra}${btn('Scan', 'scan', extra ? 'dark' : '')}</div></div>`;

const moreRows = ['Profile & Goals', 'Care Team', 'Weight history', 'Vitals', 'Symptoms', 'Visit summary', 'Reminders', 'Conditions',
  'Diet Plans', 'Apple Health'];
const more = page('More', card(['<div class="row who"><span><b>James Carter</b><small>james@nutravision.demo</small></span></div>'])
  + card(moreRows.map((name) => row(name, { id: name }))) + card([row('Privacy & data', { id: 'Privacy & data' })]), { tab: 'More' });
const addRows = [['mic', 'Hands-free scan'], ['camera', 'Photo scan'], ['scan-barcode', 'Barcode'], ['search', 'Search food'],
  ['zap', 'Quick add calories'], ['activity', 'Log exercise'], ['scale', 'Log weight']];
const toggle = (name, on, time = '') => `<div class="row"><span>${name}</span><span class="toggle ${on ? 'on' : ''}"></span></div>${time ? `<div class="row"><span>Time</span><span class="time">${time}</span></div>` : ''}`;

const dashboard = (sodium) => page('Dashboard', `<div class="ring"><svg viewBox="0 0 196 196"><circle cx="98" cy="98" r="90"/><circle class="v" cx="98" cy="98" r="90" pathLength="100"/></svg>
  <div data-id="left"><b>820</b><small>kcal remaining</small></div></div>${btn(`${i('mic')} Hands-free scan`, 'handsfree')}
  <div class="grid">${macro('Protein', 52, 87, 'g')}${macro('Carbs', 138, 265, 'g')}${macro('Fat', 31, 58, 'g')}${macro('Sat fat', 9, 13, 'g', true)}${macro('Sodium', sodium, 1500, 'mg', true)}
  <div class="macro"><small>Exercise</small><b>0 kcal</b><em>burned today</em></div></div>`, { tab: 'Dashboard' });

window.SCREENS = {
  intro: `<div class="intro"><img src="../nutravision-explainer/assets/icon.png"><h2>NutraVision</h2><p>How to use the app</p>
    <div class="note">These screens show a made-up demo account. Yours may look a little different.</div></div>`,
  conditions: real('15-onboarding-conditions'),
  targets: real('16-onboarding-targets'),
  search: real('25-patient-food-search'),
  vitals: real('28-patient-vitals'),
  more,
  moreEnd: more.replace('<div class="body ', '<div style="margin-top:-130px" class="body ').replace(/<h1.*?<\/h1>/, ''),
  dashboard: dashboard(1120),
  dashboardOver: dashboard(1640),
  add: status + sheet('Add', 'Close', card(addRows.map(([icon, name]) => `<div class="row tint" data-id="${name}"><span>${i(icon)}${name}</span></div>`))),
  barcode: status + sheet('Scan barcode', 'Cancel', `${camera(`<div class="pack"><b>Oat cereal</b><div class="code">${'<i></i>'.repeat(26)}</div></div>`)}
    <div class="type"><span>Or type the barcode number</span>${btn('Look up', '', 'small')}</div>`),
  photo: status + sheet('Photo scan', 'Cancel', `<div class="results">${result}<div class="scan total"><span>Meal</span><span class="link">Lunch</span></div>
    <div class="two">${btn('Skip', '', 'grey small')}${btn('Add', 'addMeal')}</div></div>`),
  camera: status + sheet('Photo scan', 'Cancel', camera(`${plate}<div class="shutter" data-id="shutter"></div>`).replace('camera', 'camera fullcam')),
  badges: `<div class="badges"><div class="bigbadge" data-id="good"><small>Apple</small>${badge('good', 'Good fit')}</div>
    <div class="bigbadge" data-id="mod"><small>Cheese sandwich</small>${badge('mod', 'OK in moderation', 'High saturated fat, 5 g')}</div>
    <div class="bigbadge" data-id="bad"><small>Canned soup</small>${badge('bad', 'Not recommended', 'High sodium, 900 mg, 60% of your daily limit')}</div></div>`,
  listen: listening('Say “scan this”', ''),
  heard: listening('“Scan this”', ''),
  confirm: listening('“Scan this”', '3 items, about 421 calories and 45 grams of protein. Good fit for your Hypertension plan. Say add it or skip.', btn('Skip', 'skip', 'grey') + btn('Add', 'addVoice')),
  added: listening('“Add it”', 'Added. 1531 of 1930 calories today.'),
  weight: status + sheet('Log weight', 'Cancel', card([`<div class="row"><span>Date</span><span class="time">Today</span></div>`,
    `<div class="row" data-id="kg"><span>Weight</span><span class="r"><b>211.6</b><span class="seg"><b>lb</b><span>kg</span></span></span></div>`]), 'Save'),
  reminders: page('Reminders', `<h3>Meals</h3>${card([toggle('Breakfast', true, '8:30 AM'), toggle('Lunch', false), toggle('Dinner', false)])}
    <h3>Readings</h3>${card([toggle('Blood pressure', true, '7:30 AM'), toggle('Blood sugar', false), toggle('Weight', false)])}`, { tab: 'More', back: true }),
  health: page('Apple Health', `${card(['<div class="row tint" data-id="connect"><span>Connect Apple Health</span></div>'])}
    <p class="foot">Imports workouts and weight, shows today's steps and active energy, and saves the food and weight you log to Apple Health.</p>`, { tab: 'More', back: true }),
  healthDone: page('Apple Health', `${card([`<div class="row tint"><span>${i('circle-check')}Connected</span></div>`, '<div class="row tint"><span>Sync now</span></div>'])}
    <p class="foot">Imports workouts and weight, shows today's steps and active energy, and saves the food and weight you log to Apple Health.</p>`, { tab: 'More', back: true }),
  careAsk: page('Care Team', `<h3>Pending requests</h3>${card([`<div class="row col"><b>Dr. Priya Shah</b><div class="two">${btn('Accept', 'accept', 'small')}${btn('Decline', '', 'grey small')}</div></div>`])}
    <h3>My doctors</h3>${card(['<div class="row soft"><span>No doctors yet</span></div>'])}`, { tab: 'More', back: true }),
  careDone: page('Care Team', `<h3>Pending requests</h3>${card(['<div class="row soft"><span>No pending requests</span></div>'])}
    <h3>My doctors</h3>${card([`<div class="row"><b>Dr. Priya Shah</b>${btn('Revoke', 'revoke', 'red small')}</div>`])}`, { tab: 'More', back: true }),
  privacy: page('Privacy & data', `<h3>More information</h3>${card(['Privacy policy', 'Support', 'Food data: Open Food Facts (ODbL)']
    .map((name) => `<div class="row" data-id="${name}"><span>${name}</span>${i('external-link', 'grey')}</div>`))}`, { tab: 'More', back: true }),
  end: `<div class="intro"><img src="../nutravision-explainer/assets/icon.png"><h2>NutraVision is not medical advice</h2>
    <p>Always talk to your doctor before you change your diet or treatment.</p></div>`,
};
