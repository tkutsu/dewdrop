#version 440

// The clock's world map: a dot for each land cell of `mask`, lit where the sun
// is up and dimmed where it is down, over a faint glow that carries the day
// across the sea, both easing through civil twilight (the sun 6° under).
// Compiled with: /usr/lib/qt6/bin/qsb --qt6 -o worldmap.frag.qsb worldmap.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 grid;
    // The latitudes of the top and bottom edges, in degrees.
    float north;
    float south;
    // Where the sun is overhead: latitude and longitude, in radians.
    vec2 sun;
    float dotRadius;
    vec4 dayInk;
    vec4 nightInk;
    vec4 shadeInk;
    // The corners' radius, the same as a row's fill and the city field's.
    float radius;
};
layout(binding = 1) uniform sampler2D mask;

const float degree = 0.017453293;

// How lit a place is, 0 at night to 1 by day.
float light(vec2 at) {
    float lon = (at.x / size.x * 360.0 - 180.0) * degree;
    float lat = (north - at.y / size.y * (north - south)) * degree;
    float height = sin(lat) * sin(sun.x) + cos(lat) * cos(sun.x) * cos(lon - sun.y);
    return smoothstep(-0.1045, 0.0145, height);
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 pitch = size / grid;
    vec2 cell = floor(p / pitch);
    vec2 centre = (cell + 0.5) * pitch;
    // Read at the texel's middle, so the filtering never blends two cells.
    float land = texture(mask, (cell + 0.5) / grid).r;
    float cover = clamp(dotRadius + 0.5 - length(p - centre), 0.0, 1.0) * step(0.5, land);

    // Qt hands colours over premultiplied, so they stack with `over` as is.
    vec4 ink = mix(nightInk, dayInk, light(centre)) * cover;
    vec4 glow = shadeInk * light(p);
    // Rounded at the corners, antialiased over a pixel.
    vec2 q = abs(p - size * 0.5) - (size * 0.5 - radius);
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float inside = clamp(0.5 - edge, 0.0, 1.0);
    fragColor = (ink + glow * (1.0 - ink.a)) * inside * qt_Opacity;
}
