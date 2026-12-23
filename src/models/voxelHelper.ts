import * as THREE from 'three';

export interface BoxOptions {
  castShadow?: boolean;
  receiveShadow?: boolean;
  rotX?: number;
  rotY?: number;
  rotZ?: number;
}

/**
 * Create a voxel box positioned by its bottom-center coordinates (x, y, z),
 * making architectural stacking clean and exact.
 */
export function createBox(
  w: number,
  h: number,
  d: number,
  material: THREE.Material | THREE.Material[],
  x: number,
  y: number,
  z: number,
  opts?: BoxOptions,
): THREE.Mesh {
  const geo = new THREE.BoxGeometry(w, h, d);
  const mesh = new THREE.Mesh(geo, material);
  mesh.position.set(x, y + h / 2, z);
  if (opts?.rotX) mesh.rotation.x = opts.rotX;
  if (opts?.rotY) mesh.rotation.y = opts.rotY;
  if (opts?.rotZ) mesh.rotation.z = opts.rotZ;
  mesh.castShadow = opts?.castShadow ?? true;
  mesh.receiveShadow = opts?.receiveShadow ?? true;
  return mesh;
}

export function createPixelMaterial(
  map: THREE.Texture,
  extra?: Partial<THREE.MeshStandardMaterialParameters>,
): THREE.MeshStandardMaterial {
  return new THREE.MeshStandardMaterial({
    map,
    roughness: 0.9,
    metalness: 0.04,
    ...extra,
  });
}

/**
 * 6-face BoxGeometry material order: [+x, -x, +y (top), -y (bottom), +z (front), -z (back)]
 */
export function createBlockMaterials(
  topTex: THREE.Texture,
  sideTex: THREE.Texture,
  bottomTex: THREE.Texture = sideTex,
  extra?: Partial<THREE.MeshStandardMaterialParameters>,
): THREE.MeshStandardMaterial[] {
  const sideMat = createPixelMaterial(sideTex, extra);
  const topMat = createPixelMaterial(topTex, extra);
  const bottomMat = bottomTex === sideTex ? sideMat : createPixelMaterial(bottomTex, extra);
  return [sideMat, sideMat, topMat, bottomMat, sideMat, sideMat];
}

export function createEmissiveMaterial(
  map: THREE.Texture | null,
  colorHex: number,
  emissiveHex: number,
  emissiveIntensity: number,
): THREE.MeshStandardMaterial {
  return new THREE.MeshStandardMaterial({
    map: map ?? undefined,
    color: colorHex,
    emissive: emissiveHex,
    emissiveIntensity,
    roughness: 0.65,
    metalness: 0.05,
  });
}

export function seededRand(seed: number): () => number {
  let s = seed | 0;
  return () => {
    s = (Math.imul(s, 1664525) + 1013904223) | 0;
    return ((s >>> 0) % 100000) / 100000;
  };
}
