package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import kotlin.math.abs

class EuclidTest {
    private data class S(val step: Int, val l: Double, val c: Double, val h: Double)

    /** `families.<name>.steps.<n>.oklch` from arfct/quantum's `palette/euclid-palette.json` (cf82df3), every step of every family Euclid does not adjust by hand beyond what [Euclid] models. */
    private val published = mapOf(
        "rose" to listOf(S(50, 0.9829, 0.0076, 16.44), S(100, 0.9567, 0.0204, 16.44), S(150, 0.9302, 0.0349, 16.44), S(200, 0.9032, 0.0509, 16.44), S(250, 0.8755, 0.0687, 16.44), S(300, 0.8474, 0.0881, 16.44), S(350, 0.8186, 0.1093, 16.44), S(400, 0.7889, 0.1322, 16.44), S(450, 0.7586, 0.1569, 16.44), S(500, 0.7272, 0.1835, 16.44), S(550, 0.695, 0.2136, 16.51), S(600, 0.6617, 0.2463, 16.64), S(650, 0.6213, 0.2394, 16.82), S(700, 0.5771, 0.2218, 17.05), S(750, 0.53, 0.2025, 17.33), S(800, 0.4795, 0.1813, 17.67), S(850, 0.4243, 0.1582, 18.08), S(900, 0.3654, 0.1338, 18.56), S(950, 0.2755, 0.0991, 19.37)),
        "red" to listOf(S(50, 0.9828, 0.0072, 29.53), S(100, 0.9563, 0.0193, 29.53), S(150, 0.9295, 0.0331, 29.53), S(200, 0.9022, 0.0483, 29.53), S(250, 0.8743, 0.0651, 29.53), S(300, 0.8458, 0.0835, 29.53), S(350, 0.8166, 0.1036, 29.53), S(400, 0.7866, 0.1252, 29.53), S(450, 0.7559, 0.1485, 29.53), S(500, 0.7242, 0.1735, 29.53), S(550, 0.6916, 0.2012, 29.48), S(600, 0.6578, 0.2311, 29.37), S(650, 0.6178, 0.2258, 29.21), S(700, 0.574, 0.2096, 29.02), S(750, 0.5271, 0.1907, 28.78), S(800, 0.4768, 0.1699, 28.5), S(850, 0.422, 0.1473, 28.15), S(900, 0.3633, 0.1238, 27.75), S(950, 0.2739, 0.0908, 27.07)),
        "orange" to listOf(S(50, 0.9827, 0.0089, 47.6), S(100, 0.9562, 0.0239, 47.6), S(150, 0.9292, 0.0408, 47.6), S(200, 0.9019, 0.0595, 47.6), S(250, 0.8739, 0.0802, 47.6), S(300, 0.8455, 0.1025, 47.6), S(350, 0.8163, 0.1268, 47.6), S(400, 0.7865, 0.1528, 47.6), S(450, 0.756, 0.1806, 47.6), S(500, 0.7239, 0.2036, 47.6), S(550, 0.687, 0.1949, 47.3), S(600, 0.6485, 0.1857, 46.71), S(650, 0.6082, 0.1758, 45.91), S(700, 0.5654, 0.165, 44.88), S(750, 0.5199, 0.1531, 43.63), S(800, 0.4711, 0.1403, 42.13), S(850, 0.4177, 0.1262, 40.31), S(900, 0.3606, 0.1109, 38.18), S(950, 0.2731, 0.0886, 34.59)),
        "chartreuse" to listOf(S(50, 0.9798, 0.0306, 120.0), S(100, 0.9497, 0.0677, 120.0), S(150, 0.9193, 0.1021, 120.0), S(200, 0.8887, 0.1352, 120.0), S(250, 0.8574, 0.1677, 120.0), S(300, 0.8257, 0.1998, 120.0), S(350, 0.7942, 0.2023, 120.0), S(400, 0.7621, 0.1964, 120.0), S(450, 0.729, 0.1893, 120.0), S(500, 0.6947, 0.181, 120.0), S(550, 0.6589, 0.1744, 120.0), S(600, 0.6215, 0.1666, 120.0), S(650, 0.5824, 0.1576, 120.0), S(700, 0.5411, 0.1473, 120.0), S(750, 0.4971, 0.1356, 120.0), S(800, 0.45, 0.1226, 120.0), S(850, 0.3986, 0.1081, 120.0), S(900, 0.3436, 0.0923, 120.0), S(950, 0.2594, 0.0694, 120.0)),
        "lime" to listOf(S(50, 0.9792, 0.0314, 130.85), S(100, 0.9482, 0.0694, 130.85), S(150, 0.9171, 0.1046, 130.85), S(200, 0.8856, 0.1384, 130.85), S(250, 0.8535, 0.1717, 130.85), S(300, 0.821, 0.2045, 130.85), S(350, 0.7887, 0.2188, 130.85), S(400, 0.7567, 0.2123, 130.85), S(450, 0.7238, 0.2046, 130.85), S(500, 0.6897, 0.1956, 130.85), S(550, 0.6543, 0.1861, 130.82), S(600, 0.6173, 0.1753, 130.75), S(650, 0.5786, 0.1634, 130.66), S(700, 0.5377, 0.1503, 130.55), S(750, 0.4942, 0.1362, 130.42), S(800, 0.4475, 0.121, 130.25), S(850, 0.3965, 0.1047, 130.05), S(900, 0.342, 0.0877, 129.82), S(950, 0.2583, 0.064, 129.43)),
        "green" to listOf(S(50, 0.9795, 0.0228, 143.58), S(100, 0.9474, 0.0648, 143.58), S(150, 0.9148, 0.1071, 143.58), S(200, 0.8825, 0.1417, 143.58), S(250, 0.8495, 0.1758, 143.58), S(300, 0.816, 0.2094, 143.58), S(350, 0.7833, 0.2238, 143.58), S(400, 0.7515, 0.2171, 143.58), S(450, 0.7188, 0.2093, 143.58), S(500, 0.6849, 0.2001, 143.58), S(550, 0.6491, 0.1964, 143.71), S(600, 0.6118, 0.1917, 143.96), S(650, 0.5727, 0.1857, 144.31), S(700, 0.5315, 0.1782, 144.75), S(750, 0.4877, 0.1692, 145.28), S(800, 0.4411, 0.1558, 145.93), S(850, 0.3906, 0.1367, 146.71), S(900, 0.3367, 0.1161, 147.62), S(950, 0.2541, 0.0862, 149.16)),
        "emerald" to listOf(S(50, 0.9796, 0.0193, 162.48), S(100, 0.9476, 0.0539, 162.48), S(150, 0.9141, 0.0965, 162.48), S(200, 0.8794, 0.145, 162.48), S(250, 0.8468, 0.1689, 162.48), S(300, 0.8166, 0.1662, 162.48), S(350, 0.7856, 0.1624, 162.48), S(400, 0.7537, 0.1576, 162.48), S(450, 0.7209, 0.1519, 162.48), S(500, 0.6869, 0.1452, 162.48), S(550, 0.651, 0.1425, 162.72), S(600, 0.6137, 0.1382, 163.19), S(650, 0.5748, 0.1325, 163.82), S(700, 0.5337, 0.1252, 164.63), S(750, 0.4901, 0.1165, 165.62), S(800, 0.4435, 0.1064, 166.8), S(850, 0.3927, 0.0946, 168.24), S(900, 0.3385, 0.0815, 169.92), S(950, 0.2553, 0.062, 172.76)),
        "teal" to listOf(S(50, 0.9795, 0.02, 182.5), S(100, 0.9472, 0.0563, 182.5), S(150, 0.9133, 0.1014, 182.5), S(200, 0.879, 0.1454, 182.5), S(250, 0.8491, 0.1457, 182.5), S(300, 0.8189, 0.1434, 182.5), S(350, 0.7878, 0.1402, 182.5), S(400, 0.7559, 0.136, 182.5), S(450, 0.723, 0.1311, 182.5), S(500, 0.6889, 0.1253, 182.5), S(550, 0.6531, 0.1224, 182.76), S(600, 0.6158, 0.1183, 183.25), S(650, 0.5769, 0.1132, 183.93), S(700, 0.5358, 0.1069, 184.78), S(750, 0.4922, 0.0995, 185.83), S(800, 0.4455, 0.091, 187.09), S(850, 0.3946, 0.0811, 188.61), S(900, 0.3402, 0.0702, 190.39), S(950, 0.2568, 0.0538, 193.4)),
        "sky" to listOf(S(50, 0.9815, 0.0079, 233.02), S(100, 0.9529, 0.0211, 233.02), S(150, 0.9237, 0.0358, 233.02), S(200, 0.8939, 0.0517, 233.02), S(250, 0.8632, 0.0691, 233.02), S(300, 0.8318, 0.0875, 233.02), S(350, 0.7994, 0.1071, 233.02), S(400, 0.7661, 0.1276, 233.02), S(450, 0.732, 0.1488, 233.02), S(500, 0.6971, 0.157, 233.02), S(550, 0.6614, 0.148, 233.31), S(600, 0.6242, 0.1387, 233.87), S(650, 0.5853, 0.1288, 234.64), S(700, 0.5441, 0.1185, 235.62), S(750, 0.5002, 0.1075, 236.81), S(800, 0.4532, 0.0961, 238.25), S(850, 0.4017, 0.0841, 239.99), S(900, 0.3466, 0.0716, 242.02), S(950, 0.2621, 0.0543, 245.45)),
        "blue" to listOf(S(50, 0.9817, 0.0084, 246.0), S(100, 0.9535, 0.0225, 246.0), S(150, 0.9246, 0.0381, 246.0), S(200, 0.8952, 0.0551, 246.0), S(250, 0.865, 0.0735, 246.0), S(300, 0.8342, 0.0931, 246.0), S(350, 0.8025, 0.1138, 246.0), S(400, 0.7699, 0.1354, 246.0), S(450, 0.7367, 0.157, 246.0), S(500, 0.7024, 0.1794, 246.0), S(550, 0.6672, 0.2024, 246.24), S(600, 0.6305, 0.211, 246.7), S(650, 0.5912, 0.1972, 247.33), S(700, 0.5496, 0.1826, 248.13), S(750, 0.5054, 0.1673, 249.1), S(800, 0.458, 0.1511, 250.28), S(850, 0.4061, 0.1339, 251.7), S(900, 0.3506, 0.1159, 253.36), S(950, 0.2655, 0.0908, 256.17)),
        "cobalt" to listOf(S(50, 0.9819, 0.0077, 259.82), S(100, 0.9541, 0.0206, 259.82), S(150, 0.9258, 0.0348, 259.82), S(200, 0.8969, 0.0504, 259.82), S(250, 0.8673, 0.0671, 259.82), S(300, 0.837, 0.085, 259.82), S(350, 0.8059, 0.1039, 259.82), S(400, 0.774, 0.1236, 259.82), S(450, 0.7414, 0.1441, 259.82), S(500, 0.7077, 0.1651, 259.82), S(550, 0.6731, 0.1843, 259.97), S(600, 0.6372, 0.2031, 260.26), S(650, 0.6002, 0.2213, 260.65), S(700, 0.5615, 0.2387, 261.16), S(750, 0.5211, 0.2551, 261.77), S(800, 0.4739, 0.2422, 262.51), S(850, 0.4214, 0.222, 263.41), S(900, 0.3645, 0.1958, 264.46), S(950, 0.2736, 0.1348, 266.23)),
        "indigo" to listOf(S(50, 0.9821, 0.0076, 268.0), S(100, 0.9545, 0.0203, 268.0), S(150, 0.9264, 0.0344, 268.0), S(200, 0.8978, 0.0497, 268.0), S(250, 0.8685, 0.0663, 268.0), S(300, 0.8385, 0.0839, 268.0), S(350, 0.8078, 0.1025, 268.0), S(400, 0.7762, 0.122, 268.0), S(450, 0.744, 0.1422, 268.0), S(500, 0.7107, 0.1626, 268.0), S(550, 0.6764, 0.1825, 268.1), S(600, 0.641, 0.202, 268.29), S(650, 0.6043, 0.2212, 268.54), S(700, 0.5661, 0.2398, 268.87), S(750, 0.5261, 0.2577, 269.27), S(800, 0.4843, 0.2747, 269.75), S(850, 0.4283, 0.2387, 270.33), S(900, 0.3673, 0.1945, 271.01), S(950, 0.2756, 0.1363, 272.16)),
        "iris" to listOf(S(50, 0.9823, 0.0078, 281.02), S(100, 0.9551, 0.0208, 281.02), S(150, 0.9274, 0.0352, 281.02), S(200, 0.8993, 0.0509, 281.02), S(250, 0.8704, 0.0678, 281.02), S(300, 0.841, 0.0857, 281.02), S(350, 0.8108, 0.1046, 281.02), S(400, 0.7798, 0.1245, 281.02), S(450, 0.7481, 0.1443, 281.02), S(500, 0.7154, 0.1647, 281.02), S(550, 0.6817, 0.1863, 281.05), S(600, 0.6469, 0.2068, 281.12), S(650, 0.6108, 0.2269, 281.22), S(700, 0.5731, 0.2467, 281.34), S(750, 0.5337, 0.2659, 281.48), S(800, 0.4886, 0.267, 281.66), S(850, 0.4307, 0.2265, 281.87), S(900, 0.3695, 0.1858, 282.12), S(950, 0.2773, 0.1316, 282.54)),
        "violet" to listOf(S(50, 0.9825, 0.0082, 292.72), S(100, 0.9557, 0.0218, 292.72), S(150, 0.9284, 0.0368, 292.72), S(200, 0.9007, 0.0532, 292.72), S(250, 0.8722, 0.0708, 292.72), S(300, 0.8433, 0.0896, 292.72), S(350, 0.8135, 0.1094, 292.72), S(400, 0.7831, 0.13, 292.72), S(450, 0.7519, 0.1514, 292.72), S(500, 0.7198, 0.1735, 292.72), S(550, 0.6867, 0.1959, 292.73), S(600, 0.6525, 0.2187, 292.77), S(650, 0.6171, 0.2415, 292.81), S(700, 0.5804, 0.2643, 292.87), S(750, 0.542, 0.287, 292.94), S(800, 0.4908, 0.2603, 293.03), S(850, 0.4332, 0.2235, 293.13), S(900, 0.372, 0.1856, 293.25), S(950, 0.2796, 0.1341, 293.46)),
        "purple" to listOf(S(50, 0.9828, 0.0093, 303.9), S(100, 0.9564, 0.0247, 303.9), S(150, 0.9296, 0.0416, 303.9), S(200, 0.9023, 0.0601, 303.9), S(250, 0.8744, 0.08, 303.9), S(300, 0.8461, 0.101, 303.9), S(350, 0.817, 0.1234, 303.9), S(400, 0.7871, 0.1461, 303.9), S(450, 0.7565, 0.1689, 303.9), S(500, 0.725, 0.1929, 303.9), S(550, 0.6926, 0.2181, 303.93), S(600, 0.6594, 0.2446, 304.0), S(650, 0.625, 0.2713, 304.08), S(700, 0.589, 0.2969, 304.19), S(750, 0.5438, 0.2857, 304.33), S(800, 0.4909, 0.2516, 304.49), S(850, 0.4333, 0.2156, 304.68), S(900, 0.3722, 0.1788, 304.91), S(950, 0.2798, 0.1287, 305.3)),
        "fuchsia" to listOf(S(50, 0.9833, 0.012, 322.15), S(100, 0.9578, 0.032, 322.15), S(150, 0.932, 0.054, 322.15), S(200, 0.9059, 0.0778, 322.15), S(250, 0.8791, 0.1034, 322.15), S(300, 0.852, 0.1306, 322.15), S(350, 0.8241, 0.1592, 322.15), S(400, 0.7957, 0.1892, 322.15), S(450, 0.7666, 0.2201, 322.15), S(500, 0.7366, 0.252, 322.15), S(550, 0.7057, 0.2849, 322.25), S(600, 0.6739, 0.3189, 322.43), S(650, 0.6337, 0.3112, 322.69), S(700, 0.588, 0.2844, 323.01), S(750, 0.5393, 0.2557, 323.41), S(800, 0.4871, 0.2253, 323.88), S(850, 0.4304, 0.1932, 324.46), S(900, 0.3701, 0.1603, 325.13), S(950, 0.2784, 0.1154, 326.26)),
        "pink" to listOf(S(50, 0.983, 0.0075, 354.31), S(100, 0.9569, 0.0202, 354.31), S(150, 0.9304, 0.0346, 354.31), S(200, 0.9036, 0.0506, 354.31), S(250, 0.8761, 0.0683, 354.31), S(300, 0.8481, 0.0876, 354.31), S(350, 0.8194, 0.1088, 354.31), S(400, 0.7899, 0.1318, 354.31), S(450, 0.7597, 0.1565, 354.31), S(500, 0.7285, 0.1833, 354.31), S(550, 0.6966, 0.2152, 354.47), S(600, 0.661, 0.2311, 354.78), S(650, 0.6198, 0.2188, 355.2), S(700, 0.576, 0.2045, 355.73), S(750, 0.5293, 0.1884, 356.39), S(800, 0.4791, 0.1702, 357.17), S(850, 0.4242, 0.15, 358.13), S(900, 0.3654, 0.128, 359.24), S(950, 0.2757, 0.0961, 1.12)),
    )

