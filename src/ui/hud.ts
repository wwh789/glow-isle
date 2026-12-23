import { MODEL_SHOWCASE_ITEMS } from '../models/modelCatalog';
import type { HudCallbacks } from '../game/gameApp';
import { HOTBAR_SLOTS, ITEM_META, type HudSnapshot, type ItemId, type TimePreset } from '../game/types';

const TIME_LABELS: Record<TimePreset, string> = {
  day: '☀ 白天',
  dusk: '🌅 黄昏',
  night: '🌙 夜晚',
};

export class HudOverlay {
  private readonly root: HTMLElement;
  private readonly callbacks: HudCallbacks;

  private readonly playLayer: HTMLElement;
  private readonly showcaseLayer: HTMLElement;
  private readonly toastContainer: HTMLElement;

  private readonly hpFill: HTMLElement;
  private readonly hpText: HTMLElement;
  private readonly dayText: HTMLElement;
  private readonly petBtn: HTMLButtonElement;
  private readonly petStatusEl: HTMLElement;
  private readonly timeBtn: HTMLButtonElement;
  private readonly autoTimeBtn: HTMLButtonElement;
  private readonly resourceEls = new Map<ItemId, HTMLElement>();
  private readonly hotbarEls = new Map<string, HTMLButtonElement>();
  private readonly helpPanel: HTMLElement;

  private readonly showcaseTitle: HTMLElement;
  private readonly showcaseCat: HTMLElement;
  private readonly showcaseDesc: HTMLElement;
  private readonly showcaseCounter: HTMLElement;
  private readonly showcaseLightBtn: HTMLButtonElement;
  private readonly showcasePills: HTMLButtonElement[] = [];

  private toastSeq = 0;

