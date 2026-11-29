shader_type canvas_item;
// Local indoor light: preserve source sampling, pose and the original alpha edge.
uniform vec2 source_origin = vec2(0.0);
uniform vec2 source_extent = vec2(1.0);
uniform float shadow_lift : hint_range(0.0, 1.0) = 0.0;
uniform float lamp_strength : hint_range(0.0, 0.2) = 0.06;
uniform bool alpha_cutout = false;
varying vec4 actor_tint;

void vertex() { actor_tint = COLOR; }

void fragment() {
    vec4 original = texture(TEXTURE, UV);
    if (alpha_cutout && original.a < 0.5) { discard; }
    vec2 local = UV / TEXTURE_PIXEL_SIZE - source_origin;
    vec3 pigment = original.rgb;
    float dark = 1.0 - smoothstep(0.06, 0.24, max(max(pigment.r, pigment.g), pigment.b));
    pigment = mix(pigment, max(pigment, vec3(0.14, 0.13, 0.11)), dark * shadow_lift);
    vec2 person = clamp(local / max(source_extent, vec2(1.0)), vec2(0.0), vec2(1.0));
    float light = floor(clamp(1.2 - person.y - person.x * 0.25, 0.0, 1.0) * 4.0) / 4.0;
    // Existing cloth colours remain distinct; small stepped light from above.
    vec3 lit = pigment * (vec3(1.0) + lamp_strength * light * vec3(0.50, 0.18, -0.25));
    COLOR = vec4(lit, 1.0) * actor_tint;
    if (!alpha_cutout) { COLOR.a *= original.a; }
}
