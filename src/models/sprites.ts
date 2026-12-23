import * as THREE from 'three';
import { createSpriteGridTexture, getTextures } from '../assets/pixelTextures';
import { createBox, createEmissiveMaterial, createPixelMaterial } from './voxelHelper';

export type ItemId =
  | 'wood'
  | 'stone'
  | 'copper'
  | 'crystal'
  | 'slime_gel'
  | 'glow_radish'
  | 'radish_seed';

function createContactShadow(radiusX: number, radiusZ: number): THREE.Mesh {
  const geo = new THREE.PlaneGeometry(radiusX * 2, radiusZ * 2);
  geo.rotateX(-Math.PI / 2);
  const canvas = document.createElement('canvas');
  canvas.width = 32;
  canvas.height = 32;
  const ctx = canvas.getContext('2d');
  if (ctx) {
    const grad = ctx.createRadialGradient(16, 16, 2, 16, 16, 15);
    grad.addColorStop(0, 'rgba(15, 23, 35, 0.46)');
    grad.addColorStop(0.65, 'rgba(15, 23, 35, 0.22)');
    grad.addColorStop(1, 'rgba(15, 23, 35, 0)');
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, 32, 32);
  }
  const tex = new THREE.CanvasTexture(canvas);
  const mat = new THREE.MeshBasicMaterial({
    map: tex,
    transparent: true,
    depthWrite: false,
  });
  const mesh = new THREE.Mesh(geo, mat);
  mesh.position.y = 0.03;
  return mesh;
}

export interface SpriteActorRig {
  root: THREE.Group;
  visual: THREE.Group;
  sprite: THREE.Mesh;
  material: THREE.MeshStandardMaterial;
  shadow: THREE.Mesh;
  frames: THREE.CanvasTexture[];
  setFacing: (dirX: number) => void;
  setFrame: (idx: number) => void;
  setJumpHeight: (h: number) => void;
}

function buildBillboardRig(
  frames: THREE.CanvasTexture[],
  size: number,
  shadowRadius = 0.36,
  emissive?: { hex: number; intensity: number },
): SpriteActorRig {
  const root = new THREE.Group();
  const visual = new THREE.Group();
  const shadow = createContactShadow(shadowRadius, shadowRadius * 0.65);

  const geo = new THREE.PlaneGeometry(size, size);
  const material = new THREE.MeshStandardMaterial({
    map: frames[0],
    alphaTest: 0.45,
    side: THREE.DoubleSide,
    roughness: 0.8,
    metalness: 0.02,
    emissive: emissive ? emissive.hex : 0x000000,
    emissiveMap: emissive ? frames[0] : null,
    emissiveIntensity: emissive ? emissive.intensity : 0,
  });

  const sprite = new THREE.Mesh(geo, material);
  sprite.position.y = size * 0.48;
  sprite.castShadow = true;
  sprite.receiveShadow = false;

  // Keep a crisp tilted HD-2D sprite stance toward the tilted perspective camera
  visual.add(sprite);
  root.add(shadow, visual);

  return {
    root,
    visual,
    sprite,
    material,
    shadow,
    frames,
    setFacing: (dirX: number) => {
      if (Math.abs(dirX) > 0.05) {
        sprite.scale.x = dirX < 0 ? -1 : 1;
      }
    },
    setFrame: (idx: number) => {
      const f = frames[Math.abs(idx) % frames.length];
      if (material.map !== f) {
        material.map = f;
        if (emissive) {
          material.emissiveMap = f;
        }
        material.needsUpdate = true;
      }
    },
    setJumpHeight: (h: number) => {
      visual.position.y = h;
      const shrink = Math.max(0.5, 1 - h * 0.3);
      shadow.scale.set(shrink, 1, shrink);
    },
  };
}

