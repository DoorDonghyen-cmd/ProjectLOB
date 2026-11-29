shader_type canvas_item;
// Tint the same sampled metal pixel once, keeping heat independent of silhouette coverage.
uniform vec4 heat_region = vec4(0.0);
uniform float heat_strength : hint_range(0.0, 1.0) = 0.0;
uniform float shadow_lift : hint_range(0.0, 1.0) = 0.65;
varying vec4 actor_tint;
void vertex() { actor_tint = COLOR; }
void fragment() {
    vec4 sprite = texture(TEXTURE, UV);
    if (sprite.a < 0.5) { discard; }
    float dark = 1.0 - smoothstep(0.06, 0.24, max(max(sprite.r, sprite.g), sprite.b));
    sprite.rgb = mix(sprite.rgb, max(sprite.rgb, vec3(0.105, 0.135, 0.14)), dark * shadow_lift);
    bool heated = all(greaterThanEqual(UV, heat_region.xy)) && all(lessThan(UV, heat_region.xy + heat_region.zw));
    if (heated) { sprite.rgb *= mix(vec3(1.0), vec3(1.8, 0.8, 0.5), heat_strength * 0.65); }
    COLOR = vec4(sprite.rgb, 1.0) * actor_tint;
}
