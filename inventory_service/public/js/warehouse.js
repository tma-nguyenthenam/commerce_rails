import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';

/* ================= DATA =================
   Replace this object with: const WAREHOUSE_DATA = await (await fetch('layout.json')).json(); */
const WAREHOUSE_DATA = await (await fetch(`/stock/warehouse/${window.warehouse?.id}/layout.json`)).json();
/* const WAREHOUSE_DATA = {
  locations: [
    // Racks of bins
    { id: 'A-01-01', type: 'bin', x: -20, z: -14, rack: 'A', items: [ { sku: 'SKU-1001', name: 'Bearing 6204', qty: 240 } ] },
    { id: 'A-01-02', type: 'bin', x: -17, z: -14, rack: 'A', items: [ { sku: 'SKU-1002', name: 'M8 Bolt 50pk', qty: 75 } ] },
    { id: 'A-02-01', type: 'bin', x: -20, z: -14, level: 2, items: [ { sku: 'SKU-1003', name: 'V-Belt A38', qty: 12 } ] },
    { id: 'B-01-01', type: 'bin', x: -8, z: -14, items: [ { sku: 'SKU-2001', name: 'Oil Filter', qty: 340 } ] },
    { id: 'B-01-02', type: 'bin', x: -5, z: -14, items: [] },
    { id: 'C-01-01', type: 'bin', x: 6, z: -14, items: [ { sku: 'SKU-3001', name: 'Hyd Hose 1m', qty: 90 } ] },
    { id: 'D-01-01', type: 'bin', x: 18, z: -14, items: [ { sku: 'SKU-4001', name: 'LED Lamp', qty: 500 } ] },

    // Functional areas
    { id: 'ZONE-NORTH', type: 'zone', x: 0, z: -22, w: 30, d: 4, label: 'North Zone' },
    { id: 'AISLE-01', type: 'aisle', x: -14, z: -10, w: 24, d: 3 },
    { id: 'AISLE-02', type: 'aisle', x: 14, z: -10, w: 24, d: 3 },
    { id: 'RCV-01', type: 'receiving_dock', x: -24, z: 14, w: 8, d: 6,
      items: [ { sku: 'IB-9911', name: 'Inbound PO #4412', qty: 1200 }, { sku: 'IB-9912', name: 'Inbound PO #4415', qty: 300 } ] },
    { id: 'SHP-01', type: 'shipping_dock', x: 24, z: 14, w: 8, d: 6,
      items: [ { sku: 'OB-5510', name: 'Order #88101', qty: 45 } ] },
    { id: 'STG-01', type: 'staging', x: -12, z: 10, w: 10, d: 6,
      items: [ { sku: 'ST-001', name: 'Pick wave 21', qty: 180 } ] },
    { id: 'PK-01', type: 'packing', x: 0, z: 10, w: 8, d: 5,
      items: [ { sku: 'PK-77', name: 'Packing bench 1', qty: 22 } ] },
    { id: 'QRT-01', type: 'quarantine', x: 12, z: 10, w: 8, d: 5,
      items: [ { sku: 'Q-09', name: 'Damaged return', qty: 6 } ] }
  ]
}; */

/* ================ CONFIG ================ */
const TYPE_COLORS = {
  bin: 0xf59e0b,            // amber
  zone: 0x64748b,           // slate
  aisle: 0x334155,          // dark slate
  receiving_dock: 0x22c55e, // green
  shipping_dock: 0x3b82f6,  // blue
  staging: 0xa855f7,        // purple
  packing: 0xec4899,        // pink
  quarantine: 0xef4444      // red
};

/* ================ SCENE ================ */
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x0f172a);
scene.fog = new THREE.Fog(0x0f172a, 80, 200);

const camera = new THREE.PerspectiveCamera(50, innerWidth/innerHeight, 0.1, 500);
camera.position.set(35, 30, 42);

const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setSize(innerWidth, innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.appendChild(renderer.domElement);

const controls = new OrbitControls(camera, renderer.domElement);
controls.enableDamping = true;
controls.dampingFactor = 0.08;
controls.target.set(0, 0, 0);

scene.add(new THREE.AmbientLight(0xffffff, 0.5));
const hemi = new THREE.HemisphereLight(0x8ab4ff, 0x0f172a, 0.6);
scene.add(hemi);
const sun = new THREE.DirectionalLight(0xffffff, 1.2);
sun.position.set(40, 60, 25);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
scene.add(sun);

/* ================ FLOOR ================ */
const floor = new THREE.Mesh(
  new THREE.BoxGeometry(70, 0.4, 56),
  new THREE.MeshStandardMaterial({ color: 0x1e293b, roughness: 0.9 })
);
floor.position.y = -0.2;
floor.receiveShadow = true;
scene.add(floor);

// grid overlay
const grid = new THREE.GridHelper(70, 35, 0x334155, 0x24324a);
grid.position.y = 0.01;
scene.add(grid);

/* ================ BUILD LOCATIONS ================ */
const clickable = [];   // meshes with location data
const byType = {};      // type -> meshes (for legend dimming)

function glowMat(color) {
  return new THREE.MeshStandardMaterial({
    color, roughness: 0.4, metalness: 0.2,
    emissive: color, emissiveIntensity: 0.15
  });
}

// Flat areas: zone / aisle / dock / staging / packing / quarantine
function buildArea(loc) {
  const w = loc.w ?? 6, d = loc.d ?? 4;
  const geo = new THREE.BoxGeometry(w, 0.12, d);
  const mesh = new THREE.Mesh(geo, glowMat(TYPE_COLORS[loc.type]));
  mesh.position.set(loc.x, 0.07, loc.z);
  mesh.userData.loc = loc;
  scene.add(mesh);
  clickable.push(mesh);
  registerType(loc.type, mesh);

  // outline
  const edges = new THREE.LineSegments(
    new THREE.EdgesGeometry(geo),
    new THREE.LineBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.25 })
  );
  edges.position.copy(mesh.position);
  scene.add(edges);

  // label
  if (loc.label || loc.id) addLabel(loc.label || loc.id, loc.x, 0.3, loc.z);
}