// --- Player Sprite (16x16 adventurer-farmer with straw hat, scarf & teal tunic) ---
const PLAYER_PALETTE: Record<string, string> = {
  '.': 'transparent',
  o: '#2b1e16', // outline
  h: '#e6be6a', // straw hat
  H: '#f5d68a', // hat highlight
  r: '#c9563c', // hat ribbon / scarf
  s: '#f2c9a5', // skin
  e: '#231814', // eye
  t: '#3f8c7a', // tunic
  T: '#58b09c', // tunic highlight
  b: '#6f4a2e', // belt/boots
  p: '#3b4a66', // pants
};

const PLAYER_IDLE_1 = [
  '.....HHHHHH.....',
  '....HhhhhhhH....',
  '...oHhhhhhhHo...',
  '..oorrrrrrrroo..',
  '..oHHHHHHHHHoo..',
  '....osssssso....',
  '...osessessso...',
  '....osssssso....',
  '....orrrrrro....',
  '...oTttttttro...',
  '...otTTttTtro...',
  '...osttbbttso...',
  '....oppppppo....',
  '....oppooppo....',
  '....obboobbo....',
  '....oooo.ooo....',
];

const PLAYER_IDLE_2 = [
  '................',
  '.....HHHHHH.....',
  '....HhhhhhhH....',
  '...oHhhhhhhHo...',
  '..oorrrrrrrroo..',
  '..oHHHHHHHHHoo..',
  '....osssssso....',
  '...osessessso...',
  '....osssssso....',
  '...oorrrrrroo...',
  '...oTttttttTo...',
  '...osttbbttso...',
  '....oppppppo....',
  '....oppooppo....',
  '....obboobbo....',
  '....oooo.ooo....',
];

const PLAYER_WALK_1 = [
  '.....HHHHHH.....',
  '....HhhhhhhH....',
  '...oHhhhhhhHo...',
  '..oorrrrrrrroo..',
  '..oHHHHHHHHHoo..',
  '....osssssso....',
  '...osessessso...',
  '....osssssso....',
  '...oorrrrrroo...',
  '..oTTttttttTo...',
  '..osttTTtttro...',
  '....ottbbtto....',
  '....oppppppo....',
  '...oppo..oppo...',
  '...obbo..obbo...',
  '...oooo..oooo...',
];

const PLAYER_WALK_2 = [
  '.....HHHHHH.....',
  '....HhhhhhhH....',
  '...oHhhhhhhHo...',
  '..oorrrrrrrroo..',
  '..oHHHHHHHHHoo..',
  '....osssssso....',
  '...osessessso...',
  '....osssssso....',
  '....orrrrrro....',
  '...oTttttttTTo..',
  '...orttTTttso...',
  '....ottbbtto....',
  '....oppppppo....',
  '....oppooppo....',
  '...obbo..obbo...',
  '...oooo..oooo...',
];

export interface PlayerRig extends SpriteActorRig {
  slashPivot: THREE.Group;
  slashMesh: THREE.Mesh;
}

export function createPlayerRig(): PlayerRig {
  const frames = [
    createSpriteGridTexture(PLAYER_IDLE_1, PLAYER_PALETTE),
    createSpriteGridTexture(PLAYER_IDLE_2, PLAYER_PALETTE),
    createSpriteGridTexture(PLAYER_WALK_1, PLAYER_PALETTE),
    createSpriteGridTexture(PLAYER_WALK_2, PLAYER_PALETTE),
  ];
  const base = buildBillboardRig(frames, 1.28, 0.36);

  // Attach crisp pixel slash arc for melee/tool swing feedback
  const slashPivot = new THREE.Group();
  slashPivot.position.y = 0.56;
  const slashGeo = new THREE.RingGeometry(0.45, 0.92, 12, 1, -0.7, 1.4);
  slashGeo.rotateX(-Math.PI / 2);
  const slashMat = new THREE.MeshBasicMaterial({
    color: 0xcdf6ff,
    side: THREE.DoubleSide,
    transparent: true,
    opacity: 0.9,
  });
  const slashMesh = new THREE.Mesh(slashGeo, slashMat);
  slashMesh.visible = false;
  slashPivot.add(slashMesh);
  base.root.add(slashPivot);

  return { ...base, slashPivot, slashMesh };
}

