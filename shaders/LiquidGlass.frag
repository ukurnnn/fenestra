#version 440
layout(location = 0) in vec2 vPanelPx;
layout(location = 1) in vec2 vScreenPx;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 uGeom;   // xy = panel size (px), z = shadow margin (px), w = debug mode (0..3)
    vec4 uWall;   // xy = wallpaper (screen) size (px), z = edge band width (px), w = max refraction offset (px)
    vec4 uLook;   // x = corner radius (px), y = blur radius (px), z = specular 0..1.2, w = aberration 0..1.5
    vec4 uLight;  // x = glass strength 0..1, y = shadow strength 0..1, zw = unused
    vec4 uGrade;  // x = brightness add, y = saturation 0..2, z = neutral fill 0..0.2, w = 1 in the shadow-only pass
    vec4 uWin;    // xy = window (render target) size (px), zw = window origin on the monitor (px)
} ubuf;
layout(binding = 1) uniform sampler2D uWallpaper;

vec3 sampleWall(vec2 uv) {
    // Clamp-to-edge: no black/transparent strips at screen borders.
    return texture(uWallpaper, clamp(uv, vec2(0.002), vec2(0.998))).rgb;
}

// Rounded-rect signed distance, negative inside.
float sdfRR(vec2 p, vec2 hsize, float r) {
    vec2 q = abs(p) - (hsize - vec2(r));
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// Normalized SDF gradient: the true surface normal. Smooth through rounded
// corners and pill shapes (r = h/2) - no creases, unlike "direction to center".
vec2 sdfNormal(vec2 p, vec2 hsize, float r) {
    float e = 1.5;
    vec2 g = vec2(
        sdfRR(p + vec2(e, 0.0), hsize, r) - sdfRR(p - vec2(e, 0.0), hsize, r),
        sdfRR(p + vec2(0.0, e), hsize, r) - sdfRR(p - vec2(0.0, e), hsize, r)) / (2.0 * e);
    float gl = length(g);
    return gl > 0.0001 ? g / gl : vec2(0.0);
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
    vec2 size = ubuf.uGeom.xy;
    vec2 px = vPanelPx;
    vec2 hsize = 0.5 * size;
    float r = min(ubuf.uLook.x, min(size.x, size.y) * 0.5);

    float sdf = sdfRR(px, hsize, r);
    float fill = 1.0 - smoothstep(-1.0, 1.0, sdf); // AA over ~1 px

    // Soft outer shadow, offset slightly down. In the separated shadow pass
    // (uGrade.w = 1) this is the ONLY output: no wallpaper sampling there.
    float sdfs = sdfRR(px - vec2(0.0, 3.0), hsize, r);
    float shadow = ubuf.uLight.y * exp(-max(sdfs, 0.0) / max(ubuf.uGeom.z * 0.45, 1.0));

    if (ubuf.uGrade.w > 0.5) {
        fragColor = vec4(vec3(0.0), shadow) * ubuf.qt_Opacity;
        return;
    }

    // Debug 2: SDF normals as color (r/g = x/y of the normal).
    if (ubuf.uGeom.w > 1.5 && ubuf.uGeom.w < 2.5) {
        vec2 n = sdfNormal(px, hsize, r);
        fragColor = vec4(n * 0.5 + 0.5, 0.0, fill) * ubuf.qt_Opacity;
        return;
    }

    // Debug 1: edge band as color (center = dark blue, edge = yellow).
    if (ubuf.uGeom.w > 0.5 && ubuf.uGeom.w < 1.5) {
        float t = clamp(1.0 + sdf / max(ubuf.uWall.z, 1.0), 0.0, 1.0);
        vec3 band = mix(vec3(0.05, 0.10, 0.35), vec3(1.0, 0.85, 0.15), t);
        fragColor = vec4(band * fill, fill) * ubuf.qt_Opacity;
        return;
    }

    if (fill <= 0.0005) {
        // Strictly zero outside the panel shape: the refraction layer never
        // bleeds past the rounded rect (the shadow is a separate pass).
        fragColor = vec4(0.0, 0.0, 0.0, 0.0);
        return;
    }

    // Wallpaper sample aligned to the screen: the fragment's monitor
    // position is the wallpaper position. With zero refraction and blur
    // this is pixel-identical to the desktop around the panel.
    vec2 wuv = vScreenPx / ubuf.uWall.xy;

    // Debug 3: raw wallpaper without offset/blur/grade (alignment and
    // y-flip check; also verifies zero seams around the panel).
    if (ubuf.uGeom.w > 2.5) {
        fragColor = vec4(sampleWall(wuv), fill) * ubuf.qt_Opacity;
        return;
    }

    // Edge refraction. t: 0 in the middle, 1 at the very edge.
    float t = clamp(1.0 + sdf / max(ubuf.uWall.z, 1.0), 0.0, 1.0);
    vec2 n = sdfNormal(px, hsize, r);

    // Convex-lens profile: displacement grows slowly, then sharply at the
    // rim (derivative of sqrt(1-t^2) is 0 at t=0) - the hallmark of a
    // thick glass edge, unlike a linear or plain pow() ramp.
    float disp = ubuf.uWall.w * (1.0 - sqrt(1.0 - t * t)) * ubuf.uLight.x;

    // Sample INWARD along the normal: content wraps and compresses toward
    // the edge, as seen through a convex slab.
    vec2 roff = -n * disp;

    float blurPx = ubuf.uLook.y * (0.55 + 0.75 * t); // stronger blur through the thick edge
    vec3 col = blurWall(wuv + roff / ubuf.uWall.xy, blurPx);

    // Chromatic aberration: R/B multipliers 0.96/1.04 around the green
    // sample, only inside the edge band, at most ~1 px apart.
    float ca = ubuf.uLook.w * t;
    if (ca > 0.003) {
        float k = 0.02 * ca;
        col = vec3(
            sampleWall(wuv + roff * (1.0 - k) / ubuf.uWall.xy).r,
            col.g,
            sampleWall(wuv + roff * (1.0 + k) / ubuf.uWall.xy).b);
    }

    // Neutral grade only: saturation and brightness, no tint.
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = mix(vec3(luma), col, ubuf.uGrade.y);
    col = col * (1.0 + ubuf.uGrade.x) + 0.012;

    // Neutral readability fill under content (uniform, colorless).
    col = mix(col, vec3(max(luma, 0.5)), ubuf.uGrade.z);

    // Inner glow hugging the edge.
    col += vec3(exp(-max(-sdf, 0.0) / (0.12 * min(size.x, size.y))) * 0.03);

    // Rim specular from the SAME normal: light from the top-left,
    // dark counter-rim bottom-right.
    float ndl = dot(n, normalize(vec2(-0.55, -0.83)));
    float rim = smoothstep(0.55, 1.0, t);
    float spec = ubuf.uLook.z * ubuf.uLight.x;
    col += vec3(rim * spec * (0.45 + 0.55 * max(ndl, 0.0)) * 0.85);
    col -= vec3(rim * spec * 0.22 * max(-ndl, 0.0));

    // Short bright arc along the top edge: only faces whose normal points up.
    float topFace = clamp(-n.y, 0.0, 1.0);
    float arcFade = 1.0 - smoothstep(0.45, 0.85, abs(px.x) / max(hsize.x, 1.0));
    col += vec3(exp(-max(-sdf, 0.0) / 6.0) * pow(topFace, 1.5) * arcFade * 0.12 * ubuf.uLook.z);

    fragColor = vec4(col * fill, fill) * ubuf.qt_Opacity;
}