    private fun turn(a: Double, b: Double) = abs(((a - b + 540.0) % 360.0) - 180.0)

    @Test
    fun aFamilysRampIsEuclidsPublishedRamp() {
        // The file rounds lightness and chroma to four places, hue to two, and the numbers the ramp is made from
        // to three or four. Measured, the worst of these 323 steps is 0.00007 of lightness, 0.0001 of chroma and
        // 0.009 degrees off; the tolerances are five times that or less.
        for ((name, steps) in published) {
            val hue = Euclid.FAMILIES.first { it.name == name }.hue
            for (s in steps) {
                val got = Euclid.step(hue, s.step)
                assertEquals(s.l, got.l, TOL_L, "$name ${s.step} lightness")
                assertEquals(s.c, got.c, TOL_C, "$name ${s.step} chroma")
                assertTrue(turn(got.h, s.h) < TOL_H, "$name ${s.step} hue ${got.h} for ${s.h}")
                assertTrue(ColorWallpaper.inGamut(got), "$name ${s.step}")
            }
        }
    }

    @Test
    fun theBellPeaksAtOneAndTheLadderRunsLightToDark() {
        assertEquals(1.0, Euclid.STEPS.maxOf { Euclid.bell(it) }, 0.002)
        assertEquals(19, Euclid.STEPS.size); assertEquals(19, Euclid.LADDER.size)
        for (i in 1 until Euclid.LADDER.size) assertTrue(Euclid.LADDER[i] < Euclid.LADDER[i - 1])
        assertEquals(ColorWallpaper.PIVOT_L, Euclid.LADDER[9], 1e-12); assertEquals(ColorWallpaper.SHADE_END_L, Euclid.LADDER[18], 1e-12)
        assertEquals(0.0, Euclid.position(500), 1e-12); assertEquals(1.0, Euclid.position(950), 1e-12); assertEquals(-1.0, Euclid.position(50), 1e-12)
    }

