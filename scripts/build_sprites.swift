import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct RGBA: Equatable {
    var r: UInt8, g: UInt8, b: UInt8, a: UInt8
    static let clear = RGBA(r: 0, g: 0, b: 0, a: 0)
    static let outline = RGBA(r: 18, g: 18, b: 24, a: 255)
    var lum: Double { 0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b) }
    var maxC: Int { max(Int(r), max(Int(g), Int(b))) }
    var minC: Int { min(Int(r), min(Int(g), Int(b))) }
    var chroma: Int { maxC - minC }
}

func loadImage(path: String) -> (w: Int, h: Int, data: [UInt8]) {
    let url = URL(fileURLWithPath: path)
    let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
    let w = img.width, h = img.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    return (w, h, data)
}

func savePNG(grid: [[RGBA]], scale: Int, path: String) {
    let gh = grid.count, gw = grid[0].count
    let w = gw * scale, h = gh * scale
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    for gy in 0..<gh {
        for gx in 0..<gw {
            let p = grid[gy][gx]
            let af = Double(p.a) / 255.0
            let pr = UInt8(round(Double(p.r) * af))
            let pg = UInt8(round(Double(p.g) * af))
            let pb = UInt8(round(Double(p.b) * af))
            for sy in 0..<scale {
                for sx in 0..<scale {
                    let i = ((gy * scale + sy) * w + (gx * scale + sx)) * 4
                    buf[i] = pr; buf[i+1] = pg; buf[i+2] = pb; buf[i+3] = p.a
                }
            }
        }
    }
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let cgImg = ctx.makeImage()!
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, cgImg, nil)
    CGImageDestinationFinalize(dest)
}

func fitAxis(diffs: [Double], minStep: Double, maxStep: Double) -> (step: Double, off: Double) {
    let n = diffs.count
    var bestScore = -1.0, bestStep = minStep, bestOff = 0.0
    var step = minStep
    while step <= maxStep {
        for oi in 0..<max(1, Int(step)) {
            let off = Double(oi)
            var score = 0.0, pos = off
            while pos < Double(n - 1) {
                let idx = Int(round(pos))
                if idx >= 0 && idx < n {
                    score += diffs[idx]
                    if idx > 0 { score += 0.35 * diffs[idx - 1] }
                    if idx + 1 < n { score += 0.35 * diffs[idx + 1] }
                }
                pos += step
            }
            if score > bestScore { bestScore = score; bestStep = step; bestOff = off }
        }
        step += 0.05
    }
    return (bestStep, bestOff)
}

