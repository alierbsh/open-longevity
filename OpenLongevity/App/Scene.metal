#include <metal_stdlib>
using namespace metal;

// The scene behind Today, Trends and Body Age. A band of light is the person's usual range, a thin trail their
// nights, still water lies under it, and a glass bead refracts whatever it sits on. All of it is worked out per
// pixel from the same numbers the rows show; nothing here is a picture.

static constant float3 BG = float3(0.031, 0.051, 0.071);    // Theme.night: the scene fades into the page
static constant float3 WARM = float3(1.0, 0.96, 0.86);

// A smoothstep that also takes its edges in descending order.
static float ss(float a, float b, float x) {
    float t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

static float hash(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

static float vnoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + float2(1.0, 0.0)), f.x), mix(hash(i + float2(0.0, 1.0)), hash(i + float2(1.0, 1.0)), f.x), f.y);
}

static float fbm(float2 p) {
    return 0.55 * vnoise(p) + 0.30 * vnoise(p * 2.07 + 11.3) + 0.15 * vnoise(p * 4.3 + 3.1);
}

static float stars(float2 p, float time) {
    float2 g = p / 24.0, cell = floor(g);
    float h = hash(cell * 1.7 + 3.1);
    if (h < 0.78) { return 0.0; }
    float2 o = float2(hash(cell + 7.3), hash(cell + 19.1)) * 0.7 + 0.15;
    float d = length((fract(g) - o) * 24.0);
    return ss(1.25, 0.25, d) * (0.6 + 0.4 * sin(time * (0.5 + h * 1.4) + h * 50.0)) * (h - 0.78) * 2.5;
}

// The curve: `n` samples across the width, four numbers each (the trail's y, the band's centre, its half height,
// the trail's brightness), read through a cubic B-spline so neither the band nor the trail shows a kink.
static float4 tap(const device float *P, float n, float i) {
    int k = int(clamp(i, 0.0, n - 1.0)) * 4;
    return float4(P[k], P[k + 1], P[k + 2], P[k + 3]);
}

static float4 samp(const device float *P, float n, float width, float x) {
    float u = clamp(x / width, 0.0, 1.0) * (n - 1.0);
    float i = floor(u), f = u - i, f2 = f * f, f3 = f2 * f;
    return (tap(P, n, i - 1.0) * (1.0 - 3.0 * f + 3.0 * f2 - f3) + tap(P, n, i) * (4.0 - 6.0 * f2 + 3.0 * f3)
            + tap(P, n, i + 1.0) * (1.0 + 3.0 * f + 3.0 * f2 - 3.0 * f3) + tap(P, n, i + 2.0) * f3) / 6.0;
}

struct Horizon {
    float2 res;
    float time, reveal, bloom, dotR, water, dotTop, dotBottom, n;
    float2 light;
    float3 tint;
    int dots;
};

static float3 horizon(float2 p, Horizon e, const device float *P, const device float *D) {
    float4 d = samp(P, e.n, e.res.x, p.x);
    float sl = (samp(P, e.n, e.res.x, p.x + 2.0).x - samp(P, e.n, e.res.x, p.x - 2.0).x) * 0.25;
    float hh = max(d.z, 1.0);
    float v = (p.y - d.y) / hh, av = abs(v), y01 = p.y / e.res.y;
    float3 col = mix(float3(0.010, 0.026, 0.050), float3(0.018, 0.078, 0.092), ss(0.0, 0.40, y01));
    col = mix(col, float3(0.012, 0.034, 0.040), ss(0.40, 0.80, y01));
    float dl = length(p - e.light);
    float near = exp(-dl * dl / 52000.0);
    // Mist in long wisps, drifting.
    float n = fbm(float2(p.x * 0.0045 + e.time * 0.014, p.y * 0.050 - e.time * 0.004));
    float n2 = vnoise(float2(p.x * 0.012 - e.time * 0.02, p.y * 0.11));
    float body = ss(1.20, 0.78, av);
    float halo = exp(-max(av - 1.0, 0.0) * (v < 0.0 ? 0.36 : 0.95));
    float I = e.bloom * (0.66 + 0.62 * n);
    col += e.tint * halo * I * (0.115 + 0.07 * near);
    col += mix(e.tint, WARM, 0.10 + 0.46 * near) * body * I * (0.21 + 0.15 * near) * (0.78 + 0.22 * ss(-1.0, 0.9, v)) * (0.86 + 0.28 * n2);
    col += float3(0.05) * ss(1.0, 0.3, abs(av - 1.0) * hh);
    col += float3(0.8, 0.92, 1.0) * stars(p, e.time) * ss(d.y - hh * 2.4, d.y - hh * 5.5, p.y);
    // The light's path on the water, under whichever is lower: the band's edge or the light itself.
    float wy = min(p.y - max(e.water, e.light.y + 5.0), p.y - (d.y + hh * 0.6));
    if (wy > 0.0) {
        float gv = (p.x - e.light.x) / (9.0 + wy * 0.46);
        float rip = vnoise(float2(p.x * 0.045 + 3.0, wy * 0.62 - e.time * 0.9)) * (0.55 + 0.45 * vnoise(float2(p.x * 0.012, wy * 0.15 + e.time * 0.22)));
        col += mix(e.tint, WARM, 0.55) * exp(-gv * gv) * ss(0.16, 0.50, rip) * exp(-wy / 85.0) * 0.50 * e.bloom;
    }
    float rx = e.reveal * (e.res.x + 40.0) - 20.0;
    float dy = abs(p.y - d.x) / sqrt(1.0 + sl * sl);
    col += float3(1.0, 0.985, 0.95) * (ss(1.45, 0.50, dy) * 0.95 + exp(-dy / 6.0) * 0.18) * d.w * ss(rx + 14.0, rx - 14.0, p.x);
    if (p.y > e.dotTop && p.y < e.dotBottom) {
        for (int i = 0; i < e.dots; i++) {
            float2 q = float2(D[i * 3], D[i * 3 + 1]);
            col += float3(ss(e.dotR, e.dotR - 1.2, length(p - q)) * D[i * 3 + 2] * step(q.x, rx + 10.0));
        }
    }
    col += WARM * (ss(5.2, 3.6, dl) + exp(-dl / 8.0) * 0.45 + exp(-dl / 46.0) * 0.13) * e.bloom;
    return mix(col, BG, ss(0.70, 0.97, y01));
}