  constructor(root: HTMLElement, callbacks: HudCallbacks) {
    this.root = root;
    this.callbacks = callbacks;

    this.root.innerHTML = `
      <div class="hud-play">
        <div class="hud-top-left">
          <div class="hud-card brand-card">
            <div class="brand-row">
              <span class="brand-title">萤屿物语</span>
              <span class="brand-sub">GlowIsle · HD-2D</span>
            </div>
            <div class="hp-row">
              <span class="hp-label">HP</span>
              <div class="hp-bar"><div class="hp-fill"></div></div>
              <span class="hp-text">10/10</span>
            </div>
            <div class="day-text">第 1 天 · 白天 12:00</div>
          </div>

          <button class="hud-card pet-card" type="button" data-action="toggle-pet">
            <div class="pet-top">
              <span class="pet-badge">💧 露珠史莱姆</span>
              <span class="pet-key">[Q] 切换</span>
            </div>
            <div class="pet-status">随行护卫中</div>
          </button>
        </div>

        <div class="hud-top-right">
          <button class="hud-btn" type="button" data-action="cycle-time">☀ 白天 [T]</button>
          <button class="hud-btn icon-btn" type="button" data-action="auto-time" title="自动昼夜流转">⏱</button>
          <button class="hud-btn primary-btn" type="button" data-action="open-showcase">🧱 模型图鉴 [M]</button>
          <button class="hud-btn icon-btn" type="button" data-action="toggle-help" title="操作说明">?</button>
        </div>

        <div class="hud-resources hud-card"></div>

        <div class="hud-hotbar"></div>

        <div class="hud-help hud-card">
          <div class="help-title">操作说明</div>
          <div class="help-line"><kbd>WASD</kbd> 移动 · <kbd>Space</kbd> 跳跃</div>
          <div class="help-line"><kbd>左键</kbd> 使用工具 / 挥剑 / 耕种</div>
          <div class="help-line"><kbd>右键 / E</kbd> 收获成熟萝卜 / 抚摸宠物</div>
          <div class="help-line"><kbd>1-5</kbd> 切换快捷栏 · <kbd>滚轮</kbd> 缩放视野</div>
          <div class="help-line"><kbd>Q</kbd> 宠物作战/种田 · <kbd>T</kbd> 昼夜切换</div>
          <div class="help-line"><kbd>M</kbd> 3D 模型图鉴展台</div>
        </div>
      </div>

      <div class="hud-showcase hidden">
        <div class="showcase-top">
          <div class="hud-card showcase-info">
            <div class="showcase-cat">建筑 · 中心家园</div>
            <div class="showcase-title">晨露农舍小屋</div>
            <div class="showcase-desc">描述</div>
          </div>
          <div class="showcase-actions">
            <button class="hud-btn" type="button" data-action="showcase-light">☀ 白天灯光 [T]</button>
            <button class="hud-btn primary-btn" type="button" data-action="close-showcase">返回岛屿场景 [M]</button>
          </div>
        </div>

        <div class="showcase-bottom">
          <div class="showcase-nav">
            <button class="hud-btn" type="button" data-action="showcase-prev">← 上一个</button>
            <span class="showcase-counter">1 / 16</span>
            <button class="hud-btn" type="button" data-action="showcase-next">下一个 →</button>
          </div>
          <div class="showcase-pills"></div>
          <div class="showcase-hint">拖拽旋转视角 · 滚轮缩放 · 方向键切换模型</div>
        </div>
      </div>

      <div class="toast-container"></div>
    `;

    this.playLayer = this.root.querySelector('.hud-play')!;
    this.showcaseLayer = this.root.querySelector('.hud-showcase')!;
    this.toastContainer = this.root.querySelector('.toast-container')!;

    this.hpFill = this.root.querySelector('.hp-fill')!;
    this.hpText = this.root.querySelector('.hp-text')!;
    this.dayText = this.root.querySelector('.day-text')!;
    this.petBtn = this.root.querySelector('[data-action="toggle-pet"]')!;
    this.petStatusEl = this.root.querySelector('.pet-status')!;
    this.timeBtn = this.root.querySelector('[data-action="cycle-time"]')!;
    this.autoTimeBtn = this.root.querySelector('[data-action="auto-time"]')!;
    this.helpPanel = this.root.querySelector('.hud-help')!;

    this.showcaseTitle = this.root.querySelector('.showcase-title')!;
    this.showcaseCat = this.root.querySelector('.showcase-cat')!;
    this.showcaseDesc = this.root.querySelector('.showcase-desc')!;
    this.showcaseCounter = this.root.querySelector('.showcase-counter')!;
    this.showcaseLightBtn = this.root.querySelector('[data-action="showcase-light"]')!;

    // Populate resource counters
    const resContainer = this.root.querySelector('.hud-resources')!;
    const order: ItemId[] = [
      'wood',
      'stone',
      'copper',
      'crystal',
      'slime_gel',
      'glow_radish',
      'radish_seed',
    ];
    for (const id of order) {
      const meta = ITEM_META[id];
      const chip = document.createElement('div');
      chip.className = 'res-chip';
      chip.innerHTML = `<span class="res-icon">${meta.icon}</span><span class="res-name">${meta.label}</span><strong class="res-val">0</strong>`;
      resContainer.appendChild(chip);
      this.resourceEls.set(id, chip.querySelector('.res-val')!);
    }

    // Populate hotbar
    const hbContainer = this.root.querySelector('.hud-hotbar')!;
    for (const slot of HOTBAR_SLOTS) {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'hotbar-slot';
      btn.title = slot.desc;
      btn.innerHTML = `<span class="slot-key">${slot.key}</span><span class="slot-icon">${slot.icon}</span><span class="slot-label">${slot.label}</span>`;
      btn.addEventListener('click', () => this.callbacks.onSelectTool(slot.id));
      hbContainer.appendChild(btn);
      this.hotbarEls.set(slot.id, btn);
    }

    // Populate showcase quick selector pills
    const pillsContainer = this.root.querySelector('.showcase-pills')!;
    MODEL_SHOWCASE_ITEMS.forEach((item, idx) => {
      const pill = document.createElement('button');
      pill.type = 'button';
      pill.className = 'showcase-pill';
      pill.textContent = item.name;
      pill.addEventListener('click', () => this.callbacks.onShowcaseSelect(idx));
      pillsContainer.appendChild(pill);
      this.showcasePills.push(pill);
    });

    // Bind top/showcase actions
    this.petBtn.addEventListener('click', () => this.callbacks.onTogglePetMode());
    this.timeBtn.addEventListener('click', () => this.callbacks.onCycleTime());
    this.autoTimeBtn.addEventListener('click', () => this.callbacks.onToggleAutoCycle());
    this.root
      .querySelector('[data-action="open-showcase"]')!
      .addEventListener('click', () => this.callbacks.onToggleShowcase());
    this.root
      .querySelector('[data-action="close-showcase"]')!
      .addEventListener('click', () => this.callbacks.onToggleShowcase());
    this.root
      .querySelector('[data-action="toggle-help"]')!
      .addEventListener('click', () => this.helpPanel.classList.toggle('collapsed'));
    this.root
      .querySelector('[data-action="showcase-prev"]')!
      .addEventListener('click', () => this.callbacks.onShowcaseStep(-1));
    this.root
      .querySelector('[data-action="showcase-next"]')!
      .addEventListener('click', () => this.callbacks.onShowcaseStep(1));
    this.showcaseLightBtn.addEventListener('click', () => this.callbacks.onShowcaseLight());
  }

