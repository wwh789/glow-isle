import * as THREE from 'three';
import { getTextures } from '../assets/pixelTextures';
import { createBox, createEmissiveMaterial, createPixelMaterial } from './voxelHelper';

export interface HomesteadCottageHandle {
  group: THREE.Group;
  windowMaterials: THREE.MeshStandardMaterial[];
  lanternLight: THREE.PointLight;
  lanternBulbMat: THREE.MeshStandardMaterial;
  chimneyTop: THREE.Vector3;
}

export function buildHomesteadCottage(): HomesteadCottageHandle {
  const tex = getTextures();
  const group = new THREE.Group();

  const stoneMat = createPixelMaterial(tex.stoneBrick);
  const wallMat = createPixelMaterial(tex.timberWall);
  const beamMat = createPixelMaterial(tex.woodDark);
  const plankMat = createPixelMaterial(tex.woodPlank);
  const roofMat = createPixelMaterial(tex.roofTile);
  const doorMat = createPixelMaterial(tex.woodDoor);

  // Stone foundation (3.4 x 0.4 x 2.8)
  group.add(createBox(3.4, 0.4, 2.8, stoneMat, 0, 0, 0));
  // Front stone step
  group.add(createBox(1.1, 0.18, 0.55, stoneMat, 0, 0, 1.55));
  // Front wooden porch deck
  group.add(createBox(2.2, 0.12, 0.65, plankMat, 0, 0.3, 1.55));

  // Main timber-plaster body (3.2 x 1.75 x 2.5)
  group.add(createBox(3.16, 1.75, 2.48, wallMat, 0, 0.4, 0));

  // Corner timber pillars
  for (const cx of [-1.58, 1.58]) {
    for (const cz of [-1.24, 1.24]) {
      group.add(createBox(0.22, 1.8, 0.22, beamMat, cx, 0.4, cz));
    }
  }

  // Front wooden door (+Z facing)
  group.add(createBox(0.76, 1.22, 0.1, beamMat, 0, 0.4, 1.24));
  group.add(createBox(0.64, 1.12, 0.08, doorMat, 0, 0.42, 1.28));

  // Glowing front & side windows
  const windowMaterials: THREE.MeshStandardMaterial[] = [];
  const makeWindowMat = (): THREE.MeshStandardMaterial => {
    const m = new THREE.MeshStandardMaterial({
      map: tex.windowGlow,
      color: 0xffffff,
      emissive: 0xffb84d,
      emissiveMap: tex.windowGlow,
      emissiveIntensity: 0.18,
      roughness: 0.3,
      metalness: 0.1,
    });
    windowMaterials.push(m);
    return m;
  };

  // Two front windows flanking door
  for (const wx of [-0.95, 0.95]) {
    const wMat = makeWindowMat();
    group.add(createBox(0.62, 0.62, 0.09, beamMat, wx, 0.95, 1.24));
    group.add(createBox(0.5, 0.5, 0.08, wMat, wx, 1.01, 1.27, { castShadow: false }));
    // Flower box sill
    group.add(createBox(0.66, 0.12, 0.2, beamMat, wx, 0.85, 1.32));
    group.add(createBox(0.54, 0.1, 0.12, createPixelMaterial(tex.oakLeaf), wx, 0.97, 1.34));
  }

  // Side windows (+X and -X)
  for (const side of [-1, 1]) {
    const wMat = makeWindowMat();
    group.add(createBox(0.09, 0.62, 0.68, beamMat, side * 1.58, 0.95, 0.05));
    group.add(createBox(0.08, 0.5, 0.56, wMat, side * 1.61, 1.01, 0.05, { castShadow: false }));
  }

  // Stepped pitched voxel terracotta roof + gable infill
  const layers = 6;
  const baseRoofY = 2.08;
  for (let i = 0; i < layers; i += 1) {
    const depth = 3.2 - i * 0.48;
    const width = 3.86;
    const y = baseRoofY + i * 0.28;
    group.add(createBox(width, 0.3, Math.max(0.42, depth), roofMat, 0, y, 0));
    // Timber gable wall slice inside roof overhang
    if (i < layers - 1) {
      group.add(createBox(3.18, 0.29, Math.max(0.24, depth - 0.54), wallMat, 0, y, 0));
    }
  }
  // Roof ridge cap beam
  group.add(createBox(3.96, 0.18, 0.38, beamMat, 0, baseRoofY + layers * 0.28 - 0.04, 0));

  // Front porch awning & posts
  group.add(createBox(1.85, 0.14, 0.72, roofMat, 0, 1.76, 1.54, { rotX: 0.14 }));
  group.add(createBox(0.14, 1.38, 0.14, beamMat, -0.82, 0.4, 1.8));
  group.add(createBox(0.14, 1.38, 0.14, beamMat, 0.82, 0.4, 1.8));

  // Stone chimney on east (+X) side
  group.add(createBox(0.68, 2.3, 0.68, stoneMat, 1.52, 0.4, -0.6));
  group.add(createBox(0.62, 1.55, 0.62, stoneMat, 1.35, 2.5, -0.6));
  group.add(createBox(0.76, 0.18, 0.76, stoneMat, 1.35, 4.02, -0.6));
  // Dark flue opening
  group.add(
    createBox(
      0.38,
      0.06,
      0.38,
      new THREE.MeshBasicMaterial({ color: 0x1a1715 }),
      1.35,
      4.18,
      -0.6,
      { castShadow: false },
    ),
  );

  // Hanging amber porch lantern
  group.add(createBox(0.05, 0.26, 0.05, createPixelMaterial(tex.iron), 0.56, 1.52, 1.72));
  const lanternBulbMat = createEmissiveMaterial(null, 0xffe49e, 0xffaa33, 1.35);
  group.add(createBox(0.2, 0.24, 0.2, lanternBulbMat, 0.56, 1.28, 1.72, { castShadow: false }));
  group.add(createBox(0.24, 0.05, 0.24, createPixelMaterial(tex.iron), 0.56, 1.52, 1.72));
  group.add(createBox(0.24, 0.05, 0.24, createPixelMaterial(tex.iron), 0.56, 1.24, 1.72));

  const lanternLight = new THREE.PointLight(0xffb454, 1.5, 9, 1.6);
  lanternLight.position.set(0.56, 1.4, 2.05);
  group.add(lanternLight);

  return {
    group,
    windowMaterials,
    lanternLight,
    lanternBulbMat,
    chimneyTop: new THREE.Vector3(1.35, 4.35, -0.6),
  };
}

