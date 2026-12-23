import type { ItemId } from '../models/sprites';

export type { ItemId };

export type ToolId = 'sword' | 'pickaxe' | 'hoe' | 'watering_can' | 'seed_bag';

export type PetMode = 'combat' | 'farm';

export type GameMode = 'play' | 'showcase';

export type TimePreset = 'day' | 'dusk' | 'night';

export interface HotbarSlot {
  id: ToolId;
  key: string;
  label: string;
  icon: string;
  desc: string;
}

export const HOTBAR_SLOTS: HotbarSlot[] = [
  { id: 'sword', key: '1', label: '铁剑', icon: '⚔️', desc: '挥砍攻击怪物' },
  { id: 'pickaxe', key: '2', label: '铜镐斧', icon: '⛏️', desc: '砍树与开采矿石' },
  { id: 'hoe', key: '3', label: '农锄', icon: '🪓', desc: '翻开田园草地/农田' },
  { id: 'watering_can', key: '4', label: '水壶', icon: '💧', desc: '浇灌农田加速生长' },
  { id: 'seed_bag', key: '5', label: '萝卜种子', icon: '🌱', desc: '播种荧光萝卜' },
];

export const ITEM_META: Record<ItemId, { label: string; icon: string }> = {
  wood: { label: '木材', icon: '🪵' },
  stone: { label: '石材', icon: '🪨' },
  copper: { label: '铜矿', icon: '🟠' },
  crystal: { label: '晶石', icon: '💎' },
  slime_gel: { label: '凝胶', icon: '🧪' },
  glow_radish: { label: '荧光萝卜', icon: '✨' },
  radish_seed: { label: '种子', icon: '🌱' },
};

export interface InventoryState {
  wood: number;
  stone: number;
  copper: number;
  crystal: number;
  slime_gel: number;
  glow_radish: number;
  radish_seed: number;
}

export interface HudToast {
  id: number;
  text: string;
  accent?: string;
}

export interface HudSnapshot {
  hp: number;
  maxHp: number;
  day: number;
  timeOfDayLabel: string;
  timePreset: TimePreset;
  autoCycle: boolean;
  petMode: PetMode;
  petStatus: string;
  gameMode: GameMode;
  selectedTool: ToolId;
  inventory: InventoryState;
  showcaseIndex: number;
  showcaseLightPreset: TimePreset;
}
