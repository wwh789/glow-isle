import * as THREE from 'three';
import { getTextures } from '../assets/pixelTextures';
import type { ItemId } from '../game/types';
import { buildCropMesh, type CropStage } from '../models/crops';
import { buildCrossFoliage, buildGlowMushroom, buildOreNode, buildPixelTree } from '../models/nature';
import {
  buildFenceSection,
  buildHomesteadCottage,
  buildLanternPost,
  buildMineEntrance,
  buildPetNest,
  buildStorageChest,
  buildWoodBridge,
  buildWorkbenchStation,
  type HomesteadCottageHandle,
  type LanternPostHandle,
  type MineEntranceHandle,
  type WorkbenchHandle,
} from '../models/structures';
import { createBlockMaterials, createPixelMaterial, seededRand } from '../models/voxelHelper';
import {
  CREEK_Y,
  getInitialTile,
  GRID_MAX_X,
  GRID_MAX_Z,
  GRID_MIN_X,
  GRID_MIN_Z,
  GROUND_Y,
  isInsideGrid,
  SEA_LEVEL,
  STATIC_COLLIDERS,
  tileElevation,
  tileKey,
  type TileType,
} from './islandData';

export interface FarmPlotState {
  gx: number;
  gz: number;
  tilled: boolean;
  wet: boolean;
  cropStage: CropStage | null;
  growth: number; // 0..3 -> stage
  soilMesh: THREE.Mesh;
  cropMesh: THREE.Group | null;
}

export interface HarvestableNode {
  id: string;
  kind: 'tree' | 'stone' | 'copper' | 'crystal' | 'mushroom';
  x: number;
  z: number;
  radius: number;
  hp: number;
  maxHp: number;
  dropItem: ItemId;
  dropCount: number;
  group: THREE.Group;
  canopy?: THREE.Group;
  swayPhase: number;
  shakeTimer: number;
  alive: boolean;
  emissiveMat?: THREE.MeshStandardMaterial;
}

export class IslandWorld {
  public readonly group = new THREE.Group();
  public readonly tiles = new Map<string, TileType>();
  public readonly farmPlots = new Map<string, FarmPlotState>();
  public readonly resources: HarvestableNode[] = [];
  public readonly tilePickMeshes: THREE.Mesh[] = [];

  public readonly cottage: HomesteadCottageHandle;
  public readonly workbench: WorkbenchHandle;
  public readonly mine: MineEntranceHandle;
  public readonly lanterns: LanternPostHandle[] = [];
  public readonly fireflyPoints: THREE.Points;

  private readonly foliageCards: { group: THREE.Group; phase: number }[] = [];
  private readonly oceanMat: THREE.MeshStandardMaterial;
  private readonly creekMat: THREE.MeshStandardMaterial;
  private readonly farmDryMat: THREE.MeshStandardMaterial[];
  private readonly farmWetMat: THREE.MeshStandardMaterial[];
  private readonly grassTileMat: THREE.MeshStandardMaterial[];
  private readonly fireflyMat: THREE.PointsMaterial;
  private readonly fireflyBasePos: Float32Array;
  private elapsed = 0;