export interface WorkbenchHandle {
  group: THREE.Group;
  emberLight: THREE.PointLight;
  emberMesh: THREE.Mesh;
}

export function buildWorkbenchStation(): WorkbenchHandle {
  const tex = getTextures();
  const group = new THREE.Group();

  const plankMat = createPixelMaterial(tex.woodPlank);
  const darkWoodMat = createPixelMaterial(tex.woodDark);
  const stoneMat = createPixelMaterial(tex.stoneBrick);
  const ironMat = createPixelMaterial(tex.iron, { metalness: 0.55, roughness: 0.45 });
  const furnaceFaceMat = new THREE.MeshStandardMaterial({
    map: tex.furnaceFront,
    emissive: 0xff6f22,
    emissiveMap: tex.furnaceFront,
    emissiveIntensity: 0.42,
    roughness: 0.8,
  });

  // Crafting Workbench (West side)
  group.add(createBox(1.3, 0.14, 0.78, plankMat, -0.75, 0.68, 0));
  for (const lx of [-1.28, -0.22]) {
    for (const lz of [-0.28, 0.28]) {
      group.add(createBox(0.14, 0.68, 0.14, darkWoodMat, lx, 0, lz));
    }
  }
  group.add(createBox(1.06, 0.08, 0.56, plankMat, -0.75, 0.22, 0));
  // Tiny tools & scroll on workbench top
  group.add(createBox(0.32, 0.03, 0.26, createPixelMaterial(tex.timberWall), -0.98, 0.82, 0.04));
  group.add(createBox(0.08, 0.06, 0.4, darkWoodMat, -0.45, 0.82, -0.05, { rotY: 0.35 }));
  group.add(createBox(0.24, 0.1, 0.12, ironMat, -0.41, 0.82, -0.2, { rotY: 0.35 }));
  // Copper ingot stack
  group.add(
    createBox(
      0.24,
      0.1,
      0.14,
      new THREE.MeshStandardMaterial({ color: 0xde7a3c, metalness: 0.45, roughness: 0.4 }),
      -1.08,
      0.82,
      -0.22,
    ),
  );

  // Stone Smelting Furnace (East side, facing +Z)
  const fMats = [stoneMat, stoneMat, stoneMat, stoneMat, furnaceFaceMat, stoneMat];
  group.add(createBox(1.0, 0.96, 0.96, fMats, 0.55, 0, -0.1));
  group.add(createBox(0.76, 0.36, 0.72, stoneMat, 0.55, 0.96, -0.1));
  group.add(createBox(0.46, 0.68, 0.46, stoneMat, 0.55, 1.32, -0.18));
  group.add(createBox(0.56, 0.12, 0.56, stoneMat, 0.55, 1.98, -0.18));

  const emberMat = createEmissiveMaterial(null, 0xffaa33, 0xff621a, 2.0);
  const emberMesh = createBox(0.38, 0.24, 0.08, emberMat, 0.55, 0.18, 0.39, { castShadow: false });
  group.add(emberMesh);

  const emberLight = new THREE.PointLight(0xff7b29, 1.2, 6.5, 1.8);
  emberLight.position.set(0.55, 0.45, 0.85);
  group.add(emberLight);

  // Mini Anvil in front-east
  group.add(createBox(0.38, 0.14, 0.28, ironMat, 1.38, 0, 0.22));
  group.add(createBox(0.22, 0.22, 0.2, ironMat, 1.38, 0.14, 0.22));
  group.add(createBox(0.56, 0.18, 0.24, ironMat, 1.38, 0.36, 0.22));
  group.add(createBox(0.18, 0.1, 0.14, ironMat, 1.72, 0.4, 0.22));

  return { group, emberLight, emberMesh };
}

