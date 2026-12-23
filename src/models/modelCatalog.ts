import * as THREE from 'three';
import { buildCropMesh } from './crops';
import { buildGlowMushroom, buildOreNode, buildPixelTree } from './nature';
import { createDewSlimeRig, createEnemyRig, createPlayerRig } from './sprites';
import {
  buildHomesteadCottage,
  buildLanternPost,
  buildMineEntrance,
  buildPetNest,
  buildStorageChest,
  buildWorkbenchStation,
} from './structures';

export interface ModelShowcaseItem {
  id: string;
  name: string;
  category: string;
  description: string;
  recommendedDistance: number;
  create: () => THREE.Group;
}

export const MODEL_SHOWCASE_ITEMS: ModelShowcaseItem[] = [
  {
    id: 'cottage',
    name: '晨露农舍小屋',
    category: '建筑 · 中心家园',
    description: '石砌地基、半木结构白墙、阶梯陶瓦屋顶、烟囱与门廊暖灯；夜晚窗户自动亮起暖光。',
    recommendedDistance: 8.5,
    create: () => {
      const c = buildHomesteadCottage();
      c.windowMaterials.forEach((m) => {
        m.emissiveIntensity = 0.7;
      });
      c.lanternLight.intensity = 2.6;
      return c.group;
    },
  },
  {
    id: 'workbench',
    name: '工作台、熔炉与铁砧',
    category: '建筑 · 工坊设施',
    description: '橡木制作台搭配石砖熔炉与铁砧，炉口余烬实时闪烁并照亮周围地面。',
    recommendedDistance: 5.5,
    create: () => buildWorkbenchStation().group,
  },
  {
    id: 'mine',
    name: '古老矿洞入口与矿车',
    category: '建筑 · 地下探索',
    description: '多层岩壁门脸、重木支护梁、铁轨与满载铜矿/发光晶石的木质矿车。',
    recommendedDistance: 8.2,
    create: () => buildMineEntrance().group,
  },
  {
    id: 'pet_nest',
    name: '宠物孵化窝（含露珠蛋）',
    category: '设施 · 宠物养成',
    description: '木底座草垫窝，孵化中的浅蓝斑纹露珠史莱姆蛋与暖光恒温小灯。',
    recommendedDistance: 4.0,
    create: () => buildPetNest(),
  },
  {
    id: 'chest',
    name: '铁箍木质储物箱',
    category: '道具 · 田园收纳',
    description: '经典 RPG 木箱配深铁箍边与金色搭扣，后期可供物流宠物自动入库。',
    recommendedDistance: 3.4,
    create: () => buildStorageChest(),
  },
  {
    id: 'lantern',
    name: '像素木质灯柱',
    category: '道具 · 氛围照明',
    description: '石座木柱悬挂纸灯笼，夜晚为田园小径与跨溪木桥提供柔和暖光。',
    recommendedDistance: 4.2,
    create: () => {
      const l = buildLanternPost();
      l.light.intensity = 2.8;
      return l.group;
    },
  },
  {
    id: 'oak_tree',
    name: '晨露橡树',
    category: '自然 · 森林资源',
    description: '多层错落像素体素树冠与带根系树干，砍伐后掉落木材。',
    recommendedDistance: 6.2,
    create: () => buildPixelTree('oak', 7).group,
  },
  {
    id: 'pine_tree',
    name: '菌林冷杉松',
    category: '自然 · 森林资源',
    description: '四层宝塔式深翠像素针叶树冠，分布于西北萤火菌林边缘。',
    recommendedDistance: 6.2,
    create: () => buildPixelTree('pine', 13).group,
  },
  {
    id: 'blossom_tree',
    name: '粉樱花树',
    category: '自然 · 装饰景观',
    description: '樱粉像素花冠，点缀东南野生草甸与田园景观。',
    recommendedDistance: 6.2,
    create: () => buildPixelTree('blossom', 21).group,
  },
  {
    id: 'copper_ore',
    name: '赤铜矿脉',
    category: '矿产 · 采集资源',
    description: '带金属光泽的红铜块簇，可用铜镐斧开采获得铜矿。',
    recommendedDistance: 3.8,
    create: () => buildOreNode('copper', 5).group,
  },
  {
    id: 'crystal_ore',
    name: '青辉晶石矿脉',
    category: '矿产 · 稀有资源',
    description: '暗岩基底上绽放的青色自发光晶簇，夜间与矿洞中尤为夺目。',
    recommendedDistance: 4.0,
    create: () => buildOreNode('crystal', 9).group,
  },
  {
    id: 'glow_mushroom',
    name: '萤火巨菇',
    category: '生态 · 萤火菌林',
    description: '靛蓝菌盖镶嵌青色荧光斑点，搭配共生小菇，营造奇幻夜光森林。',
    recommendedDistance: 4.2,
    create: () => buildGlowMushroom(3).group,
  },
  {
    id: 'glow_radish',
    name: '成熟荧光萝卜',
    category: '作物 · 田园种植',
    description: '第 3 阶段完全成熟，发光根茎与翠绿叶片是料理与炼金核心材料。',
    recommendedDistance: 3.0,
    create: () => buildCropMesh('glow_radish', 3),
  },
  {
    id: 'player',
    name: '冒险家主角（HD-2D 精灵）',
    category: '角色 · 像素纸片',
    description: '16×16 像素草帽农夫/冒险家，配贴地阴影、行走帧与挥剑弧光。',
    recommendedDistance: 3.8,
    create: () => createPlayerRig().root,
  },
  {
    id: 'dew_slime',
    name: '露珠史莱姆（双栖宠物）',
    category: '宠物 · 像素纸片',
    description: '头顶嫩芽的水系萌宠：战斗模式发射水弹，田园模式自动浇水与收割。',
    recommendedDistance: 3.2,
    create: () => createDewSlimeRig().root,
  },
  {
    id: 'enemies',
    name: '草甸史莱姆 & 孢子蘑菇怪',
    category: '怪物 · 像素纸片',
    description: '晨露草甸与萤火菌林的初级守卫，击败掉落史莱姆凝胶、种子、铜矿与晶石。',
    recommendedDistance: 4.4,
    create: () => {
      const g = new THREE.Group();
      const s = createEnemyRig('meadow_slime').root;
      s.position.x = -0.75;
      const m = createEnemyRig('spore_shroomling').root;
      m.position.x = 0.75;
      g.add(s, m);
      return g;
    },
  },
];
