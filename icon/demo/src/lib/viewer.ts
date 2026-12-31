import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { EffectComposer } from "three/addons/postprocessing/EffectComposer.js";
import { RenderPass } from "three/addons/postprocessing/RenderPass.js";
import { UnrealBloomPass } from "three/addons/postprocessing/UnrealBloomPass.js";
import { OutputPass } from "three/addons/postprocessing/OutputPass.js";

export interface ViewerStats {
  meshes: number;
  triangles: number;
  animations: number;
  loaded: boolean;
  error: string | null;
}

export interface ViewerHandle {
  setPlaying: (playing: boolean) => void;
  setSpeed: (speed: number) => void;
  setAutoOrbit: (enabled: boolean) => void;
  setBloom: (enabled: boolean) => void;
  setBeamVisible: (visible: boolean) => void;
  resetCamera: () => void;
  dispose: () => void;
}

// Blender HERO_CAM [0, -5.1, 1.55] -> glTF Y-up [0, 1.55, 5.1]
const DEFAULT_CAM_POS = new THREE.Vector3(0, 1.55, 5.1);
const DEFAULT_CAM_TARGET = new THREE.Vector3(0, 0.24, 0);

/**
 * Create a smooth additive volumetric-style shader for BeamCone matching Blender EEVEE's
 * radial Fresnel falloff and axial tip fade (fades to 0 at the wide open end).
 */