  constructor() {
    const tex = getTextures();

    this.oceanMat = new THREE.MeshStandardMaterial({
      map: tex.ocean,
      roughness: 0.32,
      metalness: 0.12,
      transparent: true,
      opacity: 0.94,
    });
    tex.ocean.repeat.set(16, 16);

    this.creekMat = new THREE.MeshStandardMaterial({
      map: tex.water,
      roughness: 0.25,
      metalness: 0.1,
      transparent: true,
      opacity: 0.88,
    });

    this.grassTileMat = createBlockMaterials(tex.grassTop, tex.grassSide, tex.dirt);
    this.farmDryMat = createBlockMaterials(tex.farmSoilDry, tex.dirt, tex.dirt);
    this.farmWetMat = createBlockMaterials(tex.farmSoilWet, tex.dirt, tex.dirt);

    // 1. Wide surrounding ocean plane
    const oceanGeo = new THREE.PlaneGeometry(110, 110);
    oceanGeo.rotateX(-Math.PI / 2);
    const oceanMesh = new THREE.Mesh(oceanGeo, this.oceanMat);
    oceanMesh.position.y = SEA_LEVEL;
    oceanMesh.receiveShadow = true;
    this.group.add(oceanMesh);

    // 2. Build terrain voxel tiles
    this.buildTerrain();

    // 3. Build hero structures
    this.cottage = buildHomesteadCottage();
    this.cottage.group.position.set(-7.5, GROUND_Y, -2.5);
    this.group.add(this.cottage.group);

    this.workbench = buildWorkbenchStation();
    this.workbench.group.position.set(-3.55, GROUND_Y, -2.2);
    this.group.add(this.workbench.group);

    const chest = buildStorageChest();
    chest.position.set(-5.65, GROUND_Y, 1.95);
    this.group.add(chest);

    const nest = buildPetNest();
    nest.position.set(-10.0, GROUND_Y, 0.2);
    this.group.add(nest);

    this.mine = buildMineEntrance();
    this.mine.group.position.set(6.5, GROUND_Y, -5.0);
    this.group.add(this.mine.group);

    // Wooden footbridge spanning creek (x: -1..0, z: 1..2)
    const bridge = buildWoodBridge(3.2);
    bridge.position.set(-0.5, GROUND_Y + 0.04, 1.5);
    this.group.add(bridge);

    // Farm plot wooden fences around x: -9..-5, z: 3..5 (open gate facing north at x=-7, z=2.5)
    this.buildFarmFences();

    // Warm lantern posts along courtyard, farm corner, bridge, and mine approach
    const lanternPositions: [number, number, number][] = [
      [-5.2, GROUND_Y, 0.2],
      [-4.2, GROUND_Y, 3.6],
      [-2.1, GROUND_Y, 0.4],
      [1.8, GROUND_Y, 0.4],
      [4.5, GROUND_Y, -1.2],
    ];
    for (const [lx, ly, lz] of lanternPositions) {
      const lp = buildLanternPost();
      lp.group.position.set(lx, ly, lz);
      this.group.add(lp.group);
      this.lanterns.push(lp);
    }

    // 4. Populate biomes with harvestable voxel trees, ores, mushrooms & grass tufts
    this.populateNature();

    // 5. Seed starter Glow Radishes in the farm plot so the homestead feels alive right away
    this.setCropStage(-9, 3, 3);
    this.setCropStage(-8, 3, 2);
    this.setCropStage(-7, 3, 1);
    this.setCropStage(-6, 3, 3);
    this.setCropStage(-9, 4, 2);
    this.setCropStage(-8, 4, 0);

    // 6. Ambient firefly / pollen particles drifting around the island
    const fireflyCount = 46;
    const positions = new Float32Array(fireflyCount * 3);
    this.fireflyBasePos = new Float32Array(fireflyCount * 3);
    const rng = seededRand(999);
    for (let i = 0; i < fireflyCount; i += 1) {
      const fx = -11 + rng() * 22;
      const fy = GROUND_Y + 0.6 + rng() * 2.8;
      const fz = -8.5 + rng() * 17;
      positions[i * 3] = fx;
      positions[i * 3 + 1] = fy;
      positions[i * 3 + 2] = fz;
      this.fireflyBasePos[i * 3] = fx;
      this.fireflyBasePos[i * 3 + 1] = fy;
      this.fireflyBasePos[i * 3 + 2] = fz;
    }
    const fGeo = new THREE.BufferGeometry();
    fGeo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    this.fireflyMat = new THREE.PointsMaterial({
      color: 0xdfffa0,
      size: 0.22,
      transparent: true,
      opacity: 0.35,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
    });
    this.fireflyPoints = new THREE.Points(fGeo, this.fireflyMat);
    this.group.add(this.fireflyPoints);
  }

