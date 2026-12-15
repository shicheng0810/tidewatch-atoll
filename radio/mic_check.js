// Optional pre-class exercise. Runs only at the local title screen. The
// classroom owns one audio graph; this panel has no game controls or records.
window.createMicCheck = (controls) => {
  'use strict';
  const { el, show, canTest, connect, dropMic, api, updateGate } = controls;
  const dialog = el('soundCheck');
  const watch = el('micWatch');
  const rows = Array.from(el('testSentences').children);
  const run = el('runCheck');
  let running = false,
    phase = 'idle',
    step = 0,
    misses = 0,
    job,
    timer;
  let message = '';

  function display(state, text, line) {
    phase = state;
    if (watch.dataset.phase !== state) watch.dataset.phase = state;
    show('micState', text);
    show('checkResult', line);
    if (state !== 'open') el('energy').value = 0;
  }
  function highlight() {
    rows.forEach((row, i) => {
      row.classList.toggle('pass', i < step);
      row.classList.toggle('next', running && i === step);
      row.querySelector('.stamp').textContent = i < step ? '✓' : String(i + 1);
    });
  }
  function clear() {
    running = false;
    clearTimeout(timer);
    job?.abort();
    job = null;
    highlight();
    show('runCheck', 'Try again');
  }
  function finish(state, text, line) {
    if (!running) return;
    clear();
    display(state, text, line);
    dropMic();
  }
  function stop() {
    finish('idle', 'Mic off', 'Adjust the microphone or move closer, then try again.');
  }
  function limit(ms, reason) {
    clearTimeout(timer);
    timer = setTimeout(() => {
      finish('issue', 'Check stopped', reason);
    }, ms);
  }
  function present() {
    if (!canTest() || dialog.open) return;
    show('sayChoice', 'I choose number two.');
    show('sayHold', 'Pause the game.');
    step = 0;
    highlight();
    show('runCheck', 'Start check');
    display('idle', 'Mic off', 'Use your normal voice. The mic turns off after both lines.');
    dialog.showModal();
  }
  function start() {
    if (running) {
      stop();
      return;
    }
    if (!canTest() || !dialog.open) return;
    step = misses = 0;
    running = true;
    highlight();
    show('runCheck', 'Stop mic');
    message = 'The second line will light up after the first one.';
    display('preparing', 'Connecting', 'Allow microphone access if your browser asks.');
    limit(30000, 'Permission timed out. Check your browser’s microphone settings.');
    connect(false);
  }
  function draw(open, talking, level) {
    if (!running || !dialog.open || job) return;
    if (!open) {
      if (phase === 'open') display('wait', 'One moment', message);
      return;
    }
    if (phase !== 'open') {
      display('open', 'Read line ' + (step + 1), message);
      limit(18000, 'No complete sentence heard. Check mute and try again closer to the mic.');
    }
    show('micState', talking ? 'Listening to line ' + (step + 1) : 'Read line ' + (step + 1));
    const meter = el('energy');
    meter.value = Math.max(level, meter.value * 0.86);
  }
  async function sample(raw, tooLong) {
    if (!running || !dialog.open || job || !canTest()) {
      raw.fill(0);
      return;
    }
    if (tooLong) {
      raw.fill(0);
      finish('issue', 'Mic off · too much sound', 'Wait for a quiet moment. Read one line at a time.');
      return;
    }
    clearTimeout(timer);
    const current = new AbortController();
    job = current;
    const began = performance.now();
    display('waiting', 'Checking locally', 'Wait for green before the next line.');
    updateGate();
    limit(14000, 'Check timed out. Wait for speech to be ready or choose Type.');
    try {
      const response = await api('check/en', raw.buffer, { bytes: true, signal: current.signal });
      if (!running || job !== current || !dialog.open) return;
      const elapsed = Math.round(performance.now() - began);
      if (response.lamp === 'offline') {
        finish('issue', 'Speech is restarting', 'The mic is off. Wait for speech to be ready and try again.');
        return;
      }
      if (response.lamp === ['second', 'pause'][step]) {
        step++;
        highlight();
        if (step === 2) {
          finish(
            'done',
            'Both lines heard · mic off',
            'Ready for class. Check again if you move seats or the room gets noisy.',
          );
          return;
        }
        message = 'Heard option two in ' + elapsed + ' ms.';
      } else {
        misses++;
        if (misses >= 3) {
          finish(
            'issue',
            'Could not hear both lines · mic off',
            'Move the mic closer to the speaker and away from the loudspeakers, then try again.',
          );
          return;
        }
        message =
          response.lamp === 'unclear'
            ? 'I missed that. Move closer and repeat the highlighted line.'
            : 'That sounded like another action. Read the highlighted line again.';
      }
    } catch {
      if (job === current) finish('issue', 'Check failed', 'Mic off. Check local speech or choose Type.');
    } finally {
      raw.fill(0);
      if (job === current) {
        job = null;
        clearTimeout(timer);
        updateGate();
      }
    }
  }

  el('testAudio').onclick = present;
  run.onclick = start;
  dialog.addEventListener('cancel', stop);
  dialog.addEventListener('close', stop);
  el('closeCheck').addEventListener('click', stop);
  return {
    get open() {
      return dialog.open;
    },
    get running() {
      return running;
    },
    get listening() {
      return running && !job && dialog.open && canTest();
    },
    draw,
    sample,
    released(reason) {
      if (!running) return;
      clear();
      display('issue', 'Check stopped', reason || 'Mic off. Start again when you return.');
    },
  };
};
