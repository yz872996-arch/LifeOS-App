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

    // 1. 触控局部形变 + 柔性高光：120px 半径内最大位移 8.5%
    vec2 warpedCoord = fragCoord;
    float touchGlow = 0.0;
    if (uTouchStrength > 0.001) {
        vec2 delta = fragCoord - uTouchPos;
        float dist = length(delta);
        if (dist < uRadius && dist > 0.0001) {
            float normDist = dist / uRadius;
            float falloff = (1.0 - normDist);
            falloff = falloff * falloff * (3.0 - 2.0 * falloff);
            float disp = 0.085 * uRadius * falloff * uTouchStrength;
            warpedCoord -= normalize(delta) * disp;
            touchGlow = falloff * uTouchStrength;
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
    float orbit = 0.42 * clamp(uMotion, 0.0, 1.0);
    vec2 driftA = vec2(cos(angle), sin(angle)) * orbit;
    vec2 driftB = vec2(sin(angle + 1.1), cos(angle + 1.1)) * (orbit * 0.72);

    // 5. 双层域扭曲
    vec2 p = uv * 2.35;
    vec2 q = vec2(
        organicFbm(p + driftA),
        organicFbm(p + driftB + vec2(3.4, 1.8))
    );

    float flowA = organicFbm(p + 1.35 * q + driftA * 0.5);
    float flowB = organicFbm(p * 1.1 - 1.05 * q + driftB * 0.5 + vec2(4.2, 2.6));

    float w1 = smoothstep(0.10, 0.94, flowA);
    float w2 = smoothstep(0.12, 0.92, flowB);

    // 6. 低饱和调色板：保留柔和感，但液态层次要真的看得见
    vec3 lightBase = vec3(0.941, 0.949, 0.969);
    vec3 lightCool = vec3(0.878, 0.906, 0.949);
    vec3 lightWarm = vec3(0.980, 0.949, 0.957);
    vec3 lightCol  = mix(lightBase, lightCool, w1 * 0.85);
    lightCol       = mix(lightCol,  lightWarm, w2 * 0.75);

    vec3 darkBase  = vec3(0.031, 0.031, 0.039);
    vec3 darkCool  = vec3(0.055, 0.070, 0.106);
    vec3 darkWarm  = vec3(0.090, 0.072, 0.094);
    vec3 darkCol   = mix(darkBase, darkCool, w1 * 0.85);
    darkCol        = mix(darkCol,  darkWarm, w2 * 0.70);

    vec3 color = mix(lightCol, darkCol, uDark);

    // 7. 触控处柔性高光
    color += touchGlow * mix(vec3(0.035, 0.037, 0.042), vec3(0.020, 0.024, 0.032), uDark);

    // 8. 防色带抖动
    float dither = (hash(fragCoord) - 0.5) / 255.0;
    color = clamp(color + dither, 0.0, 1.0);

    fragColor = vec4(color, 1.0);
}
