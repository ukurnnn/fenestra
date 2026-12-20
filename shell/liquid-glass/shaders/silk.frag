#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float aspect;
    float phase;
    float paletteShift;
};

// Parametric ridges. Distances are relative to the shorter side of the window.
float glow(float d, float falloff) {
    return exp2(-abs(d) * falloff);
}
float line(float d, float rate) {
    float wave = rate * d;
    float aa = 1.0 - smoothstep(0.6, 3.0, fwidth(wave));
    return aa * (0.50 + 0.50 * cos(wave));
}
float grain(vec2 p) {
    vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
    a += dot(a, a.yzx + 33.33);
    return fract((a.x + a.y) * a.z) - 0.5;
}
void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * vec2(aspect,1.0) / min(aspect,1.0);
    float t = phase * 6.2831853;
    float x = p.x + 0.135*sin(t) + 0.052*sin(2.0*t+3.0*p.y);
    float y = p.y + 0.060*sin(t+2.5*p.x);
    float u = x + 0.78*y;
    float v = y - 0.43*x;
    // Backlit sky and a deep blue fold.
    vec3 ice = vec3(0.64,0.93,1.00);
    vec3 sky = vec3(0.12,0.67,1.00);
    vec3 deep = vec3(0.019,0.075,0.39);
    vec3 c = mix(vec3(0.14,0.26,0.87), vec3(0.50,0.78,1.0),
                smoothstep(-1.25,-0.45,u-0.31*v));
    float a = u + 0.54 - 0.34*sin(3.2*v - 0.35 + 0.32*cos(t));
    c = mix(c,ice,0.85*glow(a,5.0));
    vec3 band = mix(vec3(0.02,0.36,0.98),deep,smoothstep(0.0,0.34,a));
    band += vec3(0.12,0.64,0.79)*glow(a,14.0);
    band += vec3(0.16,0.33,0.62)*glow(a-0.028,90.0);
    c = mix(c,band,smoothstep(-0.002,0.002,a));
    c += 0.048*glow(a,8.0)*line(a,900.0);

    // Silken blue layers catch light on opposite sides of the curl.
    float b = u + 0.24 - 0.245*sin(3.9*v + 0.45*sin(t));
    c = mix(c,vec3(0.025,0.17,0.88),0.66*glow(b+0.07,8.0));
    c += vec3(0.11,0.32,0.45) * glow(b,22.0);
    vec3 cyan = mix(vec3(0.21,0.78,1.0),vec3(0.095,0.45,0.97),smoothstep(0.0,0.13,b));
    cyan = mix(cyan,vec3(0.25,0.10,0.69),smoothstep(0.08,0.32,b));
    cyan += vec3(0.51,0.21,0.08)*glow(b,45.0);
    c = mix(c,cyan,smoothstep(-0.0015,0.0015,b));
    c += 0.043*glow(b,10.0)*line(b,1280.0);
    c += vec3(0.38,0.14,0.04)*glow(b+0.023,115.0);
    float r = u + 0.058 + 0.14*sin(3.3*v + 0.3*cos(t)) - 0.17*v*v;
    c = mix(c,vec3(0.86,0.52,0.88),glow(r+0.038,10.0));
    c += vec3(0.33,0.36,0.35)*glow(r,38.0);

    // A ribbon in transmitted light, from coral red to apricot.
    vec3 warm = mix(vec3(0.94,0.045,0.205),vec3(1.0,0.365,0.19),smoothstep(0.0,0.205,r));
    warm += vec3(0.15,0.13,0.30)*glow(r,28.0);
    warm += vec3(0.06,0.29,0.22)*glow(r-0.23,9.0);
    warm += vec3(0.0,0.09,0.07)*sin(3.0*v + 1.0);
    warm += 0.035*line(r,820.0)*glow(r,10.0);
    c = mix(c, warm, smoothstep(-0.002,0.002,r));
    float d = x + 0.66*y + 0.40*y*y - 0.30 + 0.08*cos(4.0*v+t);
    c = mix(c,vec3(1.0,0.87,0.68),glow(d,12.0));
    c += vec3(0.0,0.085,0.16)*glow(d+0.008,100.0);
    vec3 front = mix(vec3(0.54,0.85,1.0),vec3(0.067,0.37,0.96),smoothstep(-0.04,0.16,d));
    front = mix(front,vec3(0.021,0.037,0.32),smoothstep(0.14,0.48,d+0.24*y));
    front += vec3(0.33,0.14,0.04)*glow(d,45.0);
    c = mix(c,front,smoothstep(-0.003,0.003,d));
    c += vec3(0.02,0.024,0.04)*line(d,740.0)*glow(d,7.0);
    float e = y - 0.115 + 0.67*x - 0.21*sin(3.6*x + 0.55*sin(t)) + 0.15*x*x;
    vec3 surf = mix(vec3(0.12,0.83,0.98),vec3(0.01,0.32,0.87),smoothstep(0.0,0.14,e));
    surf = mix(surf,vec3(0.013,0.045,0.34),smoothstep(0.07,0.42,e));
    surf += vec3(0.34,0.41,0.45)*glow(e,42.0);
    surf += vec3(0.035,0.08,0.16)*glow(e-0.042,72.0);
    surf += vec3(0.06,0.18,0.30)*glow(e-0.20,7.0);
    c = mix(c,surf,smoothstep(-0.002,0.002,e));
    c += 0.033*glow(e,9.0)*line(e,1110.0);
    c += vec3(0.20,0.13,0.14)*glow(e+0.016,110.0);

    float m = paletteShift * 2.0943951;
    vec3 weights = (1.0 + 2.0*cos(m - vec3(0.,2.0943951,4.1887902)))/3.0;
    c = weights.x*c + weights.y*c.brg + weights.z*c.gbr;
    c += 0.020 * grain(gl_FragCoord.xy);
    fragColor = vec4(clamp(c,0.,1.),1.0)*qt_Opacity;
}
