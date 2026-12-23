import * as THREE from 'three';
import { createDewSlimeRig, type SpriteActorRig } from '../models/sprites';
import { GROUND_Y } from '../world/islandData';
import type { IslandWorld } from '../world/islandScene';
import type { EnemyEntity, EnemyManager } from './enemyAI';
import type { ParticleSystem } from './particles';
import type { PetMode } from './types';

interface WaterProjectile {
  mesh: THREE.Mesh;
  x: number;
  y: number;
  z: number;
  vx: number;
  vz: number;
  target: EnemyEntity;
  life: number;
}

export class PetCompanion {
  public readonly rig: SpriteActorRig;
  public readonly projectilesGroup = new THREE.Group();
  public x = -6.6;
  public z = 1.2;
  public mode: PetMode = 'combat';
  public statusText = '随行待命';

  private hopPhase = 0;
  private attackCooldown = 0;
  private farmCooldown = 0;
  private readonly projectiles: WaterProjectile[] = [];
  private readonly orbGeo = new THREE.BoxGeometry(0.22, 0.22, 0.22);
  private readonly orbMat = new THREE.MeshStandardMaterial({
    color: 0x6cefff,
    emissive: 0x26d1f0,
    emissiveIntensity: 1.15,
    roughness: 0.2,
  });

  private readonly world: IslandWorld;
  private readonly particles: ParticleSystem;
  private readonly onFarmHarvest: (x: number, z: number) => void;

  constructor(
    world: IslandWorld,
    particles: ParticleSystem,
    onFarmHarvest: (x: number, z: number) => void,
  ) {
    this.world = world;
    this.particles = particles;
    this.onFarmHarvest = onFarmHarvest;
    this.rig = createDewSlimeRig();
    this.rig.root.position.set(this.x, GROUND_Y, this.z);
  }

  public toggleMode(): PetMode {
    this.mode = this.mode === 'combat' ? 'farm' : 'combat';
    this.statusText = this.mode === 'combat' ? '随行作战中' : '田园巡逻中';
    this.particles.spawnHeart(new THREE.Vector3(this.x, GROUND_Y + 0.9, this.z));
    return this.mode;
  }

  public petInteract(): void {
    this.particles.spawnHeart(new THREE.Vector3(this.x, GROUND_Y + 1.0, this.z));
    this.statusText = '开心蹭了蹭你!';
  }

