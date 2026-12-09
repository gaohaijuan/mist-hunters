// 占位音效（照样机 prototypes/hook-army 的 sfx：WebAudio 现合成，第一次触屏后才有声音）。正式音效以后换素材。
// 规则层的 sfx 事件已经按样机节流过（kill / hit / boom ……），这里只管发声。
import { SET } from './env';

type AC = { currentTime: number; sampleRate: number; destination: unknown; createOscillator(): any; createGain(): any; createBuffer(c: number, n: number, r: number): any; createBufferSource(): any; createBiquadFilter(): any; resume?(): void };
let ac: AC | null = null, noiseBuf: any = null;

export function audioOn(): void {
  if (ac) { try { ac.resume?.(); } catch { /* 忽略 */ } return; }
  try {
    const W = globalThis as any, C = W.AudioContext || W.webkitAudioContext; if (!C) return;
    ac = new C() as AC; noiseBuf = ac.createBuffer(1, ac.sampleRate * 0.4, ac.sampleRate);
    const d = noiseBuf.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / d.length);
  } catch { ac = null; }
}
function tone(f: number, dur: number, vol: number, type = 'triangle', slide = 0): void {
  if (!ac) return; const o = ac.createOscillator(), a = ac.createGain(), n = ac.currentTime;
  o.type = type; o.frequency.setValueAtTime(f, n); if (slide) o.frequency.exponentialRampToValueAtTime(f * slide, n + dur);
  a.gain.setValueAtTime(vol, n); a.gain.exponentialRampToValueAtTime(0.001, n + dur); o.connect(a).connect(ac.destination); o.start(n); o.stop(n + dur);
}
function noise(dur: number, vol: number, cut: number): void {
  if (!ac) return; const s = ac.createBufferSource(), f = ac.createBiquadFilter(), a = ac.createGain(), n = ac.currentTime;
  s.buffer = noiseBuf; f.type = 'lowpass'; f.frequency.value = cut; a.gain.setValueAtTime(vol, n); a.gain.exponentialRampToValueAtTime(0.001, n + dur);
  s.connect(f).connect(a).connect(ac.destination); s.start(n); s.stop(n + dur);
}
const later = (ms: number, fn: () => void): void => { setTimeout(fn, ms); };

/** combo：当前连杀数（击杀音调随连杀升高） */
export function sfx(k: string, a: number | string | undefined, combo: number, frame: number): void {
  if (!ac || !SET.sound) return;
  try {
    if (k === 'kill') tone(420 * Math.pow(1.06, Math.min(combo, 60) % 14), 0.07, 0.05, 'triangle', 1.5);
    else if (k === 'hit') noise(0.04, 0.03, a === 'frost' ? 5200 : a === 'storm' ? 3800 : a === 'fire' ? 1700 : 2600);
    else if (k === 'boom') { noise(0.18, 0.09, 900); tone(120, 0.14, 0.06, 'sine', 0.5); }
    else if (k === 'zap') { tone(1500, 0.09, 0.03, 'sawtooth', 0.3); noise(0.05, 0.03, 6000); }
    else if (k === 'ice') { tone(1900, 0.22, 0.04, 'sine', 1.6); noise(0.2, 0.05, 5000); }
    else if (k === 'pick') tone(1150 + 60 * (frame % 5), 0.05, 0.02, 'sine', 1.2);
    else if (k === 'hurt') tone(170, 0.16, 0.08, 'square', 0.6);
    else if (k === 'lvl') [523, 659, 784, 1047].forEach((f, i) => later(i * 70, () => tone(f, 0.16, 0.06, 'triangle')));
    else if (k === 'dash') { noise(0.12, 0.06, 3200); tone(480, 0.12, 0.03, 'sine', 2.2); }
    else if (k === 'hb') { tone(62, 0.12, 0.12, 'sine', 0.7); later(160, () => tone(56, 0.14, 0.09, 'sine', 0.7)); }
    else if (k === 'ann') { const m = typeof a === 'number' ? a : 1; tone(330 * m, 0.22, 0.07, 'triangle', 1.5); tone(495 * m, 0.3, 0.05, 'triangle', 1.34); }
    else if (k === 'burst') { noise(0.4, 0.2, 500); tone(70, 0.5, 0.16, 'sine', 0.4); tone(880, 0.5, 0.05, 'triangle', 2); }
  } catch { /* 声音出错不影响游戏 */ }
}
