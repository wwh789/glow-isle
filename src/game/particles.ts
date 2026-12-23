import * as THREE from 'three';

interface VoxelParticle {
  mesh: THREE.Mesh;
  vx: number;
  vy: number;
  vz: number;
  life: number;
  maxLife: number;
  gravity: number;
  startScale: number;
  endScale: number;
}

export class ParticleSystem {
  public readonly group = new THREE.Group();
  private readonly particles: VoxelParticle[] = [];
  private readonly boxGeo = new THREE.BoxGeometry(0.14, 0.14, 0.14);

  public spawnBurst(
    pos: THREE.Vector3,
    colorHex: number,
    count = 8,
    speed = 2.6,
    gravity = 9.5,
  ): void {
    const mat = new THREE.MeshStandardMaterial({
      color: colorHex,
      emissive: colorHex,
      emissiveIntensity: 0.25,
      roughness: 0.6,
    });
    for (let i = 0; i < count; i += 1) {
      const mesh = new THREE.Mesh(this.boxGeo, mat);
      mesh.position.copy(pos);
      const angle = (Math.PI * 2 * i) / count + Math.random() * 0.6;
      const sp = speed * (0.45 + Math.random() * 0.75);
      this.group.add(mesh);
      this.particles.push({
        mesh,
        vx: Math.cos(angle) * sp,
        vy: 1.8 + Math.random() * 2.6,
        vz: Math.sin(angle) * sp,
        life: 0,
        maxLife: 0.35 + Math.random() * 0.3,
        gravity,
        startScale: 0.8 + Math.random() * 0.6,
        endScale: 0.05,
      });
    }
  }

  public spawnWaterSplash(pos: THREE.Vector3): void {
    this.spawnBurst(pos, 0x62e8ff, 8, 2.0, 8.5);
  }

  public spawnHeart(pos: THREE.Vector3): void {
    const mat = new THREE.MeshBasicMaterial({ color: 0xff6b9e });
    const mesh = new THREE.Mesh(this.boxGeo, mat);
    mesh.position.copy(pos);
    this.group.add(mesh);
    this.particles.push({
      mesh,
      vx: (Math.random() - 0.5) * 0.4,
      vy: 1.5,
      vz: 0,
      life: 0,
      maxLife: 0.85,
      gravity: 0,
      startScale: 1.35,
      endScale: 0.2,
    });
  }

  public spawnSmoke(pos: THREE.Vector3): void {
    const mat = new THREE.MeshBasicMaterial({
      color: 0xe6eaf0,
      transparent: true,
      opacity: 0.65,
    });
    const mesh = new THREE.Mesh(this.boxGeo, mat);
    mesh.position.set(
      pos.x + (Math.random() - 0.5) * 0.14,
      pos.y,
      pos.z + (Math.random() - 0.5) * 0.14,
    );
    this.group.add(mesh);
    this.particles.push({
      mesh,
      vx: 0.28 + Math.random() * 0.2,
      vy: 0.85 + Math.random() * 0.35,
      vz: -0.15 + (Math.random() - 0.5) * 0.2,
      life: 0,
      maxLife: 2.0 + Math.random() * 0.8,
      gravity: -0.1,
      startScale: 1.2,
      endScale: 3.1,
    });
  }

  public update(dt: number): void {
    for (let i = this.particles.length - 1; i >= 0; i -= 1) {
      const p = this.particles[i];
      p.life += dt;
      if (p.life >= p.maxLife) {
        this.group.remove(p.mesh);
        this.particles.splice(i, 1);
        continue;
      }
      const f = p.life / p.maxLife;
      p.vy -= p.gravity * dt;
      p.mesh.position.x += p.vx * dt;
      p.mesh.position.y += p.vy * dt;
      p.mesh.position.z += p.vz * dt;
      const sc = p.startScale + (p.endScale - p.startScale) * f;
      p.mesh.scale.setScalar(sc);
      p.mesh.rotation.x += dt * 4;
      p.mesh.rotation.y += dt * 3;
      const m = p.mesh.material;
      if (m instanceof THREE.MeshBasicMaterial && m.transparent) {
        m.opacity = (1 - f) * 0.6;
      }
    }
  }
}
