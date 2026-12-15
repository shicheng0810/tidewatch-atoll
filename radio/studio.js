(() => {
  'use strict';
  const el = (id) => document.getElementById(id);
  const ui = el('studio'),
    form = el('ask'),
    input = el('question');
  const key = 'tidewatch-class';
  let local = location.hash.slice(1);
  let permit = '',
    launchAfterConsent = false;
  const rehearsal = () => models?.realtime;
  if (local) history.replaceState(null, '', '/');
  try {
    if (!local) local = sessionStorage.getItem(key);
    else sessionStorage.setItem(key, local);
  } catch {}
  const clock = () => performance.now();
  let board, models, pending, request, playback, stream, source, ear, capture, sound;
  let dispatch = '',
    closing = false,
    preparing = false,
    generation = 0,
    gate = 0;
  let previousSpeech = false,
    tail = 0,
    noteEnd = 0,
    lastTurn = 0,
    lastAck = 0;
  let sessions = 0,
    wantsRoom = false,
    stopped = false;
  let recent = [],
    talking = false,
    active = 0,
    silence = 0,
    floor = 0.002,
    signal = 0;
  const audience = () => {
    if (board?.room) {
      if (['dock', 'reflect'].includes(board.task)) return 'All hands';
      return 'Seat ' + (board.turn + 1) + ' of ' + board.people;
    }
    return rehearsal() ? 'Adults only' : 'Pixel · English';
  };
  const hearing = () => (rehearsal() ? (rehearsal().available ? 'realtime' : 'off') : models?.asr?.en);
  const mobileSpeech = () =>
    Boolean(
      navigator.mediaDevices?.getUserMedia &&
        window.AudioWorkletNode &&
        ['ready', 'cli', 'realtime'].includes(hearing()),
    );
  const ready = () => board?.active && board.ready && !['off', 'moving'].includes(board.task);
  const busy = () => Boolean(preparing || request || dispatch || playback || pending || closing);
  const speaking = () => Boolean(board?.speaking || playback);
  const sleep = (n) => new Promise((resolve) => setTimeout(resolve, n));

  for (let i = 1; i <= 10; i++) el('people').add(new Option(String(i), String(i)));

  // The optional mic check borrows this audio graph only at the local title
  // screen. It cannot enqueue an operation or enter a class.
  const canTest = () =>
    Boolean(
      board?.page === 'title' &&
        board.ready &&
        board.launch !== false &&
        !board.active &&
        !board.room &&
        !wantsRoom &&
        models &&
        !models.cloud &&
        !rehearsal() &&
        mobileSpeech(),
    );
  const probe = window.createMicCheck({ el, show, canTest, connect, dropMic, api, updateGate });
  const log = window.IslandLog;
  log.update();

  // Avoid repeated aria-live announcements on every gate / frame change.
  function show(id, value) {
    const element = el(id);
    if (element.textContent !== value) element.textContent = value;
  }
  function note(text, ms = 7000) {
    noteEnd = clock() + ms;
    show('line', text);
  }
  const labIdeas = [
    ['Sky only', 'Both clues'],
    ['Try ten nights', 'Try a hundred nights'],
    ['Add a dark night', 'Add a glow'],
    ['Old wind', 'Missing wind'],
  ];
  const compareQuestions = [
    'Compare both trips. Did the wind change, or did the sky change?',
    'Did both trips end with the same weather?',
    'Count both trips too. How many days match both clues now?',
    'How many days have we seen with that icy wind?',
  ];
  const reasonQuestions = [
    'How many nights match both clues?',
    'What else might happen next time?',
    'How could a short log with a perfect score fool us?',
    'Which wind is missing from the log?',
  ];
  // The wording depends only on the public question. Keep every answer
  // blank, even when the two microphone readings disagree about a reason.
  function restatement(current) {
    if (current?.scope === 'voyage' && current.task === 'freight')
      return 'Try “I choose ___ crates.” Choose from ' + current.loads.join(', ') + '.';
    if (current?.scope !== 'island' || current.task !== 'basis') return '';
    if (current.subject === 0) return 'Try “I counted ___ nights.”';
    if (current.subject === 3) return 'Try “We have no record of ___.”';
    return 'Try a different sentence. Say it in your own words.';
  }
  function hint() {
    if (!models) return 'Connecting to your classroom…';
    if (board?.page === 'title' && !board?.room) {
      if (rehearsal())
        return rehearsal().available
          ? 'Adults only. Audio goes to OpenAI. API charges apply. Typed play stays local.'
          : 'Rehearsal limit reached. You can still type.';
      if (hearing() === 'loading') return 'Warming up English speech. You can type or check reports now.';
      if (!mobileSpeech()) return 'Voice is unavailable. Choose Type to play.';
      if (log.hint()) return log.hint();
      return 'Speak English on green. No recordings are saved.';
    }
    if (!board?.active) return 'The mic is off. Keep playing or return to class.';
    if (!board.room) return 'Ask Pixel a question. Type or turn on the mic.';
    if (board.task === 'resume')
      return 'Paused. Say “Keep going” to resume. Choose Mic off to stop listening.';
    if (board.task === 'verify') return 'Did you mean “' + board.proposal + '”? Say “Yes” or “No”.';
    if (board.task === 'explain') return 'Give one reason in your own words. You can ask for an example.';
    if (board.task === 'revisit') return 'Think it over. Say “Ready” when you want to go on.';
    if (board.scope === 'island') {
      if (board.task === 'observe') return compareQuestions[board.subject];
      if (board.task === 'dock') return 'Teach your idea to a friend. Say “Return to port” to finish.';
      if (board.task === 'reflect') {
        const [a, b] = labIdeas[board.subject];
        return 'Try “' + a + '”, “' + b + '” or “Start over”. Say “Ready” to sail.';
      }
      if (
        board.task === 'basis' &&
        ['island_hear', 'island_wind_again', 'island_count_again', 'voice_conflict'].includes(board.caption)
      )
        return restatement(board) + ' Or say “I’m not sure”.';
      if (board.task === 'basis')
        return reasonQuestions[board.subject] + ' Say “Choose again” if Pixel misheard you.';
      return 'Tell Pixel your choice. You can ask for a hint or say “I’m not sure”.';
    }
    if (board.scope === 'voyage') {
      if (board.task === 'lane') return 'Say “Top”, “Middle” or “Bottom”.';
      if (board.task === 'leap') return 'Say “Jump” or “Stay low”.';
      if (board.task === 'collect')
        return board.style === 'signal' ? 'Say “Signal” or “Pass”.' : 'Say “Take it” or “Pass”.';
      if (board.task === 'freight' && board.caption === 'voice_crates_again') return restatement(board);
      if (board.task === 'freight') return 'How many crates? Choose from ' + board.loads.join(', ') + '.';
      if (board.task === 'tally') return 'Count only your part of the log. Say the number of days.';
      if (board.task === 'home') return 'Say “Return to port” to finish.';
      if (board.task === 'next') return 'Ask a question or say “Ready” to go on.';
      if (board.task === 'moving') return 'Watch the next marker. The boat will wait for you.';
    }
    if (board.task === 'flag') return 'Say “Left”, “Middle” or “Right”, or name both clues.';
    if (board.task === 'moving') return 'Watch where the boat docks.';
    if (board.task === 'continue') return 'Tell Pixel what you saw, or say “Keep sailing”.';
    if (board.task === 'lock') return 'All votes are in. Say “Ready”.';
    if (board.scope === 'linked' && board.phase === 'results') return 'Say “Sail again” or “Back to voyage”.';
    if (board.phase === 'results') return 'Say “Sail again” or “Return to port”.';
    if (board.phase === 'load') return 'Say “Box one”, “Deck three” or “Tow five”.';
    return 'Tell Pixel your idea or pick an option by number. You can also ask “Why?”';
  }
  function paint() {
    const idle = !board?.active;
    const title = board?.page === 'title' && !board?.room && board?.launch !== false;
    el('launch').hidden = !title;
    el('idle').hidden = title || !idle;
    form.hidden = idle;
    el('testAudio').hidden = !title || !models || !!models.cloud || !!rehearsal() || hearing() === 'off';
    el('testAudio').disabled = !canTest() || busy();
    el('runCheck').disabled = !probe.running && !canTest();
    if (probe.open) probe.draw(!!gate, talking, signal);
    el('join').disabled = probe.open || !models || busy() || !board?.ready || !mobileSpeech();
    el('silent').disabled = probe.open || !models || busy() || !board?.ready;
    el('showLog').disabled = el('group').disabled = el('course').disabled = el('people').disabled = busy();
    el('keys').hidden = !board?.room;
    el('mic').hidden = !!stream || !mobileSpeech();
    el('mic').disabled = busy();
    el('stop').hidden = !stream;
    el('skip').disabled = !(speaking() || request || pending);
    el('send').disabled = !ready() || busy();
    ui.classList.toggle('hearing', talking);
    show('who', audience());
    const [mode, text] = stopped
      ? ['error', 'Class closed']
      : preparing
        ? ['think', 'Connecting']
        : request || pending || dispatch
          ? ['think', 'Thinking']
          : title
            ? ['idle', 'Ready']
            : idle
              ? ['idle', 'Mic off']
              : speaking()
                ? ['speak', 'Pixel’s turn']
                : board.task === 'moving'
                  ? ['idle', 'At sea']
                  : !stream
                    ? ['idle', 'Type to play']
                    : !gate
                      ? ['waiting', 'Please wait']
                      : talking
                        ? ['open', 'Listening']
                        : board.task === 'resume'
                          ? ['open', 'Paused']
                          : ['open', 'Your turn'];
    if (ui.dataset.mode !== mode) ui.dataset.mode = mode;
    if (el('state').textContent !== text) el('state').textContent = text;
    if (clock() >= noteEnd) show('line', hint());
    el('localGuide').hidden = !!rehearsal();
    el('onlineGuide').hidden = !rehearsal();
    show('join', rehearsal() ? 'Rehearse' : 'Start voice');
    show('mic', rehearsal() ? 'Rehearse' : 'Mic on');
    if (rehearsal()) {
      const info = rehearsal();
      const label = info.model.endsWith('-mini') ? '2.1 mini' : '2.1';
      const cost = (info.partial ? 'Partial ' : '') + 'estimate $' + Number(info.estimate).toFixed(3);
      const progress = info.responses + '/' + info.limit + ' responses · ' + cost;
      show('network', 'OpenAI ' + label + ' · ' + progress);
      show('models', info.model + ' · ' + progress + '. Check OpenAI billing for the actual charge.');
      show('demoModel', info.model + ' · ' + progress);
    } else if (models) {
      el('network').textContent =
        (models.cloud ? 'DeepSeek · ' : 'Offline · ') +
        (models.voice === 'ready'
          ? 'Kokoro ready'
          : models.voice === 'loading'
            ? 'Warming up'
            : 'Recorded voice');
      el('models').textContent =
        (models.cloud
          ? 'DeepSeek receives task categories and possible actions only. No audio, names or transcripts are sent.'
          : 'This class uses no cloud models.') +
        ' Speech recognition ' +
        (hearing() || 'off') +
        ' · Intent ' +
        models.meaning +
        ' · Kokoro ' +
        models.voice +
        '.';
    }
  }
  async function api(path, body, { signal, bytes = false, audio = false, task = '', ticket = '' } = {}) {
    const response = await fetch('/api/' + path, {
      method: 'POST',
      credentials: 'omit',
      redirect: 'error',
      cache: 'no-store',
      headers: {
        'Content-Type': bytes ? 'application/octet-stream' : 'application/json',
        Authorization: 'Bearer ' + local,
        ...(task ? { 'X-Lesson-Task': task } : {}),
        ...(ticket ? { 'X-Rehearsal': ticket } : {}),
      },
      body: bytes ? body : JSON.stringify(body),
      keepalive: path === 'end',
      signal,
    });
    if (!response.ok) throw new Error('Classroom unavailable');
    return audio ? response.body.getReader() : response.json();
  }
  function wipe() {
    recent = [];
    silence = active = 0;
    talking = false;
    ui.classList.remove('hearing');
    signal = 0;
  }
  function blocked() {
    return !(
      stream &&
      !stopped &&
      mobileSpeech() &&
      !document.hidden &&
      !el('guide').open &&
      !el('record').open &&
      !el('consent').open &&
      (!rehearsal() || (rehearsal().available && !!permit)) &&
      !busy() &&
      (probe.open ? probe.listening : ready()) &&
      !speaking() &&
      clock() >= tail &&
      document.activeElement !== input
    );
  }
  function updateGate() {
    if (blocked()) {
      if (gate) {
        gate = 0;
        ear?.port.postMessage(0);
        wipe();
      }
    } else if (!gate && ear) {
      gate = ++generation;
      ear.port.postMessage(gate);
    }
    paint();
  }
  function queue(packet) {
    if (probe.open || probe.running || dispatch || board?.revision !== packet.revision) return false;
    dispatch = JSON.stringify(packet);
    lastAck = clock();
    updateGate();
    return true;
  }
  function operation(op, value = 0) {
    return { op, value, turn: board.turn, revision: board.revision };
  }
  function listen({ data }) {
    if (!gate || gate !== data.generation || blocked()) return;
    const x = data.pcm;
    let e = 0;
    for (const sample of x) e += sample * sample;
    const level = Math.sqrt(e / x.length) / 32768;
    const high = level > Math.max(talking ? 0.005 : 0.008, floor * (talking ? 1.8 : 3.2));
    signal = Math.min(level * 16, 1);
    if (!talking && !high) floor = 0.97 * floor + 0.03 * Math.min(level, 0.015);
    recent.push(x);
    if (!talking) {
      if (recent.length > 16) recent.shift();
      active = high ? active + 1 : Math.max(0, active - 1);
      if (active < 4) return;
      talking = true;
      silence = 0;
      paint();
      return;
    }
    if (high) {
      active++;
      silence = 0;
    } else silence++;
    if (silence < 24 && recent.length < 495) return;
    const ok = active >= 7;
    const raw = new Int16Array(recent.length * x.length);
    if (ok) recent.forEach((v, i) => raw.set(v, i * x.length));
    wipe();
    if (ok) {
      if (probe.open || probe.running) {
        probe.sample(raw, raw.length >= 495 * x.length);
        return;
      }
      if (raw.length >= 495 * x.length) {
        raw.fill(0);
        // A long burst may have crossed speakers or lost its final word.
        queue(operation('repair', 5));
        tail = clock() + 400;
        note('One choice at a time. Wait for green and try again.');
      } else transact(null, raw);
    }
  }
  function dropMic(reason = '') {
    sessions++;
    if (permit) {
      const value = permit;
      permit = '';
      api('end', {}, { ticket: value }).catch(() => {});
    }
    preparing = false;
    ear?.port.postMessage(0);
    if (ear) ear.port.onmessage = null;
    source?.disconnect();
    ear?.disconnect();
    stream?.getTracks().forEach((t) => t.stop());
    capture?.close().catch(() => {});
    capture = source = ear = stream = null;
    gate = 0;
    wipe();
    if (probe.running) probe.released(reason);
    else if (reason) note(reason, 5500);
    updateGate();
  }
  function wake() {
    if (!sound || sound.state === 'closed') sound = new AudioContext();
    if (sound.state === 'suspended') sound.resume().catch(() => {});
  }
  function consent(launch) {
    if (!rehearsal()) return connect(launch);
    if (!rehearsal().available || preparing || stream || el('consent').open) return;
    launchAfterConsent = launch;
    el('consent').returnValue = 'cancel';
    el('consent').showModal();
  }
  el('consent').onclose = () => {
    if (
      el('consent').returnValue === 'start' &&
      rehearsal()?.available &&
      !document.hidden &&
      document.hasFocus()
    )
      connect(launchAfterConsent);
  };
  async function connect(launch) {
    if (preparing || stream || !mobileSpeech() || (probe.open && (!probe.listening || launch))) return;
    const scene = board?.revision,
      current = ++sessions;
    let acquired;
    preparing = true;
    updateGate();
    try {
      if (!probe.open) wake();
      const cloud = rehearsal(),
        hz = cloud ? 24000 : 16000;
      capture = new AudioContext({ sampleRate: hz, latencyHint: 'interactive' });
      await capture.resume();
      await capture.audioWorklet.addModule('/ear.js');
      if (current !== sessions) return;
      if (cloud) {
        const info = await api(
          'rehearse',
          { consent: 'adult-demo', model: cloud.model },
          { signal: AbortSignal.timeout(4000) },
        );
        if (!info.permit) throw new Error();
        if (current !== sessions || !document.hasFocus() || document.hidden) {
          api('end', {}, { ticket: info.permit }).catch(() => {});
          if (current === sessions) dropMic();
          return;
        }
        permit = info.permit;
      }
      acquired = await navigator.mediaDevices.getUserMedia({
        video: false,
        audio: { channelCount: 1, echoCancellation: true, noiseSuppression: true, autoGainControl: true },
      });
      if (
        current !== sessions ||
        document.hidden ||
        !document.hasFocus() ||
        scene !== board?.revision ||
        el('guide').open
      ) {
        acquired.getTracks().forEach((t) => t.stop());
        if (current === sessions) dropMic('The scene changed. Mic off.');
        return;
      }
      stream = acquired;
      source = capture.createMediaStreamSource(stream);
      ear = new AudioWorkletNode(capture, 'tidewatch-ear', { processorOptions: { hz } });
      ear.port.onmessage = listen;
      source.connect(ear);
      ear.connect(capture.destination);
      for (const track of stream.getTracks())
        track.onended = () => {
          if (current === sessions) dropMic('Mic disconnected. You can keep typing.');
        };
      preparing = false;
      lastTurn = clock();
      floor = 0.002;
      noteEnd = 0;
      if (launch) begin();
      else {
        if (!probe.open) el('canvas').focus({ preventScroll: true });
        updateGate();
      }
    } catch (error) {
      if (current === sessions) {
        const hint =
          {
            NotAllowedError: 'Mic permission denied. Check browser and system settings.',
            NotFoundError: 'No microphone found. Connect one first.',
            NotReadableError: 'Mic unavailable. Check if another app is using it.',
          }[error?.name] || 'Voice did not start. Check your audio device and local classroom.';
        dropMic(hint + ' You can still type.');
      }
    }
  }
  function begin() {
    if (probe.open || board?.page !== 'title' || board.room) {
      dropMic();
      return;
    }
    wake();
    el('canvas').focus({ preventScroll: true });
    wantsRoom = true;
    tail = clock() + 400;
    queue(log.packet(el('course').value, Number(el('people').value), board.revision));
  }
  function cancel(clear = true) {
    request?.abort();
    request = null;
    pending = null;
    if (playback) {
      playback.abort();
      playback.sources.forEach((item) => {
        try {
          item.stop();
        } catch {}
      });
      playback = null;
    }
    if (clear) dispatch = '';
    tail = clock() + 300;
    updateGate();
  }

  // Keep the microphone authorization during one bounded, local restart.
  // Request stays busy, so no frames are accepted during warmup. An ASR
  // failure never reaches /ask and cannot mark a choice for this seat.
  async function restoreListening(op, captured) {
    const until = clock() + 14000,
      seat = captured.turn,
      session = sessions;
    if (models?.asr) models.asr.en = 'loading';
    note('Restarting speech. No answer was sent. Same seat, try again on green.', 15500);
    while (request === op && stream && sessions === session && clock() < until) {
      await check();
      if (request !== op || !stream || sessions !== session) return;
      if (hearing() === 'ready') {
        if (
          captured.room &&
          board.room &&
          board.turn === seat &&
          board.task === captured.task &&
          board.revision === captured.revision &&
          ready() &&
          captured.task !== 'resume'
        ) {
          queue(operation('repair', 1));
        }
        note('Voice is back. Same seat, please repeat your answer on green.', 6000);
        return;
      }
      if (hearing() !== 'loading') break;
      await sleep(500);
    }
    if (request === op && stream && sessions === session) {
      dropMic('Could not restart. Mic off. Keep your place and type to continue.');
    }
  }
  async function transact(text, raw) {
    if (!ready() || busy()) return;
    let alternative = '';
    const captured = board,
      op = new AbortController();
    const remains = () =>
      request === op && !op.signal.aborted && captured.revision === board.revision && ready();
    request = op;
    const deadline = setTimeout(() => op.abort(), rehearsal() ? 11000 : raw ? 13000 : 8500);
    updateGate();
    try {
      if (speaking()) queue({ action: 'stop', revision: captured.revision });
      let response;
      if (raw && rehearsal()) {
        const header = new TextEncoder().encode(JSON.stringify(captured));
        const block = new Uint8Array(4 + header.length + raw.byteLength);
        new DataView(block.buffer).setUint32(0, header.length, true);
        block.set(header, 4);
        block.set(new Uint8Array(raw.buffer, raw.byteOffset, raw.byteLength), 4 + header.length);
        try {
          if (!permit || !rehearsal().available) throw new Error();
          response = await api('rehearse/en', block, {
            bytes: true,
            signal: op.signal,
            ticket: permit,
          });
          if (response.silence) return;
        } finally {
          raw.fill(0);
          block.fill(0);
        }
      } else if (raw) {
        try {
          const result = await api('asr/en', raw, {
            bytes: true,
            signal: op.signal,
            task: captured.task === 'pick' && captured.phase === 'load' ? 'load' : captured.task || '',
          });
          if (result.recovery) {
            raw.fill(0);
            clearTimeout(deadline);
            if (request === op) await restoreListening(op, captured);
            return;
          }
          if (result.silence) {
            if (remains())
              note(restatement(captured) || 'I missed that. Same seat, try again on green.', 4300);
            return;
          }
          text = result.text;
          alternative = result.alternative || '';
        } finally {
          raw.fill(0);
        }
        if (!remains()) return;
      }
      if (!remains()) return;
      if (!response && !text) {
        if (captured.room && captured.task !== 'resume') queue(operation('repair', 1));
        note(restatement(captured) || 'I missed that. Wait for green and try again.');
        return;
      }
      lastTurn = clock();
      if (!response)
        response = await api('ask', { question: text, state: captured, alternative }, { signal: op.signal });
      if (!remains()) return;
      if (!response.packet) {
        note('Paused. Say “Keep going” to resume.');
        return;
      }
      const packet = response.packet;
      // The student's words stay off the shared screen. Display only the
      // interpreted decision, which is safe even after an adult hand-off.
      const msg = describe(packet, captured);
      note(msg, packet.op === 'choose' ? 4100 : 6100);
      if (packet.op === 'propose' || packet.op === 'suggest') noteEnd = 0;
      if (response.ticket && captured.voice && sound?.state === 'running') {
        pending = {
          ticket: response.ticket,
          words: response.say,
          revision: captured.revision + 1,
          created: clock(),
        };
      }
      if (dispatch) {
        for (let i = 0; dispatch && i < 30; i++) await sleep(25);
      }
      if (!remains() || !queue(packet)) pending = null;
    } catch {
      if (request === op) {
        if (rehearsal()) dropMic('Rehearsal disconnected. Mic off. You can still type your answer.');
        else note('No answer was sent. Please try again.');
      }
    } finally {
      clearTimeout(deadline);
      if (request === op) request = null;
      updateGate();
    }
  }
  function describe(packet, current) {
    const { op, value, action } = packet;
    const who = current.room ? 'Seat ' + (current.turn + 1) + ' · ' : '';
    if (op === 'repair' && value === 1 && current.task === 'freight') return who + restatement(current);
    if (op === 'repair' && value <= 1 && current.scope === 'island') {
      if (current.task === 'basis') return who + restatement(current);
      if (value === 1) return who + 'I missed that. Please try again on green.';
    }
    if (op === 'repair')
      return [
        'I heard two choices. Which one do you want?',
        'Try saying one choice again.',
        'More than one buoy fits. Tell me the wind or the sky too.',
        'No buoy matches those clues. Look again.',
        'Look back at the weather on that trip.',
        'One sentence at a time, please.',
      ][value];
    if (op === 'propose' || op === 'suggest') {
      noteEnd = 0;
      return who + 'Please check the choice on screen.';
    }
    if (op === 'verify') return who + (value ? 'Confirmed.' : 'Cancelled. It’s still your turn.');
    if (op === 'rethink') return who + 'Tell me your choice again.';
    if (op === 'notice') return who + 'I heard your observation.';
    if (op === 'proof') return who + 'I heard your reason.';
    if (op === 'unsure') return who + 'We can come back to that.';
    if (op === 'evidence') return who + 'Look at the log and listen to Pixel.';
    if (op === 'pause') return 'Paused. Say “Keep going” to resume.';
    if (op === 'resume') return 'Let’s keep sailing.';
    if (op === 'experiment')
      return 'Trying your idea · ' + (labIdeas[current.subject][value] || 'Start over');
    if (op === 'choose') {
      // Keep a shared projection neutral while others are still deciding.
      // The separate confirmation card stays available for uncertain speech.
      if (current.room && current.people > 1) return who + 'Choice received.';
      if (current.task === 'freight') return who + 'Crates on board · ' + current.loads[value];
      if (current.task === 'tally') return who + 'Days counted · ' + value;
      if (current.task === 'lane') return who + ['Top lane', 'Middle lane', 'Bottom lane'][value];
      if (current.task === 'leap') return who + ['Stay low', 'Jump'][value];
      if (current.task === 'collect')
        return who + (value ? (current.style === 'signal' ? 'Signal' : 'Take it') : 'Pass');
      if (current.scope === 'linked' && current.phase === 'results' && value === 1)
        return who + 'Back to voyage';
      const choices =
        current.task === 'flag'
          ? ['Left buoy A', 'Middle buoy B', 'Right buoy C']
          : current.phase === 'load'
            ? ['Box one', 'Deck three', 'Tow five']
            : current.phase === 'claim'
              ? ['A storm is certain', 'A storm is more likely', 'Both are equally likely']
              : current.phase === 'results'
                ? ['Sail again', 'Return to port']
                : [];
      return who + 'I heard “' + (choices[value] || 'Option ' + (value + 1)) + '”.';
    }
    if (op === 'advance') return who + 'Ready to go.';
    if (action === 'slow_repeat') return who + 'Repeating more slowly. It’s still your turn.';
    if (action?.startsWith('word_')) return who + 'Ask for an example, or take your turn.';
    if (action?.startsWith('example_')) return who + 'Back to your question. It’s still your turn.';
    if (action === 'guide_word') return who + 'Try a word from this lesson, or ask your teacher.';
    if (action === 'guide_english') return 'Let’s try that in English. It’s still your turn.';
    if (action === 'teacher') return 'We’ve paused. Please ask your teacher for help.';
    if (action === 'refocus') return 'Back to this task. It’s still your turn.';
    if (['ice', 'wind', 'thin', 'twins'].includes(action))
      return (
        'Let’s try ' +
        { ice: 'icy wind', wind: 'a different wind', thin: 'a small sample', twins: 'the same two clues' }[
          action
        ] +
        '.'
      );
    return who + 'Pixel is answering. You still get to choose.';
  }
  async function speak(message) {
    const op = (playback = new AbortController());
    op.words = message.words;
    op.revision = message.revision;
    op.sources = new Set();
    // Meter just Pixel's output for the lantern face. The microphone is a
    // separate graph. The scratch buffer stays local and dies with this line.
    op.meter = sound.createAnalyser();
    op.meter.fftSize = 1024;
    op.frame = new Float32Array(op.meter.fftSize);
    op.meter.connect(sound.destination);
    const firstTimer = setTimeout(() => op.abort(), rehearsal() ? 10500 : 4500);
    const limit = setTimeout(() => op.abort(), 24000);
    let r,
      remainder,
      at = 0,
      total = 0;
    try {
      r = await api('speak', { ticket: message.ticket }, { signal: op.signal, audio: true });
      if (op !== playback) return;
      note(message.words, 12000);
      while (true) {
        const { value, done } = await r.read();
        if (op !== playback) return;
        if (op.signal.aborted) throw new Error();
        if (done) break;
        clearTimeout(firstTimer);
        const count = value.length + (remainder === undefined ? 0 : 1);
        const data = new Uint8Array(count);
        if (remainder !== undefined) data[0] = remainder;
        data.set(value, count - value.length);
        remainder = count % 2 ? data[count - 1] : undefined;
        const samples = new Int16Array(data.buffer, 0, count >> 1);
        if (!samples.length) continue;
        if (total + samples.length > 480000) throw new Error();
        const piece = sound.createBuffer(1, samples.length, 24000);
        const wave = piece.getChannelData(0);
        for (let i = 0; i < samples.length; i++) wave[i] = samples[i] / 32768;
        const source = sound.createBufferSource();
        source.buffer = piece;
        const gain = sound.createGain();
        gain.gain.value = Math.max(0, Math.min(1, board.gain ?? 0.76));
        source.connect(gain);
        gain.connect(op.meter);
        op.sources.add(source);
        source.onended = () => {
          op.sources.delete(source);
          source.disconnect();
          gain.disconnect();
        };
        at = Math.max(sound.currentTime + (total ? 0.015 : 0.32), at);
        source.start(at);
        total += samples.length;
        at += piece.duration;
      }
      if (total < 6000 || remainder !== undefined) throw new Error();
      while (playback === op && op.sources.size && !op.signal.aborted) await sleep(32);
      if (op.signal.aborted) throw new Error();
    } catch {
      if (playback === op && board.revision === message.revision) {
        op.sources.forEach((n) => {
          try {
            n.stop();
          } catch {}
        });
        queue({ action: 'fallback', revision: board.revision });
        note('Using the recorded explanation.', 3800);
      }
    } finally {
      clearTimeout(limit);
      clearTimeout(firstTimer);
      op.meter.disconnect();
      if (op === playback) {
        playback = null;
        tail = clock() + 350;
        updateGate();
      }
      if (r) r.cancel().catch(() => {});
    }
  }
  let depart = false;
  window.TidewatchRadio = {
    away() {
      const old = depart;
      depart = false;
      return old;
    },
    get streaming() {
      return !!playback && playback.revision === board?.revision;
    },
    get words() {
      return this.streaming ? playback.words : '';
    },
    get busy() {
      return busy() || talking || document.activeElement === input || el('guide').open || el('record').open;
    },
    get light() {
      if (speaking()) return 2;
      if (busy()) return 3;
      return gate ? 1 : 0;
    },
    get level() {
      return signal;
    },
    get vocal() {
      if (!this.streaming || !playback?.meter) return 0;
      const frame = playback.frame;
      playback.meter.getFloatTimeDomainData(frame);
      let power = 0;
      for (const sample of frame) power += sample * sample;
      const rms = Math.sqrt(power / frame.length) / Math.max(0.1, board.gain ?? 0.76);
      return Math.max(0, Math.min(1, (Math.log10(1 + 65 * rms) - 0.13) * 1.09));
    },
    publish(encoded) {
      const previous = board;
      board = JSON.parse(encoded);
      if (board.findings) {
        log.collect(board.findings);
        delete board.findings;
      }
      if (previous?.room && !board.room) log.update();
      if (board.scope === 'island' && (previous?.task !== board.task || previous?.turn !== board.turn))
        noteEnd = 0;
      if (board.speaking || previousSpeech) tail = clock() + 320;
      previousSpeech = board.speaking;
      if (board.room) wantsRoom = false;
      if (playback && (board.voice === false || board.gain === 0)) cancel();
      if (previous?.revision !== board.revision || previous?.active !== board.active) {
        wipe();
        if (gate) {
          gate = 0;
          ear?.port.postMessage(0);
        }
        if ((playback && playback.revision !== board.revision) || request) cancel();
        if (pending && pending.revision !== board.revision) pending = null;
      }
      if (probe.running && (!canTest() || previous?.revision !== board.revision)) {
        dropMic('Classroom settings changed. Wait until ready and try again.');
      }
      if (!board.active && !wantsRoom && !probe.running) {
        if (stream) dropMic();
        if (playback || pending || request) cancel();
        if (previous?.active) {
          input.value = '';
          noteEnd = 0;
        }
      }
      if (!board.room) closing = false;
      updateGate();
    },
    take() {
      if (closing && board?.room) return JSON.stringify(operation('detach'));
      const output = dispatch;
      dispatch = '';
      return output;
    },
    useLive(revision) {
      if (!pending || revision !== pending.revision || !board?.voice || clock() - pending.created > 3500) {
        pending = null;
        return false;
      }
      const line = pending;
      pending = null;
      speak(line);
      updateGate();
      return true;
    },
  };
  let checkNumber = 0;
  async function check() {
    const currentCheck = ++checkNumber;
    const controller = new AbortController(),
      timer = setTimeout(() => controller.abort(), 3500);
    try {
      const nextModels = await api('status', {}, { signal: controller.signal });
      if (currentCheck !== checkNumber) return;
      models = nextModels;
      if (rehearsal() && !rehearsal().available && stream)
        dropMic('Rehearsal ended. Mic off. You can keep typing.');
      if (!rehearsal() && stream && hearing() === 'off')
        dropMic('Could not restart. Mic off. Keep your place and type to continue.');
      if (stopped) {
        stopped = false;
        noteEnd = 0;
      }
    } catch {
      if (currentCheck !== checkNumber) return;
      stopped = true;
      models = null;
      dropMic('Classroom disconnected. Reopen the local classroom.', 6000);
      cancel();
    } finally {
      clearTimeout(timer);
      updateGate();
    }
  }
  form.addEventListener('submit', (event) => {
    event.preventDefault();
    const text = input.value.trim();
    if (!text || !ready() || busy()) return;
    wake();
    input.value = '';
    el('canvas').focus({ preventScroll: true });
    transact(text);
  });
  for (const node of [ui, el('guide'), el('consent'), el('record'), el('soundCheck')]) {
    for (const type of [
      'keydown',
      'keypress',
      'keyup',
      'wheel',
      'mousedown',
      'mouseup',
      'touchstart',
      'touchend',
    ]) {
      node.addEventListener(type, (event) => event.stopPropagation());
    }
  }
  el('join').onclick = () => consent(true);
  el('silent').onclick = begin;
  for (const field of ['group', 'course', 'people'])
    el(field).onchange = () => {
      log.update();
      noteEnd = 0;
      paint();
    };
  el('showLog').onclick = () => {
    if (board?.room || board?.page !== 'title') return;
    dropMic();
    cancel();
    log.open();
  };
  el('record').onclose = () => {
    noteEnd = 0;
    updateGate();
  };
  el('mic').onclick = () => consent(false);
  el('stop').onclick = () => {
    dropMic('Mic off. You can keep typing.');
    if (request) cancel();
  };
  el('skip').onclick = () => {
    cancel();
    if (board?.active) queue({ revision: board.revision, action: 'stop' });
    note('Your turn.', 2500);
  };
  el('keys').onclick = () => {
    dropMic();
    cancel();
    closing = true;
    el('canvas').focus({ preventScroll: true });
  };
  el('detail').onclick = () => {
    dropMic();
    cancel();
    el('detail').setAttribute('aria-expanded', 'true');
    el('guide').showModal();
  };
  el('guide').onclose = () => {
    el('detail').setAttribute('aria-expanded', 'false');
    noteEnd = 0;
    updateGate();
  };
  function leave() {
    depart = true;
    if (el('consent').open) el('consent').close('cancel');
    if (stream || preparing) dropMic();
    cancel();
    input.value = '';
  }
  window.addEventListener('pagehide', leave);
  window.addEventListener('blur', () => {
    if (!preparing) leave();
  });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) leave();
  });
  document.addEventListener('focusin', updateGate);
  setInterval(() => {
    if (stream && clock() - lastTurn > 120000) dropMic('Mic off after two quiet minutes.');
    if (wantsRoom && clock() - lastAck > 6000) {
      wantsRoom = false;
      dropMic('Go back to the main menu and try starting class again.');
    }
    if (pending && clock() - pending.created > 4500) pending = null;
    if (dispatch && clock() - lastAck > 2600) dispatch = '';
    updateGate();
  }, 110);
  setInterval(check, 8000);
  check();
})();