    @Test
    fun everyStepIsAsLuminousAsTheGrayAtItsStep() {
        for (hue in listOf(0.0, 86.0, 145.0, 200.0, 264.0, 330.0)) for ((i, step) in Euclid.STEPS.withIndex()) {
            val color = Euclid.step(hue, step)
            assertEquals(Euclid.luminance(Oklch(Euclid.LADDER[i], 0.0, 0.0)), Euclid.luminance(color), 1e-4, "$hue $step")
            assertTrue(color.c <= Euclid.cap(color.l) + 1e-9, "$hue $step")
            assertTrue(ColorWallpaper.inGamut(color), "$hue $step")
        }
    }

    @Test
    fun tintsKeepThe500sHueAndShadesBendAsEuclidBendsThem() {
        val hue = 259.82
        for (step in listOf(50, 250, 500)) assertEquals(hue, Euclid.step(hue, step).h, 1e-9)
        assertEquals(hue + ColorWallpaper.shadeBend(hue), Euclid.step(hue, 950).h, 1e-9)
        assertEquals(0.0, Euclid.bend(hue, 300), 1e-12)
    }

    @Test
    fun aHueBetweenTwoFamiliesTakesNumbersBetweenTheirs() {
        val cobalt = Euclid.FAMILIES.first { it.name == "cobalt" }; val indigo = Euclid.FAMILIES.first { it.name == "indigo" }
        val mid = Euclid.family((cobalt.hue + indigo.hue) / 2)
        assertEquals((cobalt.light + indigo.light) / 2, mid.light, 1e-9); assertEquals((cobalt.dark + indigo.dark) / 2, mid.dark, 1e-9)
        val own = Euclid.family(cobalt.hue)
        assertEquals("cobalt", own.name); assertEquals(cobalt.light, own.light, 1e-9); assertEquals(cobalt.dark, own.dark, 1e-9)
        // Round the top of the circle, pink to rose.
        val pink = Euclid.FAMILIES.last(); val rose = Euclid.FAMILIES.first()
        val over = Euclid.family(5.0)
        assertTrue(over.light > minOf(pink.light, rose.light) && over.light < maxOf(pink.light, rose.light))
        assertEquals(Euclid.family(5.0).dark, Euclid.family(365.0).dark, 1e-9)
    }

