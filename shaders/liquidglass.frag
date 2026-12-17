#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;           // размер поверхности, px
    vec2 mousePos;           // курсор в локальных координатах, px
    float cornerRadius;      // радиус скругления, px
    float edgeThickness;     // ширина фаски у кромки, px
    float specularStrength;  // яркость бликов 0..1
    float mouseStrength;     // сила блика за курсором 0..1
    float notchMode;         // 1 — капля/чёлка, притопленная к верхней кромке
    float notchFlare;        // радиус вогнутых скруглений у верхней кромки, px
    vec4 baseColor;          // заливка капли / тонировка линзы
    float fillMode;          // 1 — шейдер сам заливает форму (капля)
    float refractionStrength;// макс. смещение у кромки, px
    float chromaticAberration;
    float blurRadius;        // размытие копии обоев за стеклом, px
    float hasSource;         // 1 — есть текстура фона, 0 — оверлей над blur niri
};

layout(binding = 1) uniform sampler2D wallpaper;

// SDF скруглённого прямоугольника (отрицателен внутри).
float sdRoundedBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// Внешняя нормаль к границе скруглённого прямоугольника.
vec2 sdRoundedBoxNormal(vec2 p, vec2 b, float r) {
    vec2 d = abs(p) - b + vec2(r);
    vec2 s = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
    if (d.x > 0.0 && d.y > 0.0)
        return s * (d / max(length(d), 1e-4));
    return (d.x > d.y) ? vec2(s.x, 0.0) : vec2(0.0, s.y);
}

// Правая граница капли-чёлки в точке y (координаты от центра, y вниз).
float notchRight(float y, vec2 halfSize, float flare, float r) {
    float top = -halfSize.y;
    float bot = halfSize.y;
    float bodyHalf = halfSize.x - flare;
    if (y < top + flare) {
        float dy = y - (top + flare);
        return halfSize.x - sqrt(max(0.0, flare * flare - dy * dy));
    }
    if (y > bot - r) {
        float dy = y - (bot - r);
        return max(0.0, bodyHalf - r) + sqrt(max(0.0, r * r - dy * dy));
    }
    return bodyHalf;
}

float notchField(vec2 p, vec2 halfSize, float flare, float r) {
    float xr = notchRight(p.y, halfSize, flare, r);
    return max(abs(p.x) - xr, p.y - halfSize.y);
}

// Матовое размытие по спирали Фогеля (12 сэмплов).
vec4 sampleBlurred(vec2 uv, vec2 texel, float radius) {
    if (radius <= 0.1)
        return texture(wallpaper, clamp(uv, vec2(0.001), vec2(0.999)));
    vec4 acc = vec4(0.0);
    const int SAMPLES = 12;
    const float GOLDEN_ANGLE = 2.39996323;
    for (int i = 0; i < SAMPLES; i++) {
        float fi = float(i);
        float r = sqrt((fi + 0.5) / float(SAMPLES)) * radius;
        float a = fi * GOLDEN_ANGLE;
        acc += texture(wallpaper, clamp(uv + vec2(cos(a), sin(a)) * r * texel,
                                        vec2(0.001), vec2(0.999)));
    }
    return acc / float(SAMPLES);
}

