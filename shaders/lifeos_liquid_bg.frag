#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2  uSize;
uniform float uPhase;
uniform float uMotion;
uniform float uDark;
uniform vec2  uTouchPos;
uniform float uTouchStrength;
uniform float uScrollY;
uniform float uRadius;

out vec4 fragColor;

const float TWO_PI = 6.28318530718;

float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));

    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float organicFbm(vec2 p) {
    float v = 0.0;
    v += 0.65 * valueNoise(p);
    p = mat2(0.80, -0.60, 0.60, 0.80) * p * 1.92 + vec2(1.7, 9.2);
    v += 0.35 * valueNoise(p);
    return v;
}

void main() {
    vec2 fragCoord = FlutterFragCoord().xy;

    // 1. 触控局部形变：120px 半径内最大位移 5.5%
    vec2 warpedCoord = fragCoord;
    if (uTouchStrength > 0.001) {
        vec2 delta = fragCoord - uTouchPos;
        float dist = length(delta);
        if (dist < uRadius && dist > 0.0001) {
            float normDist = dist / uRadius;
            float falloff = (1.0 - normDist);
            falloff = falloff * falloff * (3.0 - 2.0 * falloff);
            float disp = 0.055 * uRadius * falloff * uTouchStrength;
            warpedCoord -= normalize(delta) * disp;
        }
    }

    // 2. 320 窄屏自适应
    float smallScreenFactor = mix(0.86, 1.0, smoothstep(320.0, 393.0, uSize.x));
    float baseScale = max(uSize.x, 320.0) * smallScreenFactor;

    vec2 uv = (warpedCoord - 0.5 * uSize) / baseScale;

    // 3. 滚动视差 0.25x
    uv.y += (uScrollY * 0.25) / baseScale;

    // 4. 30s 闭合环位移
    float angle = uPhase * TWO_PI;
    float orbit = 0.28 * clamp(uMotion, 0.0, 1.0);
    vec2 driftA = vec2(cos(angle), sin(angle)) * orbit;
    vec2 driftB = vec2(sin(angle + 1.1), cos(angle + 1.1)) * (orbit * 0.72);

    // 5. 双层域扭曲
    vec2 p = uv * 1.65;
    vec2 q = vec2(
        organicFbm(p + driftA),
        organicFbm(p + driftB + vec2(3.4, 1.8))
    );

    float flowA = organicFbm(p + 1.15 * q + driftA * 0.5);
    float flowB = organicFbm(p * 1.1 - 0.95 * q + driftB * 0.5 + vec2(4.2, 2.6));

    float w1 = smoothstep(0.18, 0.88, flowA);
    float w2 = smoothstep(0.22, 0.85, flowB);

    // 6. 低饱和调色板
    vec3 lightBase = vec3(0.949, 0.953, 0.965);
    vec3 lightCool = vec3(0.918, 0.933, 0.961);
    vec3 lightWarm = vec3(0.965, 0.957, 0.973);
    vec3 lightCol  = mix(lightBase, lightCool, w1 * 0.65);
    lightCol       = mix(lightCol,  lightWarm, w2 * 0.55);

    vec3 darkBase  = vec3(0.031, 0.031, 0.039);
    vec3 darkCool  = vec3(0.049, 0.056, 0.082);
    vec3 darkWarm  = vec3(0.062, 0.054, 0.068);
    vec3 darkCol   = mix(darkBase, darkCool, w1 * 0.65);
    darkCol        = mix(darkCol,  darkWarm, w2 * 0.50);

    vec3 color = mix(lightCol, darkCol, uDark);

    // 7. 防色带抖动
    float dither = (hash(fragCoord) - 0.5) / 255.0;
    color = clamp(color + dither, 0.0, 1.0);

    fragColor = vec4(color, 1.0);
}
