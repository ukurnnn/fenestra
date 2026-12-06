#version 440
layout(location = 0) in vec2 vUv;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 uGeom;   // xy = panel size (px), zw = panel origin on screen (px)
    vec4 uWall;   // xy = wallpaper (screen) size (px), z = shadow margin (px), w = unused
    vec4 uLook;   // x = radius (px), y = edge band width (px), z = max refraction (px), w = blur radius (px)
    vec4 uLight;  // x = specular 0..1, y = strength 0..1, z = chromatic aberration (px), w = shadow strength 0..1
    vec4 uGrade;  // x = brightness add, y = saturation 0..2, z = neutral fill 0..0.2, w = unused
} ubuf;
layout(binding = 1) uniform sampler2D uWallpaper;

vec3 sampleWall(vec2 uv) {
    return texture(uWallpaper, clamp(uv, vec2(0.002), vec2(0.998))).rgb;
}

// Cheap 13-tap gaussian approximation (center + 3 rings), radius in px.
vec3 blurWall(vec2 uv, float radiusPx) {
    vec2 t = radiusPx / ubuf.uWall.xy;
    vec3 sum = sampleWall(uv) * 0.20;
    vec2 a = t * 0.62;
    vec2 b = t * 1.25;
    sum += (sampleWall(uv + vec2( a.x,  a.y))
          + sampleWall(uv + vec2(-a.x,  a.y))
          + sampleWall(uv + vec2( a.x, -a.y))
          + sampleWall(uv + vec2(-a.x, -a.y))) * 0.075;
    sum += (sampleWall(uv + vec2( a.x, 0.0))
          + sampleWall(uv + vec2(-a.x, 0.0))
          + sampleWall(uv + vec2(0.0,  a.y))
          + sampleWall(uv + vec2(0.0, -a.y))) * 0.075;
    sum += (sampleWall(uv + vec2( b.x,  b.y))
          + sampleWall(uv + vec2(-b.x,  b.y))
          + sampleWall(uv + vec2( b.x, -b.y))
          + sampleWall(uv + vec2(-b.x, -b.y))) * 0.05;
    return sum;
}

void main() {
    float margin = ubuf.uWall.z;
    vec2 size = ubuf.uGeom.xy;
    vec2 px = vUv * (size + 2.0 * vec2(margin)) - vec2(margin); // panel coords, may be < 0 in the shadow margin
    vec2 hsize = 0.5 * size;
    vec2 p = px - hsize;

    float r = min(ubuf.uLook.x, min(size.x, size.y) * 0.5);
    // Rounded-rect SDF (negative inside).
    vec2 q = abs(p) - (hsize - vec2(r));
    float sdf = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;

    // Soft outer shadow, offset slightly down.
    vec2 ps = p - vec2(0.0, 3.0);
    vec2 qs = abs(ps) - (hsize - vec2(r));
    float sdfs = length(max(qs, vec2(0.0))) + min(max(qs.x, qs.y), 0.0) - r;
    float shadow = ubuf.uLight.w * exp(-max(sdfs, 0.0) / max(margin * 0.45, 1.0));

    float fill = 1.0 - smoothstep(-1.0, 1.0, sdf); // AA over ~1 px
    vec3 outRGB = vec3(0.0);
    float outA = 0.0;

    if (fill > 0.0005) {
        vec2 wuv = (ubuf.uGeom.zw + px) / ubuf.uWall.xy; // wallpaper uv aligned to the screen

        // Lens refraction: offset grows non-linearly toward the edge.
        float edgeT = 1.0 - clamp(-sdf / max(ubuf.uLook.y, 1.0), 0.0, 1.0);
        float bend = pow(edgeT, 2.6);
        vec2 dir = length(p) > 0.5 ? normalize(p) : vec2(0.0);
        vec2 roff = dir * bend * ubuf.uLook.z * ubuf.uLight.y;

        float blurPx = ubuf.uLook.w * (0.55 + 0.75 * bend); // slightly stronger blur through the thick edge
        vec3 col = blurWall(wuv + roff / ubuf.uWall.xy, blurPx);

        // Delicate chromatic aberration on the very edge.
        float ca = ubuf.uLight.z * bend;
        if (ca > 0.02) {
            vec3 cr = sampleWall(wuv + (roff + dir * ca) / ubuf.uWall.xy);
            vec3 cb = sampleWall(wuv + (roff - dir * ca) / ubuf.uWall.xy);
            col = mix(col, vec3(cr.r, col.g, cb.b), min(bend * 1.4, 1.0));
        }

        // Neutral grade only: saturation and brightness, no tint.
        float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
        col = mix(vec3(luma), col, ubuf.uGrade.y);
        col = col * (1.0 + ubuf.uGrade.x) + 0.012;

        // Neutral readability fill under content (uniform, colorless).
        col = mix(col, vec3(max(luma, 0.5)), ubuf.uGrade.z);

        // Inner glow hugging the edge.
        col += vec3(exp(-max(-sdf, 0.0) / (0.12 * min(size.x, size.y))) * 0.03);

        // Directional rim specular: light from the top-left, dark counter-rim bottom-right.
        float light = dot(dir, normalize(vec2(-0.55, -0.83)));
        float rimBand = 1.0 - smoothstep(0.0, 1.4, abs(sdf + 0.7));
        col += vec3(rimBand * ubuf.uLight.x * ubuf.uLight.y * (0.45 + 0.55 * max(light, 0.0)) * 0.85);
        col -= vec3(rimBand * ubuf.uLight.x * ubuf.uLight.y * 0.22 * max(-light, 0.0));

        // Short bright arc along the top edge.
        float topness = clamp(-p.y / max(hsize.y, 1.0), 0.0, 1.0);
        float arcFade = 1.0 - smoothstep(0.45, 0.85, abs(p.x) / max(hsize.x, 1.0));
        col += vec3(exp(-max(-sdf, 0.0) / 6.0) * pow(topness, 1.5) * arcFade * 0.12 * ubuf.uLight.x);

        outRGB = col * fill;
        outA = fill;
    }

    outA = clamp(outA + shadow * (1.0 - fill), 0.0, 1.0);
    fragColor = vec4(outRGB, outA) * ubuf.qt_Opacity;
}