// --- Dew Slime Pet (16x16 aqua-cyan slime with leaf sprout) ---
const DEW_SLIME_PALETTE: Record<string, string> = {
  '.': 'transparent',
  o: '#1b4f61',
  d: '#2ea8c4',
  m: '#5ad8ee',
  l: '#9ef2ff',
  w: '#ffffff',
  e: '#132836',
  p: '#f598b5',
  g: '#5ec454',
  G: '#3f8c39',
};

const DEW_SLIME_1 = [
  '.......ggG......',
  '......gGGg......',
  '.......G........',
  '.....oommoo.....',
  '...oomllllmoo...',
  '..omllwwlllmoo..',
  '..omlwllllllmo..',
  '.omllmmmmmmmmmo.',
  '.ommmemmmmemmmo.',
  '.ommpdmmmmmdpmo.',
  '.odmmddmmmddmdo.',
  '.oddddddddddddo.',
  '..oddddddddddo..',
  '...oooooooooo...',
  '................',
  '................',
];

const DEW_SLIME_2 = [
  '................',
  '.......ggG......',
  '......gGGg......',
  '.......G........',
  '....oommmmoo....',
  '..oomllllllmoo..',
  '.omllwwlllllmoo.',
  '.omlwmmmmmmmmmo.',
  '.ommmemmmmemmmo.',
  'oommpdmmmmmdpmoo',
  'odmmddmmmmddmmdo',
  'oddddddddddddddo',
  '.ooddddddddddoo.',
  '...oooooooooo...',
  '................',
  '................',
];

export function createDewSlimeRig(): SpriteActorRig {
  const frames = [
    createSpriteGridTexture(DEW_SLIME_1, DEW_SLIME_PALETTE),
    createSpriteGridTexture(DEW_SLIME_2, DEW_SLIME_PALETTE),
  ];
  return buildBillboardRig(frames, 0.92, 0.28, { hex: 0x3adcf2, intensity: 0.22 });
}

// --- Enemies ---
const MEADOW_SLIME_PALETTE: Record<string, string> = {
  '.': 'transparent',
  o: '#1f4722',
  d: '#3d9941',
  m: '#62cc5a',
  l: '#9ef086',
  w: '#ffffff',
  e: '#192619',
};

const MEADOW_SLIME_1 = [
  '................',
  '................',
  '.....oommoo.....',
  '...oomllllmoo...',
  '..omllwwlllmoo..',
  '..omlwllllllmo..',
  '.omllmmmmmmmmmo.',
  '.ommmdemmmemmdo.',
  '.ommmmmmmmmmmmo.',
  '.odmmddddddmmdo.',
  '.oddddddddddddo.',
  '..oddddddddddo..',
  '...oooooooooo...',
  '................',
  '................',
  '................',
];

const MEADOW_SLIME_2 = [
  '................',
  '................',
  '................',
  '....oommmmoo....',
  '..oomllllllmoo..',
  '.omllwwlllllmoo.',
  '.omlwmmmmmmmmmo.',
  '.ommmdemmmemmdo.',
  'ommmmmmmmmmmmmmo',
  'odmmddddddddmmdo',
  'oddddddddddddddo',
  '.ooddddddddddoo.',
  '...oooooooooo...',
  '................',
  '................',
  '................',
];

const SHROOMLING_PALETTE: Record<string, string> = {
  '.': 'transparent',
  o: '#221c38',
  c: '#4c3e85',
  C: '#6d5cb5',
  s: '#60fff1',
  S: '#c4fffb',
  b: '#e1ebf5',
  B: '#b9cce0',
  e: '#1a1426',
};

const SHROOMLING_1 = [
  '....ooCCCCoo....',
  '..ooCCssCCCCoo..',
  '.oCCCssSSCCcCCo.',
  'oCCCCcCCCCssCCCo',
  'occcccccCCCsscco',
  'occcsscccccccccO',
  '.oooocccccccooo.',
  '...obbbbbbbbo...',
  '...obebbbbebo...',
  '...obbbbbbbbo...',
  '...oBbbbbbbBo...',
  '....oBBBBBBoo...',
  '....obbo.obbo...',
  '....oooo.oooo...',
  '................',
  '................',
];

