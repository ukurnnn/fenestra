#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 tintColor;
    vec2 itemSize;
    vec2 mousePos;
    float cornerRadius;
    float edgeThickness;
    float refractionStrength;
    float chromaticAberration;
    float blurRadius;
    float specularStrength;
    float mouseStrength;
    float hasSource;
};

layout(binding = 1) uniform sampler2D source;

// SDF скруглённого прямоугольника
float sdRoundedBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// Внешняя нормаль к границе скруглённого прямоугольника
vec2 sdRoundedBoxNormal(vec2 p, vec2 b, float r) {
    vec2 d = abs(p) - b + vec2(r);
    vec2 s = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
    if (d.x > 0.0 && d.y > 0.0) {
        return s * (d / max(length(d), 1e-4));
    }
    return (d.x > d.y) ? vec2(s.x, 0.0) : vec2(0.0, s.y);
}

// Мягкое матовое размытие по спирали Фогеля (12 сэмплов)
vec4 sampleBlurred(vec2 uv, vec2 texelScale, float radius) {
    if (radius <= 0.1) {
        return texture(source, clamp(uv, vec2(0.001), vec2(0.999)));
    }
    vec4 acc = vec4(0.0);
    const int SAMPLES = 12;
    const float GOLDEN_ANGLE = 2.39996323;
    for (int i = 0; i < SAMPLES; i++) {
        float fi = float(i);
        float r = sqrt((fi + 0.5) / float(SAMPLES)) * radius;
        float a = fi * GOLDEN_ANGLE;
        vec2 offset = vec2(cos(a), sin(a)) * r * texelScale;
        acc += texture(source, clamp(uv + offset, vec2(0.001), vec2(0.999)));
    }
    return acc / float(SAMPLES);
}

void main() {
    vec2 safeSize = max(itemSize, vec2(2.0));
    vec2 halfSize = safeSize * 0.5;
    vec2 p = (qt_TexCoord0 - vec2(0.5)) * safeSize;

    float r = clamp(cornerRadius, 0.0, min(halfSize.x, halfSize.y) - 0.5);
    float dist = sdRoundedBox(p, halfSize, r);

    // Сглаженная альфа-маска контура
    float shapeMask = 1.0 - smoothstep(-0.8, 0.8, dist);
    if (shapeMask <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    vec2 n2 = sdRoundedBoxNormal(p, halfSize, r);
    float depth = max(0.0, -dist);
    float bezel = max(2.0, edgeThickness);
    float t = clamp(depth / bezel, 0.0, 1.0);

    // Выпуклый профиль линзы (максимальный изгиб у самой кромки)
    float edgeCurve = pow(max(1e-5, 1.0 - t), 2.2);
    vec2 normPos = p / max(halfSize, vec2(1.0));
    vec2 lensOffset = -normPos * 0.012;

    // Световой расчёт: студийный верхне-левый свет + контр-отражение
    vec2 lightDir = normalize(vec2(-0.62, -0.78));
    float dirRim = pow(max(1e-5, dot(n2, lightDir)), 2.2);
    float backRim = pow(max(1e-5, dot(n2, -lightDir)), 3.2) * 0.45;

    float hairline = exp(-depth * 0.65);
    float bevelSheen = exp(-depth * 0.16) * (0.28 + 0.72 * (dirRim + backRim));

    // Живой блик, следующий за курсором по краю стекла
    float pointerDist = length(p - (mousePos - halfSize));
    float pointerFalloff = exp(-pointerDist / max(36.0, min(safeSize.x, safeSize.y) * 0.45));
    float pointerRim = pointerFalloff * (hairline * 0.9 + edgeCurve * 0.45) * mouseStrength;

    float totalSpec = (hairline * (0.35 + 0.85 * dirRim + backRim) + bevelSheen * 0.38) * specularStrength + pointerRim;
    float diagGloss = smoothstep(-0.65, 0.65, -dot(normPos, vec2(0.55, 0.83))) * 0.055 * specularStrength;

    if (hasSource > 0.5) {
        vec2 texel = 1.0 / safeSize;
        vec2 disp = -n2 * (edgeCurve * refractionStrength * texel) + lensOffset * (refractionStrength * 0.04);

        // Дисперсия (разделение R, G, B по краю линзы)
        float ca = chromaticAberration * edgeCurve;
        vec2 uvR = qt_TexCoord0 + disp * (1.0 - ca);
        vec2 uvG = qt_TexCoord0 + disp;
        vec2 uvB = qt_TexCoord0 + disp * (1.0 + ca);

        float localBlur = blurRadius * mix(0.45, 1.0, t);

        vec3 glassBg;
        if (ca > 0.005) {
            float cr = sampleBlurred(uvR, texel, localBlur).r;
            vec4 cg = sampleBlurred(uvG, texel, localBlur);
            float cb = sampleBlurred(uvB, texel, localBlur).b;
            glassBg = vec3(cr, cg.g, cb);
        } else {
            glassBg = sampleBlurred(uvG, texel, localBlur).rgb;
        }

        // Лёгкий буст сочности цветов за стеклом (vibrancy)
        float lum = dot(glassBg, vec3(0.299, 0.587, 0.114));
        glassBg = mix(vec3(lum), glassBg, 1.18);

        vec3 col = mix(glassBg, tintColor.rgb, tintColor.a);
        col *= (1.0 - hairline * 0.08);
        col += vec3(1.0) * (totalSpec * 0.55 + diagGloss);

        fragColor = vec4(col * shapeMask, shapeMask) * qt_Opacity;
    } else {
        // Режим оверлея поверх системного блюра композитора
        float tintA = tintColor.a;
        float rimA = clamp(totalSpec * 0.65 + diagGloss * 0.9, 0.0, 0.85);
        float outA = clamp(tintA + rimA * (1.0 - tintA * 0.5), 0.0, 1.0) * shapeMask;

        // В Qt 6 требуется premultiplied alpha
        vec3 premulRgb = tintColor.rgb * tintA + vec3(1.0) * rimA;
        fragColor = vec4(premulRgb * shapeMask, outA) * qt_Opacity;
    }
}
