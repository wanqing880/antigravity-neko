import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct RGBA: Equatable {
    var r: UInt8
    var g: UInt8
    var b: UInt8
    var a: UInt8
    static let clear = RGBA(0, 0, 0, 0)
    static let outline = RGBA(18, 18, 24, 255)
    init(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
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

func loadPNGGrid36x38(path: String) -> [[RGBA]] {
    let url = URL(fileURLWithPath: path)
    let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
    let w = img.width, h = img.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    let scale = w / 36
    var grid = Array(repeating: Array(repeating: RGBA.clear, count: 36), count: 38)
    for gy in 0..<38 {
        for gx in 0..<36 {
            let x = gx * scale + scale / 2
            let y = gy * scale + scale / 2
            let i = (y * w + x) * 4
            let a = data[i+3]
            if a > 0 {
                let af = Double(a) / 255.0
                grid[gy][gx] = RGBA(
                    UInt8(min(255, Int(round(Double(data[i]) / af)))),
                    UInt8(min(255, Int(round(Double(data[i+1]) / af)))),
                    UInt8(min(255, Int(round(Double(data[i+2]) / af)))),
                    a
                )
            }
        }
    }
    return grid
}

/*
 36x38 TRUE chubby kitten scruff-held ("命运的后颈皮" liquid-cat loaf!)
 Matches the exact 3/4 adorable head proportion & stubby paws of the standing sprites!
 Key anatomy:
 - Small pinched scruff peak behind the head (x=15..18, y=2..4) where fingers grab the nape!
 - Drooped/flattened airplane ears tucked sideways
 - Big round chubby face matching the standing sprite's exact cuteness & eye height (3px tall!)
 - Plump pear-shaped gravity-stretched loaf body (NO human waist!)
 - Stubby little front paws dangling/tucked close against the front belly
 - Stubby curled hind paws peeking out at the bottom of the chubby loaf
 - Limp tail curving down on the left flank!

 Legend:
   . = transparent
   # = black outline
   S = small pinched scruff at nape
   L/l = left ear / pink inner
   R/r = right ear / pink inner
   H = head fur
   E = eyes (3px tall, matching standing sprite!)
   M = subtle mouth / chin shadow / muzzle
   B = chubby dangling body / back fur
   C = soft belly / chest bib fur
   P/K = stubby tucked front paws / tips
   F/W = stubby curled hind paws / tips
   T = limp drooping tail
*/

let templateFrame1: [String] = [
    "....................................", // 0
    "....................................", // 1
    "................##..................", // 2  crisp narrow pinched scruff!
    "...............#SS#.................", // 3  pulled-up nape pinch
    "...............#SS#.................", // 4
    ".........###..#SSSS#..###...........", // 5  clearly distinct splayed kitten ears!
    "........#LLL##HHHHHH##RRR#..........", // 6
    "........#LllLHHHHHHHHHRrr#..........", // 7
    ".........#LlHHHHHHHHHHHr#...........", // 8
    "..........#HHHHHHHHHHHH#............", // 9  round chubby face
    "..........#HHHHHHHHHHHHHH#..........", // 10
    "..........#HHHHHEHHHHHEHH#..........", // 11 stunned scruff-frozen gaze
    "..........#HHHHHEHHHHHEHH#..........", // 12
    "..........#HHHHHEHHHHHEHH#..........", // 13
    "..........#HHHHHHHMMHHHHH#..........", // 14
    "...........#HHHHHHHHHHHH#...........", // 15
    "..........#BB##CCCCCC##BB#..........", // 16 chubby shoulders curving into liquid loaf
    ".........#BBBBCCCCCCCCBBBB#.........", // 17
    "........#BBBB#PP#CC#PP#BBBB#........", // 18 stubby front paws tucked on chest
    "........#BBBB#PP#CC#PP#BBBB#........", // 19
    "........#BBBB#KK#CC#KK#BBBB#........", // 20
    "........#BBBBB##CCCC##BBBBB#........", // 21
    "........#BBBBBBCCCCCCBBBBBB#........", // 22 plump gravity-pulled pear belly
    "........#BBBBBBCCCCCCBBBBBB#........", // 23
    ".......#BBBBBBBCCCCCCBBBBBB#........", // 24
    ".......#BBBBBBBBCCCCBBBBBBB#........", // 25
    "......##BBBBBBBBBBBBBBBBBBB#........", // 26
    ".....#TT#BBBBBBBBBBBBBBBBBB#........", // 27 limp tail hanging downward
    "....#TT#.#BBBBBBBBBBBBBBBB#.........", // 28
    "....#TT#..#BBB##BBBB##BBB#..........", // 29 chubby rump
    "....#TT#...##FF#.##.#FF##...........", // 30 dangling stubby hind paws!
    ".....#TT#...#FF#....#FF#............", // 31
    "......##....#WW#....#WW#............", // 32
    ".............##......##.............", // 33
    "....................................", // 34
    "....................................", // 35
    "....................................", // 36
    "...................................."  // 37
]

// Frame 2: cute helpless mid-air paw paddle + drooping tail sway!
let templateFrame2: [String] = [
    "....................................", // 0
    "....................................", // 1
    "................##..................", // 2
    "...............#SS#.................", // 3
    "...............#SS#.................", // 4
    ".........###..#SSSS#..###...........", // 5
    "........#LLL##HHHHHH##RRR#..........", // 6
    "........#LllLHHHHHHHHHRrr#..........", // 7
    ".........#LlHHHHHHHHHHHr#...........", // 8
    "..........#HHHHHHHHHHHH#............", // 9
    "..........#HHHHHHHHHHHHHH#..........", // 10
    "..........#HHHHHEHHHHHEHH#..........", // 11
    "..........#HHHHHEHHHHHEHH#..........", // 12
    "..........#HHHHHEHHHHHEHH#..........", // 13
    "..........#HHHHHHHMMHHHHH#..........", // 14
    "...........#HHHHHHHHHHHH#...........", // 15
    "..........#BB##CCCCCC##BB#..........", // 16
    ".........#BBBBCCCCCCCCBBBB#.........", // 17
    "........#BBBB#PP#CC#PP#BBBB#........", // 18 front paws alternate tiny wiggle
    "........#BBBB#KK#CC#PP#BBBB#........", // 19
    "........#BBBBB##CCCC#KK#BBB#........", // 20
    "........#BBBBBBCCCCCC##BBBB#........", // 21
    "........#BBBBBBCCCCCCBBBBBB#........", // 22
    "........#BBBBBBCCCCCCBBBBBB#........", // 23
    ".......#BBBBBBBCCCCCCBBBBBB#........", // 24
    ".......#BBBBBBBBCCCCBBBBBBB#........", // 25
    "......##BBBBBBBBBBBBBBBBBBB#........", // 26
    ".....#TT#BBBBBBBBBBBBBBBBBB#........", // 27
    "...##TT#.#BBBBBBBBBBBBBBBB#.........", // 28 tail sways slightly outward-left
    "...#TT#...#BBB##BBBB##BBB#..........", // 29
    "...#TT#....##WW#.##.#FF##...........", // 30 left hind paw tucks up, right dangles down!
    "....#TT#.....##.....#FF#............", // 31
    ".....##.............#WW#............", // 32
    ".....................##.............", // 33
    "....................................", // 34
    "....................................", // 35
    "....................................", // 36
    "...................................."  // 37
]

func renderDragCat(skin: String, template: [String]) -> [[RGBA]] {
    let H = 38, W = 36
    var grid = Array(repeating: Array(repeating: RGBA.clear, count: W), count: H)

    for y in 0..<H {
        let row = Array(template[y])
        for x in 0..<W {
            let ch = row[x]
            if ch == "." { continue }
            if ch == "#" {
                grid[y][x] = RGBA.outline
                continue
            }

            switch skin {
            case "white":
                let whiteFur = RGBA(246, 250, 255)
                let shade = RGBA(218, 224, 238)
                let innerEar = RGBA(245, 198, 210)
                let eye = RGBA(86, 162, 248)
                let eyeTop = RGBA(122, 188, 255)
                switch ch {
                case "l", "r": grid[y][x] = innerEar
                case "E": grid[y][x] = (y == 11) ? eyeTop : eye
                case "M": grid[y][x] = shade // soft cool shadow line like original white cat!
                case "S": grid[y][x] = (y == 3) ? whiteFur : shade
                case "T": grid[y][x] = (y >= 29) ? shade : whiteFur
                case "B": grid[y][x] = (x <= 10 || y >= 26) ? shade : whiteFur
                case "K", "W": grid[y][x] = shade
                default: grid[y][x] = whiteFur
                }

            case "orange":
                let fur = RGBA(242, 162, 82)
                let stripe = RGBA(204, 104, 44)
                let cream = RGBA(250, 218, 168)
                let sock = RGBA(252, 236, 206)
                let innerEar = RGBA(244, 184, 152)
                let eye = RGBA(42, 178, 76)
                let eyeHi = RGBA(72, 204, 102)
                let nose = RGBA(218, 134, 118)
                // Orange cat has wider 2px eyes in the standing sprite: expand E one pixel left!
                if ch == "H" && y >= 11 && y <= 13 && (x == 15 || x == 21) {
                    grid[y][x] = (y == 11) ? eyeHi : eye
                    continue
                }
                switch ch {
                case "l", "r": grid[y][x] = innerEar
                case "E": grid[y][x] = (y == 11) ? eyeHi : eye
                case "M": grid[y][x] = (x == 18) ? nose : cream
                case "C": grid[y][x] = cream
                case "K", "W": grid[y][x] = sock
                case "S": grid[y][x] = (x == 16) ? stripe : fur
                case "T": grid[y][x] = (y % 2 == 0) ? stripe : fur
                case "H":
                    if (y >= 6 && y <= 8 && (x == 15 || x == 18 || x == 20)) ||
                       ((y == 11 || y == 13) && (x == 11 || x == 12)) {
                        grid[y][x] = stripe
                    } else if y >= 13 && y <= 15 && x >= 16 && x <= 21 {
                        grid[y][x] = cream
                    } else {
                        grid[y][x] = fur
                    }
                case "B":
                    grid[y][x] = ((y == 18 || y == 21 || y == 24) && x <= 12) || (y == 22 && x >= 23) ? stripe : fur
                case "P", "F":
                    grid[y][x] = fur
                default:
                    grid[y][x] = fur
                }

            case "calico":
                let whiteFur = RGBA(250, 250, 252)
                let shade = RGBA(220, 222, 228)
                let brown = RGBA(66, 54, 48)
                let ginger = RGBA(228, 138, 68)
                let innerEar = RGBA(236, 178, 172)
                let eye = RGBA(230, 168, 36)
                let eyeHi = RGBA(246, 194, 64)
                let nose = RGBA(232, 162, 172)
                switch ch {
                case "l", "r": grid[y][x] = innerEar
                case "E": grid[y][x] = (y == 11) ? eyeHi : eye
                case "M": grid[y][x] = (x == 19) ? nose : whiteFur
                case "L": grid[y][x] = brown
                case "R": grid[y][x] = ginger
                case "S": grid[y][x] = (x <= 16) ? brown : ginger
                case "T": grid[y][x] = (y == 28 || y == 30) ? ginger : brown
                case "H":
                    if x <= 16 && y <= 12 {
                        grid[y][x] = brown
                    } else if x >= 21 && y <= 13 {
                        grid[y][x] = ginger
                    } else {
                        grid[y][x] = whiteFur
                    }
                case "C":
                    grid[y][x] = (y == 24 || y == 25) ? shade : whiteFur
                case "P":
                    grid[y][x] = (x < 18) ? whiteFur : ginger
                case "K":
                    grid[y][x] = whiteFur
                case "B":
                    if x <= 12 && y >= 17 && y <= 23 { grid[y][x] = ginger }
                    else if x <= 13 && y >= 24 { grid[y][x] = brown }
                    else if x >= 22 && y >= 21 && y <= 27 { grid[y][x] = ginger }
                    else { grid[y][x] = whiteFur }
                case "F":
                    grid[y][x] = (x < 19) ? ginger : brown
                case "W":
                    grid[y][x] = whiteFur
                default:
                    grid[y][x] = whiteFur
                }

            case "black":
                let blackFur = RGBA(42, 42, 54)
                let hi = RGBA(58, 58, 74)
                let whiteFur = RGBA(246, 248, 252)
                let shade = RGBA(214, 218, 232)
                let innerEar = RGBA(64, 62, 78)
                let eye = RGBA(245, 188, 40)
                let eyeHi = RGBA(255, 218, 86)
                switch ch {
                case "l", "r": grid[y][x] = innerEar
                case "E": grid[y][x] = (y == 11) ? eyeHi : eye
                case "M": grid[y][x] = (x == 19) ? blackFur : whiteFur
                case "C": grid[y][x] = (y >= 22) ? blackFur : ((y == 21) ? shade : whiteFur)
                case "K", "W": grid[y][x] = whiteFur
                case "H":
                    // Iconic tuxedo vertical white blaze between eyes + white chin/bib
                    if (x == 18 || x == 19) && y >= 10 && y <= 14 {
                        grid[y][x] = whiteFur
                    } else if y >= 14 && y <= 15 && x >= 16 && x <= 22 {
                        grid[y][x] = whiteFur
                    } else if y == 7 && x >= 15 && x <= 21 {
                        grid[y][x] = hi
                    } else {
                        grid[y][x] = blackFur
                    }
                case "T": grid[y][x] = (y == 28) ? hi : blackFur
                default: grid[y][x] = blackFur
                }

            default:
                break
            }
        }
    }
    return grid
}

let projectRoot = FileManager.default.currentDirectoryPath
let outRoot = "\(projectRoot)/assets/cats"
let skins = ["white", "orange", "calico", "black"]

var drag1Map = [String: [[RGBA]]]()
var drag2Map = [String: [[RGBA]]]()
var idleMap = [String: [[RGBA]]]()

for s in skins {
    let d1 = renderDragCat(skin: s, template: templateFrame1)
    let d2 = renderDragCat(skin: s, template: templateFrame2)
    savePNG(grid: d1, scale: 4, path: "\(outRoot)/\(s)/drag_1.png")
    savePNG(grid: d2, scale: 4, path: "\(outRoot)/\(s)/drag_2.png")
    drag1Map[s] = d1
    drag2Map[s] = d2
    idleMap[s] = loadPNGGrid36x38(path: "\(outRoot)/\(s)/idle.png")
}

// Build side-by-side preview sheet: idle | drag_1 | drag_2 on light & dark rows
let W = 36, H = 38, pad = 6
let cellW = W + pad, cellH = H + pad
let sheetW = 3 * cellW + pad
let sheetH = (skins.count * 2) * cellH + pad
var sheet = Array(repeating: Array(repeating: RGBA(245, 244, 240), count: sheetW), count: sheetH)

for (si, s) in skins.enumerated() {
    let frames = [idleMap[s]!, drag1Map[s]!, drag2Map[s]!]
    for mode in 0..<2 {
        let rowIdx = si * 2 + mode
        let bg = (mode == 0) ? RGBA(245, 244, 240) : RGBA(28, 30, 38)
        let by0 = pad + rowIdx * cellH
        for y in by0..<min(sheetH, by0 + cellH) {
            for x in 0..<sheetW { sheet[y][x] = bg }
        }
        for (fi, spr) in frames.enumerated() {
            let ox = pad + fi * cellW
            let oy = by0 + pad / 2
            for y in 0..<H {
                for x in 0..<W {
                    if spr[y][x].a > 0 { sheet[oy + y][ox + x] = spr[y][x] }
                }
            }
        }
    }
}

savePNG(grid: sheet, scale: 4, path: "\(projectRoot)/scripts/preview_drag.png")
print("Regenerated chubby scruff-held kitten sprites + scripts/preview_drag.png!")
