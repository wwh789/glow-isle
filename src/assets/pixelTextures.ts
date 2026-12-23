import * as THREE from 'three';

function hash2d(x: number, y: number, seed: number): number {
  let n = Math.imul(x, 374761393) + Math.imul(y, 668265263) + Math.imul(seed, 1442695041);
  n = (n ^ (n >>> 13)) | 0;
  n = Math.imul(n, 1274126177);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967295;
}

function configurePixelTexture(canvas: HTMLCanvasElement, repeat = false): THREE.CanvasTexture {
  const tex = new THREE.CanvasTexture(canvas);
  tex.magFilter = THREE.NearestFilter;
  tex.minFilter = THREE.NearestFilter;
  tex.generateMipmaps = false;
  tex.colorSpace = THREE.SRGBColorSpace;
  if (repeat) {
    tex.wrapS = THREE.RepeatWrapping;
    tex.wrapT = THREE.RepeatWrapping;
  }
  tex.needsUpdate = true;
  return tex;
}

export function createPixelTexture(
  size: number,
  draw: (ctx: CanvasRenderingContext2D, s: number) => void,
  opts?: { repeat?: boolean },
): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d');
  if (!ctx) {
    throw new Error('Could not initialize 2D context for pixel texture');
  }
  ctx.imageSmoothingEnabled = false;
  draw(ctx, size);
  return configurePixelTexture(canvas, opts?.repeat ?? false);
}

export function createSpriteGridTexture(
  grid: string[],
  palette: Record<string, string>,
): THREE.CanvasTexture {
  const h = grid.length;
  const w = grid[0]?.length ?? 16;
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d');
  if (!ctx) {
    throw new Error('Could not initialize 2D context for sprite texture');
  }
  ctx.imageSmoothingEnabled = false;
  ctx.clearRect(0, 0, w, h);

  for (let y = 0; y < h; y += 1) {
    const row = grid[y];
    for (let x = 0; x < row.length; x += 1) {
      const ch = row[x];
      const color = palette[ch];
      if (!color || color === 'transparent') continue;
      ctx.fillStyle = color;
      ctx.fillRect(x, y, 1, 1);
    }
  }
  return configurePixelTexture(canvas, false);
}

function px(ctx: CanvasRenderingContext2D, x: number, y: number, color: string, w = 1, h = 1): void {
  ctx.fillStyle = color;
  ctx.fillRect(x, y, w, h);
}

export interface PixelTextureSet {
  // Terrain
  grassTop: THREE.CanvasTexture;
  grassAlt: THREE.CanvasTexture;
  grassFlower: THREE.CanvasTexture;
  grassSide: THREE.CanvasTexture;
  dirt: THREE.CanvasTexture;
  stoneTop: THREE.CanvasTexture;
  stoneWall: THREE.CanvasTexture;
  cliffDark: THREE.CanvasTexture;
  cobblePath: THREE.CanvasTexture;
  sand: THREE.CanvasTexture;
  water: THREE.CanvasTexture;
  ocean: THREE.CanvasTexture;
  farmSoilDry: THREE.CanvasTexture;
  farmSoilWet: THREE.CanvasTexture;

  // Architecture & Props
  timberWall: THREE.CanvasTexture;
  woodPlank: THREE.CanvasTexture;
  woodDark: THREE.CanvasTexture;
  roofTile: THREE.CanvasTexture;
  windowDay: THREE.CanvasTexture;
  windowGlow: THREE.CanvasTexture;
  woodDoor: THREE.CanvasTexture;
  mineTimber: THREE.CanvasTexture;
  stoneBrick: THREE.CanvasTexture;
  furnaceFront: THREE.CanvasTexture;
  straw: THREE.CanvasTexture;
  iron: THREE.CanvasTexture;

  // Resources & Biomes
  treeBark: THREE.CanvasTexture;
  oakLeaf: THREE.CanvasTexture;
  pineLeaf: THREE.CanvasTexture;
  blossomLeaf: THREE.CanvasTexture;
  copperOre: THREE.CanvasTexture;
  crystalOre: THREE.CanvasTexture;
  glowMushroomCap: THREE.CanvasTexture;
  glowMushroomStem: THREE.CanvasTexture;
  glowRadishBulb: THREE.CanvasTexture;

