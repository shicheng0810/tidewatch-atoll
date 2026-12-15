/* Fixed numeric marks, stored on this browser only when a teacher chooses A–D.
 * The temporary group disappears on reload. No names or free text enter a log.
 * This file is not part of the packet sent to either inference service. */
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const DAY = 86400000,
    KEEP = 12;
  const names = ['Wind Gap', 'Twin Beacons', 'Sun Shoal', 'Ice Reach'];
  const goals = [
    'Match wind and sky, then count.',
    'Can a forecast miss?',
    'Compare sample sizes.',
    'Spot a missing clue.',
  ];
  const probes = [
    'Change the wind and sky. Ask which nights still match.',
    'Could the next night turn out differently? Why?',
    'Add one night. Which log’s rate changes the most?',
    'Name a missing wind. How could we test it?',
  ];
  const memory = new Map(),
    unavailable = new Set();
  let active = null,
    history = [],
    currentKey = '',
    proposed = null,
    selection = '';
  const groupKey = () => $('group').value + '-' + $('people').value;
  const label = (key) => {
    const [group, count] = key.split('-');
    return (
      (group === 'temp' ? 'Guest' : 'Group ' + group) + ' · ' + count + (count === '1' ? ' seat' : ' seats')
    );
  };
  const saved = (key) => /^[ABCD]-(?:10|[1-9])$/.test(key);
  const path = (key) => 'tidewatch.islands.1.' + key;
  const bounded = (n, lo, hi) => Number.isInteger(n) && n >= lo && n <= hi;
  function schema(source, n) {
    if (
      !source ||
      source.v !== 1 ||
      !bounded(source.unit, 0, 3) ||
      !bounded(source.previous, -1, 3) ||
      !bounded(source.sequence, 0, 999999) ||
      typeof source.review !== 'boolean' ||
      (source.review && source.previous !== source.unit) ||
      !Array.isArray(source.seats) ||
      source.seats.length !== n ||
      !source.seats.every(
        (m) =>
          Array.isArray(m) &&
          m.length === 12 &&
          m.every((x, i) => (i % 3 === 2 ? bounded(x, 0, 1) : bounded(x, -1, 2))),
      )
    )
      return null;
    const { unit, previous, sequence, review } = source;
    const data = { v: 1, unit, previous, sequence, review, seats: source.seats.map((r) => r.slice()) };
    // Original readers and old reports only know the binary flag. The
    // optional detail separates word support from getting a puzzle clue.
    if (Object.hasOwn(source, 'wordHelp')) {
      const kinds = source.wordHelp;
      if (
        !Array.isArray(kinds) ||
        kinds.length !== n ||
        !kinds.every(
          (row, seat) =>
            Array.isArray(row) &&
            row.length === 4 &&
            row.every(
              (value, stage) =>
                bounded(value, 0, 2) && (value === 0 || data.seats[seat][3 * stage + 2] === 1),
            ),
        )
      )
        return null;
      data.wordHelp = kinds.map((row) => row.slice());
    }
    return data;
  }
  // The first retrieval comes at the start of a lesson. Time spent answering
  // must never promote an early practice attempt to a delayed review. Keep the
  // completion time for scheduling the next meeting. Older files lack started.
  function timedReport(sample, at, prior, started) {
    const row = { ...sample, at, prior };
    if (row.previous >= 0 && prior > 0 && bounded(started, prior, at)) row.started = started;
    return row;
  }
  const reviewGap = (row) => (row.started === undefined ? null : row.started - row.prior);
  function read(key) {
    if (!saved(key) || unavailable.has(key)) return memory.get(key) || [];
    try {
      const raw = localStorage.getItem(path(key));
      if (!raw) return [];
      if (raw.length > 16384) throw Error();
      const list = JSON.parse(raw);
      if (!Array.isArray(list) || list.length > KEEP) throw Error();
      const n = Number(key.split('-')[1]);
      return list.map((item) => {
        const sample = schema(item, n);
        if (!sample || !bounded(item.at, 1, 8640000000000000) || !bounded(item.prior, 0, item.at))
          throw Error();
        return timedReport(sample, item.at, item.prior, item.started);
      });
    } catch {
      unavailable.add(key);
      return memory.get(key) || [];
    }
  }
  function store(key, entries) {
    memory.set(key, entries);
    if (saved(key) && !unavailable.has(key)) {
      try {
        localStorage.setItem(path(key), JSON.stringify(entries));
      } catch {
        unavailable.add(key);
      }
    }
  }
  const title = (record) => names[record.unit] + (record.review ? ' · Review' : '');
  function plan(records, course, now) {
    const prior = new Map();
    for (const row of records) {
      prior.set(row.unit, row.at);
      if (row.previous >= 0) prior.set(row.previous, row.at);
    }
    const last = records[records.length - 1];
    const due = [...prior].filter(([, at]) => now - at >= DAY).sort((a, b) => a[1] - b[1]);
    const previous = due[0]?.[0] ?? (course === 'recall' && last ? last.unit : -1);
    return {
      unit: course === 'recall' ? -1 : Number(course.slice(-1)),
      previous,
      sequence: last ? (last.sequence + 1) % 1000000 : 0,
      prior: prior.get(previous) || 0,
    };
  }
  function update() {
    const course = $('course').value;
    const on = isIsland(course);
    const key = groupKey();
    selection = course;
    history = read(key);
    $('recall').disabled = !history.length;
    if (!history.length && course === 'recall') {
      $('course').value = 'unit0';
      selection = 'unit0';
    }
    proposed = plan(history, selection, Date.now());
    $('groupLabel').hidden = !on;
    $('showLog').hidden = !on;
    $('showLog').textContent = 'Reports' + (history.length ? ' · ' + history.length : '');
    currentKey = key;
  }
  function isIsland(course) {
    return /^(?:unit[0-3]|recall)$/.test(course);
  }
  function hint() {
    if (!isIsland(selection) || !proposed) return '';
    const { unit, previous, prior } = proposed;
    const message =
      previous >= 0
        ? (Date.now() - prior >= DAY ? 'Review due' : 'Practice') +
          ' · ' +
          names[previous] +
          (unit < 0 ? '. ' : ' first. ')
        : '';
    const where = !saved(currentKey)
      ? 'Guest reports clear on reload.'
      : unavailable.has(currentKey)
        ? 'Temporary only. Storage unavailable.'
        : 'Records stay here by seat.';
    return (message + (unit >= 0 ? goals[unit] : '') + ' ' + where).trim();
  }
  function packet(course, people, revision) {
    active = null;
    if (!isIsland(course)) return { op: course, value: people, revision };
    update();
    const { unit, previous, sequence, prior } = proposed;
    active = {
      key: currentKey,
      n: people,
      unit: unit < 0 ? previous : unit,
      previous,
      sequence,
      prior,
      started: Date.now(),
      review: unit < 0,
    };
    return { op: 'island', unit, previous, sequence, value: people, revision };
  }
  function collect(data) {
    if (!active) return;
    const sample = schema(data, active.n);
    if (!sample || !['previous', 'unit', 'sequence', 'review'].every((k) => sample[k] === active[k])) return;
    const { key, prior, sequence, started } = active;
    active = null; // Godot republishes every time the sound state changes.
    const records = read(key);
    const at = Date.now();
    if (records.length && records[records.length - 1].sequence === sequence) {
      // Another tab may have finished a class on this group in the meantime.
      unavailable.add(key);
    }
    const row = timedReport(sample, at, prior <= at ? prior : 0, started);
    store(key, [...records, row].slice(-KEEP));
    update();
  }
  const independent = (m, i) => m[i] === 1 && m[i + 1] === 1 && !m[i + 2];
  const mark = (value) => ['—', 'Check', 'Match', 'Unsure'][value + 1];
  function support(record, seat, i) {
    const m = record.seats[seat];
    if (m[i] === -1) return '—';
    if (!m[i + 2]) return 'No';
    return ['Yes', 'Word', 'Both'][record.wordHelp?.[seat]?.[i / 3] || 0];
  }
  function note(record, seat, i) {
    const type = support(record, seat, i);
    if (type === 'Yes') return ' · Hint';
    if (type === 'Word') return ' · Word help';
    if (type === 'Both') return ' · Word + hint';
    return '';
  }
  function pair(record, seat, i) {
    const m = record.seats[seat];
    if (m[i] === -1) return '—';
    return mark(m[i]) + ' / ' + mark(m[i + 1]) + note(record, seat, i);
  }
  function detail(record) {
    const report = $('results');
    report.replaceChildren();
    $('emptyLog').hidden = !!record;
    $('historyArea').hidden = !record;
    $('erase').disabled = !history.length && !unavailable.has(currentKey);
    $('saveCsv').disabled = !record;
    $('eraseCheck').hidden = true;
    if (!record) return;
    const first = record.review ? 9 : 3;
    const count = record.seats.filter((m) => independent(m, first)).length;
    const guided = record.seats.filter((m) => !independent(m, first) && m[6] === 1 && m[7] === 1).length;
    const gap = reviewGap(record);
    const timing =
      gap === null
        ? 'Review gap unknown. Retention untested.'
        : gap >= DAY
          ? 'Delayed review'
          : 'Practice only. Under 24 hours.';
    $('findings').textContent =
      names[record.unit] +
      ' · ' +
      goals[record.unit] +
      ' Independent choice and reason on the first try · ' +
      count +
      '. Both matched after practice · ' +
      guided +
      '. Still to check · ' +
      (record.seats.length - count - guided) +
      '.';
    $('nextProbe').textContent =
      'Ask next · ' +
      probes[record.unit] +
      (record.wordHelp
        ? ' Word = vocabulary help. Both = word help and a puzzle hint. Check the idea again in familiar words.'
        : '');
    $('reviewStatus').textContent =
      record.previous < 0
        ? 'No review this time. Try a fresh problem at least a day later.'
        : names[record.previous] +
          ' · ' +
          timing +
          ' · ' +
          record.seats.filter((m) => independent(m, 9)).length +
          ' / ' +
          record.seats.length +
          ' seats matched both parts unaided.';
    for (const [seat, m] of record.seats.entries()) {
      const row = report.insertRow();
      const action = independent(m, first)
        ? 'Try a new setting'
        : m[6] === 1 && m[7] === 1
          ? 'Retry tomorrow'
          : m[first] === 2 || m[first + 1] === 2
            ? 'Ask in person'
            : m[first] !== 1
              ? 'Revisit evidence'
              : 'Ask why';
      const cells = [
        seat + 1,
        mark(m[0]) + note(record, seat, 0),
        mark(m[3]),
        mark(m[4]),
        support(record, seat, 3),
        pair(record, seat, 6),
        pair(record, seat, 9),
        action,
      ];
      for (const item of cells) row.insertCell().textContent = String(item);
    }
  }
  // A prompt for the next conversation, not a permanent mastery badge.
  // A review embedded in a different lesson also restarts this island's clock.
  function renderMap(now) {
    const last = new Map();
    for (const r of history) {
      if (r.previous >= 0) last.set(r.previous, { r, offset: 9 });
      if (!r.review) last.set(r.unit, { r, offset: 3 });
    }
    document.querySelectorAll('#record .routeMap section').forEach((card, unit) => {
      let line = card.querySelector('small');
      if (!line) {
        line = document.createElement('small');
        card.append(line);
      }
      const latest = last.get(unit);
      const due = !!latest && now - latest.r.at >= DAY;
      card.classList.toggle('due', due);
      if (!latest) {
        line.textContent = 'No record';
        return;
      }
      const { r, offset } = latest;
      const total = r.seats.length;
      const count = r.seats.filter((m) => independent(m, offset)).length;
      const source = offset === 9 ? 'Latest review' : 'Latest new case';
      line.textContent = source + ' · Unaided ' + count + ' / ' + total + (due ? ' · Due' : '');
    });
  }
  function open() {
    update();
    const key = currentKey;
    $('groupTitle').textContent = label(key);
    $('storageNote').textContent = unavailable.has(key)
      ? 'Storage is unavailable or another tab is using this group. Only temporary records are shown.'
      : saved(key)
        ? 'This browser keeps the last 12 lessons for this group and seat count. Changing group, size or browser opens separate records.'
        : 'Guest reports disappear when you reload or close this page. Choose Group A to D before a lesson to review it next time.';
    renderMap(Date.now());
    const menu = $('histories');
    menu.replaceChildren();
    for (let i = history.length - 1; i >= 0; i--) {
      const r = history[i],
        date = new Date(r.at).toLocaleString('en-US', {
          month: 'short',
          day: 'numeric',
          hour: '2-digit',
          minute: '2-digit',
        });
      menu.add(new Option(date + ' · ' + title(r), String(i)));
    }
    detail(history[history.length - 1]);
    $('record').showModal();
  }
  function exportCsv() {
    const r = history[Number($('histories').value)];
    if (!r) return;
    const gap = reviewGap(r);
    const rows = [
      [
        'Group',
        'Seat',
        'Time',
        'Island',
        'Session',
        'First choice',
        'First hint',
        'New choice',
        'New reason',
        'New hint',
        'Retry choice',
        'Retry reason',
        'Retry hint',
        'Review island',
        'Review gap hours',
        'Review choice',
        'Review reason',
        'Review hint',
      ],
    ];
    for (const [i, m] of r.seats.entries())
      rows.push([
        currentKey,
        i + 1,
        new Date(r.at).toISOString(),
        names[r.unit],
        r.review ? 'Review' : 'Lesson',
        mark(m[0]),
        support(r, i, 0),
        mark(m[3]),
        mark(m[4]),
        support(r, i, 3),
        mark(m[6]),
        mark(m[7]),
        support(r, i, 6),
        names[r.previous] || '—',
        gap === null ? '—' : Math.floor(gap / 3600000),
        mark(m[9]),
        mark(m[10]),
        support(r, i, 9),
      ]);
    const url = URL.createObjectURL(
      new Blob(['\ufeff' + rows.map((cols) => cols.join(',')).join('\r\n') + '\r\n'], {
        type: 'text/csv;charset=utf-8',
      }),
    );
    const link = document.createElement('a');
    link.download = 'Tidewatch-' + currentKey + '-' + r.sequence + '.csv';
    link.href = url;
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1500);
  }
  $('histories').onchange = () => detail(history[Number($('histories').value)]);
  $('saveCsv').onclick = exportCsv;
  $('erase').onclick = () => {
    $('eraseCheck').hidden = false;
    $('eraseCancel').focus();
  };
  $('eraseCancel').onclick = () => {
    $('eraseCheck').hidden = true;
  };
  $('eraseYes').onclick = () => {
    if (currentKey !== groupKey()) return;
    if (saved(currentKey)) {
      try {
        localStorage.removeItem(path(currentKey));
        unavailable.delete(currentKey);
      } catch {
        $('storageNote').textContent = 'Local storage unavailable. Records were not cleared.';
        return;
      }
    }
    memory.delete(currentKey);
    $('record').close();
    update();
  };
  window.IslandLog = { hint, packet, collect, open, update };
})();
