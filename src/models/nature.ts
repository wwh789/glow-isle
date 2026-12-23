import * as THREE from 'three';
import { getTextures } from '../assets/pixelTextures';
import { createBox, createEmissiveMaterial, createPixelMaterial, seededRand } from './voxelHelper';

export interface PixelTreeHandle {
  group: THREE.Group;
  canopy: THREE.Group;
}

export function buildPixelTree(
  variant: 'oak' | 'pine' | 'blossom',
  seed = 1,
): PixelTreeHandle {
  const tex = getTextures();
  const rng = seededRand(seed);
  const group = new THREE.Group();
  const canopy = new THREE.Group();

  const barkMat = createPixelMaterial(tex.treeBark);
  const leafTex =
    variant === 'pine' ? tex.pineLeaf : variant === 'blossom' ? tex.blossomLeaf : tex.oakLeaf;
  const leafMat = createPixelMaterial(leafTex);

  if (variant === 'pine') {
    const trunkH = 1.05 + rng() * 0.25;
    group.add(createBox(0.38, trunkH, 0.38, barkMat, 0, 0, 0));
    group.add(createBox(0.56, 0.18, 0.56, barkMat, 0, 0, 0));

    // Multi-tiered blocky conifer crown
    canopy.position.set(0, trunkH - 0.15, 0);
    canopy.add(createBox(1.85, 0.65, 1.85, leafMat, 0, 0, 0));
    canopy.add(createBox(1.45, 0.65, 1.45, leafMat, 0, 0.58, 0));
    canopy.add(createBox(1.02, 0.58, 1.02, leafMat, 0, 1.16, 0));
    canopy.add(createBox(0.56, 0.5, 0.56, leafMat, 0, 1.66, 0));
  } else {
    const trunkH = 1.25 + rng() * 0.25;
    // Slight roots + main trunk
    group.add(createBox(0.58, 0.22, 0.58, barkMat, 0, 0, 0));
    group.add(createBox(0.4, trunkH, 0.4, barkMat, 0, 0.18, 0));
    group.add(createBox(0.24, 0.48, 0.24, barkMat, 0.24, trunkH * 0.72, 0.08, { rotZ: -0.45 }));

    // Overlapping stepped voxel canopy clusters
    canopy.position.set(0, trunkH + 0.05, 0);
    canopy.add(createBox(1.82, 0.86, 1.72, leafMat, 0, 0, 0));
    canopy.add(createBox(1.42, 0.54, 1.38, leafMat, (rng() - 0.5) * 0.18, 0.74, (rng() - 0.5) * 0.18));
    canopy.add(createBox(0.92, 0.68, 0.92, leafMat, -0.58, -0.1, 0.36));
    canopy.add(createBox(0.98, 0.62, 0.9, leafMat, 0.56, 0.08, -0.32));
    canopy.add(createBox(0.84, 0.36, 0.84, leafMat, 0.06, 1.18, -0.04));
  }

  group.add(canopy);
  return { group, canopy };
}

export interface OreNodeHandle {
  group: THREE.Group;
  emissiveMat?: THREE.MeshStandardMaterial;
}

