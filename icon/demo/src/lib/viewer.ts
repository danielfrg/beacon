import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { EffectComposer } from "three/addons/postprocessing/EffectComposer.js";
import { RenderPass } from "three/addons/postprocessing/RenderPass.js";
import { UnrealBloomPass } from "three/addons/postprocessing/UnrealBloomPass.js";
import { OutputPass } from "three/addons/postprocessing/OutputPass.js";
import { CAMERA_PRESETS, traceSquirclePath, type CameraPreset, type StudioConfig } from "./presets";
import { buildIco, buildZip, dataUrlToBytes, resizeCanvasToPngBytes } from "./pack";

export interface ViewerStats {
  meshes: number;
  triangles: number;
  animations: number;
  loaded: boolean;
  error: string | null;
}

export interface ViewerHandle {
  applyConfig: (config: StudioConfig) => void;
  setCameraPreset: (preset: CameraPreset) => void;
  exportIconPng: (size: number, shape: "square" | "squircle") => Promise<string>;
  exportIconPackZip: () => Promise<Blob>;
  dispose: () => void;
}

const DEG = Math.PI / 180;

/**
 * Create a smooth additive volumetric-style shader for BeamCone matching Blender EEVEE's
 * radial Fresnel falloff and axial tip fade (fades to 0 at the wide open end).
 */
function createAdditiveBeamMaterial(geometry: THREE.BufferGeometry): THREE.ShaderMaterial {
  geometry.computeBoundingBox();
  const box = geometry.boundingBox!;
  const size = new THREE.Vector3();
  box.getSize(size);

  let axis = 1;
  if (size.x >= size.y && size.x >= size.z) axis = 0;
  else if (size.z >= size.x && size.z >= size.y) axis = 2;

  const axisMin = axis === 0 ? box.min.x : axis === 1 ? box.min.y : box.min.z;
  const axisMax = axis === 0 ? box.max.x : axis === 1 ? box.max.y : box.max.z;

  const pos = geometry.attributes.position;
  let rNearMin = 0;
  let cMin = 0;
  let rNearMax = 0;
  let cMax = 0;
  const span = Math.max(1e-5, axisMax - axisMin);
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i);
    const y = pos.getY(i);
    const z = pos.getZ(i);
    const a = axis === 0 ? x : axis === 1 ? y : z;
    const r = axis === 0 ? Math.hypot(y, z) : axis === 1 ? Math.hypot(x, z) : Math.hypot(x, y);
    if (a - axisMin < span * 0.15) {
      rNearMin += r;
      cMin++;
    } else if (axisMax - a < span * 0.15) {
      rNearMax += r;
      cMax++;
    }
  }
  const narrowIsMax = rNearMax / Math.max(1, cMax) < rNearMin / Math.max(1, cMin);

  return new THREE.ShaderMaterial({
    transparent: true,
    depthWrite: false,
    side: THREE.DoubleSide,
    blending: THREE.AdditiveBlending,
    uniforms: {
      uColor: { value: new THREE.Color("#e5bb56") },
      uIntensity: { value: 1.1 },
      uPulse: { value: 1.0 },
      uAxis: { value: axis },
      uAxisMin: { value: axisMin },
      uAxisMax: { value: axisMax },
      uNarrowIsMax: { value: narrowIsMax ? 1.0 : 0.0 },
    },
    vertexShader: /* glsl */ `
      varying vec3 vNormalView;
      varying vec3 vViewDir;
      varying vec3 vLocalPos;
      void main() {
        vLocalPos = position;
        vec4 mvPosition = modelViewMatrix * vec4(position, 1.0);
        vNormalView = normalize(normalMatrix * normal);
        vViewDir = normalize(-mvPosition.xyz);
        gl_Position = projectionMatrix * mvPosition;
      }
    `,
    fragmentShader: /* glsl */ `
      uniform vec3 uColor;
      uniform float uIntensity;
      uniform float uPulse;
      uniform int uAxis;
      uniform float uAxisMin;
      uniform float uAxisMax;
      uniform float uNarrowIsMax;
      varying vec3 vNormalView;
      varying vec3 vViewDir;
      varying vec3 vLocalPos;

      void main() {
        float coord = uAxis == 0 ? vLocalPos.x : (uAxis == 1 ? vLocalPos.y : vLocalPos.z);
        float t = clamp((coord - uAxisMin) / max(1e-5, uAxisMax - uAxisMin), 0.0, 1.0);
        float axial = mix(1.0 - t, t, uNarrowIsMax);
        float tipFade = pow(axial, 1.75);

        float facing = abs(dot(normalize(vNormalView), normalize(vViewDir)));
        float edgeFade = pow(facing, 1.6);

        float alpha = tipFade * edgeFade * 0.42 * uIntensity * uPulse;
        gl_FragColor = vec4(uColor * (1.35 * uIntensity * uPulse), alpha);
      }
    `,
  });
}