  private buildTerrain(): void {
    const tex = getTextures();
    const rng = seededRand(42);

    const grassMatAlt = createBlockMaterials(tex.grassAlt, tex.grassSide, tex.dirt);
    const grassMatFlw = createBlockMaterials(tex.grassFlower, tex.grassSide, tex.dirt);
    const pathMat = createBlockMaterials(tex.cobblePath, tex.dirt, tex.dirt);
    const sandMat = createBlockMaterials(tex.sand, tex.sand, tex.dirt);
    const cliffMat = createBlockMaterials(tex.grassTop, tex.stoneWall, tex.cliffDark);
    const cliffHighMat = createBlockMaterials(tex.stoneTop, tex.cliffDark, tex.cliffDark);

    const unitBoxGeo = new THREE.BoxGeometry(1, 1, 1);
    const waterPlaneGeo = new THREE.PlaneGeometry(1, 1);
    waterPlaneGeo.rotateX(-Math.PI / 2);

    for (let z = GRID_MIN_Z; z <= GRID_MAX_Z; z += 1) {
      for (let x = GRID_MIN_X; x <= GRID_MAX_X; x += 1) {
        const type = getInitialTile(x, z);
        this.tiles.set(tileKey(x, z), type);

        if (type === 'ocean') continue;

        if (type === 'water' || type === 'bridge') {
          // Creek bed underneath
          const bed = new THREE.Mesh(unitBoxGeo, createPixelMaterial(tex.dirt));
          bed.scale.set(1, 0.5, 1);
          bed.position.set(x, 0.15, z);
          bed.receiveShadow = true;
          this.group.add(bed);

          const wTile = new THREE.Mesh(waterPlaneGeo, this.creekMat);
          wTile.position.set(x, CREEK_Y, z);
          wTile.receiveShadow = true;
          this.group.add(wTile);
          continue;
        }

        const topY = tileElevation(type);
        const height =
          type === 'cliff_high'
            ? 3.1
            : type === 'cliff_low'
              ? 2.1
              : type === 'sand'
                ? 0.96
                : 1.1;

        let mats: THREE.MeshStandardMaterial[];
        if (type === 'path') mats = pathMat;
        else if (type === 'sand') mats = sandMat;
        else if (type === 'cliff_low') mats = cliffMat;
        else if (type === 'cliff_high') mats = cliffHighMat;
        else if (type === 'farm_tilled') mats = this.farmDryMat;
        else if (type === 'farm_wet') mats = this.farmWetMat;
        else {
          const r = rng();
          mats = r < 0.16 ? grassMatFlw : r < 0.5 ? grassMatAlt : this.grassTileMat;
        }

        const tileMesh = new THREE.Mesh(unitBoxGeo, mats);
        tileMesh.scale.set(1, height, 1);
        tileMesh.position.set(x, topY - height / 2, z);
        tileMesh.receiveShadow = true;
        tileMesh.castShadow = type === 'cliff_low' || type === 'cliff_high';
        tileMesh.userData = { gx: x, gz: z, isGroundTile: true };
        this.group.add(tileMesh);

        if (
          type === 'grass' ||
          type === 'farm_empty' ||
          type === 'farm_tilled' ||
          type === 'farm_wet' ||
          type === 'path'
        ) {
          this.tilePickMeshes.push(tileMesh);
        }

        if (type === 'farm_empty' || type === 'farm_tilled' || type === 'farm_wet') {
          this.farmPlots.set(tileKey(x, z), {
            gx: x,
            gz: z,
            tilled: type === 'farm_tilled' || type === 'farm_wet',
            wet: type === 'farm_wet',
            cropStage: null,
            growth: 0,
            soilMesh: tileMesh,
            cropMesh: null,
          });
        }
      }
    }
  }