export function buildOreNode(
  variant: 'stone' | 'copper' | 'crystal',
  seed = 1,
): OreNodeHandle {
  const tex = getTextures();
  const rng = seededRand(seed);
  const group = new THREE.Group();

  if (variant === 'stone') {
    const stoneMat = createPixelMaterial(tex.stoneWall);
    const lightMat = createPixelMaterial(tex.stoneTop);
    group.add(createBox(0.86, 0.64, 0.82, stoneMat, 0, 0, 0, { rotY: rng() * 0.4 }));
    group.add(createBox(0.56, 0.48, 0.52, lightMat, 0.18, 0.34, -0.08, { rotY: 0.3 }));
    group.add(createBox(0.42, 0.36, 0.44, stoneMat, -0.32, 0, 0.22));
    return { group };
  }

  if (variant === 'copper') {
    const oreMat = createPixelMaterial(tex.copperOre);
    const nuggetMat = new THREE.MeshStandardMaterial({
      color: 0xe68443,
      metalness: 0.48,
      roughness: 0.38,
    });
    group.add(createBox(0.94, 0.72, 0.88, oreMat, 0, 0, 0, { rotY: rng() * 0.5 }));
    group.add(createBox(0.58, 0.48, 0.56, oreMat, -0.2, 0.46, 0.1));
    group.add(createBox(0.28, 0.26, 0.28, nuggetMat, 0.32, 0.22, 0.26, { rotZ: -0.2 }));
    group.add(createBox(0.22, 0.22, 0.22, nuggetMat, -0.36, 0.62, 0.16, { rotX: 0.2 }));
    return { group };
  }

  // Crystal ore node with glowing cyan spires
  const rockMat = createPixelMaterial(tex.cliffDark);
  const crystalMat = new THREE.MeshStandardMaterial({
    map: tex.glowRadishBulb,
    color: 0xbefbff,
    emissive: 0x1fcce8,
    emissiveMap: tex.glowRadishBulb,
    emissiveIntensity: 0.72,
    roughness: 0.35,
    metalness: 0.15,
  });
  group.add(createBox(0.96, 0.54, 0.9, rockMat, 0, 0, 0, { rotY: rng() * 0.4 }));
  group.add(createBox(0.28, 0.98, 0.28, crystalMat, 0, 0.32, 0, { rotZ: 0.08, rotX: -0.06 }));
  group.add(createBox(0.24, 0.76, 0.24, crystalMat, -0.28, 0.22, 0.14, { rotZ: 0.34, rotX: 0.18 }));
  group.add(createBox(0.22, 0.68, 0.22, crystalMat, 0.28, 0.26, -0.1, { rotZ: -0.3, rotX: -0.15 }));
  return { group, emissiveMat: crystalMat };
}

export interface GlowMushroomHandle {
  group: THREE.Group;
  capMat: THREE.MeshStandardMaterial;
}

export function buildGlowMushroom(seed = 1): GlowMushroomHandle {
  const tex = getTextures();
  const rng = seededRand(seed);
  const group = new THREE.Group();
  const scale = 0.85 + rng() * 0.45;

  const stemMat = createEmissiveMaterial(tex.glowMushroomStem, 0xd8ebfa, 0x3a6f85, 0.08);
  const capMat = new THREE.MeshStandardMaterial({
    map: tex.glowMushroomCap,
    color: 0xffffff,
    emissive: 0x45fff4,
    emissiveMap: tex.glowMushroomCap,
    emissiveIntensity: 0.55,
    roughness: 0.68,
    metalness: 0.05,
  });

  group.add(createBox(0.32, 0.72, 0.32, stemMat, 0, 0, 0, { rotZ: 0.08 }));
  group.add(createBox(0.24, 0.52, 0.24, stemMat, 0.06, 0.58, 0, { rotZ: -0.08 }));
  // Wide stepped glowing cap
  group.add(createBox(1.18, 0.26, 1.18, capMat, 0.04, 0.96, 0));
  group.add(createBox(0.92, 0.22, 0.92, capMat, 0.04, 1.2, 0));
  group.add(createBox(0.54, 0.14, 0.54, capMat, 0.04, 1.4, 0));

  // Baby side mushroom
  group.add(createBox(0.14, 0.32, 0.14, stemMat, -0.44, 0, 0.26));
  group.add(createBox(0.42, 0.18, 0.42, capMat, -0.44, 0.28, 0.26));

  group.scale.setScalar(scale);
  return { group, capMat };
}

export function buildCrossFoliage(variant: 'flower' | 'grass' | 'reed'): THREE.Group {
  const tex = getTextures();
  const map =
    variant === 'flower'
      ? tex.wildflowerCard
      : variant === 'reed'
        ? tex.reedCard
        : tex.grassTuftCard;

  const mat = new THREE.MeshStandardMaterial({
    map,
    alphaTest: 0.5,
    side: THREE.DoubleSide,
    roughness: 0.9,
    metalness: 0,
  });

  const size = variant === 'reed' ? 0.95 : variant === 'flower' ? 0.68 : 0.6;
  const geo = new THREE.PlaneGeometry(size, size);
  const group = new THREE.Group();

  const p1 = new THREE.Mesh(geo, mat);
  p1.position.y = size * 0.48;
  p1.rotation.y = Math.PI * 0.25;
  p1.receiveShadow = true;

  const p2 = new THREE.Mesh(geo, mat);
  p2.position.y = size * 0.48;
  p2.rotation.y = -Math.PI * 0.25;
  p2.receiveShadow = true;

  group.add(p1, p2);
  return group;
}