function createAdditiveBeamMaterial(geometry: THREE.BufferGeometry): THREE.ShaderMaterial {
  geometry.computeBoundingBox();
  const box = geometry.boundingBox!;
  const size = new THREE.Vector3();
  box.getSize(size);

  // Detect the cone's long axis automatically (length ~ 1.25 m)
  let axis = 1; // Y
  if (size.x >= size.y && size.x >= size.z) axis = 0;
  else if (size.z >= size.x && size.z >= size.y) axis = 2;

  const axisMin = axis === 0 ? box.min.x : axis === 1 ? box.min.y : box.min.z;
  const axisMax = axis === 0 ? box.max.x : axis === 1 ? box.max.y : box.max.z;

  // Determine which end is the narrow lantern end by comparing average radial distance at both ends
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
    const r =
      axis === 0 ? Math.hypot(y, z) : axis === 1 ? Math.hypot(x, z) : Math.hypot(x, y);
    if (a - axisMin < span * 0.15) {
      rNearMin += r;
      cMin++;
    } else if (axisMax - a < span * 0.15) {
      rNearMax += r;
      cMax++;
    }
  }
  const narrowIsMax = (rNearMax / Math.max(1, cMax)) < (rNearMin / Math.max(1, cMin));

  return new THREE.ShaderMaterial({
    transparent: true,
    depthWrite: false,
    side: THREE.DoubleSide,
    blending: THREE.AdditiveBlending,
    uniforms: {
      uColor: { value: new THREE.Color("#e5bb56") },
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
        // axial = 1 near lantern, 0 at wide far tip
        float axial = mix(1.0 - t, t, uNarrowIsMax);
        float tipFade = pow(axial, 1.75);

        // radial edge softness using view-space normal dot product
        float facing = abs(dot(normalize(vNormalView), normalize(vViewDir)));
        float edgeFade = pow(facing, 1.65);

        float alpha = tipFade * edgeFade * 0.42 * uPulse;
        gl_FragColor = vec4(uColor * (1.35 * uPulse), alpha);
      }
    `,
  });
}

export function mountLighthouseViewer(
  container: HTMLElement,
  glbUrl: string,
  onStats: (stats: ViewerStats) => void
): ViewerHandle {
  const scene = new THREE.Scene();
  scene.background = new THREE.Color("#080808");

  const width = container.clientWidth || window.innerWidth;
  const height = container.clientHeight || window.innerHeight;

  const camera = new THREE.PerspectiveCamera(32, width / height, 0.1, 100);
  camera.position.copy(DEFAULT_CAM_POS);

  const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: "high-performance" });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  renderer.setSize(width, height);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.08;
  container.appendChild(renderer.domElement);

  const composer = new EffectComposer(renderer);
  const renderPass = new RenderPass(scene, camera);
  const bloomPass = new UnrealBloomPass(new THREE.Vector2(width, height), 0.55, 0.45, 0.88);
  const outputPass = new OutputPass();
  composer.addPass(renderPass);
  composer.addPass(bloomPass);
  composer.addPass(outputPass);

  const controls = new OrbitControls(camera, renderer.domElement);
  controls.target.copy(DEFAULT_CAM_TARGET);
  controls.enableDamping = true;
  controls.dampingFactor = 0.06;
  controls.minDistance = 2.4;
  controls.maxDistance = 10.5;
  controls.autoRotate = false;
  controls.autoRotateSpeed = 1.1;
  controls.update();

  // Studio 3-point lighting matching stage.js (converted to glTF Y-up)
  const ambient = new THREE.AmbientLight("#8aa0c4", 0.35);
  scene.add(ambient);

  const keyLight = new THREE.DirectionalLight("#fff5eb", 2.1);
  keyLight.position.set(2.8, 3.2, 3.2);
  scene.add(keyLight);

  const rimLight = new THREE.DirectionalLight("#aed2ff", 1.8);
  rimLight.position.set(-2.8, 2.2, -2.5);
  scene.add(rimLight);

  const underFill = new THREE.DirectionalLight("#9ebdf2", 0.75);
  underFill.position.set(-2.4, -1.2, 2.6);
  scene.add(underFill);

  // State controlled from Svelte UI
  let playing = true;
  let speed = 1.0;
  let bloomEnabled = true;
  let mixer: THREE.AnimationMixer | null = null;
  let beamMesh: THREE.Mesh | null = null;
  let beamMaterial: THREE.ShaderMaterial | null = null;
  let lanternMaterial: THREE.MeshStandardMaterial | null = null;
  let spotLight: THREE.SpotLight | null = null;
  let elapsed = 0;
  let lastTime = performance.now();
  let rafId = 0;
  let disposed = false;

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
            lanternMaterial.emissiveIntensity = 3.2;
          }
        }
      });

      // Attach a live sweeping golden SpotLight to BeamRig so WebGL gets the sweeping crown pool too
      const beamRig = root.getObjectByName("BeamRig");
      if (beamRig) {
        spotLight = new THREE.SpotLight("#ffd262", 9.5, 4.5, (28 * Math.PI) / 180, 0.7, 1.4);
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

  const handleResize = () => {
    const w = container.clientWidth || window.innerWidth;
    const h = container.clientHeight || window.innerHeight;
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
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

    if (playing) {
      const scaledDt = dt * speed;
      elapsed += scaledDt;
      mixer?.update(scaledDt);

      // Gentle 2-cycle pulse per 2.0s revolution matching curves.js loopPulse
      const pulse = 1.0 + 0.14 * Math.sin(elapsed * Math.PI * 2 - Math.PI / 2);
      if (lanternMaterial) lanternMaterial.emissiveIntensity = 3.0 * pulse;
      if (beamMaterial) beamMaterial.uniforms.uPulse.value = pulse;
      if (spotLight) spotLight.intensity = 9.5 * pulse;
    }

    controls.update();
    if (bloomEnabled) {
      composer.render();
    } else {
      renderer.render(scene, camera);
    }
  };
  rafId = requestAnimationFrame(animate);

  return {
    setPlaying: (v) => {
      playing = v;
    },
    setSpeed: (v) => {
      speed = v;
    },
    setAutoOrbit: (v) => {
      controls.autoRotate = v;
    },
    setBloom: (v) => {
      bloomEnabled = v;
    },
    setBeamVisible: (v) => {
      if (beamMesh) beamMesh.visible = v;
      if (spotLight) spotLight.visible = v;
    },
    resetCamera: () => {
      camera.position.copy(DEFAULT_CAM_POS);
      controls.target.copy(DEFAULT_CAM_TARGET);
      controls.update();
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