  public update(snap: HudSnapshot): void {
    const isShowcase = snap.gameMode === 'showcase';
    this.playLayer.classList.toggle('hidden', isShowcase);
    this.showcaseLayer.classList.toggle('hidden', !isShowcase);

    // HP & Clock
    const pct = Math.max(0, Math.min(100, (snap.hp / snap.maxHp) * 100));
    this.hpFill.style.width = `${pct}%`;
    this.hpText.textContent = `${snap.hp}/${snap.maxHp}`;
    this.dayText.textContent = `第 ${snap.day} 天 · ${snap.timeOfDayLabel}`;

    // Pet status
    const badge = this.petBtn.querySelector('.pet-badge')!;
    badge.textContent =
      snap.petMode === 'combat' ? '⚔ 露珠史莱姆 · 作战' : '🌱 露珠史莱姆 · 种田';
    this.petBtn.classList.toggle('farm-mode', snap.petMode === 'farm');
    this.petStatusEl.textContent = snap.petStatus;

    // Time buttons
    this.timeBtn.textContent = `${TIME_LABELS[snap.timePreset]} [T]`;
    this.autoTimeBtn.classList.toggle('active', snap.autoCycle);

    // Resources
    for (const [id, el] of this.resourceEls.entries()) {
      el.textContent = String(snap.inventory[id]);
    }

    // Hotbar active slot
    for (const [id, btn] of this.hotbarEls.entries()) {
      btn.classList.toggle('active', id === snap.selectedTool);
    }

    // Showcase metadata
    const item = MODEL_SHOWCASE_ITEMS[snap.showcaseIndex];
    this.showcaseCat.textContent = item.category;
    this.showcaseTitle.textContent = item.name;
    this.showcaseDesc.textContent = item.description;
    this.showcaseCounter.textContent = `${snap.showcaseIndex + 1} / ${MODEL_SHOWCASE_ITEMS.length}`;
    this.showcaseLightBtn.textContent = `${TIME_LABELS[snap.showcaseLightPreset]}灯光 [T]`;
    this.showcasePills.forEach((pill, i) => {
      pill.classList.toggle('active', i === snap.showcaseIndex);
    });
  }

  public showToast(text: string, accent?: string): void {
    this.toastSeq += 1;
    const el = document.createElement('div');
    el.className = 'toast-item';
    el.dataset.id = String(this.toastSeq);
    el.textContent = text;
    if (accent) {
      el.style.borderLeftColor = accent;
    }
    this.toastContainer.appendChild(el);
    window.setTimeout(() => {
      el.classList.add('fade-out');
      window.setTimeout(() => el.remove(), 260);
    }, 2400);
  }
}
