import * as THREE from 'three';
import { createPlayerRig, createPickupMesh, type PlayerRig } from '../models/sprites';
import { GROUND_Y, worldToGrid } from '../world/islandData';
import { IslandWorld } from '../world/islandScene';
import { DayNightLighting } from '../world/lighting';
import { EnemyManager } from './enemyAI';
import { ParticleSystem } from './particles';
import { PetCompanion } from './petAI';
import { ShowcaseController } from './showcaseController';
import {
  HOTBAR_SLOTS,
  ITEM_META,
  type GameMode,
  type HudSnapshot,
  type InventoryState,
  type ItemId,
  type TimePreset,
  type ToolId,
} from './types';

interface DropEntity {
  item: ItemId;
  count: number;
  x: number;
  y: number;
  z: number;
  vy: number;
  age: number;
  mesh: THREE.Group;
}

export interface HudCallbacks {
  onSelectTool: (tool: ToolId) => void;
  onTogglePetMode: () => void;
  onCycleTime: () => void;
  onToggleAutoCycle: () => void;
  onToggleShowcase: () => void;
  onShowcaseStep: (delta: number) => void;
  onShowcaseSelect: (idx: number) => void;
  onShowcaseLight: () => void;
}

declare global {
  interface Window {
    __GLOW_ISLE__?: {
      setTimePreset: (preset: TimePreset) => void;
      setMode: (mode: GameMode) => void;
      selectModel: (idx: number) => void;
      setShowcaseLight: (preset: TimePreset) => void;
      setPetMode: (mode: 'combat' | 'farm') => void;
      getState: () => HudSnapshot;
      setCameraOverview: (overview: boolean) => void;
    };
  }
}

export class GameApp {
  private readonly renderer: THREE.WebGLRenderer;
  private readonly scene = new THREE.Scene();
  private readonly camera = new THREE.PerspectiveCamera(35, 16 / 9, 0.1, 140);
  private readonly world: IslandWorld;
  private readonly lighting: DayNightLighting;
  private readonly particles = new ParticleSystem();
  private readonly enemies: EnemyManager;
  private readonly pet: PetCompanion;
  private readonly playerRig: PlayerRig;
  private readonly showcase = new ShowcaseController();

  private readonly tileHighlight: THREE.LineSegments;
  private readonly raycaster = new THREE.Raycaster();
  private readonly pointerNdc = new THREE.Vector2(0, 0);
  private hoveredTile: { gx: number; gz: number } | null = null;

  private readonly drops: DropEntity[] = [];
  private readonly dropsGroup = new THREE.Group();

  // Player state
  private playerX = -5.2;
  private playerZ = 1.1;
  private playerY = 0;
  private playerVy = 0;
  private playerHp = 10;
  private readonly playerMaxHp = 10;
  private playerInvuln = 0;
  private playerWalkPhase = 0;
  private slashTimer = 0;
  private actionCooldown = 0;
  private facingDirX = 1;
  private facingDirZ = 0;

  private camTarget = new THREE.Vector3(-2.6, GROUND_Y + 0.5, 0.4);
  private camZoom = 17.5;
  private overviewMode = false;

  private gameMode: GameMode = 'play';
  private selectedTool: ToolId = 'sword';
  private readonly inventory: InventoryState = {
    wood: 0,
    stone: 0,
    copper: 0,
    crystal: 0,
    slime_gel: 0,
    glow_radish: 0,
    radish_seed: 6,
  };

  private readonly keys = new Set<string>();
  private isDraggingOrbit = false;
  private lastDragX = 0;
  private lastDragY = 0;
  private smokeTimer = 0;
  private hudSyncTimer = 0;
  private rafId = 0;
  private lastTime = 0;

  private readonly onHudUpdate: (snap: HudSnapshot) => void;
  private readonly onToast: (text: string, accent?: string) => void;