// Extract raw trimmed logical pixel grid (centered horizontally on 36x38 canvas, aligned cleanly to bottom!)
func extractCroppedGrid(path: String) -> (grid: [[RGBA]], bw: Int, bh: Int) {
    let (w, h, data) = loadImage(path: path)
    var colDiff = [Double](repeating: 0, count: w)
    var rowDiff = [Double](repeating: 0, count: h)
    for y in stride(from: 20, to: h - 20, by: 2) {
        for x in 20..<(w - 20) {
            let i1 = (y * w + x) * 4, i0 = (y * w + x - 1) * 4
            colDiff[x] += Double(abs(Int(data[i1]) - Int(data[i0])) + abs(Int(data[i1+1]) - Int(data[i0+1])) + abs(Int(data[i1+2]) - Int(data[i0+2])))
        }
    }
    for x in stride(from: 20, to: w - 20, by: 2) {
        for y in 20..<(h - 20) {
            let i1 = (y * w + x) * 4, i0 = ((y - 1) * w + x) * 4
            rowDiff[y] += Double(abs(Int(data[i1]) - Int(data[i0])) + abs(Int(data[i1+1]) - Int(data[i0+1])) + abs(Int(data[i1+2]) - Int(data[i0+2])))
        }
    }
    let scale = Double(w) / 2048.0
    let (sx, ox) = fitAxis(diffs: colDiff, minStep: 46.0 * scale, maxStep: 56.0 * scale)
    let (sy, oy) = fitAxis(diffs: rowDiff, minStep: 46.0 * scale, maxStep: 56.0 * scale)
    let cols = Int((Double(w) - ox) / sx)
    let rows = Int((Double(h) - oy) / sy)

    var raw = Array(repeating: Array(repeating: RGBA(r: 255, g: 255, b: 255, a: 255), count: cols), count: rows)
    for gy in 0..<rows {
        let cy0 = Int(oy + (Double(gy) + 0.30) * sy), cy1 = Int(oy + (Double(gy) + 0.70) * sy)
        for gx in 0..<cols {
            let cx0 = Int(ox + (Double(gx) + 0.30) * sx), cx1 = Int(ox + (Double(gx) + 0.70) * sx)
            var rs = [UInt8](), gs = [UInt8](), bs = [UInt8]()
            for y in max(0, cy0)..<min(h, max(cy0 + 1, cy1)) {
                for x in max(0, cx0)..<min(w, max(cx0 + 1, cx1)) {
                    let i = (y * w + x) * 4
                    rs.append(data[i]); gs.append(data[i+1]); bs.append(data[i+2])
                }
            }
            rs.sort(); gs.sort(); bs.sort()
            let m = rs.count / 2
            raw[gy][gx] = RGBA(r: rs[m], g: gs[m], b: bs[m], a: 255)
        }
    }

    var minX = cols, maxX = 0, minY = rows, maxY = 0
    for y in 0..<rows {
        for x in 0..<cols {
            let p = raw[y][x]
            if p.lum < 240 && !(p.r > 235 && p.g > 230 && p.b > 170) {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
    }
    let bw = maxX - minX + 1, bh = maxY - minY + 1
    var cropped = Array(repeating: Array(repeating: RGBA(r: 255, g: 255, b: 255, a: 255), count: bw), count: bh)
    for y in 0..<bh {
        for x in 0..<bw {
            cropped[y][x] = raw[minY + y][minX + x]
        }
    }
    return (cropped, bw, bh)
}

func classifyRainbow(_ p: RGBA) -> Int? {
    if p.lum > 240 && p.chroma < 30 { return nil }
    if p.r > 225 && p.g > 215 && p.b > 130 { return nil } // reject pale yellow blur
    if p.chroma < 55 { return nil }
    if Int(p.b) > 165 && Int(p.g) > 155 && Int(p.r) < 135 { return 3 } // cyan
    if Int(p.b) > 155 && Int(p.r) > 105 && Int(p.g) < 165 { return 2 } // purple
    if Int(p.r) > 195 && Int(p.g) > 180 && Int(p.b) < 135 { return 0 } // yellow
    if Int(p.r) > 185 && Int(p.g) <= 180 && Int(p.b) < 115 { return 1 } // orange
    return nil
}

let rainbowPalette: [RGBA] = [
    RGBA(r: 255, g: 230, b: 28, a: 255),  // yellow
    RGBA(r: 255, g: 108, b: 0, a: 255),   // orange
    RGBA(r: 168, g: 88, b: 248, a: 255),  // purple
    RGBA(r: 0, g: 224, b: 255, a: 255),   // cyan
]

let projectRoot = FileManager.default.currentDirectoryPath
let rawDir = "\(projectRoot)/raw"
let outRoot = "\(projectRoot)/assets/cats"
let skinIds = ["white", "orange", "calico", "black"]
let states = ["idle", "blink", "sleep", "happy", "error", "work", "work_alt", "work_blink"]

let W = 36, H = 38
var allSprites = [String: [String: [[RGBA]]]]()

for skinId in skinIds {
    let (cropped, bw, bh) = extractCroppedGrid(path: "\(rawDir)/\(skinId).jpg")

    // Build per-cat flood-fill barrier mask AND crisp outline mask in cropped coordinates
    var cOutline = Array(repeating: Array(repeating: false, count: bw), count: bh)
    var cBarrier = Array(repeating: Array(repeating: false, count: bw), count: bh)
    for y in 0..<bh {
        for x in 0..<bw {
            let p = cropped[y][x]
            switch skinId {
            case "white":
                if p.lum < 85 && p.chroma < 45 { cOutline[y][x] = true; cBarrier[y][x] = true }
            case "orange":
                if p.lum < 58 && p.chroma < 50 { cOutline[y][x] = true; cBarrier[y][x] = true }
            case "calico":
                if p.r < 38 && p.g < 38 && p.b < 38 { cOutline[y][x] = true; cBarrier[y][x] = true }
            case "black":
                // Any dark charcoal fur or black outline blocks exterior flood-fill (zero leaks!),
                // while only pure black outline pixels snap to #121218 so charcoal fur stays intact.
                if p.lum < 78 && p.chroma < 32 { cBarrier[y][x] = true }
                if p.r < 27 && p.g < 27 && p.b < 32 { cOutline[y][x] = true }
            default:
                break
            }
        }
    }

    // Close the 4 known 1px anti-aliased spots on the shared upper-body contour
    for (x, y) in [(11, 3), (6, 15), (5, 17), (3, 24)] {
        if y < bh && x < bw { cOutline[y][x] = true; cBarrier[y][x] = true }
    }
    // Per-cat exact 1px anti-aliased arch/corner closures verified from ASCII maps
    switch skinId {
    case "white":
        for (x, y) in [(8, 26), (7, 33)] { cOutline[y][x] = true; cBarrier[y][x] = true }
    case "orange":
        for (x, y) in [(9, 26), (3, 32)] { cOutline[y][x] = true; cBarrier[y][x] = true }
    case "calico":
        for (x, y) in [(10, 26)] { cOutline[y][x] = true; cBarrier[y][x] = true }
    case "black":
        for (x, y) in [(8, 25), (16, 5)] { cOutline[y][x] = true; cBarrier[y][x] = true }
    default:
        break
    }

    // Find lowest black outline row so every cat's flat 4 paws land on the EXACT same ground line y = 35!
    var maxOutlineY = 0
    for y in 0..<bh {
        for x in 0..<bw where cOutline[y][x] {
            maxOutlineY = max(maxOutlineY, y)
        }
    }
    let padX = (W - bw) / 2 // 31 wide -> padX = 2 (centered cleanly!)
    let targetGroundY = 35  // Bottom black outline of paws lands dead-on y=35 (leaving y=36..37 for rainbow rim!)
    let padY = targetGroundY - maxOutlineY

    var norm = Array(repeating: Array(repeating: RGBA(r: 255, g: 255, b: 255, a: 255), count: W), count: H)
    var outlineMask = Array(repeating: Array(repeating: false, count: W), count: H)
    var barrierMask = Array(repeating: Array(repeating: false, count: W), count: H)
    for y in 0..<bh {
        for x in 0..<bw {
            let ty = y + padY, tx = x + padX
            if ty >= 0 && ty < H && tx >= 0 && tx < W {
                norm[ty][tx] = cropped[y][x]
                outlineMask[ty][tx] = cOutline[y][x]
                barrierMask[ty][tx] = cBarrier[y][x]
            }
        }
    }

    // 4-connected flood fill from outside border stopping strictly at closed barrierMask
    var outside = Array(repeating: Array(repeating: false, count: W), count: H)
    var q: [(Int, Int)] = []
    for x in 0..<W {
        if !barrierMask[0][x] { outside[0][x] = true; q.append((x, 0)) }
        if !barrierMask[H - 1][x] { outside[H - 1][x] = true; q.append((x, H - 1)) }
    }
    for y in 0..<H {
        if !barrierMask[y][0] && !outside[y][0] { outside[y][0] = true; q.append((0, y)) }
        if !barrierMask[y][W - 1] && !outside[y][W - 1] { outside[y][W - 1] = true; q.append((W - 1, y)) }
    }
    var head = 0
    let dirs4 = [(1,0),(-1,0),(0,1),(0,-1)]
    while head < q.count {
        let (x, y) = q[head]; head += 1
        for (dx, dy) in dirs4 {
            let nx = x + dx, ny = y + dy
            if nx >= 0 && nx < W && ny >= 0 && ny < H && !outside[ny][nx] && !barrierMask[ny][nx] {
                outside[ny][nx] = true
                q.append((nx, ny))
            }
        }
    }

    let enclosed = (0..<H).reduce(0) { acc, y in acc + (0..<W).filter { !outside[y][$0] }.count }
    print("\(skinId): bw=\(bw) bh=\(bh) maxOutlineY=\(maxOutlineY) pad=(\(padX),\(padY)) enclosed=\(enclosed)")

    // Distance to cat for crisp 1-2px hard-edge rainbow border
    var distToCat = Array(repeating: Array(repeating: 99, count: W), count: H)
    var dq: [(Int, Int)] = []
    for y in 0..<H {
        for x in 0..<W where !outside[y][x] {
            distToCat[y][x] = 0
            dq.append((x, y))
        }
    }
    var dhead = 0
    while dhead < dq.count {
        let (x, y) = dq[dhead]; dhead += 1
        let nd = distToCat[y][x] + 1
        if nd > 3 { continue }
        for dy in -1...1 {
            for dx in -1...1 where !(dx == 0 && dy == 0) {
                let nx = x + dx, ny = y + dy
                if nx >= 0 && nx < W && ny >= 0 && ny < H && distToCat[ny][nx] > nd {
                    distToCat[ny][nx] = nd
                    dq.append((nx, ny))
                }
            }
        }
    }

    var rainbowClass = Array(repeating: Array(repeating: -1, count: W), count: H)
    for y in 0..<H {
        for x in 0..<W {
            if outside[y][x] && distToCat[y][x] >= 1 && distToCat[y][x] <= 2 {
                if let c = classifyRainbow(norm[y][x]) {
                    if distToCat[y][x] == 1 || norm[y][x].chroma > 110 {
                        rainbowClass[y][x] = c
                    }
                }
            }
        }
    }

    // 1. Base idle sprite (no rainbow)
    var idle = Array(repeating: Array(repeating: RGBA.clear, count: W), count: H)
    for y in 0..<H {
        for x in 0..<W where !outside[y][x] {
            idle[y][x] = outlineMask[y][x] ? RGBA.outline : norm[y][x]
        }
    }

    // Detect exact eyes inside face box (relative to padX, padY)
    let fxMin = padX + 18, fxMax = padX + 27
    let fyMin = padY + 12, fyMax = padY + 17
    var skinEyes: [(Int, Int)] = []
    for y in max(0, fyMin)...min(H - 1, fyMax) {
        for x in max(0, fxMin)...min(W - 1, fxMax) {
            if outside[y][x] || outlineMask[y][x] { continue }
            let p = idle[y][x]
            switch skinId {
            case "white":
                if Int(p.b) - Int(p.r) > 35 { skinEyes.append((x, y)) }
            case "orange":
                if Int(p.g) > Int(p.r) + 10 && Int(p.g) > 110 { skinEyes.append((x, y)) }
            case "calico":
                if Int(p.r) > 150 && Int(p.g) > 120 && Int(p.b) < 85 &&
                   (x == padX + 20 || x == padX + 21 || x == padX + 24 || x == padX + 25) &&
                   (y >= padY + 13 && y <= padY + 15) {
                    skinEyes.append((x, y))
                }
            case "black":
                if Int(p.r) > 140 && Int(p.g) > 110 && Int(p.b) < 90 { skinEyes.append((x, y)) }
            default:
                break
            }
        }
    }
    print("  \(skinId) eyes: \(skinEyes)")

    let eyeSet = Set(skinEyes.map { $0.1 * 100 + $0.0 })
    let midEyeX = padX + 23
    let leftXs = skinEyes.filter { $0.0 < midEyeX }.map { $0.0 }
    let rightXs = skinEyes.filter { $0.0 >= midEyeX }.map { $0.0 }
    let leftCenterX = leftXs.isEmpty ? padX + 20 : (leftXs.min()! + leftXs.max()!) / 2
    let rightCenterX = rightXs.isEmpty ? padX + 25 : (rightXs.min()! + rightXs.max()!) / 2
    let eyeMinY = skinEyes.map { $0.1 }.min() ?? (padY + 13)
    let eyeMaxY = skinEyes.map { $0.1 }.max() ?? (padY + 15)

    func sampleFaceColor(x: Int, y: Int) -> RGBA {
        for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1), (-2, 0), (2, 0), (0, -2)] {
            let nx = x + dx, ny = y + dy
            if nx >= 0 && nx < W && ny >= 0 && ny < H && !outlineMask[ny][nx] && !outside[ny][nx] && !eyeSet.contains(ny * 100 + nx) {
                return idle[ny][nx]
            }
        }
        return idle[y][max(0, x - 1)]
    }

    func eyelidColorAt(x: Int, y: Int) -> RGBA {
        let bg = sampleFaceColor(x: x, y: y)
        return bg.lum < 95 ? RGBA(r: 245, g: 205, b: 105, a: 255) : RGBA(r: 28, g: 28, b: 36, a: 255)
    }

    // 2. Blink sprite
    var blink = idle
    for (ex, ey) in skinEyes {
        blink[ey][ex] = sampleFaceColor(x: ex, y: ey)
    }
    let lidY = eyeMaxY
    let leftLidCol = eyelidColorAt(x: leftCenterX, y: lidY)
    let rightLidCol = eyelidColorAt(x: rightCenterX, y: lidY)
    for dx in 0...1 {
        if leftCenterX + dx < W && !outlineMask[lidY][leftCenterX + dx] { blink[lidY][leftCenterX + dx] = leftLidCol }
        if rightCenterX + dx < W && !outlineMask[lidY][rightCenterX + dx] { blink[lidY][rightCenterX + dx] = rightLidCol }
    }

    // 3. Sleep sprite (peaceful closed eyes, paws stay anchored at y=35!)
    let sleep = blink

    // 4. Happy sprite (^ ^ eyes + rosy pixel blush cheeks)
    var happy = idle
    for (ex, ey) in skinEyes {
        happy[ey][ex] = sampleFaceColor(x: ex, y: ey)
    }
    let leftArcCol = eyelidColorAt(x: leftCenterX, y: eyeMinY)
    let rightArcCol = eyelidColorAt(x: rightCenterX, y: eyeMinY)
    happy[eyeMinY][leftCenterX] = leftArcCol
    if !outlineMask[eyeMinY + 1][leftCenterX - 1] { happy[eyeMinY + 1][leftCenterX - 1] = leftArcCol }
    if !outlineMask[eyeMinY + 1][leftCenterX + 1] { happy[eyeMinY + 1][leftCenterX + 1] = leftArcCol }
    happy[eyeMinY][rightCenterX] = rightArcCol
    if !outlineMask[eyeMinY + 1][rightCenterX - 1] { happy[eyeMinY + 1][rightCenterX - 1] = rightArcCol }
    if !outlineMask[eyeMinY + 1][rightCenterX + 1] { happy[eyeMinY + 1][rightCenterX + 1] = rightArcCol }
    let blush = RGBA(r: 255, g: 145, b: 178, a: 255)
    let blushY = eyeMaxY + 1
    if !outlineMask[blushY][leftCenterX - 1] { happy[blushY][leftCenterX - 1] = blush }
    if !outlineMask[blushY][leftCenterX - 2] { happy[blushY][leftCenterX - 2] = blush }
    if rightCenterX + 1 < W && !outlineMask[blushY][rightCenterX + 1] { happy[blushY][rightCenterX + 1] = blush }
    if rightCenterX + 2 < W && !outlineMask[blushY][rightCenterX + 2] { happy[blushY][rightCenterX + 2] = blush }

    // 5. Error sprite
    var errSprite = idle
    errSprite[eyeMinY][leftCenterX] = RGBA(r: 255, g: 255, b: 255, a: 255)
    errSprite[eyeMinY][rightCenterX] = RGBA(r: 255, g: 255, b: 255, a: 255)
    for y in 0..<H {
        for x in 0..<W where outside[y][x] && distToCat[y][x] == 1 && rainbowClass[y][x] >= 0 {
            errSprite[y][x] = (y + x) % 2 == 0
                ? RGBA(r: 255, g: 72, b: 82, a: 255)
                : RGBA(r: 255, g: 168, b: 42, a: 255)
        }
    }

    // 6-8. Work rainbow sprites
    var work = idle, workAlt = idle, workBlink = blink
    for y in 0..<H {
        for x in 0..<W {
            let rc = rainbowClass[y][x]
            if rc >= 0 {
                work[y][x] = rainbowPalette[rc]
                workAlt[y][x] = rainbowPalette[(rc + 1) % rainbowPalette.count]
                workBlink[y][x] = rainbowPalette[rc]
            }
        }
    }

    let map: [String: [[RGBA]]] = [
        "idle": idle, "blink": blink, "sleep": sleep, "happy": happy,
        "error": errSprite, "work": work, "work_alt": workAlt, "work_blink": workBlink,
    ]
    allSprites[skinId] = map
    for st in states {
        savePNG(grid: map[st]!, scale: 4, path: "\(outRoot)/\(skinId)/\(st).png")
    }
}