const SHROOMLING_2 = [
  '................',
  '....ooCCCCoo....',
  '..ooCCssCCCCoo..',
  '.oCCCssSSCCcCCo.',
  'oCCCCcCCCCssCCCo',
  'occcccccCCCsscco',
  'occcsscccccccccO',
  '.oooocccccccooo.',
  '...obbbbbbbbo...',
  '...obebbbbebo...',
  '...obbbbbbbbo...',
  '...oBbbbbbbBo...',
  '...ooBBBBBBoo...',
  '...obbo..obbo...',
  '...oooo..oooo...',
  '................',
];

export function createEnemyRig(kind: 'meadow_slime' | 'spore_shroomling'): SpriteActorRig {
  if (kind === 'meadow_slime') {
    const frames = [
      createSpriteGridTexture(MEADOW_SLIME_1, MEADOW_SLIME_PALETTE),
      createSpriteGridTexture(MEADOW_SLIME_2, MEADOW_SLIME_PALETTE),
    ];
    return buildBillboardRig(frames, 1.0, 0.3);
  }

  const frames = [
    createSpriteGridTexture(SHROOMLING_1.map((r) => r.replace('O', 'o')), SHROOMLING_PALETTE),
    createSpriteGridTexture(SHROOMLING_2.map((r) => r.replace('O', 'o')), SHROOMLING_PALETTE),
  ];
  return buildBillboardRig(frames, 1.12, 0.32, { hex: 0x3ef2e4, intensity: 0.25 });
}

// --- 3D Voxel Pickup Meshes ---
export function createPickupMesh(itemType: ItemId): THREE.Group {
  const tex = getTextures();
  const group = new THREE.Group();

  switch (itemType) {
    case 'wood':
      group.add(createBox(0.38, 0.18, 0.18, createPixelMaterial(tex.treeBark), 0, 0, 0));
      group.add(createBox(0.34, 0.14, 0.14, createPixelMaterial(tex.woodPlank), 0, 0.16, 0.05, { rotY: 0.5 }));
      break;
    case 'stone':
      group.add(createBox(0.28, 0.24, 0.28, createPixelMaterial(tex.stoneWall), 0, 0, 0, { rotY: 0.3 }));
      break;
    case 'copper':
      group.add(
        createBox(
          0.3,
          0.22,
          0.22,
          new THREE.MeshStandardMaterial({ color: 0xe68443, metalness: 0.45, roughness: 0.38 }),
          0,
          0,
          0,
        ),
      );
      break;
    case 'crystal':
      group.add(
        createBox(
          0.2,
          0.38,
          0.2,
          createEmissiveMaterial(tex.glowRadishBulb, 0x70f8ff, 0x22d9f2, 1.1),
          0,
          0,
          0,
          { rotZ: 0.22 },
        ),
      );
      break;
    case 'slime_gel':
      group.add(
        createBox(
          0.28,
          0.22,
          0.28,
          createEmissiveMaterial(null, 0x7bf59e, 0x3cd96b, 0.45),
          0,
          0,
          0,
        ),
      );
      break;
    case 'glow_radish':
      group.add(
        createBox(
          0.26,
          0.24,
          0.26,
          createEmissiveMaterial(tex.glowRadishBulb, 0xffffff, 0x56ecff, 0.9),
          0,
          0,
          0,
        ),
      );
      group.add(createBox(0.18, 0.14, 0.14, createPixelMaterial(tex.oakLeaf), 0, 0.22, 0));
      break;
    case 'radish_seed':
      group.add(createBox(0.24, 0.28, 0.12, new THREE.MeshStandardMaterial({ color: 0xebd294 }), 0, 0, 0));
      group.add(createBox(0.16, 0.1, 0.14, createPixelMaterial(tex.glowRadishBulb), 0, 0.08, 0));
      break;
  }

  return group;
}