    @Test
    fun aStepIsFoundAgainFromItsColorAndOtherColorsAreOnNoRamp() {
        for (hue in listOf(29.53, 98.0, 106.0, 120.0, 143.58, 233.0, 259.82, 322.15)) for (step in listOf(50, 300, 500, 700, 950)) {
            val place = Euclid.locate(Euclid.step(hue, step))
            assertNotNull(place, "$hue $step")
            assertEquals(step, place!!.step, "$hue $step"); assertTrue(turn(hue, place.hue) < 0.05, "$hue $step found ${place.hue}")
        }
        // As the wallpaper's file keeps it: five places of lightness and chroma, three of hue.
        val kept = ColorWallpaper.read(ColorWallpaper.write(ColorWallpaper.Spec(Euclid.step(200.0, 650))))!!.first
        assertEquals(650, Euclid.locate(kept)!!.step)
        assertNull(Euclid.locate(ColorWallpaper.parse("#005493")!!))
        assertNull(Euclid.locate(ColorWallpaper.parse("#1e1e1e")!!))
        assertNull(Euclid.locate(Oklch(0.6, 0.0, 0.0)))
    }

    @Test
    fun aroundAStepIsThatRampFifteenHundredthsEachWay() {
        // Through a step of a family, the ramp around it passes through the family's other steps.
        for ((name, steps) in published) for (from in listOf(400, 500, 700)) {
            val color = Euclid.step(Euclid.FAMILIES.first { it.name == name }.hue, from)
            val around = Euclid.around(color)
            val gray = Math.cbrt(Euclid.luminance(color))
            assertEquals(gray + 0.15, Math.cbrt(Euclid.luminance(around.first())), 1e-4, name)
            assertEquals(gray - 0.15, Math.cbrt(Euclid.luminance(around.last())), 1e-4, name)
            assertEquals(color.l, around[Euclid.SIDE].l, 1e-9)
            for (s in steps) {
                val at = (gray + 0.15 - Euclid.LADDER[Euclid.STEPS.indexOf(s.step)]) / 0.3
                if (at < 0 || at > 1) continue
                val got = ColorWallpaper.color(ColorWallpaper.Spec(color, gradient = true), at)
                assertEquals(s.l, got.l, 0.003, "$name $from to ${s.step} lightness")
                assertEquals(s.c, got.c, 0.004, "$name $from to ${s.step} chroma")
                assertTrue(turn(got.h, s.h) < 0.3, "$name $from to ${s.step} hue ${got.h} for ${s.h}")
            }
        }
    }

    @Test
    fun aroundAnyColorIsInP3AndDarkensAllTheWay() {
        for (h in 0 until 360 step 30) for (l in listOf(0.0, 0.05, 0.3, 0.6, 0.9, 0.98, 1.0)) for (vivid in listOf(0.0, 0.3, 1.0)) {
            val color = ColorWallpaper.Pick(l, vivid, h.toDouble()).color
            val around = Euclid.around(color)
            for ((a, b) in around.zipWithNext()) assertTrue(Euclid.luminance(b) <= Euclid.luminance(a) + 1e-4, "$h $l $vivid")
            for (c in around) { assertTrue(ColorWallpaper.inGamut(c), "$h $l $vivid $c"); if (vivid == 0.0) assertEquals(0.0, c.c, 1e-9) }
        }
    }

    private companion object {
        const val TOL_L = 0.0005
        const val TOL_C = 0.0005
        const val TOL_H = 0.02
    }
}