  constructor(
    canvas: HTMLCanvasElement,
    onHudUpdate: (snap: HudSnapshot) => void,
    onToast: (text: string, accent?: string) => void,
  ) {
    this.onHudUpdate = onHudUpdate;
    this.onToast = onToast;

    this.renderer = new THREE.WebGLRenderer({
      canvas,
      antialias: false,
      powerPreference: 'high-performance',
    });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.setSize(window.innerWidth, window.innerHeight);
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.05;

    this.camera.aspect = window.innerWidth / window.innerHeight;
    this.camera.updateProjectionMatrix();

    // Lighting & World
    this.lighting = new DayNightLighting(this.scene);
    this.world = new IslandWorld();
    this.scene.add(this.world.group);
    this.scene.add(this.particles.group);
    this.scene.add(this.dropsGroup);

    // Tile selection cursor (crisp voxel outline)
    const hlGeo = new THREE.EdgesGeometry(new THREE.BoxGeometry(1.02, 0.08, 1.02));
    const hlMat = new THREE.LineBasicMaterial({ color: 0xfff099 });
    this.tileHighlight = new THREE.LineSegments(hlGeo, hlMat);
    this.tileHighlight.visible = false;
    this.scene.add(this.tileHighlight);

    // Player
    this.playerRig = createPlayerRig();
    this.playerRig.root.position.set(this.playerX, GROUND_Y, this.playerZ);
    this.scene.add(this.playerRig.root);

    // Enemies
    this.enemies = new EnemyManager(
      this.world,
      this.particles,
      (item, count, x, z) => this.spawnDrop(item, count, x, z),
      (dmg, dx, dz) => this.damagePlayer(dmg, dx, dz),
    );
    this.scene.add(this.enemies.group);

    // Pet companion
    this.pet = new PetCompanion(this.world, this.particles, (gx, gz) => {
      this.addItem('glow_radish', 1);
      this.addItem('radish_seed', 1);
      this.onToast('露珠史莱姆收获了 荧光萝卜 +1', '#7ef2ff');
      this.particles.spawnHeart(new THREE.Vector3(gx, GROUND_Y + 1.0, gz));
    });
    this.scene.add(this.pet.rig.root);
    this.scene.add(this.pet.projectilesGroup);

    this.updateCameraTransform(1);
    this.bindEvents();
    this.installDebugHook();
    this.emitHud();

    this.lastTime = performance.now();
    this.rafId = requestAnimationFrame(this.loop);
  }

  public getHudCallbacks(): HudCallbacks {
    return {
      onSelectTool: (tool) => this.selectTool(tool),
      onTogglePetMode: () => this.togglePetMode(),
      onCycleTime: () => this.cycleTimePreset(),
      onToggleAutoCycle: () => {
        this.lighting.autoCycle = !this.lighting.autoCycle;
        this.onToast(this.lighting.autoCycle ? '已开启昼夜自动流转' : '已暂停时间流转');
        this.emitHud();
      },
      onToggleShowcase: () => this.toggleShowcase(),
      onShowcaseStep: (delta) => {
        this.showcase.step(delta);
        this.emitHud();
      },
      onShowcaseSelect: (idx) => {
        this.showcase.selectModel(idx);
        this.emitHud();
      },
      onShowcaseLight: () => {
        this.showcase.cycleLight();
        this.emitHud();
      },
    };
  }

  public dispose(): void {
    cancelAnimationFrame(this.rafId);
    window.removeEventListener('resize', this.handleResize);
    window.removeEventListener('keydown', this.handleKeyDown);
    window.removeEventListener('keyup', this.handleKeyUp);
    this.renderer.dispose();
  }

  private installDebugHook(): void {
    window.__GLOW_ISLE__ = {
      setTimePreset: (preset) => {
        this.lighting.setPreset(preset);
        this.emitHud();
      },
      setMode: (mode) => {
        this.gameMode = mode;
        this.emitHud();
      },
      selectModel: (idx) => {
        this.showcase.selectModel(idx);
        this.emitHud();
      },
      setShowcaseLight: (preset) => {
        this.showcase.setLightPreset(preset);
        this.emitHud();
      },
      setPetMode: (mode) => {
        if (this.pet.mode !== mode) this.pet.toggleMode();
        this.emitHud();
      },
      getState: () => this.buildHudSnapshot(),
      setCameraOverview: (overview) => {
        this.overviewMode = overview;
      },
    };
  }

