#version 440

// A badge's dot turning into its count (components/Badge.qml) as one solid
// shape. The dot and the figures are each a soft field, added together and
// cut where the sum passes a half: the dot swells, pinches in between the
// strokes, and thins down to the figures, with nothing see-through on the
// way. Softness goes as it settles, so the last frame is the figures as drawn.
// Compile: /usr/lib/qt6/bin/qsb --qt6 -o badge.frag.qsb badge.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float morph;    // 0 the dot, 1 the count
    float zoom;     // the figures' size now, against their own
    vec2 span;      // this item's size
    vec2 disc;      // the dot's size now
    vec4 ink;
};
layout(binding = 1) uniform sampler2D source;

// How soft the fields are, in pixels.
const float soft = 1.8;

// The figures blurred by `radius`, grown from the middle of the disc.
float figures(vec2 p, float radius) {
    float sum = 0.0, weight = 0.0;
    for (int i = -3; i <= 3; i++)
        for (int j = -3; j <= 3; j++) {
            float w = exp(-float(i * i + j * j) / 4.5);
            vec2 at = (p + vec2(i, j) / 3.0 * radius) / zoom / span + 0.5;
            sum += w * texture(source, at).a;
            weight += w;
        }
    return sum / weight;
}

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * span;
    vec2 w = fwidth(p);
    float size = max(0.5 * (w.x + w.y), 1e-4);

    float radius = disc.y / 2.0;
    float outside = length(vec2(max(abs(p.x) - (disc.x / 2.0 - radius), 0.0), p.y)) - radius;
    float ramp = size + 8.0 * soft * morph * (1.0 - morph);
    float dot = clamp(0.5 - outside / ramp, 0.0, 1.0) * (1.0 - morph) * mix(1.0, 0.85, morph);
    float count = figures(p, soft * (1.0 - morph)) * smoothstep(0.0, 0.4, morph);

    float field = min(1.0, dot + count);
    float edge = mix(clamp(fwidth(field), 0.12, 1.0), 1.0, smoothstep(0.75, 1.0, morph));
    fragColor = ink * clamp((field - 0.5) / edge + 0.5, 0.0, 1.0) * qt_Opacity;
}
