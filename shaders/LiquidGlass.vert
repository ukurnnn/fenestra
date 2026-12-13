#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_Multiplier0;
layout(location = 0) out vec2 vPanelPx;   // panel-local px (0..size inside, negative in the shadow margin)
layout(location = 1) out vec2 vScreenPx;  // position of this fragment on the monitor (px)
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 uGeom;   // xy = panel size (px), z = shadow margin (px), w = unused
    vec4 uWall;   // xy = wallpaper (screen) size (px), z = edge band width (px), w = max refraction offset (px)
    vec4 uLook;   // x = corner radius (px), y = blur radius (px), z = specular 0..1.2, w = aberration 0..1.5
    vec4 uLight;  // x = glass strength 0..1, y = shadow strength 0..1, zw = unused
    vec4 uGrade;  // x = brightness add, y = saturation 0..2, z = neutral fill 0..0.2, w = 1 in the shadow-only pass
    vec4 uWin;    // xy = window (render target) size (px), zw = window origin on the monitor (px)
} ubuf;

// clip space -> monitor px. The render target is the WINDOW, not the whole
// monitor: the bar is a 1920x52 strip at (0,0), the control center is
// 1920x1032 at (0,48) (the bar's exclusive zone), popups are small windows.
// GL convention: NDC y is up, screen y is down.
vec2 clipToMonitorPx(vec4 clip) {
    vec2 ndc = clip.xy / clip.w;
    return ubuf.uWin.zw + vec2((ndc.x + 1.0) * 0.5 * ubuf.uWin.x,
                               (1.0 - ndc.y) * 0.5 * ubuf.uWin.y);
}

void main() {
    vec2 margin = vec2(ubuf.uGeom.z);
    vec2 lp = qt_Vertex.xy - margin; // panel-local px at this vertex

    // The item -> monitor map is affine. Extract its linear part right here,
    // per draw call: any scale/Translate animation is accounted for in the
    // very same frame, with no mapToItem polling and no one-frame lag.
    vec2 s0 = clipToMonitorPx(ubuf.qt_Matrix * vec4(qt_Vertex.xy, 0.0, 1.0));
    vec2 sx = clipToMonitorPx(ubuf.qt_Matrix * vec4(qt_Vertex.xy + vec2(1.0, 0.0), 0.0, 1.0)) - s0;
    vec2 sy = clipToMonitorPx(ubuf.qt_Matrix * vec4(qt_Vertex.xy + vec2(0.0, 1.0), 0.0, 1.0)) - s0;
    mat2 A = mat2(sx, sy);

    vec2 origin = s0 - A * qt_Vertex.xy; // monitor px of the panel top-left
    // SDF expects CENTERED coords (sdfRR treats p=0 as the panel center).
    // Wallpaper sampling keeps the uncentered position: lp=0 is the panel's
    // top-left corner on the monitor.
    vPanelPx = A * (lp - 0.5 * ubuf.uGeom.xy);
    vScreenPx = origin + A * lp;

    gl_Position = ubuf.qt_Matrix * qt_Vertex;
}
