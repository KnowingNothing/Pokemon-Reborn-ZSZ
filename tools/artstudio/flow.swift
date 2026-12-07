import CoreGraphics
import Foundation
import Vision

// Return forward and backward flow on registered animation drawings. Vision
// receives opaque pictures so transparent RGB cannot influence the match.
let args = CommandLine.arguments
guard args.count == 6, let w = Int(args[1]), let h = Int(args[2]), let count = Int(args[3]),
      w > 0, h > 0, count > 1 else { exit(2) }
let input = try Data(contentsOf: URL(fileURLWithPath: args[4]))
guard input.count == count*w*h*4 else { exit(2) }
let stride = w*h*4
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let images: [CGImage] = (0..<count).map { frame in
    var rgba = [UInt8](input[frame*stride..<(frame+1)*stride])
    for p in Swift.stride(from: 0, to: stride, by: 4) {
        let a = Int(rgba[p+3])
        for c in 0..<3 { rgba[p+c] = UInt8((Int(rgba[p+c])*a + 122*(255-a))/255) }
        rgba[p+3] = 255
    }
    let provider = CGDataProvider(data: Data(rgba) as CFData)!
    return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
          bytesPerRow: 4*w, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
          provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}
// Joint matches establish which hand and foot correspond across a long
// stride; optical flow then refines hair, cloth and the contours between them.
let landmarks: [[String:[Double]]] = try images.map { image in
    let req = VNDetectHumanBodyPoseRequest()
    try VNImageRequestHandler(cgImage:image).perform([req])
    guard let joints = try req.results?.first?.recognizedPoints(.all) else { return [:] }
    return Dictionary(uniqueKeysWithValues:joints.map { name,p in
        (name.rawValue.rawValue, [p.x*Double(w),(1-p.y)*Double(h),Double(p.confidence)])
    })
}
try JSONSerialization.data(withJSONObject:landmarks).write(to:URL(fileURLWithPath:args[5]+".json"))
var output = Data(capacity: count*2*w*h*4)
for i in 0..<count {
    let j = (i+1)%count
    for (a,b) in [(i,j),(j,i)] {
        try autoreleasepool {
            let request = VNGenerateOpticalFlowRequest(targetedCGImage: images[b])
            request.computationAccuracy = .veryHigh
            request.outputPixelFormat = kCVPixelFormatType_TwoComponent32Float
            try VNImageRequestHandler(cgImage: images[a]).perform([request])
            guard let buf = request.results?.first?.pixelBuffer,
                  CVPixelBufferGetWidth(buf) == w, CVPixelBufferGetHeight(buf) == h else { exit(3) }
            CVPixelBufferLockBaseAddress(buf,.readOnly)
            defer { CVPixelBufferUnlockBaseAddress(buf,.readOnly) }
            let ptr = CVPixelBufferGetBaseAddress(buf)!
            for y in 0..<h {
                let row = (ptr+y*CVPixelBufferGetBytesPerRow(buf)).assumingMemoryBound(to: Float.self)
                var fixed = [Int16](repeating: 0,count: w*2)
                for x in 0..<w*2 where row[x].isFinite {
                    fixed[x] = Int16(clamping: Int((min(1023,max(-1023,row[x]))*32).rounded()))
                }
                fixed.withUnsafeBytes { output.append(contentsOf: $0) }
            }
        }
    }
}
try output.write(to: URL(fileURLWithPath: args[5]), options: .atomic)