// Build visual contact sheet
let pad = 6
let cellW = W + pad, cellH = H + pad
let sheetW = states.count * cellW + pad
let sheetH = (skinIds.count * 2) * cellH + pad
var sheet = Array(repeating: Array(repeating: RGBA(r: 245, g: 244, b: 240, a: 255), count: sheetW), count: sheetH)

for (si, s) in skinIds.enumerated() {
    for mode in 0..<2 {
        let rowIdx = si * 2 + mode
        let bgCol = mode == 0 ? RGBA(r: 245, g: 244, b: 240, a: 255) : RGBA(r: 28, g: 30, b: 38, a: 255)
        let by0 = pad + rowIdx * cellH
        for y in by0..<min(sheetH, by0 + cellH) {
            for x in 0..<sheetW { sheet[y][x] = bgCol }
        }
        for (ti, st) in states.enumerated() {
            let spr = allSprites[s]![st]!
            let ox = pad + ti * cellW
            let oy = by0 + pad / 2
            for y in 0..<H {
                for x in 0..<W where spr[y][x].a > 0 {
                    sheet[oy + y][ox + x] = spr[y][x]
                }
            }
        }
    }
}

savePNG(grid: sheet, scale: 3, path: "\(projectRoot)/scripts/preview_sheet.png")
print("Done! Saved scripts/preview_sheet.png")
