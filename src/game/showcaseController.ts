import * as THREE from 'three';
import { getTextures } from '../assets/pixelTextures';
import { MODEL_SHOWCASE_ITEMS } from '../models/modelCatalog';
import { createBlockMaterials } from '../models/voxelHelper';
import type { TimePreset } from './types';

export class ShowcaseController {
  public readonly scene = new THREE.Scene();
  public readonly camera = new THREE.PerspectiveCamera(34, 16 / 9, 0.1, 80);

  private currentIndex = 0;
  private modelPivot = new THREE.Group();
  private currentModel: THREE.Group | null = null;
  private yaw = 0.48;
  private pitch = 0.34;
  private distance = 8.2;
  private autoRotate = true;
  private lightPreset: TimePreset = 'day';

  private readonly sunLight: THREE.DirectionalLight;
  private readonly hemiLight: THREE.HemisphereLight;
  private readonly fillLight: THREE.PointLight;

  constructor() {
    this.scene.background = new THREE.Color(0x1f2b3d);

    // Lighting rig for turntable inspection
    this.hemiLight = new THREE.HemisphereLight(0xe6f4ff, 0x3b4d34, 1.0);
    this.sunLight = new THREE.DirectionalLight(0xfff4d9, 2.2);
    this.sunLight.position.set(8, 12, 9);
    this.sunLight.castShadow = true;
    this.sunLight.shadow.mapSize.set(1024, 1024);
    this.sunLight.shadow.bias = -0.0005;
    this.sunLight.shadow.normalBias = 0.03;

    this.fillLight = new THREE.PointLight(0xffcb7d, 1.1, 20);
    this.fillLight.position.set(-5, 3.5, 5);
    this.scene.add(this.hemiLight, this.sunLight, this.fillLight);

    // Warm floating voxel diorama pedestal
    const tex = getTextures();
    const plinthGeo = new THREE.BoxGeometry(4.8, 0.65, 4.8);
    const plinthMat = createBlockMaterials(tex.grassTop, tex.grassSide, tex.dirt);
    const plinth = new THREE.Mesh(plinthGeo, plinthMat);
    plinth.position.y = -0.325;
    plinth.receiveShadow = true;
    plinth.castShadow = true;
    this.modelPivot.add(plinth);

    const rimGeo = new THREE.BoxGeometry(5.1, 0.25, 5.1);
    const rimMat = createBlockMaterials(tex.stoneTop, tex.stoneBrick, tex.cliffDark);
    const rim = new THREE.Mesh(rimGeo, rimMat);
    rim.position.y = -0.78;
    rim.receiveShadow = true;
    this.modelPivot.add(rim);

    this.scene.add(this.modelPivot);
    this.selectModel(0);
    this.setLightPreset('day');
    this.updateCamera();
  }

  public getIndex(): number {
    return this.currentIndex;
  }

  public getLightPreset(): TimePreset {
    return this.lightPreset;
  }

  public setLightPreset(preset: TimePreset): void {
    this.lightPreset = preset;
    if (preset === 'day') {
      this.scene.background = new THREE.Color(0x6e9bc2);
      this.sunLight.color.setHex(0xfff4d9);
      this.sunLight.intensity = 2.25;
      this.hemiLight.color.setHex(0xe8f5ff);
      this.hemiLight.intensity = 1.05;
      this.fillLight.intensity = 0.6;
    } else if (preset === 'dusk') {
      this.scene.background = new THREE.Color(0x6b4d54);
      this.sunLight.color.setHex(0xffa45e);
      this.sunLight.intensity = 1.85;
      this.hemiLight.color.setHex(0xffbd91);
      this.hemiLight.intensity = 0.78;
      this.fillLight.intensity = 1.6;
    } else {
      this.scene.background = new THREE.Color(0x131b2e);
      this.sunLight.color.setHex(0x88aae6);
      this.sunLight.intensity = 0.65;
      this.hemiLight.color.setHex(0x3a5487);
      this.hemiLight.intensity = 0.5;
      this.fillLight.intensity = 2.4;
    }
  }

  public cycleLight(): TimePreset {
    const next: TimePreset =
      this.lightPreset === 'day' ? 'dusk' : this.lightPreset === 'dusk' ? 'night' : 'day';
    this.setLightPreset(next);
    return next;
  }

  public selectModel(idx: number): void {
    const count = MODEL_SHOWCASE_ITEMS.length;
    this.currentIndex = ((idx % count) + count) % count;

    if (this.currentModel) {
      this.modelPivot.remove(this.currentModel);
      this.currentModel = null;
    }

    const item = MODEL_SHOWCASE_ITEMS[this.currentIndex];
    const obj = item.create();

    // Auto-center horizontally and ground cleanly onto pedestal top (y = 0)
    const box = new THREE.Box3().setFromObject(obj);
    const center = new THREE.Vector3();
    box.getCenter(center);
    obj.position.x -= center.x;
    obj.position.z -= center.z;
    obj.position.y -= box.min.y;

    this.modelPivot.add(obj);
    this.currentModel = obj;
    this.distance = item.recommendedDistance;
    this.yaw = 0.42;
    this.updateCamera();
  }

  public step(delta: number): void {
    this.selectModel(this.currentIndex + delta);
  }

  public dragOrbit(dx: number, dy: number): void {
    this.autoRotate = false;
    this.yaw -= dx * 0.008;
    this.pitch = Math.max(0.08, Math.min(1.15, this.pitch + dy * 0.006));
    this.updateCamera();
  }

  public zoom(delta: number): void {
    this.distance = Math.max(2.6, Math.min(14, this.distance + delta * 0.008));
    this.updateCamera();
  }

  public resize(aspect: number): void {
    this.camera.aspect = aspect;
    this.camera.updateProjectionMatrix();
  }

  public update(dt: number): void {
    if (this.autoRotate) {
      this.yaw += dt * 0.36;
      this.updateCamera();
    }
  }

  private updateCamera(): void {
    const targetY = 1.25;
    const hDist = Math.cos(this.pitch) * this.distance;
    const y = targetY + Math.sin(this.pitch) * this.distance;
    this.camera.position.set(Math.sin(this.yaw) * hDist, y, Math.cos(this.yaw) * hDist);
    this.camera.lookAt(0, targetY, 0);
  }
}
