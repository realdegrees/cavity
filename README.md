# Screen Space Cavity

Screen-space cavity and curvature for Unity URP. Convex edges catch light and creases darken, read from the camera's
depth and normals: edge lines keep a fixed width on screen, and creases are measured in the world, so they keep their
size as the camera moves. It brings out
relief that is already in the meshes and normal maps, and adds none of its own. No material or mesh changes.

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
"com.realdegrees.cavity": "https://github.com/realdegrees/cavity.git?path=Packages/com.realdegrees.cavity#v0.1.0"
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
| Cavity | 1 | How much deep creases darken. Darkening divides, so a crease grows darker without ever reaching black. |
| Curvature pixels | 2 | Width of the edge lines, in pixels, so edges read the same at any distance. |
| Cavity radius | 0.4 m | How far around a pixel the surroundings are checked for rising above its surface, in the world. |
| Fade start, fade end | 60 m, 150 m | The distance over which the effect fades out, so far surfaces do not turn to noise. |
| Show term | off | Draws the effect alone: mid grey where it does nothing, lighter on ridges, darker in creases. |

The renderer feature:

| Setting | Default | |
|---|---|---|
| Exclude stencil | 3 | Pixels whose stencil carries any of these bits are left alone. |

## Excluding surfaces

Dense geometry such as grass and leaves would only shimmer. Write a stencil bit from those materials and set it in
**Exclude stencil**, and the effect skips them. A normals-buffer alpha of 1 also keeps a pixel out of its neighbours'
surroundings, so dense grass does not darken what stands in it.

## License

MIT, see [LICENSE](LICENSE).
