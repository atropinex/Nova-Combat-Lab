Shader "Anime/ToonFace"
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

        [Header(See Through Hair)]
        [NoScaleOffset] _LookForward ("Eye Lookup Forward", 2D) = "gray" {}
        [NoScaleOffset] _LookUp ("Eye Lookup Up", 2D) = "gray" {}
        _Opacity ("Opacity Through Hair", Range(0,1)) = 0.55
        _MaxYaw ("Max Side Angle", Range(0,90)) = 40
        _MaxPitch ("Max Up Down Angle", Range(0,90)) = 30
        _Softness ("Fade Softness (degrees)", Range(1,30)) = 12
        [Toggle] _ShowBrows ("Show Eyebrows", Float) = 1
        [Toggle] _ShowWhites ("Show Eye Whites", Float) = 1
        _DepthPull ("Hair Thickness To See Through (m)", Range(0.02,0.4)) = 0.2
    }
    SubShader
    {
        // After the body, so the hair is already marked
        Tags { "RenderPipeline"="UniversalPipeline" "Queue"="AlphaTest+10" "RenderType"="TransparentCutout" }
        Cull Off

        HLSLINCLUDE
        #include "ToonCommon.hlsl"

        // Moves only the depth value toward the camera, the shape on screen is unchanged
        Varyings PullVert (Attributes v)
        {
            Varyings o = ToonVert(v);
            float3 toCam = _WorldSpaceCameraPos - o.positionWS;
            float dist = length(toCam);
            float3 pulledWS = o.positionWS + toCam / dist * min(_DepthPull, dist * 0.5);
            float4 pulled = TransformWorldToHClip(pulledWS);
            o.positionCS.z = pulled.z / pulled.w * o.positionCS.w;
            return o;
        }
        ENDHLSL

        // 1) Normal face. Where it is in front of the hair it clears the mark
        Pass
        {
            Name "Face"
            Tags { "LightMode"="SRPDefaultUnlit" }
            Cull Off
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
                return half4(ToonColor(i), 1);
            }
            ENDHLSL
        }

        // 2) Behind hair: write face depth in front, so closed eyelids still hide the iris
        Pass
        {
            Name "EyeDepth"
            Tags { "LightMode"="UniversalForward" }
            Cull Back
            ZWrite On
            ColorMask 0
            Stencil { Ref 1 ReadMask 1 Comp Equal }

            HLSLPROGRAM
            #pragma vertex PullVert
            #pragma fragment frag
            half4 frag (Varyings i) : SV_Target
            {
                ToonClip(i.uv, i.positionCS);
                return 0;
            }
            ENDHLSL
        }

        // 3) Blend the eye areas over the hair, depending on the view angle
        Pass
        {
            Name "EyeThroughHair"
            Tags { "LightMode"="UniversalForwardOnly" }
            Cull Back
            ZTest LEqual
            ZWrite Off
            Blend SrcAlpha OneMinusSrcAlpha
            Stencil { Ref 1 ReadMask 1 Comp Equal }

            HLSLPROGRAM
            #pragma vertex PullVert
            #pragma fragment frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fog
            #include "ToonCommon.hlsl"

            TEXTURE2D(_LookForward); TEXTURE2D(_LookUp);
            SAMPLER(sampler_linear_clamp);

            // Areas of the face texture that may show through
            bool IsEyeFeature (float2 uv)
            {
                bool left = uv.x < 0.5;
                if (uv.y < 0.25) return left;      // iris
                if (uv.y < 0.5)  return true;      // highlights, lashes
                if (left)        return false;     // skin
                return uv.y < 0.75 ? _ShowWhites > 0.5 : _ShowBrows > 0.5;
            }

            // Works out which way the head faces from the surface itself
            float AngleFade (Varyings i)
            {
                float3 dpx = ddx(i.positionWS), dpy = ddy(i.positionWS);
                float2 ux = ddx(i.uv), uy = ddy(i.uv);
                float s = sign(ux.x * uy.y - ux.y * uy.x);
                float3 t = normalize((dpx * uy.y - dpy * ux.y) * s);
                float3 pv = normalize((dpy * ux.x - dpx * uy.x) * s);
                float3 n = normalize(cross(pv, t));
                float3 b = cross(n, t);

                float3 f = SAMPLE_TEXTURE2D_LOD(_LookForward, sampler_linear_clamp, i.uv, 0).xyz * 2 - 1;
                float3 u = SAMPLE_TEXTURE2D_LOD(_LookUp, sampler_linear_clamp, i.uv, 0).xyz * 2 - 1;
                float3 headForward = normalize(t * f.x + b * f.y + n * f.z);
                float3 headUp = normalize(t * u.x + b * u.y + n * u.z);
                float3 headRight = normalize(cross(headUp, headForward));

                float3 toCam = normalize(_WorldSpaceCameraPos - i.positionWS);
                float yaw = degrees(atan2(abs(dot(toCam, headRight)), dot(toCam, headForward)));
                float pitch = degrees(asin(saturate(abs(dot(toCam, headUp)))));

                return (1 - smoothstep(_MaxYaw - _Softness, _MaxYaw, yaw))
                     * (1 - smoothstep(_MaxPitch - _Softness, _MaxPitch, pitch));
            }

            half4 frag (Varyings i) : SV_Target
            {
                float fade = AngleFade(i);   // derivatives first, before any clip
                ToonClip(i.uv, i.positionCS);
                float3 color = ToonColor(i);
                if (!IsEyeFeature(i.uv)) discard;
                return half4(color, _Opacity * fade);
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
