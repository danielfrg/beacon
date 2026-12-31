/**
 * Blood + Beacon brand materials for Blender 5.3 / Baku & glTF 2.0 export.
 *
 * Brand token sources:
 * - Blood crimson (#DC1F3A) & obsidian carbon (#090909): https://blood-lang.org/
 * - Beacon gold (#EDB93E / #E5BB56), pine green (#2F5A33 / #2C9A35), slate panel (#141414),
 *   and dark ground (#080808): web/src/app.css & ios/Beacon/Theme.swift
 */

function srgbToLinear(c) {
  return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

/** Convert hex color string (#RRGGBB) into linear RGBA tuple for Blender shader sockets. */
export function hexToLinearRGBA(hex, alpha = 1.0) {
  const clean = hex.replace(/^#/, "");
  const r = parseInt(clean.slice(0, 2), 16) / 255;
  const g = parseInt(clean.slice(2, 4), 16) / 255;
  const b = parseInt(clean.slice(4, 6), 16) / 255;
  return [srgbToLinear(r), srgbToLinear(g), srgbToLinear(b), alpha];
}

export const PALETTE = {
  ground: "#080808",
  rock: "#1A1E24",
  moss: "#2F5A33",
  pineDark: "#213F26",
  pineLight: "#3B7541",
  iron: "#141820",
  crimson: "#DC1F3A",
  white: "#F4F5F7",
  gold: "#EDB93E",
  beam: "#E5BB56",
};

function makePrincipled(
  D,
  name,
  { color, roughness = 0.4, metallic = 0.0, coatWeight = 0.0, coatRoughness = 0.12, specular = 0.5, emission = null, emissionStrength = 0.0 }
) {
  const mat = D.materials.new({ name });
  mat.use_nodes = true;
  mat.use_backface_culling = true;
  const nt = mat.node_tree;
  const bsdf = nt.nodes.get("Principled BSDF");
  bsdf.inputs.get("Base Color").default_value = hexToLinearRGBA(color);
  bsdf.inputs.get("Roughness").default_value = roughness;
  bsdf.inputs.get("Metallic").default_value = metallic;
  bsdf.inputs.get("Specular IOR Level").default_value = specular;
  const coat = bsdf.inputs.get("Coat Weight");
  if (coat) coat.default_value = coatWeight;
  const coatRough = bsdf.inputs.get("Coat Roughness");
  if (coatRough) coatRough.default_value = coatRoughness;
  if (emission) {
    bsdf.inputs.get("Emission Color").default_value = hexToLinearRGBA(emission);
    bsdf.inputs.get("Emission Strength").default_value = emissionStrength;
  }
  return mat;
}

/**
 * Create the Blood + Beacon brand material set in Blender 5.3.
 * Note: `lantern` and `beam` read `C.scene['lantern_pulse']` via a VIEW_LAYER Attribute node
 * so EEVEE compiles shaders once across the entire animation range.
 */
export function createMaterials(D) {
  const rock = makePrincipled(D, "BeaconRock", {
    color: PALETTE.rock,
    roughness: 0.72,
    metallic: 0.06,
    specular: 0.45,
  });

  const moss = makePrincipled(D, "BeaconMoss", {
    color: PALETTE.moss,
    roughness: 0.82,
    metallic: 0.0,
    specular: 0.25,
  });

  const pineDark = makePrincipled(D, "BeaconPineDark", {
    color: PALETTE.pineDark,
    roughness: 0.78,
    metallic: 0.0,
    specular: 0.25,
  });

  const pineLight = makePrincipled(D, "BeaconPineLight", {
    color: PALETTE.pineLight,
    roughness: 0.74,
    metallic: 0.0,
    specular: 0.3,
  });

  const iron = makePrincipled(D, "BeaconIron", {
    color: PALETTE.iron,
    roughness: 0.34,
    metallic: 0.45,
    coatWeight: 0.2,
    coatRoughness: 0.18,
  });

  const crimson = makePrincipled(D, "BeaconCrimson", {
    color: PALETTE.crimson,
    roughness: 0.26,
    metallic: 0.04,
    coatWeight: 0.45,
    coatRoughness: 0.12,
  });

  const white = makePrincipled(D, "BeaconWhite", {
    color: PALETTE.white,
    roughness: 0.30,
    metallic: 0.0,
    coatWeight: 0.32,
    coatRoughness: 0.14,
  });

  // Warm Beacon-gold glow inside the lighthouse doorway seated flush on the iron plinth
  const doorGlow = makePrincipled(D, "BeaconDoorGlow", {
    color: PALETTE.gold,
    roughness: 0.2,
    metallic: 0.0,
    emission: PALETTE.gold,
    emissionStrength: 2.2,
  });

  // Glowing Beacon-gold lantern driven by keyed scene custom property `lantern_pulse`
  const lantern = makePrincipled(D, "BeaconLantern", {
    color: PALETTE.gold,
    roughness: 0.14,
    metallic: 0.0,
    coatWeight: 0.4,
    coatRoughness: 0.05,
    emission: PALETTE.gold,
    emissionStrength: 5.5,
  });
  {
    const nt = lantern.node_tree;
    const bsdf = nt.nodes.get("Principled BSDF");

    const attr = nt.nodes.new("ShaderNodeAttribute");
    attr.attribute_type = "VIEW_LAYER";
    attr.attribute_name = "lantern_pulse";

    const mul = nt.nodes.new("ShaderNodeMath");
    mul.operation = "MULTIPLY";
    mul.inputs[1].default_value = 6.8;

    nt.links.new(attr.outputs.get("Fac"), mul.inputs[0]);
    nt.links.new(mul.outputs.get("Value"), bsdf.inputs.get("Emission Strength"));
  }

  // Soft additive translucent light beam cone for EEVEE (zero dithering, fades smoothly at edges & far tip)
  const beam = D.materials.new({ name: "BeaconBeam" });
  beam.use_nodes = true;
  if ("surface_render_method" in beam) {
    beam.surface_render_method = "BLENDED";
  }
  {
    const nt = beam.node_tree;
    nt.nodes.clear();

    const out = nt.nodes.new("ShaderNodeOutputMaterial");
    const add = nt.nodes.new("ShaderNodeAddShader");
    const transp = nt.nodes.new("ShaderNodeBsdfTransparent");
    const emit = nt.nodes.new("ShaderNodeEmission");
    emit.inputs.get("Color").default_value = hexToLinearRGBA(PALETTE.beam);

    // 1. Radial edge softness: Layer Weight Facing = 0 at center, 1 at grazing edge
    const lw = nt.nodes.new("ShaderNodeLayerWeight");
    lw.inputs.get("Blend").default_value = 0.5;

    const inv = nt.nodes.new("ShaderNodeMath");
    inv.operation = "SUBTRACT";
    inv.use_clamp = true;
    inv.inputs[0].default_value = 1.0;

    const edgePow = nt.nodes.new("ShaderNodeMath");
    edgePow.operation = "POWER";
    edgePow.inputs[1].default_value = 2.0;

    // 2. Axial tip fade: Generated Z = 1 at narrow lantern end, 0 at wide far end
    const texCoord = nt.nodes.new("ShaderNodeTexCoord");
    const sepXYZ = nt.nodes.new("ShaderNodeSeparateXYZ");
    const tipPow = nt.nodes.new("ShaderNodeMath");
    tipPow.operation = "POWER";
    tipPow.use_clamp = true;
    tipPow.inputs[1].default_value = 1.8;

    const shapeMask = nt.nodes.new("ShaderNodeMath");
    shapeMask.operation = "MULTIPLY";
    shapeMask.use_clamp = true;

    // 3. Scale additive emission strength with keyed scene property `lantern_pulse`
    const attr = nt.nodes.new("ShaderNodeAttribute");
    attr.attribute_type = "VIEW_LAYER";
    attr.attribute_name = "lantern_pulse";

    const intensity = nt.nodes.new("ShaderNodeMath");
    intensity.operation = "MULTIPLY";
    intensity.inputs[1].default_value = 1.5;

    const strength = nt.nodes.new("ShaderNodeMath");
    strength.operation = "MULTIPLY";

    nt.links.new(lw.outputs.get("Facing"), inv.inputs[1]);
    nt.links.new(inv.outputs.get("Value"), edgePow.inputs[0]);

    nt.links.new(texCoord.outputs.get("Generated"), sepXYZ.inputs.get("Vector"));
    nt.links.new(sepXYZ.outputs.get("Z"), tipPow.inputs[0]);

    nt.links.new(edgePow.outputs.get("Value"), shapeMask.inputs[0]);
    nt.links.new(tipPow.outputs.get("Value"), shapeMask.inputs[1]);

    nt.links.new(attr.outputs.get("Fac"), intensity.inputs[0]);
    nt.links.new(shapeMask.outputs.get("Value"), strength.inputs[0]);
    nt.links.new(intensity.outputs.get("Value"), strength.inputs[1]);

    nt.links.new(strength.outputs.get("Value"), emit.inputs.get("Strength"));
    nt.links.new(transp.outputs.get("BSDF"), add.inputs[0]);
    nt.links.new(emit.outputs.get("Emission"), add.inputs[1]);
    nt.links.new(add.outputs.get("Shader"), out.inputs.get("Surface"));
  }

  return {
    rock,
    moss,
    pineDark,
    pineLight,
    iron,
    crimson,
    white,
    lantern,
    doorGlow,
    beam,
    // Backward-compatible aliases for squircle.js if still imported standalone
    tile: rock,
    navy: iron,
    red: crimson,
  };
}

/**
 * Convert Blender-specific EEVEE shader nodes (`ShaderNodeAttribute`, `AddShader`) on
 * `BeaconLantern` and `BeaconBeam` into clean glTF 2.0-compatible Principled BSDF materials
 * immediately before calling `bpy.ops.export_scene.gltf`.
 * Call this AFTER saving `.blend` and rendering EEVEE stills/video, or restore afterwards.
 */
export function prepareMaterialsForGltf(D) {
  // 1. Freeze BeaconLantern emission as literal warm Beacon gold (Attribute nodes don't export to glTF)
  const lantern = D.materials.get("BeaconLantern");
  if (lantern) {
    const nt = lantern.node_tree;
    const bsdf = nt.nodes.get("Principled BSDF");
    const emSock = bsdf.inputs.get("Emission Strength");
    for (const link of Array.from(nt.links)) {
      if (link.to_socket === emSock) nt.links.remove(link);
    }
    bsdf.inputs.get("Base Color").default_value = hexToLinearRGBA(PALETTE.gold);
    bsdf.inputs.get("Emission Color").default_value = hexToLinearRGBA(PALETTE.gold);
    emSock.default_value = 3.5;
    lantern.use_backface_culling = true;
  }

  // 2. Replace BeaconBeam AddShader with Principled BSDF alpha-blended emission so glTF doesn't emit opaque black
  const beam = D.materials.get("BeaconBeam");
  if (beam) {
    const nt = beam.node_tree;
    nt.nodes.clear();
    const out = nt.nodes.new("ShaderNodeOutputMaterial");
    const bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled");
    nt.links.new(bsdf.outputs.get("BSDF"), out.inputs.get("Surface"));
    bsdf.inputs.get("Base Color").default_value = hexToLinearRGBA(PALETTE.beam, 1.0);
    bsdf.inputs.get("Emission Color").default_value = hexToLinearRGBA(PALETTE.beam, 1.0);
    bsdf.inputs.get("Emission Strength").default_value = 2.0;
    bsdf.inputs.get("Alpha").default_value = 0.16;
    bsdf.inputs.get("Roughness").default_value = 1.0;
    bsdf.inputs.get("Metallic").default_value = 0.0;
    if ("surface_render_method" in beam) {
      beam.surface_render_method = "BLENDED";
    }
    beam.use_backface_culling = false;
  }
}
