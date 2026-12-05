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

            float4 _CavityParams;   // x curvature width (pixels), y ridge, z valley, w debug view
            float4 _CavityParams2;  // x fade start, y fade end, z 1 - cos(edge angle)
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

            // Pixels per metre at this distance, for turning a step on screen into a distance in the world.
            float PixelsPerMetre(float eyeDepth)
            {
                return _CavityCamera.w / max(eyeDepth, 0.01);
            }

            // The surface's own normal at a pixel, rebuilt from the depth of its neighbours rather than read from the normals
            // buffer, so it follows the mesh and not its normal maps. Along each axis the nearer neighbour is used, so a
            // pixel at a silhouette takes its normal from its own surface.
            float3 GeometricNormal(float2 uv, float3 p)
            {
                float2 texel = _ScreenSize.zw;
                float raw;
                float3 right = PositionAt(uv + float2(texel.x, 0), raw) - p;
                float3 left = p - PositionAt(uv - float2(texel.x, 0), raw);
                float3 up = PositionAt(uv + float2(0, texel.y), raw) - p;
                float3 down = p - PositionAt(uv - float2(0, texel.y), raw);
                float3 dx = dot(right, right) < dot(left, left) ? right : left;
                float3 dy = dot(up, up) < dot(down, down) ? up : down;
                float3 n = normalize(cross(dy, dx));
                return dot(n, _CavityCamera.xyz - p) < 0.0 ? -n : n;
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
                float fade = saturate((_CavityParams2.y - eye) / max(_CavityParams2.y - _CavityParams2.x, 0.01));
                if (fade <= 0.0)
                    return color;

                float ppm = PixelsPerMetre(eye);
                float2 texel = _ScreenSize.zw;

                // Curvature: along four directions, how the surface on one side of this pixel faces away from the surface
                // on the other, a width in pixels out each way, so an edge reads the same near and far and a pixel right on an
                // edge sees both its faces. A pair across a depth gap is left out. A pair counts only where the surface bends
                // past the edge angle between its sides, easing in over that much again, and only as far as the shaded normals
                // bend there too: a smooth-shaded mesh carries continuous normals across the folds between its triangles, so a
                // low-poly limb or rock draws no line along every fold, while a hard edge or a bevel bends both.
                // An edge is a bend held in a short span. A rounded surface bends evenly, so a limb seen from afar or toward
                // its outline turns past the edge angle within a few pixels too; it is told apart by the same pair at twice
                // the width: the bend across a rounded surface grows four times over (one minus the cosine goes with the
                // square of the angle), the bend across an edge stays as it is. Both the surface and its shaded normals
                // must hold their bend, so a fold between triangles under a normal map's own relief does not count either.
                float curveStep = _CavityParams.x;
                float curvature = 0.0;
                float pairs = 0.0;
                const float2 dirs4[4] = { float2(1, 0), float2(0.7071, 0.7071), float2(0, 1), float2(-0.7071, 0.7071) };
                float gap = max(curveStep / ppm * 4.0, 0.02);
                [unroll]
                for (int i = 0; i < 4; i++)
                {
                    float2 auv = uv + dirs4[i] * curveStep * texel;
                    float2 buv = uv - dirs4[i] * curveStep * texel;
                    float araw, braw;
                    float3 pa = PositionAt(auv, araw);
                    float3 pb = PositionAt(buv, braw);
                    if (IsSky(araw) || IsSky(braw) || distance(pa, p) > gap || distance(pb, p) > gap || IsIgnored(auv) || IsIgnored(buv))
                        continue;
                    float3 na = GeometricNormal(auv, pa);
                    float3 nb = GeometricNormal(buv, pb);
                    float near = 1.0 - dot(na, nb);
                    float shadedNear = 1.0 - dot(SampleSceneNormals(auv), SampleSceneNormals(buv));
                    float bend = min(near, shadedNear);
                    float sharp = saturate((bend - _CavityParams2.z) / max(_CavityParams2.z, 1e-4));
                    if (sharp <= 0.0)
                        continue;
                    float2 awuv = uv + dirs4[i] * 2.0 * curveStep * texel;
                    float2 bwuv = uv - dirs4[i] * 2.0 * curveStep * texel;
                    float awraw, bwraw;
                    float3 paw = PositionAt(awuv, awraw);
                    float3 pbw = PositionAt(bwuv, bwraw);
                    if (IsSky(awraw) || IsSky(bwraw) || distance(paw, p) > 2.0 * gap || distance(pbw, p) > 2.0 * gap || IsIgnored(awuv) || IsIgnored(bwuv))
                        continue;
                    float wide = 1.0 - dot(GeometricNormal(awuv, paw), GeometricNormal(bwuv, pbw));
                    float shadedWide = 1.0 - dot(SampleSceneNormals(awuv), SampleSceneNormals(bwuv));
                    // Rounded: wide is four times the near bend, an even share of a quarter. Sharp: wide is the near bend.
                    float held = saturate((min(near / max(wide, 1e-5), shadedNear / max(shadedWide, 1e-5)) - 0.4) / 0.4);
                    sharp *= held;
                    float3 across = pa - pb;
                    float span = length(across);
                    if (span < 1e-5)
                        continue;
                    curvature += dot(na - nb, across / span) * sharp;
                    pairs += 1.0;
                }
                curvature = pairs > 0.0 ? curvature / pairs : 0.0;

                float ridgeTerm = saturate(curvature * 3.0) * _CavityParams.y;
                float valleyTerm = saturate(-curvature * 3.0) * _CavityParams.z * 1.2;
                // Darkening divides, so a sharp valley grows darker without ever reaching black.
                float shade = lerp(1.0, (1.0 + ridgeTerm) / (1.0 + valleyTerm), fade);

                if (_CavityParams.w > 0.5)
                    return half4((0.5 * shade).xxx, 1.0);
                return half4(color.rgb * shade, color.a);
            }
            ENDHLSL
        }
    }
}
