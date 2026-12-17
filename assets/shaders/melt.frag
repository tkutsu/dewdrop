#version 440

// One icon melting into another (components/GlyphMelt.qml) as one solid
// shape, as a badge's dot does into its count (badge.frag). Both faces are
// soft fields, added together and cut where the sum passes a half; the
// softness comes and goes, so each end is the face as drawn. The same
// either way round, so turning back half way carries on from where it is.
// Compile: /usr/lib/qt6/bin/qsb --qt6 -o melt.frag.qsb melt.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float melt;     // 0 the old face, 1 the new one
    float soft;     // the most blur, in pixels
    vec2 span;      // this item's size
    vec4 ink;
};
layout(binding = 1) uniform sampler2D from;
layout(binding = 2) uniform sampler2D to;

// The two faces blurred by `radius`.
vec2 faces(float radius) {
    vec2 sum = vec2(0.0);
    float weight = 0.0;
    for (int i = -3; i <= 3; i++)
        for (int j = -3; j <= 3; j++) {
            float w = exp(-float(i * i + j * j) / 4.5);
            vec2 at = qt_TexCoord0 + vec2(i, j) / 3.0 * radius / span;
            sum += w * vec2(texture(from, at).a, texture(to, at).a);
            weight += w;
        }
    return sum / weight;
}

void main() {
    vec2 face = faces(soft * 4.0 * melt * (1.0 - melt));
    float field = min(1.0, face.x * (1.0 - smoothstep(0.3, 1.0, melt)) + face.y * smoothstep(0.0, 0.7, melt));
    float settled = smoothstep(0.25, 0.5, abs(melt - 0.5));
    float edge = mix(clamp(fwidth(field), 0.12, 1.0), 1.0, settled);
    fragColor = ink * clamp((field - 0.5) / edge + 0.5, 0.0, 1.0) * qt_Opacity;
}
