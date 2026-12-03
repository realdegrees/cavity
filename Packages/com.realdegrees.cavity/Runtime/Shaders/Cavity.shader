Shader "Hidden/ScreenSpaceCavity"
{
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" }
        ZWrite Off ZTest Always Cull Off Blend Off

        Pass
        {
            Name "Cavity"
            Stencil
            {
                Ref 0
                ReadMask [_CavityStencilMask]
                Comp Equal
            }

            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareNormalsTexture.hlsl"

            float4 _CavityParams;   // x curvature width (pixels), y ridge, z valley, w cavity radius (m)
            float4 _CavityParams2;  // x cavity, y fade start, z fade end, w debug view
            float4x4 _CavityInvViewProj;
            float4 _CavityCamera;   // xyz camera position, w pixels per metre at one metre
            float4 _CavityForward;

            float3 PositionAt(float2 uv, out float rawDepth)
            {
                rawDepth = SampleSceneDepth(uv);
                return ComputeWorldSpacePosition(uv, rawDepth, _CavityInvViewProj);
            }

            // A normals alpha of 1 marks a pixel that should not count as surroundings (dense grass).
            bool IsIgnored(float2 uv)
            {
                return SAMPLE_TEXTURE2D_X(_CameraNormalsTexture, sampler_PointClamp, UnityStereoTransformScreenSpaceTex(uv)).a > 0.5;
            }

            bool IsSky(float rawDepth)
            {
            #if UNITY_REVERSED_Z
                return rawDepth <= 1e-6;
            #else
                return rawDepth >= 1.0 - 1e-6;
            #endif
            }

            // Pixels per metre at this distance, for turning a radius in the world into a step on screen.
            float PixelsPerMetre(float eyeDepth)
            {
                return _CavityCamera.w / max(eyeDepth, 0.01);
            }

            half4 Frag(Varyings input) : SV_Target
            {
                float2 uv = input.texcoord;
                half4 color = SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_PointClamp, uv);

                float raw;
                float3 p = PositionAt(uv, raw);
                if (IsSky(raw))
                    return color;

                float eye = dot(p - _CavityCamera.xyz, _CavityForward.xyz);
                float fade = saturate((_CavityParams2.z - eye) / max(_CavityParams2.z - _CavityParams2.y, 0.01));
                if (fade <= 0.0)
                    return color;

                float3 n = normalize(SampleSceneNormals(uv));
                float ppm = PixelsPerMetre(eye);
                float2 texel = _ScreenSize.zw;

                // Curvature: how the normals around this pixel turn toward or away from the direction they sit in, over a
                // width in pixels, so an edge reads the same near and far. Taps across a depth gap are left out.
                float curveStep = _CavityParams.x;
                float curvature = 0.0;
                float curveTaps = 0.0;
                const float2 dirs8[8] =
                {
                    float2(1, 0), float2(0.7071, 0.7071), float2(0, 1), float2(-0.7071, 0.7071),
                    float2(-1, 0), float2(-0.7071, -0.7071), float2(0, -1), float2(0.7071, -0.7071)
                };
                float gap = max(curveStep / ppm * 4.0, 0.02);
                [unroll]
                for (int i = 0; i < 8; i++)
                {
                    float2 tuv = uv + dirs8[i] * curveStep * texel;
                    float traw;
                    float3 tp = PositionAt(tuv, traw);
                    float3 offset = tp - p;
                    float dist = length(offset);
                    if (IsSky(traw) || dist > gap || dist < 1e-5 || IsIgnored(tuv))
                        continue;
                    float3 tn = normalize(SampleSceneNormals(tuv));
                    curvature += dot(tn - n, offset / dist);
                    curveTaps += 1.0;
                }
                curvature = curveTaps > 0.0 ? curvature / curveTaps : 0.0;

                // Cavity: how high the surroundings rise above this surface's plane, in twelve directions at four distances
                // out to the radius, each tap fading out with its distance so nothing switches on at a hard edge. A crease
                // beside a wall sees the wall from a few directions only, so the rise is taken as a share of all the taps
                // and weighted up; open ground sees nothing rise and stays as it is.
                float cavityStep = clamp(_CavityParams.w * ppm, 3.0, 64.0);
                float reach = _CavityParams.w * 1.5;
                float occlusion = 0.0;
                [unroll]
                for (int j = 0; j < 12; j++)
                {
                    float angle = j * (TWO_PI / 12.0);
                    float2 dir = float2(cos(angle), sin(angle));
                    [unroll]
                    for (int r = 1; r <= 4; r++)
                    {
                        float2 tuv = uv + dir * cavityStep * (r / 4.0) * texel;
                        float traw;
                        float3 tp = PositionAt(tuv, traw);
                        float3 offset = tp - p;
                        float dist = length(offset);
                        if (IsSky(traw) || IsIgnored(tuv))
                            continue;
                        float falloff = saturate(1.0 - dist / reach);
                        occlusion += saturate(dot(offset, n) / max(dist, 1e-4) - 0.1) * falloff;
                    }
                }
                occlusion = saturate(occlusion / 48.0 * 10.0);

                float ridgeTerm = saturate(curvature * 3.0) * _CavityParams.y;
                float valleyTerm = saturate(-curvature * 3.0) * _CavityParams.z * 1.2 + occlusion * _CavityParams2.x * 1.5;
                // Darkening divides, so a deep crease grows darker without ever reaching black.
                float shade = lerp(1.0, (1.0 + ridgeTerm) / (1.0 + valleyTerm), fade);

                if (_CavityParams2.w > 0.5)
                    return half4((0.5 * shade).xxx, 1.0);
                return half4(color.rgb * shade, color.a);
            }
            ENDHLSL
        }
    }
}