  // Foliage cards
  wildflowerCard: THREE.CanvasTexture;
  grassTuftCard: THREE.CanvasTexture;
  reedCard: THREE.CanvasTexture;

  dispose: () => void;
}

let cachedTextures: PixelTextureSet | null = null;

export function getTextures(): PixelTextureSet {
  if (cachedTextures) return cachedTextures;

  const S = 16;
  const all: THREE.CanvasTexture[] = [];
  const reg = (t: THREE.CanvasTexture): THREE.CanvasTexture => {
    all.push(t);
    return t;
  };

  // --- Terrain ---
  const grassPalette = ['#68a84b', '#74b855', '#5f9c45', '#7ec25c', '#589340'];
  const grassTop = reg(
    createPixelTexture(S, (ctx) => {
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          const r = hash2d(x, y, 11);
          px(ctx, x, y, grassPalette[Math.floor(r * grassPalette.length)]);
        }
      }
      // Subtle blade tufts
      px(ctx, 3, 5, '#89ce63');
      px(ctx, 11, 10, '#89ce63');
      px(ctx, 7, 13, '#4c8237');
      px(ctx, 13, 3, '#4c8237');
    }),
  );

  const grassAlt = reg(
    createPixelTexture(S, (ctx) => {
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          const r = hash2d(x, y, 29);
          px(ctx, x, y, grassPalette[Math.floor(r * grassPalette.length)]);
        }
      }
      px(ctx, 2, 11, '#8fd168', 1, 2);
      px(ctx, 3, 12, '#53893b');
      px(ctx, 10, 4, '#8fd168', 1, 2);
      px(ctx, 11, 5, '#53893b');
      px(ctx, 6, 8, '#4e8338');
    }),
  );

  const grassFlower = reg(
    createPixelTexture(S, (ctx) => {
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          const r = hash2d(x, y, 47);
          px(ctx, x, y, grassPalette[Math.floor(r * grassPalette.length)]);
        }
      }
      // Small white daisy & golden blossom specks
      px(ctx, 4, 4, '#fff8dc');
      px(ctx, 3, 4, '#fff8dc');
      px(ctx, 5, 4, '#fff8dc');
      px(ctx, 4, 3, '#fff8dc');
      px(ctx, 4, 5, '#fff8dc');
      px(ctx, 4, 4, '#f6c343');

      px(ctx, 11, 11, '#ffe4ef');
      px(ctx, 12, 11, '#f497b6');
      px(ctx, 11, 12, '#f497b6');
      px(ctx, 11, 10, '#fff4a3');
    }),
  );

  const grassSide = reg(
    createPixelTexture(S, (ctx) => {
      const dirtColors = ['#7c583a', '#6d4c31', '#886242', '#61432b'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          const r = hash2d(x, y, 71);
          let col = dirtColors[Math.floor(r * dirtColors.length)];
          if (y > 8 && r > 0.72) col = '#583d27';
          if (r > 0.92 && y > 4) col = '#9c7853';
          px(ctx, x, y, col);
        }
      }
      // Lush overhanging grass fringe at top
      const fringeHeights = [3, 4, 5, 3, 4, 6, 4, 3, 5, 4, 3, 5, 6, 4, 3, 4];
      for (let x = 0; x < S; x += 1) {
        const fh = fringeHeights[x];
        for (let y = 0; y < fh; y += 1) {
          if (y === 0) px(ctx, x, y, '#84c95e');
          else if (y === fh - 1) px(ctx, x, y, '#477b34');
          else px(ctx, x, y, hash2d(x, y, 83) > 0.5 ? '#66a84a' : '#58943f');
        }
        // Dark drop shadow pixel directly under grass overhang
        px(ctx, x, fh, '#4b3320');
      }
    }),
  );

  const dirt = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#7f5939', '#704e32', '#8c6443', '#63442a'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 97) * cols.length)]);
        }
      }
      px(ctx, 4, 7, '#997455', 2, 1);
      px(ctx, 11, 12, '#553a24', 2, 1);
    }),
  );

  const stoneTop = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#7c8591', '#89929e', '#6f7782', '#959fab'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 113) * cols.length)]);
        }
      }
      // Subtle pixel cracks
      px(ctx, 2, 5, '#596069', 3, 1);
      px(ctx, 5, 6, '#596069', 2, 1);
      px(ctx, 10, 11, '#a9b3be', 3, 1);
    }),
  );

  const stoneWall = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#666e7a', '#59606b', '#747d8a', '#4d545f'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 131) * cols.length)]);
        }
      }
      // Horizontal strata seams
      for (let x = 0; x < S; x += 1) {
        if (hash2d(x, 5, 137) > 0.25) px(ctx, x, 5, '#3f454e');
        if (hash2d(x, 11, 139) > 0.25) px(ctx, x, 11, '#3f454e');
      }
      px(ctx, 3, 1, '#828b98', 4, 1);
      px(ctx, 9, 7, '#828b98', 5, 1);
    }),
  );

  const cliffDark = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#4a505d', '#3f4552', '#555c6b', '#363b47'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 151) * cols.length)]);
        }
      }
      px(ctx, 2, 4, '#2a2e38', 5, 1);
      px(ctx, 9, 10, '#2a2e38', 4, 1);
    }),
  );

  const cobblePath = reg(
    createPixelTexture(S, (ctx) => {
      px(ctx, 0, 0, '#9d907b', S, S);
      const stones = [
        [1, 1, 6, 4, '#c7baa5'],
        [8, 1, 7, 5, '#b8ab95'],
        [1, 6, 5, 4, '#b3a58e'],
        [7, 7, 4, 3, '#cfc3ae'],
        [12, 7, 3, 5, '#b7aa94'],
        [1, 11, 7, 4, '#c4b69f'],
        [9, 11, 6, 4, '#ada08a'],
      ] as const;
      for (const [x, y, w, h, c] of stones) {
        px(ctx, x, y, c, w, h);
        px(ctx, x, y, '#dfd5c3', w - 1, 1);
        px(ctx, x, y + h - 1, '#7d7261', w, 1);
      }
    }),
  );

  const sand = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#e8cf94', '#dfc385', '#edd69f', '#d5b777'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 173) * cols.length)]);
        }
      }
      px(ctx, 3, 5, '#f6e4b7', 2, 1);
      px(ctx, 10, 12, '#c8a86a', 2, 1);
    }),
  );

  const water = reg(
    createPixelTexture(
      S,
      (ctx) => {
        const cols = ['#38a5c4', '#40b1cf', '#2f96b6', '#4abdd9'];
        for (let y = 0; y < S; y += 1) {
          for (let x = 0; x < S; x += 1) {
            const band = (x + y * 2) % 8 === 0;
            px(ctx, x, y, band ? '#62cbe3' : cols[Math.floor(hash2d(x, y, 191) * cols.length)]);
          }
        }
        // Crisp sparkle ripples
        px(ctx, 2, 3, '#a9edf7', 3, 1);
        px(ctx, 9, 10, '#a9edf7', 4, 1);
        px(ctx, 6, 14, '#7ddaec', 2, 1);
      },
      { repeat: true },
    ),
  );

  const ocean = reg(
    createPixelTexture(
      S,
      (ctx) => {
        const cols = ['#2178a0', '#2784ad', '#1d6c92', '#2c8eb8'];
        for (let y = 0; y < S; y += 1) {
          for (let x = 0; x < S; x += 1) {
            px(ctx, x, y, cols[Math.floor(hash2d(x, y, 211) * cols.length)]);
          }
        }
        px(ctx, 1, 2, '#5cb5d6', 4, 1);
        px(ctx, 8, 7, '#75c8e3', 3, 1);
        px(ctx, 4, 12, '#5cb5d6', 5, 1);
        px(ctx, 12, 14, '#4aa7cc', 2, 1);
      },
      { repeat: true },
    ),
  );

  const farmSoilDry = reg(
    createPixelTexture(S, (ctx) => {
      px(ctx, 0, 0, '#8d643d', S, S);
      for (let y = 0; y < S; y += 1) {
        const furrow = y % 4;
        for (let x = 0; x < S; x += 1) {
          const r = hash2d(x, y, 223);
          if (furrow === 0) px(ctx, x, y, r > 0.4 ? '#9e7348' : '#a97d50');
          else if (furrow === 1) px(ctx, x, y, r > 0.5 ? '#875f39' : '#7d5633');
          else if (furrow === 2) px(ctx, x, y, r > 0.5 ? '#6d4929' : '#634124');
          else px(ctx, x, y, r > 0.4 ? '#5c3c21' : '#714d2c');
        }
      }
      // Subtle border
      ctx.strokeStyle = '#5c3d22';
      ctx.lineWidth = 1;
      ctx.strokeRect(0.5, 0.5, S - 1, S - 1);
    }),
  );

  const farmSoilWet = reg(
    createPixelTexture(S, (ctx) => {
      px(ctx, 0, 0, '#4f3520', S, S);
      for (let y = 0; y < S; y += 1) {
        const furrow = y % 4;
        for (let x = 0; x < S; x += 1) {
          const r = hash2d(x, y, 229);
          if (furrow === 0) px(ctx, x, y, r > 0.4 ? '#614127' : '#69472b');
          else if (furrow === 1) px(ctx, x, y, r > 0.5 ? '#4c321d' : '#442d1a');
          else if (furrow === 2) px(ctx, x, y, r > 0.5 ? '#3b2616' : '#352213');
          else px(ctx, x, y, r > 0.4 ? '#2f1e11' : '#402917');
        }
      }
      // Tiny wet sheen specks
      px(ctx, 3, 2, '#785a3e');
      px(ctx, 11, 6, '#785a3e');
      px(ctx, 6, 10, '#785a3e');
      ctx.strokeStyle = '#2d1c10';
      ctx.lineWidth = 1;
      ctx.strokeRect(0.5, 0.5, S - 1, S - 1);
    }),
  );

  // --- Architecture & Props ---
  const timberWall = reg(
    createPixelTexture(S, (ctx) => {
      const plaster = ['#f2e4c7', '#ecdcba', '#f6ebd2', '#e5d4b0'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, plaster[Math.floor(hash2d(x, y, 241) * plaster.length)]);
        }
      }
      // Dark oak framing border & cross beam
      px(ctx, 0, 0, '#5a3b24', S, 2);
      px(ctx, 0, S - 2, '#5a3b24', S, 2);
      px(ctx, 0, 0, '#5a3b24', 2, S);
      px(ctx, S - 2, 0, '#5a3b24', 2, S);
      px(ctx, 2, 1, '#755033', S - 4, 1);
      px(ctx, 1, 2, '#755033', 1, S - 4);
      // Subtle plaster shade bottom
      px(ctx, 2, S - 3, '#d7c39c', S - 4, 1);
    }),
  );

  const woodPlank = reg(
    createPixelTexture(S, (ctx) => {
      const wood = ['#9c6b40', '#8f6038', '#a87649', '#825530'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          if (y % 4 === 0) px(ctx, x, y, '#5e3d21');
          else px(ctx, x, y, wood[Math.floor(hash2d(x, y, 257) * wood.length)]);
        }
      }
      // Plank vertical seams
      px(ctx, 5, 1, '#5e3d21', 1, 3);
      px(ctx, 12, 5, '#5e3d21', 1, 3);
      px(ctx, 3, 9, '#5e3d21', 1, 3);
      px(ctx, 10, 13, '#5e3d21', 1, 3);
      // Nail heads
      px(ctx, 6, 2, '#423934');
      px(ctx, 11, 6, '#423934');
    }),
  );

  const woodDark = reg(
    createPixelTexture(S, (ctx) => {
      const wood = ['#654328', '#593a22', '#704b2d', '#4e321d'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, wood[Math.floor(hash2d(x, y, 263) * wood.length)]);
        }
      }
      px(ctx, 0, 5, '#3b2515', S, 1);
      px(ctx, 0, 11, '#3b2515', S, 1);
    }),
  );

  const roofTile = reg(
    createPixelTexture(S, (ctx) => {
      for (let y = 0; y < S; y += 1) {
        const row = Math.floor(y / 4);
        const offset = (row % 2) * 2;
        for (let x = 0; x < S; x += 1) {
          const tx = (x + offset) % 4;
          const ty = y % 4;
          const r = hash2d(x, y, 277);
          if (ty === 3 || tx === 3) {
            px(ctx, x, y, '#7f3325');
          } else if (ty === 0) {
            px(ctx, x, y, r > 0.5 ? '#d9694a' : '#cc5c3f');
          } else {
            px(ctx, x, y, r > 0.5 ? '#bf4e36' : '#b2452f');
          }
        }
      }
    }),
  );

  const windowDay = reg(
    createPixelTexture(S, (ctx) => {
      px(ctx, 0, 0, '#5a3b24', S, S);
      px(ctx, 2, 2, '#6ca9cf', 12, 12);
      px(ctx, 3, 3, '#88c5ea', 4, 4);
      px(ctx, 9, 3, '#88c5ea', 4, 4);
      px(ctx, 3, 9, '#5792b8', 4, 4);
      px(ctx, 9, 9, '#5792b8', 4, 4);
      // Specular highlight
      px(ctx, 3, 3, '#c8eeff', 2, 1);
      px(ctx, 3, 4, '#c8eeff', 1, 1);
      // Cross muntin
      px(ctx, 7, 2, '#5a3b24', 2, 12);
      px(ctx, 2, 7, '#5a3b24', 12, 2);
    }),
  );

  const windowGlow = reg(
    createPixelTexture(S, (ctx) => {
      px(ctx, 0, 0, '#4d311d', S, S);
      px(ctx, 2, 2, '#ffcf5d', 12, 12);
      px(ctx, 3, 3, '#fff09c', 10, 10);
      px(ctx, 4, 4, '#fff8cf', 8, 8);
      // Cross muntin
      px(ctx, 7, 2, '#4d311d', 2, 12);
      px(ctx, 2, 7, '#4d311d', 12, 2);
    }),
  );

  const woodDoor = reg(
    createPixelTexture(S, (ctx) => {
      px(ctx, 0, 0, '#4a2f1c', S, S);
      px(ctx, 2, 2, '#7d502e', 12, 14);
      px(ctx, 4, 4, '#6b4225', 8, 4);
      px(ctx, 4, 10, '#6b4225', 8, 4);
      // Vertical grain
      px(ctx, 6, 2, '#5c381f', 1, 14);
      px(ctx, 10, 2, '#5c381f', 1, 14);
      // Gold knob
      px(ctx, 11, 8, '#f0c24b', 2, 2);
      px(ctx, 11, 8, '#ffea94', 1, 1);
    }),
  );

  const mineTimber = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#6d4c30', '#5e4028', '#795638', '#4e3520'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 293) * cols.length)]);
        }
      }
      // Dark wood striations
      px(ctx, 3, 0, '#3e2918', 1, S);
      px(ctx, 11, 0, '#3e2918', 1, S);
      // Iron strap
      px(ctx, 0, 3, '#3b424c', S, 2);
      px(ctx, 2, 3, '#69727e');
      px(ctx, 13, 3, '#69727e');
    }),
  );

  const stoneBrick = reg(
    createPixelTexture(S, (ctx) => {
      px(ctx, 0, 0, '#5a6069', S, S);
      const bricks = [
        [0, 0, 7, 3, '#89909b'],
        [8, 0, 8, 3, '#7b828e'],
        [0, 4, 3, 3, '#7e8591'],
        [4, 4, 7, 3, '#939aa6'],
        [12, 4, 4, 3, '#787f8b'],
        [0, 8, 7, 3, '#868d99'],
        [8, 8, 8, 3, '#9198a4'],
        [0, 12, 4, 3, '#7e8591'],
        [5, 12, 7, 3, '#8c939f'],
        [13, 12, 3, 3, '#787f8b'],
      ] as const;
      for (const [x, y, w, h, c] of bricks) {
        px(ctx, x, y, c, w, h);
        px(ctx, x, y, '#adb4c0', w, 1);
      }
    }),
  );

  const furnaceFront = reg(
    createPixelTexture(S, (ctx) => {
      px(ctx, 0, 0, '#4f555f', S, S);
      // Brick surround
      px(ctx, 1, 1, '#79808c', 14, 14);
      px(ctx, 1, 5, '#4c525c', 14, 1);
      // Hearth opening
      px(ctx, 3, 6, '#1c1311', 10, 9);
      px(ctx, 4, 5, '#2b1e1a', 8, 1);
      // Glowing embers
      px(ctx, 4, 11, '#d94826', 8, 3);
      px(ctx, 5, 10, '#f5822b', 6, 3);
      px(ctx, 6, 11, '#ffd45e', 4, 2);
      px(ctx, 7, 12, '#fff5b8', 2, 1);
      // Tiny grate bars
      px(ctx, 5, 7, '#35383f', 1, 4);
      px(ctx, 10, 7, '#35383f', 1, 4);
    }),
  );

  const straw = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#d9b455', '#c9a144', '#e8c76b', '#b88f37'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 311) * cols.length)]);
        }
      }
      px(ctx, 2, 3, '#f2d98d', 5, 1);
      px(ctx, 7, 9, '#f2d98d', 6, 1);
      px(ctx, 1, 13, '#9e772b', 4, 1);
    }),
  );

  const iron = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#49515e', '#56606e', '#3e4550', '#677182'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 331) * cols.length)]);
        }
      }
      px(ctx, 1, 1, '#8490a3', S - 2, 1);
    }),
  );

  // --- Resources & Biomes ---
  const treeBark = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#6d4a2d', '#5c3d24', '#7a5434', '#4d331e'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          const ridge = x % 4 === 0 ? '#442c19' : cols[Math.floor(hash2d(x, y, 349) * cols.length)];
          px(ctx, x, y, ridge);
        }
      }
      px(ctx, 6, 5, '#8c6340', 2, 3);
      px(ctx, 13, 10, '#8c6340', 1, 4);
    }),
  );

  const oakLeaf = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#3f8c3c', '#4ea148', '#337632', '#61b556', '#2b632a'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 367) * cols.length)]);
        }
      }
      px(ctx, 3, 3, '#7cd169', 2, 2);
      px(ctx, 10, 8, '#7cd169', 2, 2);
      px(ctx, 6, 12, '#245224', 2, 2);
    }),
  );

  const pineLeaf = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#28594a', '#1f493d', '#316b59', '#3b7d67', '#193b32'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 383) * cols.length)]);
        }
      }
      px(ctx, 4, 4, '#4c967d', 2, 1);
      px(ctx, 11, 10, '#4c967d', 2, 1);
    }),
  );

  const blossomLeaf = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#f08fb3', '#f7abc7', '#e0729c', '#ffc9dd', '#d45f8d'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 397) * cols.length)]);
        }
      }
      px(ctx, 2, 4, '#ffe5ef', 2, 2);
      px(ctx, 10, 11, '#ffe5ef', 2, 2);
    }),
  );

  const copperOre = reg(
    createPixelTexture(S, (ctx) => {
      const stone = ['#666e7a', '#59606b', '#747d8a', '#4d545f'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, stone[Math.floor(hash2d(x, y, 409) * stone.length)]);
        }
      }
      // Copper flecks
      px(ctx, 3, 3, '#c8642d', 3, 3);
      px(ctx, 4, 3, '#f29a57', 2, 1);
      px(ctx, 10, 8, '#c8642d', 4, 3);
      px(ctx, 11, 8, '#f5a967', 2, 1);
      px(ctx, 4, 11, '#d97438', 3, 2);
    }),
  );

  const crystalOre = reg(
    createPixelTexture(S, (ctx) => {
      const rock = ['#3e4454', '#333847', '#4a5163', '#292d3a'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, rock[Math.floor(hash2d(x, y, 421) * rock.length)]);
        }
      }
      // Luminous cyan crystal veins
      px(ctx, 3, 2, '#34d8e8', 3, 4);
      px(ctx, 4, 2, '#aaf8ff', 1, 2);
      px(ctx, 10, 6, '#34d8e8', 4, 5);
      px(ctx, 11, 7, '#aaf8ff', 2, 2);
      px(ctx, 5, 11, '#26b6cc', 3, 3);
    }),
  );

  const glowMushroomCap = reg(
    createPixelTexture(S, (ctx) => {
      const cap = ['#34467c', '#2a3869', '#415896', '#212c56'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cap[Math.floor(hash2d(x, y, 439) * cap.length)]);
        }
      }
      // Glowing cyan/mint spots
      px(ctx, 3, 3, '#5bf5eb', 3, 3);
      px(ctx, 4, 4, '#c7fffb');
      px(ctx, 10, 5, '#5bf5eb', 2, 2);
      px(ctx, 6, 10, '#5bf5eb', 3, 2);
      px(ctx, 12, 11, '#8cfff7', 2, 2);
    }),
  );

  const glowMushroomStem = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#d8e6f2', '#c4d6e8', '#e8f3fa', '#b1c6dc'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 457) * cols.length)]);
        }
      }
    }),
  );

  const glowRadishBulb = reg(
    createPixelTexture(S, (ctx) => {
      const cols = ['#a8f9ff', '#7cecf7', '#d1fcff', '#5bd8ea'];
      for (let y = 0; y < S; y += 1) {
        for (let x = 0; x < S; x += 1) {
          px(ctx, x, y, cols[Math.floor(hash2d(x, y, 463) * cols.length)]);
        }
      }
      px(ctx, 3, 3, '#ffffff', 3, 3);
    }),
  );

  // --- Transparent Foliage Cards ---
  const wildflowerCard = reg(
    createSpriteGridTexture(
      [
        '................',
        '................',
        '....W.....Y.....',
        '...WYW...YYY....',
        '....W.....Y.....',
        '....G.....G..P..',
        '....G..W..G.PPP.',
        '...GG.WYW.G..P..',
        '....G..W..GG.G..',
        '..G.G..G..G..G..',
        '..GGg.gG.gG.gG..',
        '...gG.Gg.Gg.Gg..',
        '...gGGgGGgGGg...',
        '..ggGGgGGgGGgg..',
        '..ggggGGGGgggg..',
        '..ggggGGGGgggg..',
      ],
      {
        '.': 'transparent',
        W: '#fff9e6',
        Y: '#ffd147',
        P: '#f6a2be',
        G: '#67b049',
        g: '#427d32',
      },
    ),
  );

  const grassTuftCard = reg(
    createSpriteGridTexture(
      [
        '................',
        '................',
        '................',
        '................',
        '................',
        '................',
        '........L.......',
        '....L...L..L....',
        '....L..LL..L....',
        '..L.LL.GG.LL.L..',
        '..LLGG.GG.GGLL..',
        '...GGG.GG.GGG...',
        '...GGGGGGGGGG...',
        '..gGGGGGGGGGGg..',
        '..gGGGGGGGGGGg..',
        '..ggggGGGGgggg..',
      ],
      {
        '.': 'transparent',
        L: '#8ad463',
        G: '#5fa343',
        g: '#3e732c',
      },
    ),
  );

  const reedCard = reg(
    createSpriteGridTexture(
      [
        '................',
        '......B.........',
        '......B.....B...',
        '......B.....B...',
        '......G..L..B...',
        '...L..G..L..G...',
        '...L..G..G..G...',
        '...G..G..G..G...',
        '..gG..G..G..Gg..',
        '..GG..G..G..GG..',
        '..gG.gG..G..Gg..',
        '...GgGG..Gg.G...',
        '...GGGG..GGGG...',
        '..gGGGG..GGGGg..',
        '..gGGGGggGGGGg..',
        '..gggggggggggg..',
      ],
      {
        '.': 'transparent',
        B: '#875734',
        L: '#90cc66',
        G: '#579642',
        g: '#38682c',
      },
    ),
  );

  cachedTextures = {
    grassTop,
    grassAlt,
    grassFlower,
    grassSide,
    dirt,
    stoneTop,
    stoneWall,
    cliffDark,
    cobblePath,
    sand,
    water,
    ocean,
    farmSoilDry,
    farmSoilWet,
    timberWall,
    woodPlank,
    woodDark,
    roofTile,
    windowDay,
    windowGlow,
    woodDoor,
    mineTimber,
    stoneBrick,
    furnaceFront,
    straw,
    iron,
    treeBark,
    oakLeaf,
    pineLeaf,
    blossomLeaf,
    copperOre,
    crystalOre,
    glowMushroomCap,
    glowMushroomStem,
    glowRadishBulb,
    wildflowerCard,
    grassTuftCard,
    reedCard,
    dispose: () => {
      for (const tex of all) {
        tex.dispose();
      }
      cachedTextures = null;
    },
  };

  return cachedTextures;
}
