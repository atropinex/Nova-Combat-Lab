#ifndef ANIME_TOON_COMMON
#define ANIME_TOON_COMMON
// Code port of ToonShading.shadergraph + ToonRamp.hlsl, shared by ToonBody and ToonFace

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

TEXTURE2D(MainTex);             SAMPLER(samplerMainTex);
TEXTURE2D(Mask_R_Emission);     SAMPLER(samplerMask_R_Emission);

CBUFFER_START(UnityPerMaterial)
    float4 _Color;
    float4 Toon_Ramp_Tint;
    float4 _HairRect;
    float Toon_Ramp_Smoothness, Toon_Ramp_Offset, Rim_Power, Brightness_Rim, _Distance, _Metallic;
    float _Opacity, _MaxYaw, _MaxPitch, _Softness, _ShowBrows, _ShowWhites, _DepthPull;
CBUFFER_END

struct Attributes { float4 positionOS : POSITION; float3 normalOS : NORMAL; float2 uv : TEXCOORD0; };
struct Varyings
{
    float4 positionCS : SV_POSITION;
    float2 uv         : TEXCOORD0;
    float3 positionWS : TEXCOORD1;
    float3 normalWS   : TEXCOORD2;
    float  fog        : TEXCOORD3;
};

Varyings ToonVert (Attributes v)
{
    Varyings o;
    o.positionWS = TransformObjectToWorld(v.positionOS.xyz);
    o.positionCS = TransformWorldToHClip(o.positionWS);
    o.normalWS = TransformObjectToWorldNormal(v.normalOS);
    o.uv = v.uv;
    o.fog = ComputeFogFactor(o.positionCS.z);
    return o;
}

// Same result as the graph's Dither node feeding Alpha, clip threshold 0.5
void ToonClip (float2 uv, float4 positionCS)
{
    static const float thresholds[16] =
    {
         1.0/17,  9.0/17,  3.0/17, 11.0/17,
        13.0/17,  5.0/17, 15.0/17,  7.0/17,
         4.0/17, 12.0/17,  2.0/17, 10.0/17,
        16.0/17,  8.0/17, 14.0/17,  6.0/17
    };
    uint index = (uint(positionCS.x) % 4) * 4 + uint(positionCS.y) % 4;
    float alpha = SAMPLE_TEXTURE2D(MainTex, samplerMainTex, uv).a * (-_Distance - thresholds[index]);
    clip(alpha - 0.5);
}

float3 ToonColor (Varyings i)
{
    float3 normal = normalize(i.normalWS);
    Light light = GetMainLight(TransformWorldToShadowCoord(i.positionWS));

    float d = dot(normal, light.direction) * 0.5 + 0.5;
    float ramp = smoothstep(Toon_Ramp_Offset, Toon_Ramp_Offset + Toon_Ramp_Smoothness, d);
    ramp *= light.shadowAttenuation;
    float3 rampColor = light.color * (ramp + Toon_Ramp_Tint.rgb);

    float3 base = SAMPLE_TEXTURE2D(MainTex, samplerMainTex, i.uv).rgb * _Color.rgb;
    float mask = SAMPLE_TEXTURE2D(Mask_R_Emission, samplerMask_R_Emission, i.uv).r;

    float fresnel = pow(1.0 - saturate(dot(normal, GetWorldSpaceNormalizeViewDir(i.positionWS))), Rim_Power);
    float rim = step(0.5, dot(normal, light.direction) * fresnel);

    float3 color = base * mask + base * rim * Brightness_Rim * rampColor + base * rampColor;
    return MixFog(color, i.fog);
}
#endif
