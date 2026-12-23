export type TileType =
  | 'ocean'
  | 'sand'
  | 'water'
  | 'grass'
  | 'path'
  | 'farm_empty'
  | 'farm_tilled'
  | 'farm_wet'
  | 'cliff_low'
  | 'cliff_high'
  | 'bridge';

export const GRID_MIN_X = -14;
export const GRID_MAX_X = 13;
export const GRID_MIN_Z = -12;
export const GRID_MAX_Z = 11;
export const GRID_W = GRID_MAX_X - GRID_MIN_X + 1; // 28
export const GRID_D = GRID_MAX_Z - GRID_MIN_Z + 1; // 24

export const SEA_LEVEL = 0.0;
export const GROUND_Y = 1.0;
export const CREEK_Y = 0.65;

export interface IslandCollider {
  minX: number;
  maxX: number;
  minZ: number;
  maxZ: number;
}

export const INITIAL_TILE_MAP: TileType[][] = (() => {
  const map: TileType[][] = [];

  for (let z = GRID_MIN_Z; z <= GRID_MAX_Z; z += 1) {
    const row: TileType[] = [];
    for (let x = GRID_MIN_X; x <= GRID_MAX_X; x += 1) {
      // Soft organic island silhouette
      const nx = (x + 0.5) / 13.0;
      const nz = (z + 0.5) / 10.6;
      const dist = nx * nx + nz * nz + Math.sin(x * 0.45) * 0.06 + Math.cos(z * 0.55) * 0.06;

      if (dist > 1.08) {
        row.push('ocean');
        continue;
      }
      if (dist > 0.9) {
        row.push('sand');
        continue;
      }
      row.push('grass');
    }
    map.push(row);
  }

  const setTile = (gx: number, gz: number, t: TileType): void => {
    const ix = gx - GRID_MIN_X;
    const iz = gz - GRID_MIN_Z;
    if (iz >= 0 && iz < GRID_D && ix >= 0 && ix < GRID_W) {
      map[iz][ix] = t;
    }
  };

  // Winding turquoise creek cutting down the center from north pond to south ocean
  for (let z = GRID_MIN_Z; z <= GRID_MAX_Z; z += 1) {
    const center = z < -4 ? 0 : z < 3 ? 0 : z < 7 ? 1 : 0;
    const width = z < -6 ? 2 : 1;
    for (let dx = -width; dx <= width; dx += 1) {
      if (Math.abs(dx) <= (z % 3 === 0 ? 1 : 0) || (z < -6 && Math.abs(dx) <= 1)) {
        setTile(center + dx, z, 'water');
      }
    }
    // Always keep a clean flowing creek channel
    setTile(center, z, 'water');
    if (z >= -2 && z <= 9) {
      setTile(center - 1, z, 'water');
    }
  }
  // Wider northern pond
  for (let z = -9; z <= -6; z += 1) {
    for (let x = -2; x <= 1; x += 1) {
      setTile(x, z, 'water');
    }
  }

  // Ensure southern creek exits cleanly into ocean
  for (let z = 8; z <= GRID_MAX_Z; z += 1) {
    setTile(-1, z, 'ocean');
    setTile(0, z, 'ocean');
    setTile(1, z, 'ocean');
  }

  // Tiered voxel rock cliffs behind the Mine Entrance (Northeast)
  for (let x = 3; x <= 11; x += 1) {
    for (let z = -10; z <= -6; z += 1) {
      const ix = x - GRID_MIN_X;
      const iz = z - GRID_MIN_Z;
      if (map[iz]?.[ix] === 'ocean') continue;
      if (z <= -8 && x >= 4 && x <= 10) {
        setTile(x, z, 'cliff_high');
      } else if (x >= 3 && x <= 10 && z >= -7 && z <= -6) {
        setTile(x, z, 'cliff_low');
      }
    }
  }
  // Rocky side flanks right beside mine portal at (6.5, -5.5)
  setTile(4, -5, 'cliff_low');
  setTile(9, -5, 'cliff_low');

  // Subtle low cliff ridge at far Northwest for framing the glow grove
  setTile(-11, -8, 'cliff_low');
  setTile(-10, -8, 'cliff_low');
  setTile(-10, -9, 'cliff_high');
  setTile(-9, -9, 'cliff_low');

  // Wood bridge crossing creek at z = 1..2
  for (let x = -1; x <= 0; x += 1) {
    setTile(x, 1, 'bridge');
    setTile(x, 2, 'bridge');
  }

  // Cobblestone paths: cottage courtyard -> farm gate -> bridge -> mine & meadow
  for (let x = -8; x <= -3; x += 1) {
    setTile(x, 0, 'path');
    setTile(x, 1, 'path');
  }
  setTile(-7, -1, 'path');
  setTile(-8, -1, 'path');
  setTile(-2, 1, 'path');
  setTile(-2, 2, 'path');
  setTile(1, 1, 'path');
  setTile(1, 2, 'path');
  setTile(2, 1, 'path');
  setTile(3, 1, 'path');
  setTile(4, 1, 'path');
  // Path curving north toward mine entrance (6, -3)
  for (let z = -3; z <= 1; z += 1) {
    setTile(5, z, 'path');
    setTile(6, z, 'path');
  }
  setTile(6, -4, 'path');
  // Branch south into meadow
  setTile(3, 2, 'path');
  setTile(3, 3, 'path');
  setTile(4, 3, 'path');

  // Fenced Farm Plot (x: -9..-4, z: 2..5) — wait, keep clean 5x3 plot (-9..-5, z: 3..5) plus walkway
  // Let's use x: -9..-5 (5 cols), z: 3..5 (3 rows) or x: -9..-6 (4 cols), z: 3..5 (3 rows)
  // Better: x: -9..-5 (5 cols) x z: 2..4 (3 rows), keeping z=1 as path!
  for (let x = -9; x <= -5; x += 1) {
    for (let z = 3; z <= 5; z += 1) {
      setTile(x, z, 'farm_empty');
    }
  }
  // Pre-tilled & pre-watered starter rows so farm reads unmistakably at frame 1
  setTile(-9, 3, 'farm_wet');
  setTile(-8, 3, 'farm_wet');
  setTile(-7, 3, 'farm_tilled');
  setTile(-6, 3, 'farm_wet');
  setTile(-9, 4, 'farm_wet');
  setTile(-8, 4, 'farm_tilled');
  setTile(-7, 4, 'farm_empty');
  setTile(-6, 4, 'farm_tilled');
  setTile(-5, 3, 'farm_empty');
  setTile(-5, 4, 'farm_empty');

  return map;
})();