export function mountLighthouseViewer(
  container: HTMLElement,
  glbUrl: string,
  initialConfig: StudioConfig,
  onStats: (stats: ViewerStats) => void
): ViewerHandle {
  let config: StudioConfig = { ...initialConfig };

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(config.background);

  const width = Math.max(1, container.clientWidth || window.innerWidth);
  const height = Math.max(1, container.clientHeight || window.innerHeight);

  const camera = new THREE.PerspectiveCamera(32, width / height, 0.1, 100);
  camera.position.set(...CAMERA_PRESETS.hero.pos);

  const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: "high-performance" });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  renderer.setSize(width, height);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = config.exposure;
  container.appendChild(renderer.domElement);

  const composer = new EffectComposer(renderer);
  const renderPass = new RenderPass(scene, camera);
  const bloomPass = new UnrealBloomPass(
    new THREE.Vector2(width, height),
    config.bloomStrength,
    config.bloomRadius,
    config.bloomThreshold
  );
  const outputPass = new OutputPass();
  composer.addPass(renderPass);
  composer.addPass(bloomPass);
  composer.addPass(outputPass);

  const controls = new OrbitControls(camera, renderer.domElement);
  controls.target.set(...CAMERA_PRESETS.hero.target);
  controls.enableDamping = true;
  controls.dampingFactor = 0.06;
  controls.minDistance = 2.4;
  controls.maxDistance = 10.5;
  controls.autoRotate = config.autoOrbit;
  controls.autoRotateSpeed = 1.1;
  controls.update();

  // Ambient fill
  const ambient = new THREE.AmbientLight("#9bb0d1", config.ambientIntensity);
  scene.add(ambient);

  // Controllable Top "Moon" Key Light (positioned by azimuth & elevation around the lighthouse)
  const moonLight = new THREE.DirectionalLight(config.moonColor, config.moonIntensity);
  scene.add(moonLight);

  // Secondary cool architectural rim + soft under-cliff fill
  const rimLight = new THREE.DirectionalLight("#9ec5ff", config.rimIntensity);
  rimLight.position.set(-2.8, 2.2, -2.6);
  scene.add(rimLight);

  const underFill = new THREE.DirectionalLight("#8cb0eb", 0.65);
  underFill.position.set(-2.2, -1.4, 2.6);
  scene.add(underFill);

  const updateMoonPosition = () => {
    const dist = 5.6;
    const elev = config.moonElevation * DEG;
    const azim = config.moonAzimuth * DEG;
    const horiz = Math.cos(elev) * dist;
    moonLight.position.set(Math.sin(azim) * horiz, Math.sin(elev) * dist + 0.3, Math.cos(azim) * horiz);
  };
  updateMoonPosition();

  let mixer: THREE.AnimationMixer | null = null;
  let beamRig: THREE.Object3D | null = null;
  let beamMesh: THREE.Mesh | null = null;
  let beamMaterial: THREE.ShaderMaterial | null = null;
  let lanternMaterial: THREE.MeshStandardMaterial | null = null;
  let doorMaterial: THREE.MeshStandardMaterial | null = null;
  let spotLight: THREE.SpotLight | null = null;
  let elapsed = 0;
  let lastTime = performance.now();
  let rafId = 0;
  let disposed = false;

  const syncMaterialControls = (pulse: number) => {
    if (lanternMaterial) lanternMaterial.emissiveIntensity = config.lanternIntensity * pulse;
    if (doorMaterial) doorMaterial.emissiveIntensity = config.doorIntensity;
    if (beamMaterial) {
      beamMaterial.uniforms.uIntensity.value = config.beamIntensity;
      beamMaterial.uniforms.uPulse.value = pulse;
    }
    if (beamMesh) beamMesh.visible = config.showBeam;
    if (spotLight) {
      spotLight.visible = config.showSpot;
      spotLight.intensity = 9.5 * config.beamIntensity * pulse;
    }
  };

  const syncConfig = (next: StudioConfig) => {
    config = { ...next };
    scene.background = new THREE.Color(config.background);

    moonLight.intensity = config.moonIntensity;
    moonLight.color.set(config.moonColor);
    updateMoonPosition();

    rimLight.intensity = config.rimIntensity;
    ambient.intensity = config.ambientIntensity;

    bloomPass.strength = config.bloomStrength;
    bloomPass.radius = config.bloomRadius;
    bloomPass.threshold = config.bloomThreshold;
    renderer.toneMappingExposure = config.exposure;

    controls.autoRotate = config.autoOrbit;

    if (!config.playing && beamRig) {
      beamRig.rotation.set(0, config.beamAngleDeg * DEG, 0);
    }
    syncMaterialControls(1.0);
  };

  const loader = new GLTFLoader();
  loader.load(
    glbUrl,
    (gltf) => {
      if (disposed) return;
      const root = gltf.scene;
      scene.add(root);

      let meshes = 0;
      let triangles = 0;
      root.traverse((obj) => {
        if (obj instanceof THREE.Mesh) {
          meshes++;
          const index = obj.geometry.index;
          triangles += index ? index.count / 3 : obj.geometry.attributes.position.count / 3;

          if (obj.name === "BeamCone") {
            beamMesh = obj;
            beamMaterial = createAdditiveBeamMaterial(obj.geometry);
            obj.material = beamMaterial;
            obj.renderOrder = 2;
          } else if (obj.name === "LanternCore" && obj.material instanceof THREE.MeshStandardMaterial) {
            lanternMaterial = obj.material;
          } else if (obj.name === "DoorGlow" && obj.material instanceof THREE.MeshStandardMaterial) {
            doorMaterial = obj.material;
          }
        }
      });

      beamRig = root.getObjectByName("BeamRig") ?? null;
      if (beamRig) {
        spotLight = new THREE.SpotLight("#ffd262", 9.5, 4.5, 28 * DEG, 0.7, 1.4);
        spotLight.position.set(0, 0, 0.27);
        const spotTarget = new THREE.Object3D();
        spotTarget.position.set(0, -0.98, 0.68);
        beamRig.add(spotLight);
        beamRig.add(spotTarget);
        spotLight.target = spotTarget;
      }

      if (gltf.animations.length > 0) {
        mixer = new THREE.AnimationMixer(root);
        for (const clip of gltf.animations) {
          const action = mixer.clipAction(clip);
          action.setLoop(THREE.LoopRepeat, Infinity);
          action.play();
        }
      }

      syncConfig(config);
      onStats({
        meshes,
        triangles: Math.round(triangles),
        animations: gltf.animations.length,
        loaded: true,
        error: null,
      });
    },
    undefined,
    (err) => {
      if (disposed) return;
      onStats({
        meshes: 0,
        triangles: 0,
        animations: 0,
        loaded: false,
        error: err instanceof Error ? err.message : String(err),
      });
    }
  );

  const renderFrame = () => {
    if (config.bloomEnabled) {
      composer.render();
    } else {
      renderer.render(scene, camera);
    }
  };

  const handleResize = () => {
    const w = Math.max(1, container.clientWidth);
    const h = Math.max(1, container.clientHeight);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    renderer.setSize(w, h);
    composer.setSize(w, h);
  };
  const resizeObserver = new ResizeObserver(handleResize);
  resizeObserver.observe(container);

  const animate = (now: number) => {
    if (disposed) return;
    rafId = requestAnimationFrame(animate);
    const dt = Math.min(0.1, (now - lastTime) / 1000);
    lastTime = now;

    if (config.playing) {
      const scaledDt = dt * config.speed;
      elapsed += scaledDt;
      mixer?.update(scaledDt);
      const pulse = 1.0 + 0.14 * Math.sin(elapsed * Math.PI * 2 - Math.PI / 2);
      syncMaterialControls(pulse);
    } else if (beamRig) {
      beamRig.rotation.set(0, config.beamAngleDeg * DEG, 0);
      syncMaterialControls(1.0);
    }

    controls.update();
    renderFrame();
  };
  rafId = requestAnimationFrame(animate);

  const captureCanvas = (size: number, shape: "square" | "squircle"): HTMLCanvasElement => {
    const prevW = Math.max(1, container.clientWidth);
    const prevH = Math.max(1, container.clientHeight);
    const prevRatio = renderer.getPixelRatio();

    renderer.setPixelRatio(1);
    renderer.setSize(size, size, false);
    composer.setSize(size, size);
    camera.aspect = 1;
    camera.updateProjectionMatrix();
    controls.update();
    renderFrame();

    const outCanvas = document.createElement("canvas");
    outCanvas.width = size;
    outCanvas.height = size;
    const ctx = outCanvas.getContext("2d")!;

    if (shape === "squircle") {
      ctx.save();
      traceSquirclePath(ctx, size, 0);
      ctx.clip();
      ctx.drawImage(renderer.domElement, 0, 0, size, size);
      ctx.restore();

      ctx.save();
      traceSquirclePath(ctx, size, 1.5);
      ctx.strokeStyle = "rgba(255, 255, 255, 0.14)";
      ctx.lineWidth = 3;
      ctx.stroke();
      ctx.restore();
    } else {
      ctx.drawImage(renderer.domElement, 0, 0, size, size);
    }

    renderer.setPixelRatio(prevRatio);
    renderer.setSize(prevW, prevH, false);
    composer.setSize(prevW, prevH);
    camera.aspect = prevW / prevH;
    camera.updateProjectionMatrix();
    renderFrame();

    return outCanvas;
  };

  return {
    applyConfig: syncConfig,
    setCameraPreset: (preset: CameraPreset) => {
      const spec = CAMERA_PRESETS[preset];
      camera.position.set(...spec.pos);
      controls.target.set(...spec.target);
      controls.update();
    },
    exportIconPng: async (size: number, shape: "square" | "squircle") => {
      return captureCanvas(size, shape).toDataURL("image/png");
    },
    exportIconPackZip: async () => {
      const square1024 = captureCanvas(1024, "square");
      const squircle1024 = captureCanvas(1024, "squircle");

      const fav16 = resizeCanvasToPngBytes(squircle1024, 16);
      const fav32 = resizeCanvasToPngBytes(squircle1024, 32);
      const fav48 = resizeCanvasToPngBytes(squircle1024, 48);
      const faviconIco = buildIco([
        { size: 16, png: fav16 },
        { size: 32, png: fav32 },
        { size: 48, png: fav48 },
      ]);

      const encoder = new TextEncoder();
      const zipBytes = buildZip([
        { path: "ios/icon-1024.png", bytes: dataUrlToBytes(square1024.toDataURL("image/png")) },
        { path: "ios/preview-180.png", bytes: resizeCanvasToPngBytes(square1024, 180) },
        { path: "macos/icon-squircle-1024.png", bytes: dataUrlToBytes(squircle1024.toDataURL("image/png")) },
        { path: "web/favicon.ico", bytes: faviconIco },
        { path: "web/favicon-16.png", bytes: fav16 },
        { path: "web/favicon-32.png", bytes: fav32 },
        { path: "web/apple-touch-icon.png", bytes: resizeCanvasToPngBytes(square1024, 180) },
        { path: "web/icon-192.png", bytes: resizeCanvasToPngBytes(squircle1024, 192) },
        { path: "web/icon-512.png", bytes: resizeCanvasToPngBytes(squircle1024, 512) },
        { path: "preset.json", bytes: encoder.encode(JSON.stringify(config, null, 2) + "\n") },
      ]);

      return new Blob([zipBytes as BlobPart], { type: "application/zip" });
    },
    dispose: () => {
      disposed = true;
      cancelAnimationFrame(rafId);
      resizeObserver.disconnect();
      controls.dispose();
      composer.dispose();
      renderer.dispose();
      renderer.domElement.remove();
    },
  };
}
