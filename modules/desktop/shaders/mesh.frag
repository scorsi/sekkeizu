// Slow mesh gradient: large colour fields drifting over the base, with silky detail inside them
// (domain-warped noise: thin streaks and soft sheens), plus a faint static grain.
// Shadertoy-style entry point, run by shaderbg. The palette (base00 … base0F, vec3 in 0..1) is
// injected above by modules/desktop/live-wallpaper.nix (Stylix).

const float STRENGTH = 0.38;  // how far the colour pulls away from base00
const float SIZE     = 4.2;   // larger = tighter fields, more base showing
const float DETAIL   = 0.70;  // 0 = smooth fields only, 1 = strongly streaked
const float SHEEN    = 0.06;  // brightness of the silky highlights
const float GRAIN    = 0.018;

// Static hash: grain that does not flicker from frame to frame.
float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// Gradient noise with a quintic fade, in 0..1. Value noise with a cubic fade leaves straight creases
// along its grid, which the contrast and sheen below turn into visible lines.
float gnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a0 = 6.2831853 * hash12(i);
    float a1 = 6.2831853 * hash12(i + vec2(1.0, 0.0));
    float a2 = 6.2831853 * hash12(i + vec2(0.0, 1.0));
    float a3 = 6.2831853 * hash12(i + vec2(1.0, 1.0));
    float n = mix(mix(dot(vec2(cos(a0), sin(a0)), f),
                      dot(vec2(cos(a1), sin(a1)), f - vec2(1.0, 0.0)), u.x),
                  mix(dot(vec2(cos(a2), sin(a2)), f - vec2(0.0, 1.0)),
                      dot(vec2(cos(a3), sin(a3)), f - vec2(1.0, 1.0)), u.x), u.y);
    return 0.5 + n; // n stays within ±0.71, spread like the value noise it replaces
}

// 4 octaves, every one rotated (the first too), so no grid direction survives.
float fbm(vec2 p) {
    const mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
    float v = 0.0;
    float a = 0.5;
    for (int k = 0; k < 4; k++) {
        p = rot * p;
        v += a * gnoise(p);
        p *= 2.03;
        a *= 0.5;
    }
    return v;
}

// Centre of field i: a slow Lissajous path, each with its own pace and phase.
vec2 centre(float i, float t, float aspect) {
    return vec2(
        (0.5 + 0.45 * sin(t * (0.11 + 0.03 * i) + i * 2.1)) * aspect,
        0.5 + 0.42 * cos(t * (0.09 + 0.025 * i) + i * 1.3)
    );
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    float aspect = iResolution.x / iResolution.y;
    vec2  p = fragCoord / iResolution.y;
    float t = iTime;

    // Domain warp: the noise bends itself, which draws the flowing streaks.
    vec2 q = vec2(fbm(p * 1.6 + vec2(0.0, t * 0.03)),
                  fbm(p * 1.6 + vec2(5.2, 1.3) - t * 0.025));
    float r = fbm(p * 2.2 + 2.8 * q + vec2(1.7, 9.2) + t * 0.02);

    // The colour fields follow the warped space, so their edges carry the streaks too.
    vec2 wp = p + DETAIL * 0.35 * (q - 0.5);
    vec3 accents[5] = vec3[5](base0D, base0E, base0C, base09, base0F);
    vec3  sum = vec3(0.0);
    float wsum = 0.0;
    for (int k = 0; k < 5; k++) {
        float i = float(k);
        vec2  d = wp - centre(i, t, aspect);
        float w = exp(-dot(d, d) * SIZE);
        sum  += accents[k] * w;
        wsum += w;
    }
    vec3 field = sum / max(wsum, 1e-4);

    float cover = smoothstep(0.08, 1.0, wsum);
    // The noise modulates the colour's density inside each field.
    float density = mix(1.0, 1.5 * smoothstep(0.32, 0.72, r), DETAIL);
    vec3 col = mix(base00, field, clamp(STRENGTH * cover * density, 0.0, 1.0));

    // Soft sheen on the noise ridges, tinted by the field underneath.
    float ridge = smoothstep(0.64, 0.73, r) * (1.0 - smoothstep(0.73, 0.82, r));
    col += mix(base05, field, 0.6) * ridge * SHEEN * cover;

    // Darker towards the corners, keeps windows and the bar readable.
    vec2 uv = fragCoord / iResolution.xy;
    col *= mix(1.0, 0.75, smoothstep(0.35, 0.95, length(uv - 0.5)));

    col += (hash12(fragCoord) - 0.5) * GRAIN;
    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