export function tileKey(gx: number, gz: number): string {
  return `${gx},${gz}`;
}

export function isInsideGrid(gx: number, gz: number): boolean {
  return gx >= GRID_MIN_X && gx <= GRID_MAX_X && gz >= GRID_MIN_Z && gz <= GRID_MAX_Z;
}

export function worldToGrid(wx: number, wz: number): { gx: number; gz: number } {
  return {
    gx: Math.round(wx),
    gz: Math.round(wz),
  };
}

export function getInitialTile(gx: number, gz: number): TileType {
  if (!isInsideGrid(gx, gz)) return 'ocean';
  return INITIAL_TILE_MAP[gz - GRID_MIN_Z][gx - GRID_MIN_X];
}

export function tileElevation(t: TileType): number {
  switch (t) {
    case 'ocean':
      return SEA_LEVEL - 0.12;
    case 'water':
      return CREEK_Y;
    case 'sand':
      return GROUND_Y - 0.16;
    case 'cliff_low':
      return GROUND_Y + 1.0;
    case 'cliff_high':
      return GROUND_Y + 2.0;
    case 'bridge':
      return GROUND_Y + 0.08;
    case 'farm_tilled':
    case 'farm_wet':
      return GROUND_Y - 0.03;
    default:
      return GROUND_Y;
  }
}

export const STATIC_COLLIDERS: IslandCollider[] = [
  // Homestead Cottage at (-7.5, -2.5)
  { minX: -9.35, maxX: -5.65, minZ: -3.95, maxZ: -1.05 },
  // Workbench + Furnace + Anvil at (-3.7, -2.2)
  { minX: -5.15, maxX: -1.85, minZ: -2.85, maxZ: -1.55 },
  // Storage chest at (-5.65, 1.95)
  { minX: -6.15, maxX: -5.15, minZ: 1.55, maxZ: 2.35 },
  // Pet incubator nest at (-10.0, 0.2)
  { minX: -10.7, maxX: -9.3, minZ: -0.5, maxZ: 0.9 },
  // Mine entrance rocky facade at (6.5, -5.0)
  { minX: 4.5, maxX: 8.5, minZ: -6.2, maxZ: -4.0 },
  // Minecart resting on rails at (6.5, -2.55)
  { minX: 5.9, maxX: 7.1, minZ: -3.25, maxZ: -1.85 },
];
