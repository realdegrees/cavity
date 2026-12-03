using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.RenderGraphModule.Util;
using UnityEngine.Rendering.Universal;

namespace Cavity
{
    /// <summary>
    /// Screen-space cavity after the opaques: a convex edge catches light and a concave one darkens, measured on the
    /// meshes' own shape, rebuilt from the camera's depth, so the edges of the geometry show and normal-map detail does not.
    /// Pixels whose stencil carries any bit of <see cref="excludeStencil"/> are left alone (dense foliage would only
    /// shimmer). It amplifies edges that are already in the geometry; it adds none of its own. Its look comes from the
    /// <see cref="CavityVolume"/> on the camera's volume stack.
    /// </summary>
    [DisallowMultipleRendererFeature("Screen Space Cavity")]
    public sealed class CavityRendererFeature : ScriptableRendererFeature
    {
        const string ShaderName = "Hidden/ScreenSpaceCavity";

        [SerializeField, Tooltip("Hidden/ScreenSpaceCavity. Kept as a reference so builds include it.")]
        Shader shader;

        [SerializeField, Range(0, 255), Tooltip("Stencil bits that exclude a pixel.")]
        int excludeStencil = 3;

        Material _material;
        CavityPass _pass;

        public override void Create()
        {
            if (_material != null) CoreUtils.Destroy(_material);
            _material = null;
            _pass = null;
            if (shader == null) shader = Shader.Find(ShaderName);
            if (shader == null) return;
            _material = CoreUtils.CreateEngineMaterial(shader);
            _pass = new CavityPass(_material) { renderPassEvent = RenderPassEvent.AfterRenderingOpaques };
        }

        public override void AddRenderPasses(ScriptableRenderer renderer, ref RenderingData renderingData)
        {
            if (_pass == null) return;
            var volume = VolumeManager.instance.stack.GetComponent<CavityVolume>();
            if (volume == null || !volume.IsActive()) return;
            ref CameraData cameraData = ref renderingData.cameraData;
            if (cameraData.cameraType != CameraType.Game && cameraData.cameraType != CameraType.SceneView) return;
            if (cameraData.renderType != CameraRenderType.Base) return;

            float k = volume.intensity.value;
            float fadeStart = volume.fadeStart.value;
            _material.SetVector(ParamsId, new Vector4(volume.curvaturePixels.value, volume.ridge.value * k, volume.valley.value * k,
                volume.showTerm.value ? 1f : 0f));
            _material.SetVector(Params2Id, new Vector4(fadeStart, Mathf.Max(volume.fadeEnd.value, fadeStart + 0.01f),
                1f - Mathf.Cos(volume.edgeAngle.value * Mathf.Deg2Rad), 0f));
            _material.SetInt(StencilMaskId, excludeStencil);
            renderer.EnqueuePass(_pass);
        }

        protected override void Dispose(bool disposing)
        {
            if (_material != null) CoreUtils.Destroy(_material);
            _material = null;
            _pass = null;
        }

#if UNITY_EDITOR
        void Reset() => shader = Shader.Find(ShaderName);
        void OnValidate() { if (shader == null) shader = Shader.Find(ShaderName); }
#endif

        static readonly int ParamsId = Shader.PropertyToID("_CavityParams");
        static readonly int Params2Id = Shader.PropertyToID("_CavityParams2");
        static readonly int StencilMaskId = Shader.PropertyToID("_CavityStencilMask");

        sealed class CavityPass : ScriptableRenderPass
        {
            readonly Material _material;

            public CavityPass(Material material)
            {
                _material = material;
                profilingSampler = new ProfilingSampler("Screen Space Cavity");
                ConfigureInput(ScriptableRenderPassInput.Depth | ScriptableRenderPassInput.Normal);
            }

            sealed class PassData
            {
                public Material material;
                public TextureHandle color;
            }

            static readonly int InvViewProjId = Shader.PropertyToID("_CavityInvViewProj");
            static readonly int CameraId = Shader.PropertyToID("_CavityCamera");
            static readonly int ForwardId = Shader.PropertyToID("_CavityForward");

            public override void RecordRenderGraph(RenderGraph renderGraph, ContextContainer frameData)
            {
                UniversalResourceData resources = frameData.Get<UniversalResourceData>();
                if (resources.isActiveTargetBackBuffer || !resources.activeColorTexture.IsValid()) return;

                // The shader measures in the world, so it gets the camera's own matrices rather than whatever a full-screen
                // pass leaves in the globals.
                UniversalCameraData camera = frameData.Get<UniversalCameraData>();
                Matrix4x4 view = camera.GetViewMatrix();
                Matrix4x4 projection = camera.GetProjectionMatrix();
                _material.SetMatrix(InvViewProjId, (GL.GetGPUProjectionMatrix(projection, true) * view).inverse);
                Matrix4x4 toWorld = view.inverse;
                Vector3 forward = -(Vector3)toWorld.GetColumn(2);
                _material.SetVector(CameraId, new Vector4(toWorld.m03, toWorld.m13, toWorld.m23, camera.scaledHeight * 0.5f * projection.m11));
                _material.SetVector(ForwardId, forward.normalized);

                TextureDesc desc = renderGraph.GetTextureDesc(resources.activeColorTexture);
                desc.name = "Cavity Color";
                desc.msaaSamples = MSAASamples.None;
                desc.bindTextureMS = false;
                desc.clearBuffer = false;
                desc.filterMode = FilterMode.Point;
                desc.useMipMap = false;
                TextureHandle copy = renderGraph.CreateTexture(desc);
                renderGraph.AddBlitPass(resources.activeColorTexture, copy, Vector2.one, Vector2.zero, passName: "Cavity Copy");

                using IRasterRenderGraphBuilder builder =
                    renderGraph.AddRasterRenderPass("Screen Space Cavity", out PassData data, profilingSampler);
                data.material = _material;
                data.color = copy;
                builder.UseTexture(copy);
                builder.UseTexture(resources.cameraDepthTexture);
                builder.UseTexture(resources.cameraNormalsTexture);
                builder.SetRenderAttachment(resources.activeColorTexture, 0, AccessFlags.Write);
                builder.SetRenderAttachmentDepth(resources.activeDepthTexture, AccessFlags.Read);
                builder.SetRenderFunc(static (PassData d, RasterGraphContext context) =>
                    Blitter.BlitTexture(context.cmd, d.color, new Vector4(1, 1, 0, 0), d.material, 0));
            }
        }
    }
}
