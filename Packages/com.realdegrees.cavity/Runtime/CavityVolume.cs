using System;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace Cavity
{
    /// <summary>
    /// The look of the screen-space cavity, blended by volumes like any post effect. Intensity 0 turns it off.
    /// </summary>
    [Serializable, VolumeComponentMenu("Post-processing/Screen Space Cavity")]
    [SupportedOnRenderPipeline(typeof(UniversalRenderPipelineAsset))]
    public sealed class CavityVolume : VolumeComponent
    {
        [Tooltip("Scales the whole effect; 0 turns it off.")]
        public ClampedFloatParameter intensity = new(1f, 0f, 2f);

        [Tooltip("How much convex edges lighten.")]
        public ClampedFloatParameter ridge = new(1f, 0f, 3f);

        [Tooltip("How much concave edges darken.")]
        public ClampedFloatParameter valley = new(1f, 0f, 3f);

        [Tooltip("Width of the edge lines, in pixels: edges read the same at any distance.")]
        public ClampedFloatParameter curvaturePixels = new(2f, 1f, 8f);

        [Tooltip("How sharply the surface must bend to count as an edge, in degrees. The surface and its shaded normals " +
                 "must both bend this far, and hold that bend in a short span, so neither the folds between the triangles of a " +
                 "smooth-shaded mesh nor a rounded surface such as a limb ever count.")]
        public ClampedFloatParameter edgeAngle = new(25f, 0f, 90f);

        [Tooltip("Distance from the camera where the effect starts to fade, in metres.")]
        public MinFloatParameter fadeStart = new(60f, 0f);

        [Tooltip("Distance from the camera where the effect is gone, in metres.")]
        public MinFloatParameter fadeEnd = new(150f, 0f);

        [Tooltip("Draws the effect alone: mid grey where it does nothing.")]
        public BoolParameter showTerm = new(false);

        public bool IsActive() => intensity.value > 0f;
    }
}