  public update(
    dt: number,
    playerX: number,
    playerZ: number,
    enemyManager: EnemyManager,
  ): void {
    this.attackCooldown = Math.max(0, this.attackCooldown - dt);
    this.farmCooldown = Math.max(0, this.farmCooldown - dt);

    let targetX = playerX - 1.15;
    let targetZ = playerZ + 0.45;
    let moving = false;

    if (this.mode === 'combat') {
      const targetEnemy = enemyManager.findNearestAlive(this.x, this.z, 6.8);
      if (targetEnemy) {
        this.statusText =
          targetEnemy.kind === 'meadow_slime' ? '水弹攻击草甸史莱姆' : '水弹攻击孢子蘑菇怪';
        if (this.attackCooldown <= 0) {
          this.fireWaterOrb(targetEnemy);
          this.attackCooldown = 1.25;
        }
      } else {
        this.statusText = '随行护卫中';
      }
    } else {
      // Autonomous farm helper: water dry tilled plots first, then harvest mature Glow Radishes!
      const dryPlot = this.world.getNearestDryCropTile(this.x, this.z);
      const maturePlot = dryPlot ? null : this.world.getNearestMatureCropTile(this.x, this.z);

      if (dryPlot) {
        targetX = dryPlot.gx;
        targetZ = dryPlot.gz + 0.35;
        this.statusText = '正在前往浇水…';
        if (Math.hypot(dryPlot.gx - this.x, dryPlot.gz - this.z) < 0.95 && this.farmCooldown <= 0) {
          this.world.waterTile(dryPlot.gx, dryPlot.gz);
          this.particles.spawnWaterSplash(new THREE.Vector3(dryPlot.gx, GROUND_Y + 0.25, dryPlot.gz));
          this.farmCooldown = 1.1;
          this.statusText = '已帮农田浇水!';
        }
      } else if (maturePlot) {
        targetX = maturePlot.gx;
        targetZ = maturePlot.gz + 0.35;
        this.statusText = '发现成熟荧光萝卜!';
        if (
          Math.hypot(maturePlot.gx - this.x, maturePlot.gz - this.z) < 0.95 &&
          this.farmCooldown <= 0
        ) {
          if (this.world.harvestCrop(maturePlot.gx, maturePlot.gz)) {
            this.onFarmHarvest(maturePlot.gx, maturePlot.gz);
            this.particles.spawnBurst(
              new THREE.Vector3(maturePlot.gx, GROUND_Y + 0.4, maturePlot.gz),
              0x7ef2ff,
              8,
              2.0,
            );
            this.farmCooldown = 1.3;
            this.statusText = '已自动收获萝卜!';
          }
        }
      } else {
        this.statusText = '田园照料完成';
        targetX = -7.0 + Math.sin(this.hopPhase * 0.15) * 1.4;
        targetZ = 2.0;
      }
    }

    const dx = targetX - this.x;
    const dz = targetZ - this.z;
    const dist = Math.hypot(dx, dz);
    if (dist > 0.35) {
      moving = true;
      const speed = this.mode === 'farm' ? 2.5 : Math.min(4.2, dist * 2.1 + 1.2);
      const stepX = (dx / dist) * speed * dt;
      const stepZ = (dz / dist) * speed * dt;
      // Companion can glide slightly more freely around fences while still respecting water/buildings
      this.x += stepX;
      this.z += stepZ;
      this.rig.setFacing(stepX);
    }

    this.hopPhase += dt * (moving ? 9.0 : 3.2);
    const hop = Math.max(0, Math.sin(this.hopPhase)) * (moving ? 0.34 : 0.08);
    this.rig.root.position.set(this.x, this.world.getGroundHeight(this.x, this.z), this.z);
    this.rig.setJumpHeight(hop);
    this.rig.setFrame(moving ? Math.floor(this.hopPhase / 2.2) : 0);

    // Update water-orb projectiles
    for (let i = this.projectiles.length - 1; i >= 0; i -= 1) {
      const p = this.projectiles[i];
      p.life += dt;
      if (p.life > 1.8 || !p.target.alive) {
        this.projectilesGroup.remove(p.mesh);
        this.projectiles.splice(i, 1);
        continue;
      }
      p.x += p.vx * dt;
      p.z += p.vz * dt;
      p.mesh.position.set(p.x, p.y, p.z);
      p.mesh.rotation.y += dt * 8;
      p.mesh.rotation.x += dt * 6;

      if (Math.hypot(p.target.x - p.x, p.target.z - p.z) < 0.6) {
        enemyManager.damageEnemy(p.target, 1, p.vx, p.vz);
        this.particles.spawnWaterSplash(new THREE.Vector3(p.x, p.y, p.z));
        this.projectilesGroup.remove(p.mesh);
        this.projectiles.splice(i, 1);
      }
    }
  }

  private fireWaterOrb(target: EnemyEntity): void {
    const mesh = new THREE.Mesh(this.orbGeo, this.orbMat);
    const dx = target.x - this.x;
    const dz = target.z - this.z;
    const d = Math.hypot(dx, dz) || 1;
    const speed = 7.4;
    mesh.position.set(this.x, GROUND_Y + 0.55, this.z);
    this.projectilesGroup.add(mesh);
    this.projectiles.push({
      mesh,
      x: this.x,
      y: GROUND_Y + 0.55,
      z: this.z,
      vx: (dx / d) * speed,
      vz: (dz / d) * speed,
      target,
      life: 0,
    });
  }
}