  private bindEvents(): void {
    window.addEventListener('resize', this.handleResize);
    window.addEventListener('keydown', this.handleKeyDown);
    window.addEventListener('keyup', this.handleKeyUp);

    const dom = this.renderer.domElement;
    dom.addEventListener('pointermove', (e) => {
      const rect = dom.getBoundingClientRect();
      this.pointerNdc.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
      this.pointerNdc.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;

      if (this.gameMode === 'showcase' && this.isDraggingOrbit) {
        this.showcase.dragOrbit(e.clientX - this.lastDragX, e.clientY - this.lastDragY);
        this.lastDragX = e.clientX;
        this.lastDragY = e.clientY;
      }
    });

    dom.addEventListener('pointerdown', (e) => {
      if (this.gameMode === 'showcase') {
        this.isDraggingOrbit = true;
        this.lastDragX = e.clientX;
        this.lastDragY = e.clientY;
        return;
      }

      if (e.button === 0) {
        this.performPrimaryAction();
      } else if (e.button === 2) {
        this.performInteract();
      }
    });

    window.addEventListener('pointerup', () => {
      this.isDraggingOrbit = false;
    });

    dom.addEventListener('contextmenu', (e) => e.preventDefault());

    dom.addEventListener(
      'wheel',
      (e) => {
        e.preventDefault();
        if (this.gameMode === 'showcase') {
          this.showcase.zoom(e.deltaY);
          return;
        }
        this.camZoom = Math.max(9, Math.min(26, this.camZoom + e.deltaY * 0.01));
      },
      { passive: false },
    );
  }

  private readonly handleResize = (): void => {
    const w = window.innerWidth;
    const h = window.innerHeight;
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.showcase.resize(w / h);
    this.renderer.setSize(w, h);
  };

  private readonly handleKeyDown = (e: KeyboardEvent): void => {
    const code = e.code;
    this.keys.add(code);

    if (code === 'Space' && this.gameMode === 'play') {
      e.preventDefault();
      if (this.playerY <= 0.01) {
        this.playerVy = 5.6;
        this.particles.spawnBurst(
          new THREE.Vector3(this.playerX, GROUND_Y + 0.08, this.playerZ),
          0xd4c7a8,
          5,
          1.4,
          6,
        );
      }
    } else if (code === 'Digit1') {
      this.selectTool('sword');
    } else if (code === 'Digit2') {
      this.selectTool('pickaxe');
    } else if (code === 'Digit3') {
      this.selectTool('hoe');
    } else if (code === 'Digit4') {
      this.selectTool('watering_can');
    } else if (code === 'Digit5') {
      this.selectTool('seed_bag');
    } else if (code === 'KeyQ' && this.gameMode === 'play') {
      this.togglePetMode();
    } else if (code === 'KeyT') {
      if (this.gameMode === 'showcase') {
        this.showcase.cycleLight();
        this.emitHud();
      } else {
        this.cycleTimePreset();
      }
    } else if (code === 'KeyM') {
      this.toggleShowcase();
    } else if (code === 'KeyE' && this.gameMode === 'play') {
      this.performInteract();
    } else if (code === 'ArrowLeft' && this.gameMode === 'showcase') {
      this.showcase.step(-1);
      this.emitHud();
    } else if (code === 'ArrowRight' && this.gameMode === 'showcase') {
      this.showcase.step(1);
      this.emitHud();
    }
  };

  private readonly handleKeyUp = (e: KeyboardEvent): void => {
    this.keys.delete(e.code);
  };

  private selectTool(tool: ToolId): void {
    this.selectedTool = tool;
    this.emitHud();
  }

