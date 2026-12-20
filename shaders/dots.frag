#version 440
// Dot screen: a grid of round dots whose size and colour follow a slow, swaying field of horizontal bands. Every dot reads
// the field once at its centre, so the whole picture costs one pass.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;
    float size;
    float mode; // 0 ripple stripes, 1 quiet mono
    vec2 res;
    vec4 c0;
    vec4 c1;
    vec4 c2;
    vec4 c3;
};

vec3 pal(float x)
{
    x = clamp(x, 0.0, 1.0) * 3.0;
    if (x < 1.0)
        return mix(c0.rgb, c1.rgb, x);
    if (x < 2.0)
        return mix(c1.rgb, c2.rgb, x - 1.0);
    return mix(c2.rgb, c3.rgb, x - 2.0);
}

float field(vec2 p)
{
    vec2 q = p / res.y;
    if (mode > 0.5) {
        float b = sin(q.x * 3.1 + t * 0.50) + sin(q.y * 4.3 - t * 0.40) + sin((q.x + q.y) * 3.7 + t * 0.30)
            + sin(length(q - vec2(0.9, 0.5)) * 5.5 - t * 0.6);
        return 0.58 + 0.2 * b;   // wider than the ripple field, so the highlights get bright
    }
    float w = sin(q.x * 2.2 + t * 0.7) * 0.35 + sin(q.x * 5.0 - t * 0.5) * 0.12;
    float v = sin((q.y + w) * 9.0 + t * 0.6) * 0.5 + sin((q.y - w) * 17.0 - t * 0.4) * 0.25;
    return 0.5 + 0.5 * v;
}

void main()
{
    vec2 p = vec2(qt_TexCoord0.x, 1.0 - qt_TexCoord0.y) * res;
    vec2 ctr = (floor(p / size) + 0.5) * size;
    vec3 col = pal(field(ctr));
    float lum = dot(col, vec3(0.3, 0.59, 0.11));
    float r = size * 0.5 * mix(mode > 0.5 ? 0.12 : 0.15, mode > 0.5 ? 0.8 : 0.95, clamp(lum * 1.15 + 0.05, 0.0, 1.0));
    float a = 1.0 - smoothstep(r - 0.7, r + 0.7, length(p - ctr));
    // The quiet style fades toward the edges.
    vec2 e = p / res - 0.5;
    float v = 1.0 - (mode > 0.5 ? 0.5 * pow(length(e) * 1.25, 2.4) : 0.0);
    fragColor = vec4(mix(vec3(mode > 0.5 ? 0.04 : 0.03), col, a) * v, 1.0) * qt_Opacity;
}
