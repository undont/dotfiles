// Source: https://github.com/cmdralph/dotfiles
// Modified: thicker, brighter streak with a glow, a slower fade and a lower jump threshold
//
// MIT License
//
// Copyright (c) 2026 Ralph Turner
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

// ─────────────────────────────────────────────────────────────────────
//  comet.glsl — a soft, short-lived cursor trail for Ghostty
//
//  When the cursor jumps (moving across a line, switching panes in a TUI,
//  jumping in vim), a tapered streak in the cursor's own colour sweeps
//  from the old position to the new one and dissolves. A bar
//  cursor is narrow enough that typing triggers it too; a block isn't.
//
//  Colour comes from the active theme's cursor-color, and it's alpha-
//  blended (not additive), so it reads on both Nocturne and Aubade.
//
//  Uses Ghostty's cursor uniforms (1.2+):
//    iCurrentCursor / iPreviousCursor  xy = top-left (px, y-up), zw = size
//    iCurrentCursorColor, iTimeCursorChange
// ─────────────────────────────────────────────────────────────────────

const float DURATION      = 0.32;  // seconds the trail lives
const float OPACITY       = 0.95;  // peak trail opacity
const float MIN_JUMP      = 1.2;   // in cursor widths; smaller moves are ignored
const float HEAD_RADIUS   = 0.38;  // × max(cursor w, h)
const float TAIL_RADIUS   = 0.15;  // fraction of head radius at the tail
const float EDGE_SOFTNESS = 0.60;  // fraction of the radius that is feathered
const float GLOW_REACH    = 3.2;   // × head radius, past the edge of the streak
const float GLOW_OPACITY  = 0.50;  // peak glow opacity

float easeOutCubic(float x) {
    float k = 1.0 - x;
    return 1.0 - k * k * k;
}

// Distance from p to segment a→b; t receives the projection (0 at a, 1 at b).
float segmentDistance(vec2 p, vec2 a, vec2 b, out float t) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    t = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
    return length(pa - ba * t);
}

// 1 at the edge, easing to 0 at reach.
float falloff(float dist, float reach) {
    float k = 1.0 - clamp(dist / reach, 0.0, 1.0);
    return k * k;
}

vec2 cursorCenter(vec4 c) {
    return vec2(c.x + c.z * 0.5, c.y - c.w * 0.5);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec4 term = texture(iChannel0, uv);
    fragColor = term;

    vec2 head = cursorCenter(iCurrentCursor);
    vec2 from = cursorCenter(iPreviousCursor);

    if (distance(head, from) < iCurrentCursor.z * MIN_JUMP) return;

    float progress = clamp((iTime - iTimeCursorChange) / DURATION, 0.0, 1.0);
    if (progress >= 1.0) return;
    float eased = easeOutCubic(progress);

    // The tail chases the head, so the streak shortens as it fades.
    vec2 tail = mix(from, head, eased);

    float t;
    float d = segmentDistance(fragCoord, head, tail, t);

    float headR  = max(iCurrentCursor.z, iCurrentCursor.w) * HEAD_RADIUS;
    float radius = headR * mix(1.0, TAIL_RADIUS, t);
    float shape  = 1.0 - smoothstep(radius * (1.0 - EDGE_SOFTNESS), radius + 1.0, d);

    float streak = shape * (1.0 - 0.95 * t) * OPACITY;

    // Glow around the streak and the cursor's own rectangle.
    float reach = headR * GLOW_REACH;
    vec2 outside = max(abs(fragCoord - head) - iCurrentCursor.zw * 0.5, 0.0);
    float glow = falloff(d - radius, reach) * (1.0 - 0.95 * t);
    float halo = falloff(length(outside), reach);
    float light = max(glow, halo) * GLOW_OPACITY;

    float fade = 1.0 - pow(progress, 1.3);
    float alpha = mix(streak, 1.0, light) * fade;

    // Never paint over the cursor cell itself.
    vec2 lo = vec2(iCurrentCursor.x, iCurrentCursor.y - iCurrentCursor.w);
    vec2 hi = vec2(iCurrentCursor.x + iCurrentCursor.z, iCurrentCursor.y);
    if (all(greaterThanEqual(fragCoord, lo)) && all(lessThanEqual(fragCoord, hi))) {
        alpha = 0.0;
    }

    fragColor.rgb = mix(term.rgb, iCurrentCursorColor.rgb, alpha);
    fragColor.a   = max(term.a, alpha);
}