  private togglePetMode(): void {
    const mode = this.pet.toggleMode();
    this.onToast(
      mode === 'combat' ? '露珠史莱姆切换：随行作战模式' : '露珠史莱姆切换：田园打工模式',
      '#6cefff',
    );
    this.emitHud();
  }

  private cycleTimePreset(): void {
    const next = this.lighting.cyclePreset();
    const label = next === 'day' ? '白天 · 晨露晴空' : next === 'dusk' ? '黄昏 · 暖金余晖' : '夜晚 · 萤火灯海';
    this.onToast(`时间切换：${label}`, next === 'night' ? '#ffd075' : '#8ed6ff');
    this.emitHud();
  }

  private toggleShowcase(): void {
    this.gameMode = this.gameMode === 'play' ? 'showcase' : 'play';
    this.emitHud();
  }

  private addItem(item: ItemId, count: number): void {
    this.inventory[item] += count;
    this.emitHud();
  }

  private spawnDrop(item: ItemId, count: number, x: number, z: number): void {
    const mesh = createPickupMesh(item);
    mesh.position.set(x, GROUND_Y + 0.45, z);
    this.dropsGroup.add(mesh);
    this.drops.push({
      item,
      count,
      x: x + (Math.random() - 0.5) * 0.25,
      y: 0.45,
      z: z + (Math.random() - 0.5) * 0.25,
      vy: 3.6 + Math.random() * 1.4,
      age: 0,
      mesh,
    });
  }

  private damagePlayer(damage: number, knockX: number, knockZ: number): void {
    if (this.playerInvuln > 0) return;
    this.playerHp = Math.max(1, this.playerHp - damage);
    this.playerInvuln = 1.0;
    this.playerRig.material.emissive.setHex(0xff5555);
    this.playerRig.material.emissiveIntensity = 1.0;
    const len = Math.hypot(knockX, knockZ) || 1;
    const nx = this.playerX + (knockX / len) * 0.65;
    const nz = this.playerZ + (knockZ / len) * 0.65;
    if (this.world.isWalkable(nx, nz, 0.28)) {
      this.playerX = nx;
      this.playerZ = nz;
    }
    this.playerVy = 2.8;
    this.onToast('受到攻击! 注意走位或切换战宠护卫', '#ff8c7a');
    this.emitHud();
  }

  private performInteract(): void {
    // Check mature crop harvest near player or cursor
    const targetTile = this.hoveredTile ?? worldToGrid(this.playerX, this.playerZ);
    if (this.world.harvestCrop(targetTile.gx, targetTile.gz)) {
      this.addItem('glow_radish', 1);
      this.addItem('radish_seed', 1);
      this.particles.spawnBurst(
        new THREE.Vector3(targetTile.gx, GROUND_Y + 0.4, targetTile.gz),
        0x7ef2ff,
        8,
        2.2,
      );
      this.onToast('收获荧光萝卜 +1，种子 +1', '#7ef2ff');
      return;
    }

    // Check petting Dew Slime companion
    if (Math.hypot(this.pet.x - this.playerX, this.pet.z - this.playerZ) < 2.2) {
      this.pet.petInteract();
      this.onToast('摸了摸露珠史莱姆，好感度提升了!', '#ff9cc2');
      this.emitHud();
    }
  }

