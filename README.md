# Screen Space Cavity

Screen-space cavity for Unity URP. Convex edges of the geometry catch light and concave ones darken, the way a viewport
cavity shades a sculpt. The edges are read from the meshes' own shape, rebuilt from the camera's depth, so normal-map
detail stays as it is and only real edges show; the lines keep a fixed width on screen at any distance. It brings out
edges that are already in the meshes and adds none of its own. No material or mesh changes.

![Cavity off and on across a divider, on a rock cluster on sand, grass and dirt](docs/images/cavity.gif)

## Contents

- [Requirements](#requirements)
- [Install](#install)
- [Setup](#setup)
- [Settings](#settings)
- [Excluding surfaces](#excluding-surfaces)
- [License](#license)

## Requirements

- Unity 6000.3 or later, URP 17.3 or later (Render Graph).
- The renderer's depth and normals, which the feature requests itself.

## Install

Add to `Packages/manifest.json`:

```json
"com.realdegrees.cavity": "https://github.com/realdegrees/cavity.git?path=Packages/com.realdegrees.cavity#v0.2.0"
```

## Setup

1. Add the **Screen Space Cavity** renderer feature to your URP renderer.
2. Tune it with the **Post-processing ▸ Screen Space Cavity** volume override. Without one it runs at intensity 1;
   intensity 0 turns it off.

It draws for game and scene view cameras, on base cameras only.

## Settings

The volume override:

| Setting | Default | |
|---|---|---|
| Intensity | 1 | Scales the whole effect; 0 turns it off. |
| Ridge | 1 | How much convex edges lighten. |
| Valley | 1 | How much concave edges darken. |
| Curvature pixels | 2 | Width of the edge lines, in pixels, so edges read the same at any distance. |
| Edge angle | 25° | How sharply the surface must bend to count as an edge. The surface and its shaded normals must both bend this far, so the folds between the triangles of a smooth-shaded mesh never count however low-poly it is. Only a bend held in a short span is an edge: a rounded surface (a limb, a column) never draws a line, however small it is on screen or however steeply it is seen. Lower it to bring out softer edges. |
| Fade start, fade end | 60 m, 150 m | The distance over which the effect fades out, so far surfaces do not turn to noise. |
| Show term | off | Draws the effect alone: mid grey where it does nothing, lighter on ridges, darker in valleys. |

The renderer feature:

| Setting | Default | |
|---|---|---|
| Exclude stencil | 3 | Pixels whose stencil carries any of these bits are left alone. |

## Excluding surfaces

Dense geometry such as grass and leaves would only shimmer. Write a stencil bit from those materials and set it in
**Exclude stencil**, and the effect skips them. A normals-buffer alpha of 1 also keeps a pixel out of its neighbours'
edges, so dense grass draws no edges onto what stands in it.

## License

MIT, see [LICENSE](LICENSE).
