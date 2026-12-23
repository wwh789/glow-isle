import * as THREE from 'three';
import { createEnemyRig, type SpriteActorRig } from '../models/sprites';
import { GROUND_Y } from '../world/islandData';
import type { IslandWorld } from '../world/islandScene';
import type { ParticleSystem } from './particles';
import type { ItemId } from './types';

export interface EnemyEntity {
  id: string;
  kind: 'meadow_slime' | 'spore_shroomling';
  homeX: number;
  homeZ: number;
  x: number;
  z: number;
  vx: number;
  vz: number;
  hp: number;
  maxHp: number;
  alive: boolean;
  respawnTimer: number;
  wanderTimer: number;
  wanderAngle: number;
  hitFlash: number;
  hopPhase: number;
  rig: SpriteActorRig;
}

export class EnemyManager {
  public readonly group = new THREE.Group();
  public readonly enemies: EnemyEntity[] = [];

  private readonly world: IslandWorld;
  private readonly particles: ParticleSystem;
  private readonly onDrop: (item: ItemId, count: number, x: number, z: number) => void;
  private readonly onPlayerHit: (damage: number, dirX: number, dirZ: number) => void;

  constructor(
    world: IslandWorld,
    particles: ParticleSystem,
    onDrop: (item: ItemId, count: number, x: number, z: number) => void,
    onPlayerHit: (damage: number, dirX: number, dirZ: number) => void,
  ) {
    this.world = world;
    this.particles = particles;
    this.onDrop = onDrop;
    this.onPlayerHit = onPlayerHit;

    // 3 Meadow Slimes (Southeast meadow)
    this.spawn('slime_1', 'meadow_slime', 4.6, 3.8);
    this.spawn('slime_2', 'meadow_slime', 6.8, 4.6);
    this.spawn('slime_3', 'meadow_slime', 4.9, 6.2);

    // 2 Spore Shroomlings (Northwest glow grove)
    this.spawn('shroom_1', 'spore_shroomling', -7.2, -5.0);
    this.spawn('shroom_2', 'spore_shroomling', -5.2, -4.4);
  }

  private spawn(
    id: string,
    kind: 'meadow_slime' | 'spore_shroomling',
    homeX: number,
    homeZ: number,
  ): void {
    const rig = createEnemyRig(kind);
    rig.root.position.set(homeX, GROUND_Y, homeZ);
    this.group.add(rig.root);
    const maxHp = kind === 'meadow_slime' ? 3 : 4;
    this.enemies.push({
      id,
      kind,
      homeX,
      homeZ,
      x: homeX,
      z: homeZ,
      vx: 0,
      vz: 0,
      hp: maxHp,
      maxHp,
      alive: true,
      respawnTimer: 0,
      wanderTimer: Math.random() * 2,
      wanderAngle: Math.random() * Math.PI * 2,
      hitFlash: 0,
      hopPhase: Math.random() * Math.PI * 2,
      rig,
    });
  }

  public damageEnemy(enemy: EnemyEntity, dmg: number, knockX: number, knockZ: number): boolean {
    if (!enemy.alive) return false;
    enemy.hp -= dmg;
    enemy.hitFlash = 0.16;
    const len = Math.hypot(knockX, knockZ) || 1;
    enemy.vx = (knockX / len) * 5.2;
    enemy.vz = (knockZ / len) * 5.2;
    enemy.rig.material.emissive.setHex(0xffffff);
    enemy.rig.material.emissiveIntensity = 1.6;

    this.particles.spawnBurst(
      new THREE.Vector3(enemy.x, GROUND_Y + 0.5, enemy.z),
      enemy.kind === 'meadow_slime' ? 0x62e364 : 0x66fff1,
      7,
      2.2,
    );

    if (enemy.hp <= 0) {
      enemy.alive = false;
      enemy.respawnTimer = 18;
      enemy.rig.root.visible = false;
      if (enemy.kind === 'meadow_slime') {
        this.onDrop('slime_gel', 1, enemy.x, enemy.z);
        if (Math.random() < 0.65) {
          this.onDrop('radish_seed', 1, enemy.x + 0.3, enemy.z);
        }
      } else {
        this.onDrop('crystal', 1, enemy.x, enemy.z);
        this.onDrop('copper', 1, enemy.x - 0.3, enemy.z);
      }
      return true;
    }
    return false;
  }