  private performPrimaryAction(): void {
    if (this.actionCooldown > 0) return;
    this.actionCooldown = 0.24;

    // Face cursor tile if available
    let targetX = this.playerX + this.facingDirX * 1.1;
    let targetZ = this.playerZ + this.facingDirZ * 1.1;
    if (this.hoveredTile) {
      const dx = this.hoveredTile.gx - this.playerX;
      const dz = this.hoveredTile.gz - this.playerZ;
      const d = Math.hypot(dx, dz);
      if (d > 0.1) {
        this.facingDirX = dx / d;
        this.facingDirZ = dz / d;
        this.playerRig.setFacing(dx);
      }
      if (d <= 3.6) {
        targetX = this.hoveredTile.gx;
        targetZ = this.hoveredTile.gz;
      }
    }

    // Trigger swing arc visual for sword/pickaxe/hoe
    if (
      this.selectedTool === 'sword' ||
      this.selectedTool === 'pickaxe' ||
      this.selectedTool === 'hoe'
    ) {
      this.slashTimer = 0.16;
      const angle = Math.atan2(this.facingDirZ, this.facingDirX);
      this.playerRig.slashPivot.rotation.y = -angle;
      this.playerRig.slashMesh.visible = true;
    }

    if (this.selectedTool === 'sword') {
      const hitCenterX = this.playerX + this.facingDirX * 1.05;
      const hitCenterZ = this.playerZ + this.facingDirZ * 1.05;
      let hitCount = 0;
      for (const e of this.enemies.enemies) {
        if (!e.alive) continue;
        if (Math.hypot(e.x - hitCenterX, e.z - hitCenterZ) <= 1.5) {
          const killed = this.enemies.damageEnemy(e, 1, e.x - this.playerX, e.z - this.playerZ);
          hitCount += 1;
          if (killed) {
            this.onToast(
              e.kind === 'meadow_slime' ? '击败草甸史莱姆!' : '击败孢子蘑菇怪!',
              '#9ef086',
            );
          }
        }
      }
      if (hitCount === 0) {
        // Gentle feedback if swinging in open air near a resource
        this.world.damageResourceAt(hitCenterX, hitCenterZ, 1.0, 0);
      }
      return;
    }

    if (this.selectedTool === 'pickaxe') {
      const res = this.world.damageResourceAt(targetX, targetZ, 1.8, 1);
      if (res) {
        const col =
          res.node.kind === 'tree'
            ? 0x8a5d3b
            : res.node.kind === 'copper'
              ? 0xe68443
              : res.node.kind === 'crystal' || res.node.kind === 'mushroom'
                ? 0x5beeff
                : 0x9aa3b0;
        this.particles.spawnBurst(
          new THREE.Vector3(res.node.x, GROUND_Y + 0.65, res.node.z),
          col,
          8,
          2.5,
        );
        if (res.destroyed) {
          this.spawnDrop(res.node.dropItem, res.node.dropCount, res.node.x, res.node.z);
          this.onToast(
            `采集获得 ${ITEM_META[res.node.dropItem].label} x${res.node.dropCount}`,
            '#ffd875',
          );
        }
      }
      return;
    }

    const tile = this.hoveredTile ?? worldToGrid(targetX, targetZ);
    if (Math.hypot(tile.gx - this.playerX, tile.gz - this.playerZ) > 3.6) {
      return;
    }

    if (this.selectedTool === 'hoe') {
      if (this.world.tillTile(tile.gx, tile.gz)) {
        this.particles.spawnBurst(new THREE.Vector3(tile.gx, GROUND_Y + 0.1, tile.gz), 0x8a613b, 6, 1.8);
        this.onToast('已翻垦农田');
      }
      return;
    }

    if (this.selectedTool === 'watering_can') {
      if (this.world.waterTile(tile.gx, tile.gz)) {
        this.particles.spawnWaterSplash(new THREE.Vector3(tile.gx, GROUND_Y + 0.15, tile.gz));
        this.onToast('已浇水，荧光萝卜生长加速!', '#6cefff');
      }
      return;
    }

    if (this.selectedTool === 'seed_bag') {
      if (this.inventory.radish_seed <= 0) {
        this.onToast('种子不足，可收获成熟萝卜或击败史莱姆获取!', '#ffaa70');
        return;
      }
      if (this.world.plantCrop(tile.gx, tile.gz)) {
        this.inventory.radish_seed -= 1;
        this.particles.spawnBurst(new THREE.Vector3(tile.gx, GROUND_Y + 0.15, tile.gz), 0x89db6c, 5, 1.4);
        this.onToast('已种下荧光萝卜种子', '#9ef086');
        this.emitHud();
      } else if (this.world.harvestCrop(tile.gx, tile.gz)) {
        this.addItem('glow_radish', 1);
        this.addItem('radish_seed', 1);
        this.onToast('收获荧光萝卜 +1，种子 +1', '#7ef2ff');
      }
    }
  }

