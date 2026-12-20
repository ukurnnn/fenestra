#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 delta;
};
layout(binding = 1) uniform sampler2D src;
// One axis of a Gaussian. Pair adjacent texels using the bilinear filter.
vec4 pairOfTaps(float k) {
    return texture(src,qt_TexCoord0-delta*k) + texture(src,qt_TexCoord0+delta*k);
}
void main() {
    vec4 c = 0.13574908 * texture(src,qt_TexCoord0);
    c += 0.23604621 * pairOfTaps(1.45701530);
    c += 0.13507836 * pairOfTaps(3.40078790);
    c += 0.04943725 * pairOfTaps(5.34705666);
    c += 0.01156363 * pairOfTaps(7.29695896);
    fragColor = c * qt_Opacity;
}