struct Rings {
    float2 res, centre;
    float time, bloom, outerPx, outerYears, exponent, body, age, low, high, hasBody;
    float3 tint;
};

// One arc for each year lived, around one centre; the dashed arc is the person's age, the bright one Body Age,
// the haze between two radii its range. `m` is how much the glass magnifies: lines keep their width under it.
static float3 rings(float2 p, float m, Rings e) {
    float2 d = p - e.centre;
    float below = step(0.0, d.y);
    if (below > 0.5) {
        d.x += sin(d.y * 0.55 + e.time) * 1.4 * min(d.y / 18.0, 1.0);
        d.y = -d.y * 3.2;
    }
    float r = max(length(d), 0.001);
    float yr = e.outerYears * pow(r / e.outerPx, 1.0 / e.exponent);
    float ppy = e.outerPx * e.exponent / e.outerYears * pow(max(yr, 0.05) / e.outerYears, e.exponent - 1.0) * m;
    float y01 = p.y / e.res.y;
    float3 col = mix(float3(0.010, 0.026, 0.050), float3(0.018, 0.058, 0.070), ss(0.0, 0.55, y01));
    float edge = e.outerPx * pow(e.age / e.outerYears, e.exponent);
    col += e.tint * (0.26 * exp(-r / (edge * 0.55)) + 0.05 * exp(-r / (edge * 1.6))) * e.bloom;
    float yi = floor(yr + 0.5);
    float decade = 1.0 - step(0.5, fmod(yi, 10.0));
    float on = step(0.5, yi) * step(yi, e.age - 0.5);
    float wave = 0.5 + 0.5 * sin(yi * 0.55 - e.time * 0.9);
    col += float3(0.74, 0.93, 0.85) * ss(1.05, 0.25, abs(yr - yi) * ppy) * on * mix(0.13 + 0.07 * wave, 0.50, decade);
    float dash = step(0.45, fract(atan2(-d.y, d.x) * r * m / 9.0));
    col += float3(0.9) * ss(1.05, 0.35, abs(yr - e.age) * ppy) * dash;
    if (e.hasBody > 0.5) {
        col += e.tint * 0.15 * e.bloom * ss(e.low - 0.06, e.low + 0.06, yr) * ss(e.high + 0.06, e.high - 0.06, yr);
        float kb = abs(yr - e.body) * ppy;
        col += (e.tint * 1.1 + 0.12) * (ss(1.8, 0.7, kb) + exp(-kb / 6.0) * 0.24);
    }
    if (below > 0.5) { col = mix(float3(0.013, 0.032, 0.044), col, 0.22 * exp(-(p.y - e.centre.y) / 24.0)); }
    col += float3(0.22) * ss(1.1, 0.3, abs(p.y - e.centre.y) * m);
    col += float3(0.8, 0.92, 1.0) * stars(p, e.time) * (1.0 - below) * ss(edge * 1.02, edge * 1.35, r);
    return mix(col, BG, ss(0.62, 0.92, y01));
}

// What lies around the bead: its shadow, and the light it gathers falling just under it.
static float3 around(float3 col, float2 dv, float R, float bloom) {
    col *= 1.0 - 0.42 * ss(1.60, 0.92, length(dv - float2(0.0, R * 0.20)) / R);
    float cz = length(dv - float2(R * 0.28, R * 1.02)) / R;
    return col + WARM * 0.16 * exp(-cz * cz * 7.0) * bloom;
}

