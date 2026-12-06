#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_Multiplier0;
layout(location = 0) out vec2 vUv;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 uGeom;   // xy = panel size (px), zw = panel origin on screen (px)
    vec4 uWall;   // xy = wallpaper (screen) size (px), z = shadow margin (px), w = unused
    vec4 uLook;   // x = radius (px), y = edge band width (px), z = max refraction (px), w = blur radius (px)
    vec4 uLight;  // x = specular 0..1, y = strength 0..1, z = chromatic aberration (px), w = shadow strength 0..1
    vec4 uGrade;  // x = brightness add, y = saturation 0..2, z = neutral fill 0..0.2, w = unused
} ubuf;

void main() {
    vUv = qt_Multiplier0;
    gl_Position = ubuf.qt_Matrix * qt_Vertex;
}
