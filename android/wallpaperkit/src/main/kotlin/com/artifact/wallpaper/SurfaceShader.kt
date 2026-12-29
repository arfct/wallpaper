package com.artifact.wallpaper

import com.artifact.wallpaper.core.WallpaperCurve
import com.artifact.wallpaper.core.WallpaperTexture

/**
 * The AGSL of a surface on a bent sheet, with a Highlight or with a light that was put somewhere, for the live
 * wallpaper: `WallpaperTexture.Painter`'s arithmetic, as the web's
 * `renderer.ts` has it in GLSL. It is written for one curve and with or
 * without a texture, so a frame has no work for what isn't there; a texture
 * alone keeps the service's shorter `TEXTURED`.
 */
internal object SurfaceShader {
    /** A pixel's most reads each way, where the pattern closes up. AGSL has no mipmaps to read instead. */
    private const val TAPS = 16

    /** What goes before the service's `GRADIENT_START`, whose `main` it adds to. */
    fun before(axis: WallpaperCurve.Axis?, textured: Boolean, put: Boolean): String = buildString {
        append(LIGHTS)
        if (put) append(LAMP)
        if (textured) append(TILE)
        if (axis != null) append(MEETS).append(spot(axis))
    }

    /** What goes between `GRADIENT_START`, where the pixel's color is `c`, and `GRADIENT_END`. */
    fun inside(axis: WallpaperCurve.Axis?, textured: Boolean, put: Boolean): String = buildString {
        append(if (axis == null) "float2 bent = float2(0.0);\n" else "float2 halves = size / 2.0;\nfloat4 on = spot(xy - halves, halves);\nfloat2 bent = on.zw;\n")
        append(if (!textured) "float3 m = float3(0.0);\n" else if (axis == null) READ_FLAT else READ_BENT)
        if (axis != null && textured) append(LEAN)
        append(LIT.replace("FACE", if (put) FACE_LAMP else FACE).replace("SHINES", if (put) "shines(calm, away)" else "boxes(calm, q) * reflected"))
    }

    private const val LIGHTS = """
        uniform shader light;
        uniform float lightSteps;
        uniform float place;
        uniform float swing;
        uniform float3 glint;
        uniform float reflected;

        float glow(float along, float across) {
            float2 d = float2((along - ${WallpaperTexture.GLOW_MIDDLE}) / ${WallpaperTexture.GLOW_ALONG}, across / ${WallpaperTexture.GLOW_ACROSS});
            float near = max(1.0 - dot(d, d), 0.0);
            return near * near;
        }

        float boxes(float2 n, float q) {
            return 1.0 - (1.0 - glow(-n.y * sign(q), n.x) * abs(q)) * (1.0 - glow(-n.x, n.y) * ${WallpaperTexture.GLOW_SIDE});
        }
    """

    /** `WallpaperTexture.Lamp`: `lamp` is where the light is, 0 to 1, and `away` how far a pixel is from it, in heights of the screen. It swings as the gradient's center moves. */
    private const val LAMP = """
        uniform float2 lamp;

        float shines(float2 n, float2 away) {
            float3 to = float3(-away, ${WallpaperTexture.LAMP_OVER});
            float3 between = to / length(to) + float3(0.0, 0.0, 1.0);
            float facing = dot(float3(n, sqrt(max(1.0 - dot(n, n), 0.0))), between) / length(between);
            return pow(max(facing, 0.0), ${WallpaperTexture.LAMP_TIGHT}) * sqrt(reflected);
        }
    """

    private const val FACE = "float face = m.x * (ux * q + ${WallpaperTexture.SIDE} + swing * (center / w - 0.5)) - m.y * sqrt(1.0 - ux * ux) * q + m.z;"

    private const val FACE_LAMP = """
        float2 away = (xy - float2(lamp.x * w + ${WallpaperTexture.LAMP_SWING} * (center - w / 2.0), lamp.y * h)) / h;
        float dims = min(length(away) / ${WallpaperTexture.LAMP_FAR}, 1.0);
        float2 rakes = clamp(away / ${WallpaperTexture.RAKE}, -1.0, 1.0);
        float face = m.z - dot(m.xy, rakes) - ${WallpaperTexture.LAMP_DIMS} * sqrt(reflected) * dims * dims * (3.0 - 2.0 * dims);
    """

    private const val TILE = """
        uniform shader tile;
        uniform float2 start;
        uniform float depth;
    """

    /** `WallpaperCurve.Bend.meets`. */
    private const val MEETS = """
        uniform float way;
        uniform float radius;
        uniform float eye;
        uniform float bow;
        uniform float level;

        float3 meets(float p) {
            float a = way * p * eye;
            float turn = asin(clamp((p / radius + a * level) / sqrt(1.0 + a * a), -1.0, 1.0)) - atan(a);
            return float3(radius * turn, 1.0 + way * radius * (level - cos(turn)) * bow, way * sin(turn));
        }
    """

