/// Metal source, compiled at launch. It is the same text as in `aurora.blood` and `kit/shaders.blood`.
enum Shaders {
    static let shared = #"""
#include <metal_stdlib>
using namespace metal;

// Lengths are in points with the origin at the top left, as they are in Blood.
struct Frame { float2 size; float2 cursor; float time; float pull; float scale; float pad; };

float hash(float2 p) {
    float3 q = fract(float3(p.xyx) * .1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
struct Full { float4 at [[position]]; float2 uv; };
vertex Full full_vertex(uint i [[vertex_id]]) {
    float2 p = float2((i << 1) & 2, i & 2);
    return { float4(p * float2(2, -2) + float2(-1, 1), 0, 1), p };
}

"""#

    static let aurora = #"""
float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x),
               mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
}
float fbm(float2 p) {
    float sum = 0, gain = .5;
    for (int i = 0; i < 5; ++i) {
        sum += gain * noise(p);
        p = float2x2(1.6, 1.2, -1.2, 1.6) * p + 7.7;
        gain *= .5;
    }
    return sum;
}

// ---- The sky: three aurora curtains over faint stars, bent by the cursor like light near a mass.
float3 stars(float2 p, float time) {
    float2 cell = floor(p / 26);
    float chance = hash(cell);
    float2 spot = (cell + .2 + .6 * float2(hash(cell + 3.1), hash(cell + 8.7))) * 26;
    float glow = exp(-dot(p - spot, p - spot) * 2.2) * step(.55, chance);
    return mix(float3(.7, .8, 1), float3(1, .8, .7), hash(cell + 1.7)) * glow * (.35 + .25 * sin(time * 1.5 + chance * 90));
}
fragment float4 scene_fragment(Full in [[stage_in]], constant Frame &f [[buffer(0)]]) {
    float2 p = in.uv * f.size, d = p - f.cursor;
    p -= d * f.pull * 2600 / (dot(d, d) + 5200);
    float2 q = p / f.size.y;
    float3 color = mix(float3(.004, .005, .016), float3(.035, .008, .03), smoothstep(.1, 1.1, q.y));
    color += stars(p, f.time);
    const float3 low[3] = { float3(1.0, .16, .20), float3(.95, .10, .38), float3(.10, .62, .66) };
    const float3 high[3] = { float3(.42, .05, .55), float3(.25, .06, .60), float3(.05, .16, .55) };
    for (int i = 0; i < 3; ++i) {
        float wander = fbm(float2(q.x * .9 + i * 7.3 - f.time * .025, f.time * .05 + i * 3.1));
        float base = .52 + .16 * i + (wander - .5) * .9;
        float above = base - q.y;
        float body = smoothstep(-.035, .03, above) * exp(-max(above, 0.) * (4.6 - .7 * i));
        float ray = fbm(float2(q.x * 7 + wander * 11 + i * 13, f.time * .14 + q.y * .5));
        float fine = noise(float2(q.x * 46 + wander * 60, f.time * .5 + i * 5));
        color += mix(low[i], high[i], saturate(above * 2.6)) * body * (.05 + 1.35 * ray * ray * ray * (.75 + .5 * fine));
    }
    return float4(color, 1);
}

// ---- The swarm: a soft streak for each particle, longer and hotter the faster it goes.
struct Particle { float2 at; float2 velocity; float phase; float size; };
struct Dot { float4 at [[position]]; float2 uv; float3 light; };
vertex Dot swarm_vertex(uint i [[vertex_id]], uint n [[instance_id]],
                        constant Frame &f [[buffer(0)]], const device Particle *all [[buffer(1)]]) {
    Particle p = all[n];
    float speed = length(p.velocity), heat = saturate(speed / 640);
    float2 along = speed > 1 ? p.velocity / speed : float2(1, 0), across = float2(-along.y, along.x);
    float2 corner = float2(i & 1, i >> 1) * 2 - 1;
    float wide = p.size * 1.7, longer = wide + min(speed * .015, 14.);
    float2 at = p.at + along * corner.x * longer + across * corner.y * wide;
    float3 cool = mix(float3(.75, .25, .45), float3(.35, .55, .80), .5 + .5 * sin(p.phase));
    float3 light = mix(cool, float3(1.5, .62, .28), smoothstep(.05, .6, heat));
    light = mix(light, float3(2.2, 1.7, 1.3), smoothstep(.7, 1.1, heat));
    float twinkle = .75 + .25 * sin(f.time * 2 + p.phase * 5);
    return { float4(at / f.size * float2(2, -2) + float2(-1, 1), 0, 1), corner, light * twinkle * wide / longer };
}
fragment float4 swarm_fragment(Dot in [[stage_in]]) {
    float d = dot(in.uv, in.uv);
    return float4(in.light * exp(-4.5 * d) * saturate(1.6 - 1.6 * d), 0);
}

"""#

    static let effects = #"""
// ---- The blur: a quarter of the size, then a Gaussian each way. It is the frost in the glass and the bloom.
constexpr sampler smooth(filter::linear, address::clamp_to_edge);
fragment float4 shrink_fragment(Full in [[stage_in]], texture2d<float> from [[texture(0)]]) {
    float2 t = 1 / float2(from.get_width(), from.get_height());
    return .25 * (from.sample(smooth, in.uv + t * float2(-1, -1)) + from.sample(smooth, in.uv + t * float2(1, -1)) +
                  from.sample(smooth, in.uv + t * float2(-1, 1)) + from.sample(smooth, in.uv + t * float2(1, 1)));
}
float4 gauss(texture2d<float> from, float2 uv, float2 way) {
    float2 t = way / float2(from.get_width(), from.get_height());
    float4 sum = 0;
    float total = 0;
    // Each tap lands between two texels, so 17 taps cover 34.
    for (int i = -8; i <= 8; ++i) {
        float x = i * 2 + .5, w = exp(-x * x / 98);
        sum += w * from.sample(smooth, uv + t * x);
        total += w;
    }
    return sum / total;
}
fragment float4 blur_x_fragment(Full in [[stage_in]], texture2d<float> from [[texture(0)]]) { return gauss(from, in.uv, float2(1, 0)); }
fragment float4 blur_y_fragment(Full in [[stage_in]], texture2d<float> from [[texture(0)]]) { return gauss(from, in.uv, float2(0, 1)); }

// ---- The finish: light to screen.
float3 grade(float3 c) {
    c *= 1.15;
    return saturate((c * (2.51 * c + .03)) / (c * (2.43 * c + .59) + .14));
}
fragment float4 finish_fragment(Full in [[stage_in]],
                                texture2d<float> scene [[texture(0)]], texture2d<float> blur [[texture(1)]]) {
    float3 color = scene.sample(smooth, in.uv).rgb + .22 * blur.sample(smooth, in.uv).rgb;
    float2 v = in.uv - .5;
    color *= 1 - .55 * dot(v, v);
    return float4(grade(color) + (hash(in.at.xy) - .5) / 255, 1);
}

"""#

    static let panel = #"""
// ---- The panel: glass, plain rectangles and letters, all from one list of quads. Colours are premultiplied.
struct Quad { float4 box; float4 sheet; float4 ink; float kind; float radius; float2 pad; };
struct Part { float4 at [[position]]; float2 local; float2 sheet; uint n [[flat]]; };
vertex Part panel_vertex(uint i [[vertex_id]], uint n [[instance_id]],
                         constant Frame &f [[buffer(0)]], const device Quad *all [[buffer(1)]]) {
    Quad q = all[n];
    float2 corner = float2(i & 1, i >> 1), reach = q.kind == 0 ? 60 : 0;
    float2 local = (corner - .5) * (q.box.zw + 2 * reach);
    float2 at = q.box.xy + q.box.zw / 2 + local;
    return { float4(at / f.size * float2(2, -2) + float2(-1, 1), 0, 1), local, q.sheet.xy + corner * q.sheet.zw, n };
}
// How far `p` is outside a rounded box. Negative inside.
float edge(float2 p, float2 size, float radius) {
    float2 q = abs(p) - size / 2 + radius;
    return length(max(q, 0)) + min(max(q.x, q.y), 0.) - radius;
}
float4 glass(Quad q, float2 p, float2 pixel, constant Frame &f, texture2d<float> blur) {
    float d = edge(p, q.box.zw, q.radius);
    float2 out = normalize(float2(edge(p + float2(.5, 0), q.box.zw, q.radius) - edge(p - float2(.5, 0), q.box.zw, q.radius),
                                  edge(p + float2(0, .5), q.box.zw, q.radius) - edge(p - float2(0, .5), q.box.zw, q.radius)) + 1e-5);
    // The rim is a lens: it bends in what lies further inside.
    float bend = pow(saturate(1 + d / 20), 2.5);
    float2 grain = float2(hash(pixel), hash(pixel + 71.7)) - .5;
    float2 seen = q.box.xy + q.box.zw / 2 + p - out * bend * 30 + grain * 5;
    float3 c = grade(blur.sample(smooth, seen / f.size).rgb);
    c = max(mix(float3(dot(c, float3(.2126, .7152, .0722))), c, 1.3), 0.);
    c = c * .55 + float3(.022, .018, .03);
    c += .05 * saturate(.5 - p.y / q.box.w) + .008 * grain.x;
    float rim = saturate(1 - abs(d + .8) / 1.1), lit = dot(out, normalize(float2(-.5, -.85)));
    c += rim * (.07 + .5 * pow(max(lit, 0.), 2) + .2 * pow(max(-lit, 0.), 3));
    float inside = saturate(.5 - d * f.scale);
    float shade = .5 * exp(-pow(max(edge(p - float2(0, 10), q.box.zw, q.radius), 0.) / 22, 1.3));
    return float4(c * inside, inside + shade * (1 - inside));
}
// Game quads reuse sheet.x/y for animation parameters. Sizes below are local to the quad.
float4 scope_disc(Quad q, float2 local, float scale) {
    float radius = q.box.z * .5;
    float2 p = local / radius;
    float r = length(p), aa = 1. / (radius * scale);
    float a = atan2(p.y, p.x);
    float sweep = fract((q.sheet.x - a) / (2. * M_PI_F));
    float ticks = step(.86, r) * step(.985, cos(a * 36.));
    float grid = min(abs(r - .49), min(abs(p.x), abs(p.y)));
    float line = 1. - smoothstep(.002, .002 + aa, grid);
    float ring = 1. - smoothstep(.009, .009 + aa, abs(r - .95));
    float beam = exp(-sweep * 13.) * .36 + .55 * (1. - smoothstep(.001, .005, sweep));
    float3 c = float3(.004, .018, .033) + q.ink.rgb * (.18 * line + .6 * ring + ticks + beam);
    float arrow = max(abs(p.x) - .54 * p.y - .093, p.y - .045 - abs(p.x) * .5);
    c = mix(c, float3(1), 1. - smoothstep(0., aa, arrow));
    float alpha = (1. - smoothstep(1. - aa, 1., r)) * q.ink.a;
    return float4(c, 1.) * alpha;
}
float4 sight(Quad q, float2 local, float scale) {
    float unit = q.box.z / 72., aa = 1. / (scale * unit);
    float2 p = abs(local / unit);
    float2 d = float2(max(p.x, p.y), min(p.x, p.y));
    float bar = max(abs(d.x - 13. - q.sheet.x * 9.) - 4., d.y - 1.);
    float mark = max(abs(d.x - 14.) - 4., abs(d.x - d.y) - 1.8);
    float cross = min(bar, length(p) - 1.8);
    float hit = q.sheet.y * saturate(.5 - mark / aa);
    float3 c = mix(q.ink.rgb * saturate(.5 - cross / aa), float3(1, .22, .055), hit);
    return float4(c, max(hit, saturate(.5 - (cross - 1.) / aa))) * q.ink.a;
}
fragment float4 panel_fragment(Part in [[stage_in]], constant Frame &f [[buffer(0)]], const device Quad *all [[buffer(1)]],
                               texture2d<float> letters [[texture(0)]], texture2d<float> blur [[texture(1)]]) {
    Quad q = all[in.n];
    if (q.kind == 0) return glass(q, in.local, in.at.xy, f, blur);
    if (q.kind == 3) return scope_disc(q, in.local, f.scale);
    if (q.kind == 4) return sight(q, in.local, f.scale);
    float cover = q.kind == 1 ? saturate(.5 - edge(in.local, q.box.zw, q.radius) * f.scale)
                              : letters.sample(smooth, in.sheet / float2(letters.get_width(), letters.get_height())).r;
    return float4(q.ink.rgb, 1) * q.ink.a * cover;
}

"""#
}