function addLabel(text, x, y, z) {
  const canvas = document.createElement('canvas');
  canvas.width = 256; canvas.height = 64;
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = 'rgba(0,0,0,0)';
  ctx.fillRect(0,0,256,64);
  ctx.font = '600 28px Segoe UI, sans-serif';
  ctx.fillStyle = '#e2e8f0';
  ctx.textAlign = 'center';
  ctx.fillText(text, 128, 42);
  const tex = new THREE.CanvasTexture(canvas);
  const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex, transparent: true }));
  sprite.scale.set(6, 1.5, 1);
  sprite.position.set(x, y, z);
  scene.add(sprite);
}

// Bins stacked as rack slots
function buildBin(loc) {
  const level = loc.level ?? 1;
  const y = 0.6 + (level - 1) * 1.6;
  const mesh = new THREE.Mesh(
    new THREE.BoxGeometry(2.6, 1.2, 1.4),
    glowMat(TYPE_COLORS.bin)
  );
  mesh.position.set(loc.x, y, loc.z);
  mesh.userData.loc = loc;
  scene.add(mesh);
  clickable.push(mesh);
  registerType('bin', mesh);

  // steel frame uprights per rack footprint (drawn once per level 1)
  if (level === 1) {
    const postMat = new THREE.MeshStandardMaterial({ color: 0x475569, metalness: 0.6, roughness: 0.4 });
    for (const dx of [-1.4, 1.4]) {
      for (const dz of [-0.75, 0.75]) {
        const post = new THREE.Mesh(new THREE.BoxGeometry(0.12, 6, 0.12), postMat);
        post.position.set(loc.x + dx, 3, loc.z + dz);
        post.castShadow = true;
        scene.add(post);
      }
    }
  }
}

function registerType(type, mesh) {
  (byType[type] ??= []).push(mesh);
}

for (const loc of WAREHOUSE_DATA.locations) {
  if (loc.type === 'bin') buildBin(loc);
  else buildArea(loc);
}

/* ================ LEGEND ================ */
const legendEl = document.getElementById('legend');
const typeNames = Object.keys(TYPE_COLORS);
const dimmed = new Set();

for (const t of typeNames) {
  const item = document.createElement('div');
  item.className = 'item';
  item.innerHTML = `<span class="swatch" style="background:#${TYPE_COLORS[t].toString(16).padStart(6,'0')}"></span>${t.replace('_',' ')}`;
  item.onclick = () => {
    dimmed.has(t) ? dimmed.delete(t) : dimmed.add(t);
    item.classList.toggle('dim');
    for (const m of byType[t]) m.visible = !dimmed.has(t);
  };
  legendEl.appendChild(item);
}

/* ================ PICKING ================ */
const raycaster = new THREE.Raycaster();
const mouse = new THREE.Vector2();
const tooltip = document.getElementById('tooltip');
let selected = null;
let hovered = null;

addEventListener('mousemove', (e) => {
  mouse.set((e.clientX/innerWidth)*2 - 1, -(e.clientY/innerHeight)*2 + 1);
  raycaster.setFromCamera(mouse, camera);
  const hits = raycaster.intersectObjects(clickable.filter(m => m.visible), false);
  hovered = hits[0]?.object ?? null;
  document.body.style.cursor = hovered ? 'pointer' : 'default';
  if (hovered) {
    const loc = hovered.userData.loc;
    const qty = (loc.items ?? []).reduce((s,p) => s + p.qty, 0);
    tooltip.style.display = 'block';
    tooltip.style.left = (e.clientX + 12) + 'px';
    tooltip.style.top = (e.clientY + 12) + 'px';
    tooltip.textContent = `${loc.id} · ${loc.type.replace('_',' ')}${loc.items?.length ? ' · ' + qty + ' units' : ''}`;
  } else {
    tooltip.style.display = 'none';
  }
});

addEventListener('click', () => {
  if (hovered) showPanel(hovered.userData.loc);
});

function showPanel(loc) {
  selected = loc;
  document.getElementById('p-name').textContent = loc.id;
  document.getElementById('p-type').textContent = loc.type.replace(/_/g, ' ');
  const items = loc.items ?? [];
  const total = items.reduce((s,p) => s + p.qty, 0);
  document.getElementById('p-capacity').textContent =
    items.length ? `${items.length} item(s) · total ${total.toLocaleString()} units` : 'Empty location';
  document.getElementById('p-table').innerHTML = items.map(p =>
    `<tr><td>${p.name}</td><td>${p.sku}</td><td>${p.qty.toLocaleString()}</td></tr>`
  ).join('') || '<tr><td colspan="3" style="color:var(--muted)">No stock</td></tr>';
  document.getElementById('panel').style.display = 'block';
}
window.closePanel = () => { document.getElementById('panel').style.display = 'none'; selected = null; };

/* ================ LOOP ================ */
function animate() {
  requestAnimationFrame(animate);
  // pulse emissive on hovered
  for (const m of clickable) m.material.emissiveIntensity = 0.15;
  if (hovered) hovered.material.emissiveIntensity = 0.6;
  controls.update();
  renderer.render(scene, camera);
}
animate();

addEventListener('resize', () => {
  camera.aspect = innerWidth/innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(innerWidth, innerHeight);
});