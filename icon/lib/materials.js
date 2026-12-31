/**
 * Beacon dark-theme PBR & emission materials for Blender 5.3 / Baku.
 * Colors match `ios/Beacon/Assets.xcassets/AppIcon.appiconset/icon-dark.png`.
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
  tile: "#1F283D",
  navy: "#1B2742",
  red: "#EB5243",
  white: "#F4F5F7",
  lantern: "#FFB81C",
  beam: "#FFD36B",
};

function makePrincipled(D, name, { color, roughness = 0.35, metallic = 0.0, coatWeight = 0.0, coatRoughness = 0.1, specular = 0.5 }) {
  const mat = D.materials.new({ name });
  mat.use_nodes = true;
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
  return mat;
}

/**
 * Create the complete set of Beacon materials in Blender 5.3.
 * Note: `lantern` reads `C.scene['lantern_pulse']` via a VIEW_LAYER Attribute node so EEVEE
 * compiles the shader once across the entire animation range.
 */
export function createMaterials(D) {
  const tile = makePrincipled(D, "BeaconTile", {
    color: PALETTE.tile,
    roughness: 0.24,
    metallic: 0.08,
    coatWeight: 0.65,
    coatRoughness: 0.08,
    specular: 0.55,
  });

  const navy = makePrincipled(D, "BeaconNavy", {
    color: PALETTE.navy,
    roughness: 0.32,
    metallic: 0.12,
    coatWeight: 0.3,
    coatRoughness: 0.15,
  });

  const red = makePrincipled(D, "BeaconRed", {
    color: PALETTE.red,
    roughness: 0.28,
    metallic: 0.02,
    coatWeight: 0.45,
    coatRoughness: 0.12,
  });

  const white = makePrincipled(D, "BeaconWhite", {
    color: PALETTE.white,
    roughness: 0.30,
    metallic: 0.0,
    coatWeight: 0.35,
    coatRoughness: 0.14,
  });

  // Glowing amber lantern driven by keyed scene custom property `lantern_pulse`
  const lantern = makePrincipled(D, "BeaconLantern", {
    color: PALETTE.lantern,
    roughness: 0.15,
    metallic: 0.0,
    coatWeight: 0.4,
    coatRoughness: 0.05,
  });
  {
    const nt = lantern.node_tree;
    const bsdf = nt.nodes.get("Principled BSDF");
    bsdf.inputs.get("Emission Color").default_value = hexToLinearRGBA(PALETTE.lantern);

    const attr = nt.nodes.new("ShaderNodeAttribute");
    attr.attribute_type = "VIEW_LAYER";
    attr.attribute_name = "lantern_pulse";

    const mul = nt.nodes.new("ShaderNodeMath");
    mul.operation = "MULTIPLY";
    mul.inputs[1].default_value = 6.5;

    nt.links.new(attr.outputs.get("Fac"), mul.inputs[0]);
    nt.links.new(mul.outputs.get("Value"), bsdf.inputs.get("Emission Strength"));
  }

  // Soft translucent light beam cone (alpha-blended, zero stippling, fades smoothly at edges & far tip)
  const beam = D.materials.new({ name: "BeaconBeam" });
  beam.use_nodes = true;
  if ("surface_render_method" in beam) {
    beam.surface_render_method = "BLENDED";
  }
  {
    const nt = beam.node_tree;
    nt.nodes.clear();

    const out = nt.nodes.new("ShaderNodeOutputMaterial");
    const mix = nt.nodes.new("ShaderNodeMixShader");
    const transp = nt.nodes.new("ShaderNodeBsdfTransparent");
    const emit = nt.nodes.new("ShaderNodeEmission");
    emit.inputs.get("Color").default_value = hexToLinearRGBA(PALETTE.beam);
    emit.inputs.get("Strength").default_value = 3.2;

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

    // 3. Scale opacity with keyed scene property `lantern_pulse`
    const attr = nt.nodes.new("ShaderNodeAttribute");
    attr.attribute_type = "VIEW_LAYER";
    attr.attribute_name = "lantern_pulse";

    const opacity = nt.nodes.new("ShaderNodeMath");
    opacity.operation = "MULTIPLY";
    opacity.inputs[1].default_value = 0.34;

    const fac = nt.nodes.new("ShaderNodeMath");
    fac.operation = "MULTIPLY";
    fac.use_clamp = true;

    nt.links.new(lw.outputs.get("Facing"), inv.inputs[1]);
    nt.links.new(inv.outputs.get("Value"), edgePow.inputs[0]);

    nt.links.new(texCoord.outputs.get("Generated"), sepXYZ.inputs.get("Vector"));
    nt.links.new(sepXYZ.outputs.get("Z"), tipPow.inputs[0]);

    nt.links.new(edgePow.outputs.get("Value"), shapeMask.inputs[0]);
    nt.links.new(tipPow.outputs.get("Value"), shapeMask.inputs[1]);

    nt.links.new(attr.outputs.get("Fac"), opacity.inputs[0]);
    nt.links.new(shapeMask.outputs.get("Value"), fac.inputs[0]);
    nt.links.new(opacity.outputs.get("Value"), fac.inputs[1]);

    nt.links.new(fac.outputs.get("Value"), mix.inputs.get("Fac"));
    nt.links.new(transp.outputs.get("BSDF"), mix.inputs[1]);
    nt.links.new(emit.outputs.get("Emission"), mix.inputs[2]);
    nt.links.new(mix.outputs.get("Shader"), out.inputs.get("Surface"));
  }

  return { tile, navy, red, white, lantern, beam };
}