export interface MineEntranceHandle {
  group: THREE.Group;
  lanternLight: THREE.PointLight;
}

export function buildMineEntrance(): MineEntranceHandle {
  const tex = getTextures();
  const group = new THREE.Group();

  const cliffMat = createPixelMaterial(tex.stoneWall);
  const darkCliffMat = createPixelMaterial(tex.cliffDark);
  const grassTopMat = createPixelMaterial(tex.grassTop);
  const timberMat = createPixelMaterial(tex.mineTimber);
  const ironMat = createPixelMaterial(tex.iron, { metalness: 0.5, roughness: 0.5 });

  // Outer rocky cliff facade
  group.add(createBox(3.8, 2.7, 1.8, darkCliffMat, 0, 0, -0.3));
  group.add(createBox(1.1, 2.35, 0.85, cliffMat, -1.45, 0, 0.65));
  group.add(createBox(1.1, 2.35, 0.85, cliffMat, 1.45, 0, 0.65));
  group.add(createBox(2.2, 0.72, 0.9, cliffMat, 0, 2.0, 0.65));
  // Overhanging turf cap
  group.add(createBox(4.0, 0.26, 2.0, [cliffMat, cliffMat, grassTopMat, cliffMat, cliffMat, cliffMat], 0, 2.7, -0.25));
  group.add(createBox(2.6, 0.22, 1.1, [cliffMat, cliffMat, grassTopMat, cliffMat, cliffMat, cliffMat], 0, 2.7, 0.65));

  // Pitch-dark mine tunnel opening
  group.add(
    createBox(1.85, 1.98, 0.5, new THREE.MeshBasicMaterial({ color: 0x0b0d14 }), 0, 0, 0.62, {
      castShadow: false,
      receiveShadow: false,
    }),
  );

  // Heavy oak support frame
  group.add(createBox(0.28, 2.06, 0.34, timberMat, -0.92, 0, 0.92));
  group.add(createBox(0.28, 2.06, 0.34, timberMat, 0.92, 0, 0.92));
  group.add(createBox(2.38, 0.3, 0.42, timberMat, 0, 1.96, 0.92));
  // Corner braces
  group.add(createBox(0.14, 0.46, 0.2, timberMat, -0.7, 1.62, 0.92, { rotZ: -0.78 }));
  group.add(createBox(0.14, 0.46, 0.2, timberMat, 0.7, 1.62, 0.92, { rotZ: 0.78 }));

  // Wooden sleepers & iron minecart rails extending +Z
  for (let i = 0; i < 6; i += 1) {
    group.add(createBox(1.12, 0.06, 0.16, timberMat, 0, 0, 0.85 + i * 0.48));
  }
  group.add(createBox(0.08, 0.08, 3.0, ironMat, -0.38, 0.06, 2.0));
  group.add(createBox(0.08, 0.08, 3.0, ironMat, 0.38, 0.06, 2.0));

  // Ore-filled wooden minecart on the rails
  const cartZ = 2.45;
  group.add(createBox(0.92, 0.1, 1.12, timberMat, 0, 0.24, cartZ));
  group.add(createBox(0.92, 0.56, 0.1, timberMat, 0, 0.34, cartZ + 0.51));
  group.add(createBox(0.92, 0.56, 0.1, timberMat, 0, 0.34, cartZ - 0.51));
  group.add(createBox(0.1, 0.56, 1.12, timberMat, -0.41, 0.34, cartZ));
  group.add(createBox(0.1, 0.56, 1.12, timberMat, 0.41, 0.34, cartZ));
  // Iron straps
  group.add(createBox(0.96, 0.07, 1.16, ironMat, 0, 0.78, cartZ));
  // Wheels
  for (const wx of [-0.38, 0.38]) {
    for (const wz of [cartZ - 0.36, cartZ + 0.36]) {
      group.add(createBox(0.1, 0.22, 0.22, ironMat, wx, 0.08, wz));
    }
  }
  // Copper & glowing cyan crystal chunks brimming in the cart
  const copperMat = new THREE.MeshStandardMaterial({ color: 0xe68443, roughness: 0.5, metalness: 0.35 });
  const crystalMat = createEmissiveMaterial(tex.crystalOre, 0x4defff, 0x26d9f0, 1.2);
  group.add(createBox(0.32, 0.28, 0.32, copperMat, -0.18, 0.65, cartZ - 0.12, { rotY: 0.4 }));
  group.add(createBox(0.28, 0.24, 0.28, cliffMat, 0.16, 0.65, cartZ + 0.18, { rotY: 0.2 }));
  group.add(createBox(0.24, 0.42, 0.22, crystalMat, 0.14, 0.72, cartZ - 0.12, { rotZ: -0.25, rotX: 0.2 }));
  group.add(createBox(0.2, 0.3, 0.2, crystalMat, -0.06, 0.72, cartZ + 0.22, { rotZ: 0.2 }));

  // Hanging mine lantern
  group.add(createBox(0.05, 0.22, 0.05, ironMat, -0.92, 1.72, 1.18));
  group.add(
    createBox(0.2, 0.24, 0.2, createEmissiveMaterial(null, 0xffe49c, 0xffaa33, 1.7), -0.92, 1.48, 1.18, {
      castShadow: false,
    }),
  );
  const lanternLight = new THREE.PointLight(0xffb555, 1.8, 10, 1.6);
  lanternLight.position.set(-0.92, 1.55, 1.5);
  group.add(lanternLight);

  return { group, lanternLight };
}