void main() {
    vec2 safeSize = max(itemSize, vec2(2.0));
    vec2 halfSize = safeSize * 0.5;
    vec2 p = (qt_TexCoord0 - vec2(0.5)) * safeSize;

    float r = clamp(cornerRadius, 0.0, min(halfSize.x, halfSize.y) - 0.5);
    bool isNotch = notchMode > 0.5;
    float flare = isNotch ? clamp(notchFlare, 0.0, min(halfSize.x * 0.45, halfSize.y * 0.45)) : 0.0;
    if (isNotch)
        r = clamp(cornerRadius, 0.0, min(max(0.0, halfSize.x - flare),
                                         max(0.0, halfSize.y)));

    float dist = isNotch ? notchField(p, halfSize, flare, r)
                         : sdRoundedBox(p, halfSize, r);

    float shapeMask = 1.0 - smoothstep(-0.8, 0.8, dist);
    if (shapeMask <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    vec2 n2;
    if (isNotch) {
        vec2 e = vec2(0.75);
        float gx = notchField(p + vec2(e.x, 0.0), halfSize, flare, r)
                 - notchField(p - vec2(e.x, 0.0), halfSize, flare, r);
        float gy = notchField(p + vec2(0.0, e.y), halfSize, flare, r)
                 - notchField(p - vec2(0.0, e.y), halfSize, flare, r);
        n2 = normalize(vec2(gx, gy) + vec2(1e-5));
    } else {
        n2 = sdRoundedBoxNormal(p, halfSize, r);
    }
    float depth = max(0.0, -dist);
    float bezel = max(2.0, edgeThickness);
    float t = clamp(depth / bezel, 0.0, 1.0);
    float edgeCurve = pow(max(1e-5, 1.0 - t), 2.2);
    vec2 normPos = p / max(halfSize, vec2(1.0));

    // Студийный верхне-левый свет + контр-отражение снизу-справа.
    vec2 lightDir = normalize(vec2(-0.62, -0.78));
    float dirRim = pow(max(1e-5, dot(n2, lightDir)), 2.2);
    float backRim = pow(max(1e-5, dot(n2, -lightDir)), 3.2) * 0.45;
    float hairline = exp(-depth * 0.65);
    float bevelSheen = exp(-depth * 0.16) * (0.28 + 0.72 * (dirRim + backRim));

    // Живой блик, следующий за курсором по краю стекла.
    float pointerDist = length(p - (mousePos - halfSize));
    float pointerFalloff = exp(-pointerDist / max(36.0, min(safeSize.x, safeSize.y) * 0.45));
    float pointerRim = pointerFalloff * (hairline * 0.9 + edgeCurve * 0.45) * mouseStrength;

    float totalSpec = (hairline * (0.35 + 0.85 * dirRim + backRim) + bevelSheen * 0.38)
                    * specularStrength + pointerRim;
    float diagGloss = smoothstep(-0.65, 0.65, -dot(normPos, vec2(0.55, 0.83)))
                    * 0.055 * specularStrength;
    float rawRim = clamp(totalSpec * 0.65 + diagGloss * 0.9, 0.0, 0.85);

    if (hasSource > 0.5) {
        // Линза бара: выпуклое преломление копии обоев у кромки,
        // хроматическая аберрация, размытие и лёгкая сочность цветов.
        vec2 texel = 1.0 / safeSize;
        vec2 disp = -n2 * (edgeCurve * refractionStrength * texel)
                  - normPos * (refractionStrength * 0.00048);
        float refrNorm = clamp(refractionStrength / 20.0, 0.0, 1.0);
        float ca = clamp(chromaticAberration, 0.0, 1.0) * edgeCurve * refrNorm;
        float localBlur = blurRadius * mix(0.45, 1.0, t);

        vec2 uvG = qt_TexCoord0 + disp;
        vec3 glassBg;
        if (ca > 0.005) {
            vec2 uvR = qt_TexCoord0 + disp * (1.0 - ca);
            vec2 uvB = qt_TexCoord0 + disp * (1.0 + ca);
            glassBg = vec3(sampleBlurred(uvR, texel, localBlur).r,
                           sampleBlurred(uvG, texel, localBlur).g,
                           sampleBlurred(uvB, texel, localBlur).b);
        } else {
            glassBg = sampleBlurred(uvG, texel, localBlur).rgb;
        }

        float lum = dot(glassBg, vec3(0.299, 0.587, 0.114));
        glassBg = mix(vec3(lum), glassBg, 1.18);

        vec3 col = mix(glassBg, baseColor.rgb, clamp(baseColor.a, 0.0, 1.0));
        col *= (1.0 - hairline * 0.08);
        col += vec3(1.0) * (totalSpec * 0.55 + diagGloss);

        fragColor = vec4(col, 1.0) * shapeMask * qt_Opacity;
    } else if (fillMode > 0.5) {
        float ba = baseColor.a * shapeMask;
        float ra = rawRim * shapeMask;
        vec3 rgb = baseColor.rgb * ba * (1.0 - ra) + vec3(1.0) * ra;
        float alpha = ba * (1.0 - ra) + ra;
        fragColor = vec4(rgb, alpha) * qt_Opacity;
    } else {
        // Оверлей поверх системного blur niri: только блики и свет курсора,
        // реальный фон под стеклом размывает композитор.
        float rimA = rawRim * shapeMask;
        fragColor = vec4(vec3(1.0) * rimA, rimA) * qt_Opacity;
    }
}
