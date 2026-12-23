import * as THREE from 'three';
import type { TimePreset } from '../game/types';

interface LightKeyframe {
  t: number; // 0..1 cycle
  sky: number;
  fog: number;
  fogDensity: number;
  sunColor: number;
  sunIntensity: number;
  sunPos: [number, number, number];
  hemiSky: number;
  hemiGround: number;
  hemiIntensity: number;
  nightFactor: number;
}

const KEYFRAMES: LightKeyframe[] = [
  {
    // Morning (soft warm peach-blue)
    t: 0.0,
    sky: 0x9cd0f2,
    fog: 0xaad6ef,
    fogDensity: 0.011,
    sunColor: 0xffe4bd,
    sunIntensity: 1.95,
    sunPos: [18, 22, 16],
    hemiSky: 0xd6eeff,
    hemiGround: 0x5c7344,
    hemiIntensity: 1.05,
    nightFactor: 0.08,
  },
  {
    // Noon (crisp sunlit cerulean)
    t: 0.3,
    sky: 0x7ec0ee,
    fog: 0x9fd3f0,
    fogDensity: 0.009,
    sunColor: 0xfff7e6,
    sunIntensity: 2.35,
    sunPos: [12, 30, 14],
    hemiSky: 0xdff3ff,
    hemiGround: 0x628047,
    hemiIntensity: 1.15,
    nightFactor: 0.0,
  },
  {
    // Dusk (golden-amber HD-2D sunset)
    t: 0.62,
    sky: 0xd68963,
    fog: 0xc27b5c,
    fogDensity: 0.014,
    sunColor: 0xffa65e,
    sunIntensity: 1.8,
    sunPos: [-22, 11, 14],
    hemiSky: 0xffb98a,
    hemiGround: 0x4b3f4a,
    hemiIntensity: 0.85,
    nightFactor: 0.58,
  },
  {
    // Night (deep indigo moonlight where warm lanterns pop!)
    t: 0.84,
    sky: 0x162240,
    fog: 0x162340,
    fogDensity: 0.016,
    sunColor: 0x8eaee8,
    sunIntensity: 0.72,
    sunPos: [-14, 24, -10],
    hemiSky: 0x3b5894,
    hemiGround: 0x1c2538,
    hemiIntensity: 0.55,
    nightFactor: 1.0,
  },
  {
    // Wrap back to morning
    t: 1.0,
    sky: 0x9cd0f2,
    fog: 0xaad6ef,
    fogDensity: 0.011,
    sunColor: 0xffe4bd,
    sunIntensity: 1.95,
    sunPos: [18, 22, 16],
    hemiSky: 0xd6eeff,
    hemiGround: 0x5c7344,
    hemiIntensity: 1.05,
    nightFactor: 0.08,
  },
];

const PRESET_T: Record<TimePreset, number> = {
  day: 0.25,
  dusk: 0.62,
  night: 0.85,
};

export class DayNightLighting {
  public readonly sun: THREE.DirectionalLight;
  public readonly hemi: THREE.HemisphereLight;
  public readonly fog: THREE.FogExp2;

  private readonly scene: THREE.Scene;
  private cycleT = PRESET_T.day;
  private dayCount = 1;
  public autoCycle = false;
  public nightFactor = 0;

  private readonly cA = new THREE.Color();
  private readonly cB = new THREE.Color();
  private readonly outColor = new THREE.Color();

  constructor(scene: THREE.Scene) {
    this.scene = scene;

    this.sun = new THREE.DirectionalLight(0xfff4d9, 2.2);
    this.sun.castShadow = true;
    this.sun.shadow.mapSize.set(1024, 1024);
    this.sun.shadow.camera.near = 2;
    this.sun.shadow.camera.far = 65;
    this.sun.shadow.camera.left = -18;
    this.sun.shadow.camera.right = 18;
    this.sun.shadow.camera.top = 18;
    this.sun.shadow.camera.bottom = -18;
    this.sun.shadow.bias = -0.0005;
    this.sun.shadow.normalBias = 0.03;

    this.hemi = new THREE.HemisphereLight(0xdff3ff, 0x628047, 1.1);
    this.fog = new THREE.FogExp2(0x9fd3f0, 0.009);

    scene.fog = this.fog;
    scene.add(this.sun, this.hemi);

    this.applyAt(this.cycleT);
  }