export interface LanternPostHandle {
  group: THREE.Group;
  light: THREE.PointLight;
  bulbMat: THREE.MeshStandardMaterial;
}

export function buildLanternPost(): LanternPostHandle {
  const tex = getTextures();
  const group = new THREE.Group();
  const woodMat = createPixelMaterial(tex.woodDark);
  const stoneMat = createPixelMaterial(tex.stoneBrick);
  const ironMat = createPixelMaterial(tex.iron);

  group.add(createBox(0.32, 0.18, 0.32, stoneMat, 0, 0, 0));
  group.add(createBox(0.16, 1.72, 0.16, woodMat, 0, 0.18, 0));
  group.add(createBox(0.56, 0.12, 0.12, woodMat, 0.2, 1.78, 0));
  group.add(createBox(0.06, 0.16, 0.06, ironMat, 0.42, 1.62, 0));

  const bulbMat = createEmissiveMaterial(null, 0xffe9a8, 0xffb340, 1.6);
  group.add(createBox(0.24, 0.3, 0.24, bulbMat, 0.42, 1.32, 0, { castShadow: false }));
  group.add(createBox(0.3, 0.06, 0.3, ironMat, 0.42, 1.62, 0));
  group.add(createBox(0.28, 0.05, 0.28, ironMat, 0.42, 1.28, 0));

  const light = new THREE.PointLight(0xffb85c, 1.2, 8.5, 1.6);
  light.position.set(0.42, 1.46, 0.05);
  group.add(light);

  return { group, light, bulbMat };
}

export function buildWoodBridge(lengthTiles: number): THREE.Group {
  const tex = getTextures();
  const group = new THREE.Group();
  const plankMat = createPixelMaterial(tex.woodPlank);
  const postMat = createPixelMaterial(tex.woodDark);

  const deckWidth = 2.05;
  const totalLen = lengthTiles;
  const numPlanks = lengthTiles * 3;
  const plankLen = totalLen / numPlanks;

  for (let i = 0; i < numPlanks; i += 1) {
    const px = -totalLen / 2 + plankLen * (i + 0.5);
    const jitterY = (i % 2) * 0.015;
    group.add(createBox(plankLen - 0.04, 0.12, deckWidth, plankMat, px, 0 + jitterY, 0));
  }

  // Side beams
  group.add(createBox(totalLen + 0.15, 0.14, 0.14, postMat, 0, -0.1, -deckWidth / 2 + 0.08));
  group.add(createBox(totalLen + 0.15, 0.14, 0.14, postMat, 0, -0.1, deckWidth / 2 - 0.08));

  // Railings & support pilings
  const postCount = lengthTiles + 1;
  for (let i = 0; i < postCount; i += 1) {
    const px = -totalLen / 2 + i * (totalLen / (postCount - 1));
    for (const pz of [-deckWidth / 2 + 0.1, deckWidth / 2 - 0.1]) {
      group.add(createBox(0.14, 0.56, 0.14, postMat, px, 0.1, pz));
      group.add(createBox(0.16, 0.65, 0.16, postMat, px, -0.65, pz));
    }
  }
  group.add(createBox(totalLen + 0.08, 0.08, 0.1, plankMat, 0, 0.54, -deckWidth / 2 + 0.1));
  group.add(createBox(totalLen + 0.08, 0.08, 0.1, plankMat, 0, 0.54, deckWidth / 2 - 0.1));

  return group;
}

