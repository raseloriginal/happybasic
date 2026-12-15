/* Instant Talk — admin side. Listen live to a partner / SR / DSR over WebRTC.
   The admin is the receiver: it makes the offer (recvonly), the app answers with its mic.
   Signaling rides on the realtime channels: admin -> app via POST /admin/instant-talk/signal,
   app -> admin via the /rt/admin event stream (event: rtc). */
(function () {
  const root = document.getElementById('instantTalkApp');
  if (!root) return;

  const signalUrl = root.dataset.signalUrl;
  const iceServers = JSON.parse(root.dataset.ice || '[]');
  const csrf = () => document.querySelector('meta[name="csrf-token"]')?.getAttribute('content') || '';

  const list = document.getElementById('talkList');
  const dock = document.getElementById('talkDock');
  const whoEl = document.getElementById('talkWho');
  const stateEl = document.getElementById('talkState');
  const barsEl = document.getElementById('talkBars');
  const audio = document.getElementById('talkAudio');
  const stopBtn = document.getElementById('talkStop');
  const muteBtn = document.getElementById('talkMuteSpk');
  const pingBtn = document.getElementById('talkPing');
  const search = document.getElementById('talkSearch');

  let pc = null;         // active RTCPeerConnection
  let call = null;       // id of the active call
  let peerId = 0;        // user id being called
  let pending = [];      // ICE candidates that arrived before the answer
  let ringTimer = null;
  let meter = null;      // { ctx, raf }

  // ---- signaling out (admin -> app) ----------------------------------------
  async function send(kind, extra) {
    try {
      await fetch(signalUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-CSRF-TOKEN': csrf() },
        body: JSON.stringify({ to: peerId, call, kind, ...extra }),
      });
    } catch (e) { /* network blip — realtime will retry the session on a new click */ }
  }

  function setState(text) { stateEl.textContent = text; }

  // ---- start / stop a call -------------------------------------------------
  async function startCall(id, name) {
    stopCall();
    peerId = id;
    call = Math.random().toString(36).slice(2) + Date.now().toString(36);
    pending = [];
    whoEl.textContent = name;
    setState('Ringing…');
    dock.hidden = false;
    markCalling(id);

    pc = new RTCPeerConnection({ iceServers });
    pc.addTransceiver('audio', { direction: 'recvonly' });
    pc.onicecandidate = (e) => { if (e.candidate) send('ice', { candidate: e.candidate }); };
    pc.ontrack = (e) => { audio.srcObject = e.streams[0]; startMeter(e.streams[0]); };
    pc.onconnectionstatechange = () => {
      if (!pc) return;
      const s = pc.connectionState;
      if (s === 'connected') { clearTimeout(ringTimer); setState('🔊 Listening'); dot(peerId, 'on'); }
      else if (s === 'failed') setState('Connection failed (needs TURN?)');
      else if (s === 'disconnected') setState('Reconnecting…');
    };

    const offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    await send('offer', { sdp: offer });

    ringTimer = setTimeout(() => {
      if (pc && pc.connectionState !== 'connected') setState('No answer — app closed or offline');
    }, 12000);
  }

  function stopCall() {
    clearTimeout(ringTimer);
    stopMeter();
    if (call && peerId) send('hangup', {});
    if (pc) { pc.onicecandidate = pc.ontrack = pc.onconnectionstatechange = null; pc.close(); }
    pc = null; call = null;
    audio.srcObject = null;
    dock.hidden = true;
    document.querySelectorAll('.talk-row.is-calling').forEach((r) => r.classList.remove('is-calling'));
    peerId = 0;
  }

  // ---- signaling in (app -> admin, via /rt/admin event: rtc) ---------------
  async function onSignal(msg) {
    if (!msg || !pc) return;
    if (msg.kind === 'pong') { dot(msg.from, 'on'); return; }
    if (String(msg.call) !== String(call) || Number(msg.from) !== Number(peerId)) return; // stale / other call
    try {
      if (msg.kind === 'answer' && msg.sdp) {
        await pc.setRemoteDescription(msg.sdp);
        for (const c of pending) { try { await pc.addIceCandidate(c); } catch (e) {} }
        pending = [];
      } else if (msg.kind === 'ice' && msg.candidate) {
        if (pc.remoteDescription) await pc.addIceCandidate(msg.candidate);
        else pending.push(msg.candidate);
      } else if (msg.kind === 'hangup') {
        setState('Ended on the phone'); stopCall();
      }
    } catch (e) { setState('Signal error'); }
  }

  // ---- presence: ping everyone, light up who replies -----------------------
  function markCalling(id) {
    document.querySelector(`.talk-row[data-id="${id}"]`)?.classList.add('is-calling');
  }
  function dot(id, cls) {
    const d = document.querySelector(`.talk-row[data-id="${id}"] .talk-dot`);
    if (d) { d.classList.remove('on', 'pending'); if (cls) d.classList.add(cls); }
  }
  async function pingAll() {
    document.querySelectorAll('.talk-dot').forEach((d) => { d.classList.remove('on'); d.classList.add('pending'); });
    peerId = 0; call = null; // ping is broadcast, not tied to a call
    try {
      await fetch(signalUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-CSRF-TOKEN': csrf() },
        body: JSON.stringify({ kind: 'ping' }),
      });
    } catch (e) {}
    setTimeout(() => document.querySelectorAll('.talk-dot.pending').forEach((d) => d.classList.remove('pending')), 4000);
  }

  // ---- audio level meter ---------------------------------------------------
  function startMeter(stream) {
    stopMeter();
    try {
      const ctx = new (window.AudioContext || window.webkitAudioContext)();
      const src = ctx.createMediaStreamSource(stream);
      const an = ctx.createAnalyser();
      an.fftSize = 64;
      src.connect(an);
      const buf = new Uint8Array(an.frequencyBinCount);
      const tick = () => {
        an.getByteFrequencyData(buf);
        const avg = buf.reduce((a, b) => a + b, 0) / buf.length;
        barsEl.style.setProperty('--lvl', Math.min(100, Math.round((avg / 160) * 100)) + '%');
        meter.raf = requestAnimationFrame(tick);
      };
      meter = { ctx, raf: requestAnimationFrame(tick) };
    } catch (e) {}
  }
  function stopMeter() {
    if (meter) { cancelAnimationFrame(meter.raf); meter.ctx.close(); meter = null; }
    barsEl?.style.setProperty('--lvl', '0%');
  }

  // ---- realtime stream -----------------------------------------------------
  function connectStream() {
    const es = new EventSource(root.dataset.rtUrl, { withCredentials: true });
    es.addEventListener('rtc', (e) => { try { onSignal(JSON.parse(e.data)); } catch (err) {} });
    es.onerror = () => { /* EventSource retries on its own */ };
  }

  // ---- wiring --------------------------------------------------------------
  list?.addEventListener('click', (e) => {
    const btn = e.target.closest('[data-mic]');
    if (!btn) return;
    const row = btn.closest('.talk-row');
    startCall(Number(row.dataset.id), row.querySelector('.talk-meta strong')?.textContent.trim() || 'Caller');
  });
  stopBtn?.addEventListener('click', stopCall);
  pingBtn?.addEventListener('click', pingAll);
  muteBtn?.addEventListener('click', () => {
    audio.muted = !audio.muted;
    muteBtn.textContent = audio.muted ? 'Unmute' : 'Mute';
  });
  search?.addEventListener('input', () => {
    const q = search.value.trim().toLowerCase();
    document.querySelectorAll('.talk-row').forEach((r) => {
      r.style.display = !q || (r.dataset.search || '').includes(q) ? '' : 'none';
    });
  });
  window.addEventListener('beforeunload', stopCall);

  connectStream();
})();
