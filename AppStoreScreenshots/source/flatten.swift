// 左上を切り出し、指定サイズの透過なし RGB の PNG にする。 入力 出力 幅 高さ [切り出す幅 高さ]
import AppKit
let a = CommandLine.arguments, w = Int(a[3])!, h = Int(a[4])!
let cw = a.count > 6 ? Int(a[5])! : w, ch = a.count > 6 ? Int(a[6])! : h
let data = try! Data(contentsOf: URL(fileURLWithPath: a[1]))
let image = NSBitmapImageRep(data: data)!.cgImage!.cropping(to: CGRect(x: 0, y: 0, width: cw, height: ch))!
precondition(image.width == cw && image.height == ch, "画像が小さすぎます")
let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
c.interpolationQuality = .high
c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
