#if os(macOS)
import Foundation
import CoreGraphics

/// The output is a fixed 256px preview. Sample in device space and map
/// back to the current viewport, including group transforms. Draw through
/// the existing clip (fill or stroked path), never tile unbounded geometry.
enum APKSampledGradient {
    static func draw(_ gradient: APKComplexColor.Gradient,alpha: CGFloat,context: CGContext) -> Bool {
        let transform = context.ctm
        let determinant = transform.a*transform.d-transform.b*transform.c
        guard determinant.isFinite,abs(determinant) > 1e-12 else { return false }
        let inverse = transform.inverted()
        let n = 256
        var rgba = Data(count:n*n*4)
        let valid = rgba.withUnsafeMutableBytes { (bytes:UnsafeMutableRawBufferPointer) -> Bool in
            for y in 0..<n {
                for x in 0..<n {
                    let p = CGPoint(x:CGFloat(x)+0.5,y:CGFloat(n-y)-0.5).applying(inverse)
                    guard let t = APKComplexColor.position(gradient,x:Double(p.x),y:Double(p.y)) else { return false }
                    let c = APKComplexColor.sample(gradient.stops,at:t)
                    let a = UInt32((CGFloat(c>>24)*alpha).rounded())
                    let i = (y*n+x)*4
                    bytes[i] = UInt8((((c>>16)&255)*a+127)/255)
                    bytes[i+1] = UInt8((((c>>8)&255)*a+127)/255)
                    bytes[i+2] = UInt8(((c&255)*a+127)/255)
                    bytes[i+3] = UInt8(a)
                }
            }
            return true
        }
        guard valid,let provider = CGDataProvider(data:rgba as CFData),
              let image = CGImage(width:n,height:n,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:n*4,
                                  space:CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent) else { return false }
        context.saveGState()
        context.concatenate(inverse)
        context.interpolationQuality = .none
        context.draw(image,in:CGRect(x:0,y:0,width:n,height:n))
        context.restoreGState()
        return true
    }
}
#endif