  private buildFarmFences(): void {
    // North fence behind plot (gap at x=-7 for cozy gate)
    for (let x = -9; x <= -5; x += 1) {
      if (x === -7) continue;
      const f = buildFenceSection('x');
      f.position.set(x, GROUND_Y, 2.52);
      this.group.add(f);
    }
    // South fence
    for (let x = -9; x <= -5; x += 1) {
      const f = buildFenceSection('x');
      f.position.set(x, GROUND_Y, 5.52);
      this.group.add(f);
    }
    // West & East sides
    for (let z = 3; z <= 5; z += 1) {
      const fw = buildFenceSection('z');
      fw.position.set(-9.52, GROUND_Y, z);
      this.group.add(fw);

      const fe = buildFenceSection('z');
      fe.position.set(-4.48, GROUND_Y, z);
      this.group.add(fe);
    }
  }

  private addTree(variant: 'oak' | 'pine' | 'blossom', x: number, z: number, seed: number): void {
    const h = buildPixelTree(variant, seed);
    h.group.position.set(x, GROUND_Y, z);
    this.group.add(h.group);
    this.resources.push({
      id: `tree_${x}_${z}`,
      kind: 'tree',
      x,
      z,
      radius: 0.62,
      hp: 3,
      maxHp: 3,
      dropItem: 'wood',
      dropCount: 2,
      group: h.group,
      canopy: h.canopy,
      swayPhase: seed * 1.13,
      shakeTimer: 0,
      alive: true,
    });
  }

  private addOre(variant: 'stone' | 'copper' | 'crystal', x: number, z: number, seed: number): void {
    const h = buildOreNode(variant, seed);
    h.group.position.set(x, GROUND_Y, z);
    this.group.add(h.group);
    this.resources.push({
      id: `${variant}_${x}_${z}`,
      kind: variant,
      x,
      z,
      radius: 0.56,
      hp: variant === 'crystal' ? 4 : 3,
      maxHp: variant === 'crystal' ? 4 : 3,
      dropItem: variant,
      dropCount: variant === 'stone' ? 2 : 1,
      group: h.group,
      swayPhase: seed * 0.7,
      shakeTimer: 0,
      alive: true,
      emissiveMat: h.emissiveMat,
    });
  }

  private addMushroom(x: number, z: number, seed: number): void {
    const h = buildGlowMushroom(seed);
    h.group.position.set(x, GROUND_Y, z);
    this.group.add(h.group);
    this.resources.push({
      id: `mush_${x}_${z}`,
      kind: 'mushroom',
      x,
      z,
      radius: 0.55,
      hp: 2,
      maxHp: 2,
      dropItem: 'crystal',
      dropCount: 1,
      group: h.group,
      swayPhase: seed * 0.9,
      shakeTimer: 0,
      alive: true,
      emissiveMat: h.capMat,
    });
  }

  private populateNature(): void {
    // Northwest Glow-Fungi Grove Fringe
    this.addTree('pine', -10.5, -5.0, 11);
    this.addTree('pine', -7.2, -6.5, 17);
    this.addTree('pine', -4.2, -6.2, 23);
    this.addMushroom(-8.5, -5.6, 31);
    this.addMushroom(-5.4, -5.2, 37);
    this.addMushroom(-9.8, -3.5, 41);
    this.addOre('crystal', -6.0, -7.8, 43);
    this.addOre('crystal', -3.6, -4.5, 47);

    // West / South Homestead framing trees
    this.addTree('oak', -11.2, 2.8, 53);
    this.addTree('blossom', -10.2, 6.2, 59);
    this.addTree('oak', -3.2, 6.6, 61);

    // Northeast Ancient Mine Foothills ore cluster
    this.addOre('copper', 3.4, -3.2, 67);
    this.addOre('copper', 8.8, -2.5, 71);
    this.addOre('stone', 4.2, -1.5, 73);
    this.addOre('stone', 9.2, -0.8, 79);
    this.addOre('crystal', 8.2, -3.6, 83);
    this.addOre('copper', 2.8, -5.2, 89);

    // Southeast Wild Meadow
    this.addTree('oak', 8.8, 3.6, 97);
    this.addTree('blossom', 6.8, 6.5, 101);
    this.addTree('oak', 3.5, 7.2, 103);
    this.addOre('stone', 7.4, 1.8, 107);
    this.addOre('copper', 9.6, 1.2, 109);

    // Decorative grass tufts, wildflowers & waterside reeds
    const grassSpots: [number, number, 'grass' | 'flower' | 'reed'][] = [
      [-6.5, 1.8, 'flower'],
      [-4.2, 2.1, 'grass'],
      [-3.1, 4.2, 'flower'],
      [-10.4, 3.5, 'flower'],
      [-1.7, 3.6, 'reed'],
      [-1.8, 5.2, 'reed'],
      [0.8, -0.8, 'reed'],
      [0.9, 4.4, 'reed'],
      [1.2, 6.2, 'reed'],
      [-2.8, -4.5, 'reed'],
      [4.5, 4.8, 'flower'],
      [6.2, 3.9, 'grass'],
      [5.5, 5.8, 'flower'],
      [7.8, 5.0, 'flower'],
      [2.6, 4.6, 'grass'],
      [-6.8, -4.6, 'grass'],
      [-8.5, -6.8, 'flower'],
    ];
    grassSpots.forEach(([x, z, kind], idx) => {
      const card = buildCrossFoliage(kind);
      card.position.set(x, GROUND_Y - 0.02, z);
      card.rotation.y = idx * 0.7;
      this.group.add(card);
      this.foliageCards.push({ group: card, phase: idx * 0.85 });
    });
  }

