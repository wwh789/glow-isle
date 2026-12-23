import * as THREE from 'three';
import { getTextures } from '../assets/pixelTextures';
import { createBox, createPixelMaterial } from './voxelHelper';

export type CropType = 'glow_radish';
export type CropStage = 0 | 1 | 2 | 3;

export function buildCropMesh(_type: CropType, stage: CropStage): THREE.Group {
  const tex = getTextures();
  const group = new THREE.Group();

  if (stage === 0) {
    // Seed mound
    const seedMat = new THREE.MeshStandardMaterial({ color: 0xe6d49c, roughness: 0.9 });
    const moundMat = createPixelMaterial(tex.farmSoilDry);
    group.add(createBox(0.32, 0.08, 0.32, moundMat, 0, 0, 0));
    group.add(createBox(0.08, 0.06, 0.08, seedMat, -0.1, 0.06, 0.06));
    group.add(createBox(0.08, 0.06, 0.08, seedMat, 0.1, 0.06, -0.08));
    group.add(createBox(0.08, 0.06, 0.08, seedMat, 0.04, 0.06, 0.12));
    return group;
  }

  const leafMat = createPixelMaterial(tex.oakLeaf);

  if (stage === 1) {
    // Small green sprout
    group.add(createBox(0.09, 0.22, 0.09, leafMat, 0, 0, 0));
    group.add(createBox(0.18, 0.09, 0.1, leafMat, -0.11, 0.16, 0, { rotZ: 0.45 }));
    group.add(createBox(0.18, 0.09, 0.1, leafMat, 0.11, 0.16, 0, { rotZ: -0.45 }));
    return group;
  }

  if (stage === 2) {
    // Fuller leafy tuft
    group.add(createBox(0.14, 0.28, 0.14, leafMat, 0, 0, 0));
    group.add(createBox(0.26, 0.12, 0.14, leafMat, -0.16, 0.18, 0.04, { rotZ: 0.38 }));
    group.add(createBox(0.26, 0.12, 0.14, leafMat, 0.16, 0.18, -0.04, { rotZ: -0.38 }));
    group.add(createBox(0.14, 0.12, 0.26, leafMat, 0, 0.22, 0.14, { rotX: -0.35 }));
    group.add(createBox(0.14, 0.12, 0.26, leafMat, 0, 0.22, -0.14, { rotX: 0.35 }));
    return group;
  }

  // Stage 3: Mature Glow Radish with luminous bulb!
  const bulbMat = new THREE.MeshStandardMaterial({
    map: tex.glowRadishBulb,
    color: 0xffffff,
    emissive: 0x4be6ff,
    emissiveMap: tex.glowRadishBulb,
    emissiveIntensity: 0.55,
    roughness: 0.55,
    metalness: 0.05,
  });
  group.add(createBox(0.42, 0.38, 0.42, bulbMat, 0, -0.02, 0));
  group.add(createBox(0.32, 0.14, 0.32, bulbMat, 0, 0.34, 0));

  // Lush radish greens radiating from top
  group.add(createBox(0.14, 0.32, 0.14, leafMat, 0, 0.42, 0));
  group.add(createBox(0.3, 0.12, 0.14, leafMat, -0.2, 0.48, 0.04, { rotZ: 0.42 }));
  group.add(createBox(0.3, 0.12, 0.14, leafMat, 0.2, 0.48, -0.04, { rotZ: -0.42 }));
  group.add(createBox(0.14, 0.12, 0.3, leafMat, 0.03, 0.5, 0.19, { rotX: -0.42 }));
  group.add(createBox(0.14, 0.12, 0.3, leafMat, -0.03, 0.5, -0.19, { rotX: 0.42 }));

  return group;
}