    /** `WallpaperCurve.Sheet.finder`: the place on the sheet of a pixel `off` from the middle, and the sheet's lean there. */
    private fun spot(axis: WallpaperCurve.Axis): String = "float4 spot(float2 off, float2 halves) {\nfloat2 p = off / halves;\n" + when (axis) {
        WallpaperCurve.Axis.Vertical -> "float3 m = meets(p.y);\nreturn float4(off.x * m.y, m.x * halves.y, 0.0, m.z);\n"
        WallpaperCurve.Axis.Horizontal -> "float3 m = meets(p.x);\nreturn float4(m.x * halves.x, off.y * m.y, m.z, 0.0);\n"
        WallpaperCurve.Axis.Spherical -> """
            float2 s = min(p * p, 1.0);
            float r = max(sqrt(max(s.x + s.y - s.x * s.y, 0.0)), 1e-3);
            float3 m = meets(min(r, 1.0));
            return float4(off * m.x / r, m.z / r * p * sqrt(1.0 - s.yx / 2.0));
        """
        WallpaperCurve.Axis.Pillow -> """
            float3 u = meets(p.x);
            float3 v = meets(p.y);
            float2 l = float2(u.z, v.z);
            return float4(u.x * halves.x, v.x * halves.y, l * sqrt(max(1.0 - l.yx * l.yx, 0.0)) / sqrt(max(1.0 - l.x * l.x * l.y * l.y, 1e-6)));
        """
    } + "}\n"

    private const val READ_FLAT = """
        float3 m = (float3(tile.eval(xy + start).rgb) * 255.0 - 128.0) / 127.0 * depth;
    """

    /** The mean over the part of the sheet the pixel holds, as `WallpaperCurve.Reader` takes it: toward a bulge's edge that is many of the tile's pixels, and one of them would shimmer. */
    private const val READ_BENT = """
        float2 across = spot(xy + float2(0.5, 0.0) - halves, halves).xy - spot(xy - float2(0.5, 0.0) - halves, halves).xy;
        float2 down = spot(xy + float2(0.0, 0.5) - halves, halves).xy - spot(xy - float2(0.0, 0.5) - halves, halves).xy;
        float2 reads = clamp(ceil(float2(length(across), length(down)) - 0.01), 1.0, $TAPS.0);
        float3 m = float3(0.0);
        for (int j = 0; j < $TAPS; j++) {
            if (float(j) >= reads.y) break;
            for (int i = 0; i < $TAPS; i++) {
                if (float(i) >= reads.x) break;
                float2 at = on.xy + across * ((float(i) + 0.5) / reads.x - 0.5) + down * ((float(j) + 0.5) / reads.y - 0.5);
                m += float3(tile.eval(at + halves + start).rgb);
            }
        }
        m = (m / (reads.x * reads.y) * 255.0 - 128.0) / 127.0 * depth;
    """

    /** A slope is foreshortened where the sheet turns away. */
    private const val LEAN = """
        m.xy -= bent * dot(m.xy, bent) / (1.0 + sqrt(max(1.0 - dot(bent, bent), 0.0)));
    """

    /** The swing and Tilt-lighting's glint are the service's own, as in its `TEXTURED`; here the sheet's own lean catches them too. */
    private const val LIT = """
        float2 calm = m.xy * smoothstep(${WallpaperTexture.SETTLE_FROM}, ${WallpaperTexture.SETTLE_TO}, length(m.xy)) + bent;
        m.xy += bent;
        float q = clamp((t - place) / ${WallpaperTexture.RAKE}, -1.0, 1.0);
        float ux = -dx / r;
        FACE
        float2 to = glint.xy - xy;
        float far = length(to) / w;
        face += glint.z * max(1.0 - far, 0.0) * dot(m.xy, to / max(length(to), 1.0));
        face = clamp(face, -1.0, 1.0);
        if (reflected > 0.0) {
            t = clamp(t + reflected * ${WallpaperTexture.WRAP} * m.y, 0.0, 1.0);
            c = float3(ramp.eval(float2(t * steps + 0.5, 0.5)).rgb);
        }
        float3 turned = float3(light.eval(float2(t * lightSteps + 0.5, face < 0.0 ? 1.5 : 0.5)).rgb);
        c = mix(c, turned, abs(face));
        if (reflected > 0.0) c = mix(c, float3(light.eval(float2(t * lightSteps + 0.5, 0.5)).rgb), SHINES * ${WallpaperTexture.GLOW});
    """
}