  public getTile(gx: number, gz: number): TileType {
    return this.tiles.get(tileKey(gx, gz)) ?? 'ocean';
  }

  public getGroundHeight(wx: number, wz: number): number {
    const t = this.getTile(Math.round(wx), Math.round(wz));
    if (t === 'bridge') return GROUND_Y + 0.14;
    if (t === 'farm_tilled' || t === 'farm_wet') return GROUND_Y - 0.03;
    return GROUND_Y;
  }

  public isWalkable(wx: number, wz: number, radius = 0.28): boolean {
    const samples: [number, number][] = [
      [wx, wz],
      [wx + radius, wz],
      [wx - radius, wz],
      [wx, wz + radius],
      [wx, wz - radius],
    ];
    for (const [sx, sz] of samples) {
      const gx = Math.round(sx);
      const gz = Math.round(sz);
      if (!isInsideGrid(gx, gz)) return false;
      const t = this.getTile(gx, gz);
      if (t === 'ocean' || t === 'water' || t === 'cliff_low' || t === 'cliff_high') {
        return false;
      }
    }

    for (const c of STATIC_COLLIDERS) {
      if (
        wx + radius > c.minX &&
        wx - radius < c.maxX &&
        wz + radius > c.minZ &&
        wz - radius < c.maxZ
      ) {
        return false;
      }
    }

    for (const r of this.resources) {
      if (!r.alive) continue;
      const dx = wx - r.x;
      const dz = wz - r.z;
      const minD = radius + r.radius * 0.68;
      if (dx * dx + dz * dz < minD * minD) return false;
    }

    return true;
  }

  public ensureFarmPlot(gx: number, gz: number): FarmPlotState | null {
    const k = tileKey(gx, gz);
    const existing = this.farmPlots.get(k);
    if (existing) return existing;

    const t = this.getTile(gx, gz);
    if (t !== 'grass') return null;

    // Only allow tilling inside the homestead / meadow flat ground
    const soilMesh = this.tilePickMeshes.find((m) => m.userData.gx === gx && m.userData.gz === gz);
    if (!soilMesh) return null;

    const plot: FarmPlotState = {
      gx,
      gz,
      tilled: false,
      wet: false,
      cropStage: null,
      growth: 0,
      soilMesh,
      cropMesh: null,
    };
    this.farmPlots.set(k, plot);
    return plot;
  }

  public tillTile(gx: number, gz: number): boolean {
    const plot = this.ensureFarmPlot(gx, gz);
    if (!plot || plot.tilled) return false;
    plot.tilled = true;
    plot.wet = false;
    this.tiles.set(tileKey(gx, gz), 'farm_tilled');
    plot.soilMesh.material = this.farmDryMat;
    plot.soilMesh.position.y = GROUND_Y - 0.03 - 1.1 / 2;
    return true;
  }