  private updatePlayer(dt: number): void {
    this.actionCooldown = Math.max(0, this.actionCooldown - dt);
    if (this.playerInvuln > 0) {
      this.playerInvuln = Math.max(0, this.playerInvuln - dt);
      if (this.playerInvuln === 0) {
        this.playerRig.material.emissive.setHex(0x000000);
        this.playerRig.material.emissiveIntensity = 0;
      }
    }

    if (this.slashTimer > 0) {
      this.slashTimer = Math.max(0, this.slashTimer - dt);
      const progress = 1 - this.slashTimer / 0.16;
      this.playerRig.slashMesh.rotation.y = (progress - 0.5) * 1.1;
      if (this.slashTimer === 0) {
        this.playerRig.slashMesh.visible = false;
      }
    }

    let ix = 0;
    let iz = 0;
    if (this.keys.has('KeyW') || this.keys.has('ArrowUp')) iz -= 1;
    if (this.keys.has('KeyS') || this.keys.has('ArrowDown')) iz += 1;
    if (this.keys.has('KeyA') || this.keys.has('ArrowLeft')) ix -= 1;
    if (this.keys.has('KeyD') || this.keys.has('ArrowRight')) ix += 1;

    const moving = ix !== 0 || iz !== 0;
    if (moving) {
      const len = Math.hypot(ix, iz);
      ix /= len;
      iz /= len;
      this.facingDirX = ix;
      this.facingDirZ = iz;
      const speed = 4.9;
      const nx = this.playerX + ix * speed * dt;
      const nz = this.playerZ + iz * speed * dt;
      if (this.world.isWalkable(nx, this.playerZ, 0.28)) this.playerX = nx;
      if (this.world.isWalkable(this.playerX, nz, 0.28)) this.playerZ = nz;
      this.playerRig.setFacing(ix);
      this.playerWalkPhase += dt * 9.5;
      this.playerRig.setFrame(2 + (Math.floor(this.playerWalkPhase) % 2));
    } else {
      this.playerWalkPhase += dt * 2.2;
      this.playerRig.setFrame(Math.floor(this.playerWalkPhase) % 2);
    }

    // Jump physics (Z/Y axis depth feel)
    if (this.playerY > 0 || this.playerVy > 0) {
      this.playerVy -= 15.5 * dt;
      this.playerY += this.playerVy * dt;
      if (this.playerY <= 0) {
        this.playerY = 0;
        this.playerVy = 0;
      }
    }

    const groundY = this.world.getGroundHeight(this.playerX, this.playerZ);
    this.playerRig.root.position.set(this.playerX, groundY, this.playerZ);
    this.playerRig.setJumpHeight(this.playerY);
  }

  private updateDrops(dt: number): void {
    for (let i = this.drops.length - 1; i >= 0; i -= 1) {
      const d = this.drops[i];
      d.age += dt;
      if (d.y > 0 || d.vy > 0) {
        d.vy -= 14 * dt;
        d.y += d.vy * dt;
        if (d.y < 0) {
          d.y = 0;
          d.vy = Math.abs(d.vy) > 1.2 ? -d.vy * 0.35 : 0;
        }
      }
      d.mesh.position.set(d.x, GROUND_Y + d.y + 0.08 + Math.sin(d.age * 4) * 0.05, d.z);
      d.mesh.rotation.y += dt * 2.2;

      const dist = Math.hypot(this.playerX - d.x, this.playerZ - d.z);
      if (dist < 1.9 && d.age > 0.25) {
        // Gentle magnetic pull toward player
        d.x += (this.playerX - d.x) * Math.min(1, dt * 7);
        d.z += (this.playerZ - d.z) * Math.min(1, dt * 7);
      }
      if (dist < 0.72 && d.age > 0.25) {
        this.addItem(d.item, d.count);
        this.dropsGroup.remove(d.mesh);
        this.drops.splice(i, 1);
      }
    }
  }

