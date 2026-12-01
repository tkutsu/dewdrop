#version 440

// A slash drawn over a glyph (components/Glyph.qml), and a gap cut out of
// the glyph clear of the slash's upper side, as the font's *_off drawings
// have. The slash runs at 45° from `start`, down and to the right, `reach`
// along; both it and the gap grow with it, so the slash draws across.
// Compile: /usr/lib/qt6/bin/qsb --qt6 -o slash.frag.qsb slash.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 span;
    vec2 start;
    float reach;
    float stroke;
    float gap;
    vec4 ink;
};
layout(binding = 1) uniform sampler2D source;

// How much of a pixel `size` wide about x falls between lo and hi.
float cover(float x, float lo, float hi, float size) {
    return clamp(min(x + size / 2.0, hi) - max(x - size / 2.0, lo), 0.0, size) / size;
}

void main() {
    vec2 p = qt_TexCoord0 * span;
    vec2 d = p - start;
    float along = (d.x + d.y) * 0.70710678;
    // Positive above the slash, toward its upper right.
    float across = (d.x - d.y) * 0.70710678;
    vec2 w = fwidth(p);
    float size = max(0.5 * (w.x + w.y), 1e-4);

    float drawn = cover(along, 0.0, reach, size);
    float slash = drawn * cover(across, -stroke / 2.0, stroke / 2.0, size);
    float cut = drawn * cover(across, stroke / 2.0, stroke / 2.0 + gap, size);

    vec4 face = texture(source, qt_TexCoord0) * (1.0 - cut);
    fragColor = mix(face, ink, slash) * qt_Opacity;
}