  public setPreset(preset: TimePreset): void {
    this.cycleT = PRESET_T[preset];
    this.applyAt(this.cycleT);
  }

  public cyclePreset(): TimePreset {
    const current = this.getPreset();
    const next: TimePreset = current === 'day' ? 'dusk' : current === 'dusk' ? 'night' : 'day';
    this.setPreset(next);
    return next;
  }

  public getPreset(): TimePreset {
    if (this.nightFactor >= 0.8) return 'night';
    if (this.nightFactor >= 0.35) return 'dusk';
    return 'day';
  }

  public getDay(): number {
    return this.dayCount;
  }

  public getTimeLabel(): string {
    // Map cycleT to 06:00 -> 06:00 clock
    const totalHours = (6 + this.cycleT * 24) % 24;
    const h = Math.floor(totalHours);
    const m = Math.floor((totalHours - h) * 60);
    const period = this.nightFactor >= 0.8 ? '夜晚' : this.nightFactor >= 0.35 ? '黄昏' : '白天';
    return `${period} ${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
  }

  public update(dt: number): void {
    if (this.autoCycle) {
      this.cycleT += dt / 120; // ~120s full day
      if (this.cycleT >= 1) {
        this.cycleT -= 1;
        this.dayCount += 1;
      }
      this.applyAt(this.cycleT);
    }
  }

  private lerpColor(a: number, b: number, f: number): THREE.Color {
    this.cA.setHex(a);
    this.cB.setHex(b);
    return this.outColor.copy(this.cA).lerp(this.cB, f);
  }

  private applyAt(t: number): void {
    let k0 = KEYFRAMES[0];
    let k1 = KEYFRAMES[1];
    for (let i = 0; i < KEYFRAMES.length - 1; i += 1) {
      if (t >= KEYFRAMES[i].t && t <= KEYFRAMES[i + 1].t) {
        k0 = KEYFRAMES[i];
        k1 = KEYFRAMES[i + 1];
        break;
      }
    }
    const span = Math.max(0.0001, k1.t - k0.t);
    const f = (t - k0.t) / span;
    const smooth = f * f * (3 - 2 * f);

    const skyCol = this.lerpColor(k0.sky, k1.sky, smooth).clone();
    this.scene.background = skyCol;
    this.fog.color.copy(this.lerpColor(k0.fog, k1.fog, smooth));
    this.fog.density = k0.fogDensity + (k1.fogDensity - k0.fogDensity) * smooth;

    this.sun.color.copy(this.lerpColor(k0.sunColor, k1.sunColor, smooth));
    this.sun.intensity = k0.sunIntensity + (k1.sunIntensity - k0.sunIntensity) * smooth;
    this.sun.position.set(
      k0.sunPos[0] + (k1.sunPos[0] - k0.sunPos[0]) * smooth,
      k0.sunPos[1] + (k1.sunPos[1] - k0.sunPos[1]) * smooth,
      k0.sunPos[2] + (k1.sunPos[2] - k0.sunPos[2]) * smooth,
    );

    this.hemi.color.copy(this.lerpColor(k0.hemiSky, k1.hemiSky, smooth));
    this.hemi.groundColor.copy(this.lerpColor(k0.hemiGround, k1.hemiGround, smooth));
    this.hemi.intensity = k0.hemiIntensity + (k1.hemiIntensity - k0.hemiIntensity) * smooth;

    this.nightFactor = k0.nightFactor + (k1.nightFactor - k0.nightFactor) * smooth;
  }
}