export function buildFenceSection(orientation: 'x' | 'z' | 'corner'): THREE.Group {
  const tex = getTextures();
  const group = new THREE.Group();
  const postMat = createPixelMaterial(tex.woodDark);
  const railMat = createPixelMaterial(tex.woodPlank);

  group.add(createBox(0.14, 0.64, 0.14, postMat, 0, 0, 0));
  if (orientation === 'x' || orientation === 'corner') {
    group.add(createBox(1.02, 0.09, 0.08, railMat, 0, 0.44, 0));
    group.add(createBox(1.02, 0.09, 0.08, railMat, 0, 0.22, 0));
  }
  if (orientation === 'z' || orientation === 'corner') {
    group.add(createBox(0.08, 0.09, 1.02, railMat, 0, 0.44, 0));
    group.add(createBox(0.08, 0.09, 1.02, railMat, 0, 0.22, 0));
  }
  return group;
}

export function buildPetNest(): THREE.Group {
  const tex = getTextures();
  const group = new THREE.Group();
  const woodMat = createPixelMaterial(tex.woodDark);
  const strawMat = createPixelMaterial(tex.straw);
  const eggMat = createEmissiveMaterial(null, 0x7ef2ff, 0x2ecde8, 0.35);

  // Low timber platform
  group.add(createBox(1.26, 0.14, 1.26, woodMat, 0, 0, 0));
  // Straw cushion ring
  group.add(createBox(1.08, 0.18, 1.08, strawMat, 0, 0.14, 0));
  group.add(createBox(1.16, 0.14, 0.2, strawMat, 0, 0.24, 0.44));
  group.add(createBox(1.16, 0.14, 0.2, strawMat, 0, 0.24, -0.44));
  group.add(createBox(0.2, 0.14, 0.88, strawMat, 0.44, 0.24, 0));
  group.add(createBox(0.2, 0.14, 0.88, strawMat, -0.44, 0.24, 0));

  // Dew Slime Egg nestled inside
  group.add(createBox(0.42, 0.42, 0.42, eggMat, 0, 0.28, 0));
  group.add(createBox(0.32, 0.16, 0.32, eggMat, 0, 0.68, 0));
  // Tiny leaf crown sprout on egg
  group.add(createBox(0.14, 0.12, 0.08, createPixelMaterial(tex.oakLeaf), 0.06, 0.84, 0, { rotZ: -0.35 }));

  // Mini incubator lantern stake
  group.add(createBox(0.08, 0.9, 0.08, woodMat, -0.58, 0, -0.52));
  group.add(
    createBox(0.2, 0.2, 0.2, createEmissiveMaterial(null, 0xffe49c, 0xffaa33, 1.4), -0.58, 0.88, -0.52, {
      castShadow: false,
    }),
  );

  return group;
}

export function buildStorageChest(): THREE.Group {
  const tex = getTextures();
  const group = new THREE.Group();
  const plankMat = createPixelMaterial(tex.woodPlank);
  const ironMat = createPixelMaterial(tex.iron, { metalness: 0.5, roughness: 0.45 });
  const goldMat = new THREE.MeshStandardMaterial({ color: 0xf0be43, metalness: 0.6, roughness: 0.35 });

  group.add(createBox(0.88, 0.42, 0.62, plankMat, 0, 0, 0));
  group.add(createBox(0.92, 0.2, 0.66, plankMat, 0, 0.42, 0));
  // Iron bands
  group.add(createBox(0.08, 0.64, 0.68, ironMat, -0.32, 0, 0));
  group.add(createBox(0.08, 0.64, 0.68, ironMat, 0.32, 0, 0));
  // Gold clasp facing +Z
  group.add(createBox(0.14, 0.18, 0.08, goldMat, 0, 0.32, 0.33));

  return group;
}