  public waterTile(gx: number, gz: number): boolean {
    const plot = this.farmPlots.get(tileKey(gx, gz));
    if (!plot || !plot.tilled || plot.wet) return false;
    plot.wet = true;
    this.tiles.set(tileKey(gx, gz), 'farm_wet');
    plot.soilMesh.material = this.farmWetMat;
    return true;
  }

  public plantCrop(gx: number, gz: number): boolean {
    const plot = this.farmPlots.get(tileKey(gx, gz));
    if (!plot || !plot.tilled || plot.cropStage !== null) return false;
    this.setCropStage(gx, gz, 0);
    return true;
  }

  public setCropStage(gx: number, gz: number, stage: CropStage): void {
    const plot = this.farmPlots.get(tileKey(gx, gz));
    if (!plot) return;
    if (plot.cropMesh) {
      this.group.remove(plot.cropMesh);
    }
    const mesh = buildCropMesh('glow_radish', stage);
    mesh.position.set(gx, GROUND_Y - 0.03, gz);
    this.group.add(mesh);
    plot.cropStage = stage;
    plot.growth = stage;
    plot.cropMesh = mesh;
  }

  public harvestCrop(gx: number, gz: number): boolean {
    const plot = this.farmPlots.get(tileKey(gx, gz));
    if (!plot || plot.cropStage !== 3) return false;
    if (plot.cropMesh) {
      this.group.remove(plot.cropMesh);
      plot.cropMesh = null;
    }
    plot.cropStage = null;
    plot.growth = 0;
    plot.wet = false;
    this.tiles.set(tileKey(gx, gz), 'farm_tilled');
    plot.soilMesh.material = this.farmDryMat;
    return true;
  }

  public advanceCrops(dt: number): void {
    for (const plot of this.farmPlots.values()) {
      if (plot.cropStage === null || plot.cropStage >= 3) continue;
      const rate = plot.wet ? 0.2 : 0.06; // ~5s per stage when watered
      plot.growth = Math.min(3, plot.growth + dt * rate);
      const nextStage = Math.floor(plot.growth) as CropStage;
      if (nextStage > plot.cropStage) {
        this.setCropStage(plot.gx, plot.gz, nextStage);
      }
    }
  }

  public getNearestDryCropTile(wx: number, wz: number): FarmPlotState | null {
    let best: FarmPlotState | null = null;
    let bestD2 = Infinity;
    for (const plot of this.farmPlots.values()) {
      if (!plot.tilled || plot.wet) continue;
      if (plot.cropStage === null && Math.abs(plot.gx + 7) > 3) continue;
      const dx = plot.gx - wx;
      const dz = plot.gz - wz;
      const d2 = dx * dx + dz * dz;
      if (d2 < bestD2) {
        bestD2 = d2;
        best = plot;
      }
    }
    return best;
  }

  public getNearestMatureCropTile(wx: number, wz: number): FarmPlotState | null {
    let best: FarmPlotState | null = null;
    let bestD2 = Infinity;
    for (const plot of this.farmPlots.values()) {
      if (plot.cropStage !== 3) continue;
      const dx = plot.gx - wx;
      const dz = plot.gz - wz;
      const d2 = dx * dx + dz * dz;
      if (d2 < bestD2) {
        bestD2 = d2;
        best = plot;
      }
    }
    return best;
  }

  public damageResourceAt(
    wx: number,
    wz: number,
    maxDist: number,
    damage: number,
  ): { node: HarvestableNode; destroyed: boolean } | null {
    let target: HarvestableNode | null = null;
    let bestD = maxDist;
    for (const node of this.resources) {
      if (!node.alive) continue;
      const d = Math.hypot(node.x - wx, node.z - wz);
      if (d <= bestD) {
        bestD = d;
        target = node;
      }
    }
    if (!target) return null;

    target.hp -= damage;
    target.shakeTimer = 0.22;
    if (target.hp <= 0) {
      target.alive = false;
      target.group.visible = false;
      return { node: target, destroyed: true };
    }
    return { node: target, destroyed: false };
  }