  private updateTileHover(): void {
    this.raycaster.setFromCamera(this.pointerNdc, this.camera);
    const hits = this.raycaster.intersectObjects(this.world.tilePickMeshes, false);
    if (hits.length > 0) {
      const ud = hits[0].object.userData as { gx: number; gz: number };
      this.hoveredTile = { gx: ud.gx, gz: ud.gz };
      this.tileHighlight.position.set(ud.gx, GROUND_Y + 0.02, ud.gz);
      this.tileHighlight.visible = true;
    } else {
      this.hoveredTile = null;
      this.tileHighlight.visible = false;
    }
  }

  private updateCameraTransform(lerpAmt: number): void {
    if (this.overviewMode) {
      const target = new THREE.Vector3(-0.6, GROUND_Y + 0.2, -0.4);
      this.camTarget.lerp(target, lerpAmt);
      this.camera.position.set(
        this.camTarget.x + 0.0,
        this.camTarget.y + 15.2,
        this.camTarget.z + 20.5,
      );
      this.camera.lookAt(this.camTarget);
      return;
    }

    // Gently track player while keeping homestead, bridge & foothills nicely framed
    const desired = new THREE.Vector3(this.playerX * 0.75 + 0.4, GROUND_Y + 0.45, this.playerZ * 0.72 - 0.5);
    this.camTarget.lerp(desired, lerpAmt);
    const yOff = this.camZoom * 0.62;
    const zOff = this.camZoom * 0.86;
    this.camera.position.set(this.camTarget.x, this.camTarget.y + yOff, this.camTarget.z + zOff);
    this.camera.lookAt(this.camTarget);
  }

  private buildHudSnapshot(): HudSnapshot {
    return {
      hp: this.playerHp,
      maxHp: this.playerMaxHp,
      day: this.lighting.getDay(),
      timeOfDayLabel: this.lighting.getTimeLabel(),
      timePreset: this.lighting.getPreset(),
      autoCycle: this.lighting.autoCycle,
      petMode: this.pet.mode,
      petStatus: this.pet.statusText,
      gameMode: this.gameMode,
      selectedTool: this.selectedTool,
      inventory: { ...this.inventory },
      showcaseIndex: this.showcase.getIndex(),
      showcaseLightPreset: this.showcase.getLightPreset(),
    };
  }

  private emitHud(): void {
    this.onHudUpdate(this.buildHudSnapshot());
  }

  private readonly loop = (now: number): void => {
    const dt = Math.min(0.05, Math.max(0.001, (now - this.lastTime) / 1000));
    this.lastTime = now;

    if (this.gameMode === 'showcase') {
      this.showcase.update(dt);
      this.renderer.render(this.showcase.scene, this.showcase.camera);
    } else {
      this.lighting.update(dt);
      this.world.updateEnvironment(dt, this.lighting.nightFactor);
      this.world.advanceCrops(dt);

      // Gentle cozy chimney smoke puffs from homestead cottage
      this.smokeTimer -= dt;
      if (this.smokeTimer <= 0) {
        this.smokeTimer = 0.55;
        const smokePos = this.world.cottage.group.position
          .clone()
          .add(this.world.cottage.chimneyTop);
        this.particles.spawnSmoke(smokePos);
      }

      this.updatePlayer(dt);
      this.enemies.update(dt, this.playerX, this.playerZ);
      this.pet.update(dt, this.playerX, this.playerZ, this.enemies);
      this.updateDrops(dt);
      this.particles.update(dt);
      this.updateTileHover();
      this.updateCameraTransform(Math.min(1, dt * 5.2));

      this.renderer.render(this.scene, this.camera);

      this.hudSyncTimer += dt;
      if (this.hudSyncTimer >= 0.25) {
        this.hudSyncTimer = 0;
        this.emitHud();
      }
    }

    this.rafId = requestAnimationFrame(this.loop);
  };
}

export { HOTBAR_SLOTS };