// The bead's own light on what it shows: a bright rim towards the light, a dimmer one opposite, a soft sheen
// and one hot spot.
static float3 glass(float3 l, float2 ds, float R, float r, float press) {
    l = l * float3(1.02, 1.07, 1.04) + float3(0.022, 0.036, 0.032);
    float2 n = ds / max(length(ds), 0.001);
    float ndl = dot(n, normalize(float2(-0.52, -0.85)));
    float rim = ss(0.86, 0.97, r) * ss(1.0, 0.985, r);
    l += float3(1.0, 0.99, 0.96) * rim * (0.12 + 0.95 * pow(max(ndl, 0.0), 3.0) + 0.50 * pow(max(-ndl, 0.0), 3.0));
    l *= 1.0 - 0.30 * ss(0.50, 0.96, r) * pow(max(ndl, 0.0), 1.4);
    l += WARM * 0.26 * ss(0.45, 0.93, r) * pow(max(-ndl, 0.0), 2.2);
    float2 gq = (ds / R - float2(-0.24, -0.52)) / float2(0.50, 0.20);
    l += float3(0.10) * ss(1.0, 0.0, length(gq)) * (1.0 + press * 0.7);
    l += float3(0.85) * ss(0.085, 0.02, length(ds / R - float2(-0.40, -0.56)));
    return l;
}

// a: time, reveal, bloom, dot radius.  b: waterline, stretch, the dots' top and bottom.
// c: display scale, samples in the curve.  lens: x, y, radius, press.
[[ stitchable ]] half4 olHorizon(float2 position, half4 color, float2 size, float4 a, float4 b, float4 c, float4 lens, float4 tint,
                                 device const float *curve, int curveCount, device const float *dots, int dotCount) {
    Horizon e;
    e.res = size;
    e.time = a.x; e.reveal = a.y; e.bloom = a.z; e.dotR = a.w;
    e.water = b.x; e.dotTop = b.z; e.dotBottom = b.w;
    e.n = min(c.y, float(curveCount / 4));
    e.light = lens.xy;
    e.tint = tint.rgb;
    e.dots = min(dotCount / 3, 96);
    float2 p = position, dv = p - lens.xy;
    float R = lens.z;
    float2 ds = dv / float2(1.0 + b.y, 1.0 - 0.45 * b.y);
    float r = length(ds) / max(R, 1.0);
    float inside = R > 1.0 ? ss(1.0, 1.0 - 1.6 / max(R, 1.0), r) : 0.0;
    float3 col = float3(0.0);
    if (e.n < 4.0) { return half4(half3(BG), 1.0h); }
    if (inside < 1.0) {
        col = horizon(p, e, curve, dots);
        if (R > 1.0) { col = around(col, dv, R, e.bloom); }
    }
    if (inside > 0.0) {
        // A wide-angle bead: the middle magnified, the rim taking in the band, the sky and the water.
        float g = (1.0 / 1.55) * (1.0 + 2.0 * pow(r, 3.2));
        float disp = 0.05 * r * r;
        float3 l = float3(horizon(lens.xy + dv * g * (1.0 - disp), e, curve, dots).r, horizon(lens.xy + dv * g, e, curve, dots).g,
                          horizon(lens.xy + dv * g * (1.0 + disp), e, curve, dots).b);
        col = mix(col, glass(l, ds, R, r, lens.w), inside);
    }
    col += (hash(position * c.x + fract(e.time) * 61.7) - 0.5) * 0.028;
    return half4(half3(clamp(col, 0.0, 1.0)), 1.0h);
}

// a: time, bloom, display scale, 1 when there is a Body Age.  ring: centre x and y, the outer radius in points,
// the age at that radius.  ages: Body Age, the person's age, the range's low and high.  lens: x, y, radius, press.
[[ stitchable ]] half4 olRings(float2 position, half4 color, float2 size, float4 a, float4 ring, float4 ages, float4 lens, float4 tint) {
    Rings e;
    e.res = size;
    e.centre = ring.xy;
    e.time = a.x; e.bloom = a.y; e.hasBody = a.w;
    e.outerPx = max(ring.z, 1.0); e.outerYears = max(ring.w, 1.0); e.exponent = tint.w;
    e.body = ages.x; e.age = ages.y; e.low = ages.z; e.high = ages.w;
    e.tint = tint.rgb;
    float2 p = position, dv = p - lens.xy;
    float R = lens.z;
    float r = length(dv) / max(R, 1.0);
    float inside = R > 1.0 ? ss(1.0, 1.0 - 1.6 / max(R, 1.0), r) : 0.0;
    float3 col = float3(0.0);
    if (inside < 1.0) {
        col = rings(p, 1.0, e);
        if (R > 1.0) { col = around(col, dv, R, e.bloom); }
    }
    if (inside > 0.0) {
        // Eight times in the middle, to tell the age's arc from Body Age's; back to life size at the rim.
        float mag = 8.0;
        float g = (1.0 / mag) * (1.0 + 7.0 * pow(r, 4.5));
        float disp = 0.05 * r * r;
        float3 l = float3(rings(lens.xy + dv * g * (1.0 - disp), mag, e).r, rings(lens.xy + dv * g, mag, e).g,
                          rings(lens.xy + dv * g * (1.0 + disp), mag, e).b);
        col = mix(col, glass(l, dv, R, r, lens.w), inside);
    }
    col += (hash(position * a.z + fract(e.time) * 61.7) - 0.5) * 0.028;
    return half4(half3(clamp(col, 0.0, 1.0)), 1.0h);
}