  public findNearestAlive(wx: number, wz: number, maxDist: number): EnemyEntity | null {
    let best: EnemyEntity | null = null;
    let bestD = maxDist;
    for (const e of this.enemies) {
      if (!e.alive) continue;
      const d = Math.hypot(e.x - wx, e.z - wz);
      if (d < bestD) {
        bestD = d;
        best = e;
      }
    }
    return best;
  }

  public update(dt: number, playerX: number, playerZ: number): void {
    for (const e of this.enemies) {
      if (!e.alive) {
        e.respawnTimer -= dt;
        if (e.respawnTimer <= 0) {
          e.alive = true;
          e.hp = e.maxHp;
          e.x = e.homeX;
          e.z = e.homeZ;
          e.vx = 0;
          e.vz = 0;
          e.rig.root.visible = true;
        }
        continue;
      }

      if (e.hitFlash > 0) {
        e.hitFlash = Math.max(0, e.hitFlash - dt);
        if (e.hitFlash === 0) {
          if (e.kind === 'spore_shroomling') {
            e.rig.material.emissive.setHex(0x3ef2e4);
            e.rig.material.emissiveIntensity = 0.25;
          } else {
            e.rig.material.emissive.setHex(0x000000);
            e.rig.material.emissiveIntensity = 0;
          }
        }
      }

      // Knockback decay
      e.vx *= Math.exp(-8 * dt);
      e.vz *= Math.exp(-8 * dt);

      const distToPlayer = Math.hypot(playerX - e.x, playerZ - e.z);
      let moveX = e.vx;
      let moveZ = e.vz;

      if (distToPlayer < 4.6) {
        const dx = playerX - e.x;
        const dz = playerZ - e.z;
        const d = Math.hypot(dx, dz) || 1;
        const chaseSpeed = e.kind === 'meadow_slime' ? 1.55 : 1.3;
        moveX += (dx / d) * chaseSpeed;
        moveZ += (dz / d) * chaseSpeed;
      } else {
        e.wanderTimer -= dt;
        if (e.wanderTimer <= 0) {
          e.wanderTimer = 1.6 + Math.random() * 2.2;
          const distHome = Math.hypot(e.homeX - e.x, e.homeZ - e.z);
          if (distHome > 2.4) {
            e.wanderAngle = Math.atan2(e.homeZ - e.z, e.homeX - e.x);
          } else {
            e.wanderAngle = Math.random() * Math.PI * 2;
          }
        }
        moveX += Math.cos(e.wanderAngle) * 0.55;
        moveZ += Math.sin(e.wanderAngle) * 0.55;
      }

      const nextX = e.x + moveX * dt;
      const nextZ = e.z + moveZ * dt;
      if (this.world.isWalkable(nextX, e.z, 0.28)) e.x = nextX;
      if (this.world.isWalkable(e.x, nextZ, 0.28)) e.z = nextZ;

      e.hopPhase += dt * (distToPlayer < 4.6 ? 7.5 : 4.2);
      const hop = Math.max(0, Math.sin(e.hopPhase)) * (e.kind === 'meadow_slime' ? 0.28 : 0.14);
      e.rig.root.position.set(e.x, this.world.getGroundHeight(e.x, e.z), e.z);
      e.rig.setJumpHeight(hop);
      e.rig.setFacing(moveX);
      e.rig.setFrame(Math.floor(e.hopPhase / 2));

      // Contact damage check
      if (distToPlayer < 0.72) {
        this.onPlayerHit(1, playerX - e.x, playerZ - e.z);
      }
    }
  }
}
