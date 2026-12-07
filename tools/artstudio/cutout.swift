import AppKit
import CoreImage
import Vision

// Keep the actual cel pixels. Select the subject at a known point when a
// second character overlaps the shot. Coordinates are normalized from the top.
let args = CommandLine.arguments
guard args.count == 5, let x = Double(args[3]), let y = Double(args[4]),
      let input = NSImage(contentsOfFile: args[1]),
      let cg = input.cgImage(forProposedRect: nil, context: nil, hints: nil) else { exit(2) }
let handler = VNImageRequestHandler(cgImage: cg)
let request = VNGenerateForegroundInstanceMaskRequest()
try handler.perform([request])
guard let mask = request.results?.first else { exit(3) }
let map = mask.instanceMask
CVPixelBufferLockBaseAddress(map, .readOnly)
let width = CVPixelBufferGetWidth(map), height = CVPixelBufferGetHeight(map)
let pixels = CVPixelBufferGetBaseAddress(map)!.assumingMemoryBound(to: UInt8.self)
let i = min(height-1,max(0,Int(y*Double(height))))*CVPixelBufferGetBytesPerRow(map) + min(width-1,max(0,Int(x*Double(width))))
let selected = Int(pixels[i])
CVPixelBufferUnlockBaseAddress(map, .readOnly)
let instances = selected == 0 ? mask.allInstances : IndexSet(integer:selected)
guard !instances.isEmpty else { exit(4) }
let alpha = try mask.generateScaledMaskForImage(forInstances: instances, from: handler)
let frame = CIImage(cgImage: cg)
let result = frame.applyingFilter("CIBlendWithMask", parameters: [
    kCIInputBackgroundImageKey: CIImage(color: .clear).cropped(to: frame.extent),
    kCIInputMaskImageKey: CIImage(cvPixelBuffer: alpha)])
try CIContext().writePNGRepresentation(of: result, to: URL(fileURLWithPath: args[2]), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
