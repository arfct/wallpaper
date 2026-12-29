import Dispatch

/// Softens the photo seen through a texture, as `web/src/core/blur.ts` does;
/// `web/test/glass.json` holds the two to the same pictures.
enum WallpaperBlur {
    /// A photo, with one pixel for each `shrunk` by `shrunk` of the one it was made from.
    struct Soft {
        let px: [UInt8]
        let w: Int
        let h: Int
        let shrunk: Int
    }

    /// The least a blur is, in the pixels it is done at. One wider is done at fewer pixels, which none can see and which are quicker to bend.
    private static let least = 0.9
    /// Lines blurred at a time, which share their room and are written side by side.
    private static let band = 16

    /// `photo` blurred by `across` and `down`, each a Gaussian's standard deviation in its pixels. Past its edges it turns back.
    static func soften(_ photo: [UInt8], width w: Int, height h: Int, across: Double, down: Double) -> Soft {
        let k = max(Int(min(across, down) / least), 1)
        let small = k > 1 ? shrink(photo, width: w, height: h, by: k) : Soft(px: photo, w: w, h: h, shrunk: 1)
        // Taking the mean of k pixels and reading between the results blur it a little already.
        func left(_ s: Double) -> Double { max(s * s - Double(k * k - 1) / 4, 0) / Double(k * k) }
        let turned = lines(small.px, width: small.w, height: small.h, variance: left(across))
        return Soft(px: lines(turned, width: small.h, height: small.w, variance: left(down)), w: small.w, h: small.h, shrunk: k)
    }

    @inline(__always)
    private static func byte(_ v: Double) -> UInt8 { UInt8(min(max(v.rounded(.toNearestOrEven), 0), 255)) }

    /// The mean of each `k` by `k` pixels, or of those there are at the far edges.
    private static func shrink(_ photo: [UInt8], width w: Int, height h: Int, by k: Int) -> Soft {
        let (sw, sh) = ((w + k - 1) / k, (h + k - 1) / k)
        let px: [UInt8] = photo.withUnsafeBufferPointer { photo in
            nonisolated(unsafe) let photo = photo
            return WallpaperCurve.filled(sw * sh * 4, rows: sh) { y, out in
                let to = min((y + 1) * k, h)
                for x in 0..<sw {
                    let end = min((x + 1) * k, w)
                    var sum = SIMD3<Int32>()
                    for j in y * k..<to {
                        for i in x * k..<end {
                            let p = (j * w + i) * 4
                            sum &+= SIMD3(Int32(photo[p]), Int32(photo[p + 1]), Int32(photo[p + 2]))
                        }
                    }
                    let count = Double((to - y * k) * (end - x * k))
                    for c in 0..<3 { out[x * 4 + c] = byte(Double(sum[c]) / count) }
                    out[x * 4 + 3] = 255
                }
            }
        }
        return Soft(px: px, w: sw, h: sh, shrunk: k)
    }

    /// Each line blurred by three boxes, together near a Gaussian of `variance`. The picture comes out turned, its lines as columns, so doing it twice blurs both ways.
    private static func lines(_ px: [UInt8], width w: Int, height h: Int, variance: Double) -> [UInt8] {
        let v = variance / 3
        // Each box is whole for r pixels either side, and the next one out counts for a part, so any width can be had.
        let r = Int(((1 + 12 * v).squareRoot() - 1) / 2)
        let part = Double(2 * r + 1) * (v - Double(r * (r + 1)) / 3) / (2 * (Double((r + 1) * (r + 1)) - v))
        let share = 1 / (Double(2 * r + 1) + 2 * part)
        let step = r + 1
        let long = w + 6 * step
        // Where on the line each place is, turning back at its ends.
        let from = (0..<long).map { i in
            let at = ((i - 3 * step) % (2 * w) + 2 * w) % (2 * w)
            return (at < w ? at : 2 * w - 1 - at) * 4
        }
        let stop = WallpaperStop.current
        return [UInt8](unsafeUninitializedCapacity: w * h * 4) { out, made in
            out.initialize(repeating: 255)
            nonisolated(unsafe) let out = out.baseAddress!
            px.withUnsafeBufferPointer { px in
                nonisolated(unsafe) let px = px
                DispatchQueue.concurrentPerform(iterations: (h + band - 1) / band) { at in
                    if stop?.isStopped == true { return }
                    withUnsafeTemporaryAllocation(of: SIMD3<Double>.self, capacity: long * 2) { room in
                        var (a, b) = (room.baseAddress!, room.baseAddress! + long)
                        for y in at * band..<min((at + 1) * band, h) {
                            for i in 0..<long {
                                let p = y * w * 4 + from[i]
                                a[i] = SIMD3(Double(px[p]), Double(px[p + 1]), Double(px[p + 2]))
                            }
                            for pass in 1...3 {
                                let first = pass * step
                                var sum = SIMD3<Double>()
                                for i in first - r..<first + r { sum += a[i] }
                                for i in first..<long - first {
                                    sum += a[i + r]
                                    b[i] = (sum + part * (a[i - step] + a[i + step])) * share
                                    sum -= a[i - r]
                                }
                                swap(&a, &b)
                            }
                            for x in 0..<w {
                                let (v, o) = (a[x + 3 * step], (x * h + y) * 4)
                                for c in 0..<3 { out[o + c] = byte(v[c]) }
                            }
                        }
                    }
                }
            }
            made = w * h * 4
        }
    }
}
