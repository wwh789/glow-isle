import { GameApp } from './game/gameApp';
import { HudOverlay } from './ui/hud';
import './style.css';

const canvas = document.getElementById('game-canvas') as HTMLCanvasElement | null;
const hudRoot = document.getElementById('hud-root') as HTMLElement | null;

if (!canvas || !hudRoot) {
  throw new Error('Missing #game-canvas or #hud-root in index.html');
}

let hud: HudOverlay | null = null;

const app = new GameApp(
  canvas,
  (snap) => hud?.update(snap),
  (text, accent) => hud?.showToast(text, accent),
);

hud = new HudOverlay(hudRoot, app.getHudCallbacks());
hud.update(window.__GLOW_ISLE__!.getState());

window.addEventListener('beforeunload', () => {
  app.dispose();
});
