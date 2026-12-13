Shader "Anime/ToonBody"
{
    Properties
    {
        _Color ("Color", Color) = (1,1,1,1)
        MainTex ("MainTex", 2D) = "white" {}
        Mask_R_Emission ("Mask(R = Emission)", 2D) = "black" {}
        Toon_Ramp_Smoothness ("Toon Ramp Smoothness", Float) = 0.35
        Toon_Ramp_Tint ("Toon Ramp Tint", Color) = (0.4906,0.4906,0.4906,1)
        Toon_Ramp_Offset ("Toon Ramp Offset", Float) = 0.65
        Rim_Power ("Rim Power", Float) = 5
        Brightness_Rim ("Brightness Rim", Float) = 2
        _Distance ("Distance", Float) = -2
        [HideInInspector] _Metallic ("Metallic", Float) = 0
        [Header(Hair area in the texture UV)]
        _HairRect ("Min U, Min V, Max U, Max V", Vector) = (0.249, 0.805, 0.376, 0.945)
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "Queue"="AlphaTest" "RenderType"="TransparentCutout" }
        Cull Off

        // Hair: marks stencil 1
        Pass
        {
            Name "Hair"
            Tags { "LightMode"="SRPDefaultUnlit" }
            Stencil { Ref 1 WriteMask 1 Comp Always Pass Replace }

            HLSLPROGRAM
            #pragma vertex ToonVert
            #pragma fragment frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fog
            #include "ToonCommon.hlsl"
            half4 frag (Varyings i) : SV_Target
            {
                ToonClip(i.uv, i.positionCS);
                float3 color = ToonColor(i);
                if (any(i.uv < _HairRect.xy) || any(i.uv > _HairRect.zw)) discard;
                return half4(color, 1);
            }
            ENDHLSL
        }

        // Rest of the body: clears the mark
        Pass
        {
            Name "Body"
            Tags { "LightMode"="UniversalForward" }
            Stencil { Ref 0 WriteMask 1 Comp Always Pass Replace }

            HLSLPROGRAM
            #pragma vertex ToonVert
            #pragma fragment frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fog
            #include "ToonCommon.hlsl"
            half4 frag (Varyings i) : SV_Target
            {
                ToonClip(i.uv, i.positionCS);
                float3 color = ToonColor(i);
                if (all(i.uv >= _HairRect.xy) && all(i.uv <= _HairRect.zw)) discard;
                return half4(color, 1);
            }
            ENDHLSL
        }

        // Shadows and depth
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode"="ShadowCaster" }
            ZWrite On
            ColorMask 0

            HLSLPROGRAM
            #pragma vertex ShadowVert
            #pragma fragment ShadowFrag
            #pragma multi_compile_vertex _ _CASTING_PUNCTUAL_LIGHT_SHADOW
            #include "ToonCommon.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"

            float3 _LightDirection;
            float3 _LightPosition;

            Varyings ShadowVert (Attributes v)
            {
                Varyings o = ToonVert(v);
                #if _CASTING_PUNCTUAL_LIGHT_SHADOW
                    float3 lightDir = normalize(_LightPosition - o.positionWS);
                #else
                    float3 lightDir = _LightDirection;
                #endif
                o.positionCS = TransformWorldToHClip(ApplyShadowBias(o.positionWS, o.normalWS, lightDir));
                #if UNITY_REVERSED_Z
                    o.positionCS.z = min(o.positionCS.z, UNITY_NEAR_CLIP_VALUE);
                #else
                    o.positionCS.z = max(o.positionCS.z, UNITY_NEAR_CLIP_VALUE);
                #endif
                return o;
            }

            half4 ShadowFrag (Varyings i) : SV_Target
            {
                ToonClip(i.uv, i.positionCS);
                return 0;
            }
            ENDHLSL
        }

        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode"="DepthOnly" }
            ZWrite On
            ColorMask R

            HLSLPROGRAM
            #pragma vertex ToonVert
            #pragma fragment frag
            #include "ToonCommon.hlsl"
            float4 frag (Varyings i) : SV_Target
            {
                ToonClip(i.uv, i.positionCS);
                return i.positionCS.z;
            }
            ENDHLSL
        }

        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode"="DepthNormals" }
            ZWrite On

            HLSLPROGRAM
            #pragma vertex ToonVert
            #pragma fragment frag
            #include "ToonCommon.hlsl"
            float4 frag (Varyings i) : SV_Target
            {
                ToonClip(i.uv, i.positionCS);
                return float4(normalize(i.normalWS), 0);
            }
            ENDHLSL
        }
    }
}
