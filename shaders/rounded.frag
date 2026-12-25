#version 440
// A picture that fills its item (cropped, not stretched) with rounded corners, in one pass.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    vec2 size; // of the item, in the same units as the radius
    vec2 crop; // the part of the picture shown, 1 = all of it
};
layout(binding = 1) uniform sampler2D source;

void main()
{
    vec2 fromCorner = abs(qt_TexCoord0 - 0.5) * size - (size * 0.5 - radius);
    float outside = length(max(fromCorner, 0.0)) + min(max(fromCorner.x, fromCorner.y), 0.0) - radius;
    // One screen pixel of soft edge, at any scale.
    float cover = clamp(0.5 - outside / fwidth(outside), 0.0, 1.0);
    fragColor = texture(source, 0.5 + (qt_TexCoord0 - 0.5) * crop) * (cover * qt_Opacity);
}