  public updateEnvironment(dt: number, nightFactor: number): void {
    this.elapsed += dt;
    const tex = getTextures();

    // Gentle scrolling water textures
    tex.ocean.offset.x = (tex.ocean.offset.x + dt * 0.045) % 1;
    tex.ocean.offset.y = (tex.ocean.offset.y + dt * 0.018) % 1;
    tex.water.offset.y = (tex.water.offset.y + dt * 0.16) % 1;

    // Gentle breeze on trees & foliage + hit shake feedback
    for (const r of this.resources) {
      if (!r.alive) continue;
      if (r.canopy) {
        r.canopy.rotation.z = Math.sin(this.elapsed * 1.4 + r.swayPhase) * 0.025;
      }
      if (r.shakeTimer > 0) {
        r.shakeTimer = Math.max(0, r.shakeTimer - dt);
        const s = r.shakeTimer * 0.35;
        r.group.position.x = r.x + Math.sin(this.elapsed * 55) * s;
      } else {
        r.group.position.x = r.x;
      }
      if (r.emissiveMat) {
        if (r.kind === 'mushroom') {
          r.emissiveMat.emissiveIntensity =
            0.35 + nightFactor * 0.72 + Math.sin(this.elapsed * 2 + r.swayPhase) * 0.08;
        } else if (r.kind === 'crystal') {
          r.emissiveMat.emissiveIntensity = 0.45 + nightFactor * 0.65;
        }
      }
    }

    for (const f of this.foliageCards) {
      f.group.rotation.z = Math.sin(this.elapsed * 1.9 + f.phase) * 0.06;
    }

    // Ramp warm cottage windows, lanterns, furnace & mine light up as dusk/night falls!
    const windowGlow = 0.15 + nightFactor * 1.45;
    for (const wm of this.cottage.windowMaterials) {
      wm.emissiveIntensity = windowGlow;
    }
    const flicker = 1 + Math.sin(this.elapsed * 9.5) * 0.06 + Math.cos(this.elapsed * 14.3) * 0.04;
    this.cottage.lanternLight.intensity = (0.7 + nightFactor * 5.2) * flicker;
    this.cottage.lanternBulbMat.emissiveIntensity = 0.95 + nightFactor * 1.65;

    this.workbench.emberLight.intensity = (0.9 + nightFactor * 4.2) * flicker;
    (this.workbench.emberMesh.material as THREE.MeshStandardMaterial).emissiveIntensity =
      (1.4 + nightFactor * 1.5) * flicker;

    this.mine.lanternLight.intensity = (0.8 + nightFactor * 5.4) * flicker;

    for (const lp of this.lanterns) {
      lp.light.intensity = (0.45 + nightFactor * 4.6) * flicker;
      lp.bulbMat.emissiveIntensity = 0.8 + nightFactor * 1.8;
    }

    // Drift glowing fireflies around the island (more vivid at dusk/night)
    const posAttr = this.fireflyPoints.geometry.getAttribute('position') as THREE.BufferAttribute;
    const count = posAttr.count;
    for (let i = 0; i < count; i += 1) {
      const bx = this.fireflyBasePos[i * 3];
      const by = this.fireflyBasePos[i * 3 + 1];
      const bz = this.fireflyBasePos[i * 3 + 2];
      posAttr.setXYZ(
        i,
        bx + Math.sin(this.elapsed * 0.65 + i * 1.3) * 0.7,
        by + Math.sin(this.elapsed * 1.15 + i * 0.9) * 0.35,
        bz + Math.cos(this.elapsed * 0.55 + i * 1.7) * 0.7,
      );
    }
    posAttr.needsUpdate = true;
    this.fireflyMat.opacity = 0.16 + nightFactor * 0.78;
    this.fireflyMat.size = 0.18 + nightFactor * 0.14;
  }
}
