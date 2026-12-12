// Short, original Web Audio voices. Unlock only on a user gesture.
// The mix has no dependency on or write access to the simulation.
export function soundscape() {
  let ctx, output, noise, lastHit = -1, enabled = true;
  try { enabled = localStorage.getItem('tribola.mute') !== 'yes'; } catch {}
  function unlock() {
    if (!enabled) return;
    const Audio = window.AudioContext || window.webkitAudioContext;
    if (!Audio) return;
    try {
      if (!ctx) {
        ctx = new Audio();
        output = ctx.createGain();
        output.gain.value = .52;
        output.connect(ctx.destination);
        noise = ctx.createBuffer(1,ctx.sampleRate,ctx.sampleRate);
        const samples = noise.getChannelData(0);
        for (let i=0;i<samples.length;i++) samples[i] = Math.random()*2-1;
      }
      if (ctx.state !== 'running') ctx.resume().catch(()=>{});
    } catch { ctx = null; }
  }
  function toggle() {
    enabled = !enabled;
    try { localStorage.setItem('tribola.mute',enabled?'no':'yes'); } catch {}
    unlock();
    if (ctx) output.gain.setTargetAtTime(enabled?.52:0,ctx.currentTime,.015);
    if (enabled) play('select');
  }
  function voice(hz, end, duration, level, delay=0, type='sine', attack=.009) {
    const at = ctx.currentTime + delay, gain = ctx.createGain();
    let source, signal;
    if (type === 'air') {
      source = ctx.createBufferSource();
      source.buffer = noise;
      signal = ctx.createBiquadFilter();
      signal.type='bandpass';
      signal.frequency.value=hz;
      signal.Q.value=1.6;
      source.connect(signal);
    } else {
      source = signal = ctx.createOscillator();
      source.type=type;
      source.frequency.setValueAtTime(hz,at);
      source.frequency.exponentialRampToValueAtTime(end,at+duration*.78);
    }
    gain.gain.setValueAtTime(.0001,at);
    gain.gain.exponentialRampToValueAtTime(level,at+attack);
    gain.gain.exponentialRampToValueAtTime(.0001,at+duration);
    signal.connect(gain);gain.connect(output);
    source.start(at);source.stop(at+duration+.01);
  }
  function play(key) {
    if (!ctx || !enabled || document.hidden) return;
    const drum = (vol,delay=0)=>{voice(183,54,.43,vol,delay);voice(790,300,.19,vol*.65,delay,'air')};
    const horn = (pitch,delay)=>{voice(pitch,pitch*.98,1.75,.28,delay,'triangle',.13);voice(pitch*1.5,pitch*1.47,1.55,.09,delay,'sine',.17)};
    switch (key) {
      case 'select': voice(710,520,.12,.08); voice(1400,600,.08,.08,0,'air'); break;
      case 'step': drum(.11); drum(.055,.15); break;
      case 'bend': drum(.23); drum(.16,.18); break;
      case 'signal': drum(.54); horn(196,0); horn(293.66,.27); break;
      case 'alert': voice(193,104,.82,.22,0,'triangle'); drum(.3); break;
      case 'salva': voice(2800,500,.38,.16,0,'air',.08); break;
      case 'hit':
        if (ctx.currentTime-lastHit < .19) return;
        lastHit=ctx.currentTime;
        drum(.26); voice(1450,1090,.28,.075); voice(3180,3180,.19,.26,0,'air'); break;
      case 'break': drum(.37); voice(392,392,1.3,.16,.03); voice(587,587,1.6,.12,.23); break;
      case 'exit': horn(164.8,0); break;
      case 'win': case 'loss': {
        const chord = key==='win'?[146.83,220,293.66,369.99,440]:[146.83,174.61,110,73.41];
        chord.forEach((f,i)=>voice(f,f,3.8,.24,i*.24,'triangle',.27));
        break;
      }
    }
  }
  return {get enabled(){return enabled}, unlock, toggle, play};
}
