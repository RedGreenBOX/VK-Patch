import Foundation

enum APKVectorDrawable {
    struct Attribute {
        let type: UInt8
        let value: UInt32
        let text: String?
        var number: Double? {
            switch type {
            case 4: return Double(Float(bitPattern:value))
            case 0x10,0x11: return Double(Int32(bitPattern:value))
            default: return nil
            }
        }
        var color: UInt32? {
            switch type {
            case 0x1c: return value
            case 0x1d: return value | 0xff000000
            case 0x1e:
                let a = ((value>>12)&15)*17, r = ((value>>8)&15)*17
                let g = ((value>>4)&15)*17, b = (value&15)*17
                return a<<24 | r<<16 | g<<8 | b
            case 0x1f:
                let r = ((value>>8)&15)*17, g = ((value>>4)&15)*17, b = (value&15)*17
                return 0xff000000 | r<<16 | g<<8 | b
            default: return nil
            }
        }
    }
    struct Node {
        let name: String
        let attributes: [String:Attribute]
        let end: Bool
    }

    enum Token: Equatable { case command(UInt8), number(Double) }
    static func tokens(_ text: String) -> [Token]? {
        let a = Array(text.utf8)
        guard !a.isEmpty,a.count <= 65536 else { return nil }
        var out: [Token] = [], i = 0
        func digit(_ b: UInt8) -> Bool { (48...57).contains(b) }
        while i < a.count {
            let b = a[i]
            if [UInt8(9),10,13,32,44].contains(b) { i += 1; continue }
            if "MmLlHhVvCcSsQqTtAaZz".utf8.contains(b) {
                out.append(.command(b)); i += 1
            } else {
                let start = i
                if b == 43 || b == 45 { i += 1 }
                var digits = 0
                while i < a.count && digit(a[i]) { i += 1; digits += 1 }
                if i < a.count && a[i] == 46 {
                    i += 1
                    while i < a.count && digit(a[i]) { i += 1; digits += 1 }
                }
                guard digits > 0 else { return nil }
                if i < a.count && (a[i] == 69 || a[i] == 101) {
                    i += 1
                    if i < a.count && (a[i] == 43 || a[i] == 45) { i += 1 }
                    let e = i
                    while i < a.count && digit(a[i]) { i += 1 }
                    guard i > e else { return nil }
                }
                guard i-start <= 64,let n = Double(String(decoding:a[start..<i],as:UTF8.self)),
                      n.isFinite,abs(n) <= 1_000_000 else { return nil }
                out.append(.number(n))
            }
            guard out.count <= 8192 else { return nil }
        }
        return out
    }
}

#if os(macOS)
import CoreGraphics
import ImageIO

extension APKVectorDrawable {
    // All coordinates are kept in Android's viewport coordinate space.
    // Arcs are converted into cubic segments (at most four per arc).
    static func path(_ text: String) -> CGPath? {
        guard let tokens = tokens(text), !tokens.isEmpty else { return nil }
        let path = CGMutablePath()
        var i = 0, command: UInt8 = 0, previous: UInt8 = 0
        var p = CGPoint.zero, start = CGPoint.zero, control = CGPoint.zero
        var moved = false, segments = 0
        func reflect(_ c: CGPoint) -> CGPoint { CGPoint(x:2*p.x-c.x,y:2*p.y-c.y) }
        func arc(_ rawX: Double,_ rawY: Double,_ rotation: Double,_ large: Bool,_ sweep: Bool,_ end: CGPoint) -> Bool {
            var rx = abs(rawX), ry = abs(rawY)
            if p == end { return true }
            if rx == 0 || ry == 0 { path.addLine(to:end); return true }
            let phi = rotation.truncatingRemainder(dividingBy:360)*Double.pi/180
            let co = cos(phi), si = sin(phi)
            let dx = Double(p.x-end.x)/2, dy = Double(p.y-end.y)/2
            let x = co*dx+si*dy, y = -si*dx+co*dy
            let scale = x*x/(rx*rx)+y*y/(ry*ry)
            if scale > 1 { let s = sqrt(scale); rx *= s; ry *= s }
            let denominator = rx*rx*y*y+ry*ry*x*x
            guard denominator > 0, denominator.isFinite else { return false }
            let factor = (large == sweep ? -1.0 : 1.0)*sqrt(max(0,(rx*rx*ry*ry-denominator)/denominator))
            let cx1 = factor*rx*y/ry, cy1 = -factor*ry*x/rx
            let cx = co*cx1-si*cy1+Double(p.x+end.x)/2
            let cy = si*cx1+co*cy1+Double(p.y+end.y)/2
            var theta = atan2((y-cy1)/ry,(x-cx1)/rx)
            var delta = atan2((-y-cy1)/ry,(-x-cx1)/rx)-theta
            if sweep && delta < 0 { delta += 2*Double.pi }
            if !sweep && delta > 0 { delta -= 2*Double.pi }
            guard delta.isFinite,theta.isFinite,cx.isFinite,cy.isFinite else { return false }
            let count = max(1,min(4,Int(ceil(abs(delta)/(Double.pi/2)))))
            let step = delta/Double(count)
            func point(_ a: Double) -> CGPoint {
                CGPoint(x:cx+rx*co*cos(a)-ry*si*sin(a),y:cy+rx*si*cos(a)+ry*co*sin(a))
            }
            func tangent(_ a: Double) -> CGPoint {
                CGPoint(x:-rx*co*sin(a)-ry*si*cos(a),y:-rx*si*sin(a)+ry*co*cos(a))
            }
            for n in 0..<count {
                let next = theta+step, k = CGFloat(4.0/3.0*tan(step/4))
                let a = point(theta), b = point(next), t1 = tangent(theta), t2 = tangent(next)
                let c1 = CGPoint(x:a.x+k*t1.x,y:a.y+k*t1.y)
                let c2 = CGPoint(x:b.x-k*t2.x,y:b.y-k*t2.y)
                guard [c1.x,c1.y,c2.x,c2.y,b.x,b.y].allSatisfy({ $0.isFinite && abs($0) <= 10_000_000 }) else { return false }
                path.addCurve(to:n == count-1 ? end : b,control1:c1,control2:c2)
                theta = next
            }
            return true
        }
        while i < tokens.count {
            if case .command(let c) = tokens[i] {
                command = c; i += 1
                if c == 90 || c == 122 {
                    guard moved else { return nil }
                    path.closeSubpath(); p = start; control = p; previous = 90; command = 0
                    continue
                }
            }
            guard command != 0 else { return nil }
            let relative = command >= 97, upper = relative ? command-32 : command
            let arity: Int
            switch upper {
            case 77,76,84: arity = 2
            case 72,86: arity = 1
            case 67: arity = 6
            case 83,81: arity = 4
            case 65: arity = 7
            default: return nil
            }
            guard i+arity <= tokens.count,moved || upper == 77 else { return nil }
            var n: [Double] = []
            for token in tokens[i..<i+arity] {
                guard case .number(let x) = token else { return nil }
                n.append(x)
            }
            i += arity; segments += 1
            guard segments <= 4096 else { return nil }
            func xy(_ x: Double,_ y: Double) -> CGPoint {
                CGPoint(x:x+(relative ? Double(p.x) : 0),y:y+(relative ? Double(p.y) : 0))
            }
            switch upper {
            case 77:
                p = xy(n[0],n[1]); path.move(to:p); start = p; moved = true
                command = relative ? 108 : 76
            case 76: p = xy(n[0],n[1]); path.addLine(to:p)
            case 72: p.x = CGFloat(n[0])+(relative ? p.x : 0); path.addLine(to:p)
            case 86: p.y = CGFloat(n[0])+(relative ? p.y : 0); path.addLine(to:p)
            case 67:
                let c1 = xy(n[0],n[1]), c2 = xy(n[2],n[3]), end = xy(n[4],n[5])
                path.addCurve(to:end,control1:c1,control2:c2); p = end; control = c2
            case 83:
                let c1 = previous == 67 || previous == 83 ? reflect(control) : p
                let c2 = xy(n[0],n[1]), end = xy(n[2],n[3])
                path.addCurve(to:end,control1:c1,control2:c2); p = end; control = c2
            case 81:
                let c = xy(n[0],n[1]), end = xy(n[2],n[3])
                path.addQuadCurve(to:end,control:c); p = end; control = c
            case 84:
                let c = previous == 81 || previous == 84 ? reflect(control) : p
                let end = xy(n[0],n[1]); path.addQuadCurve(to:end,control:c); p = end; control = c
            case 65:
                guard (n[3] == 0 || n[3] == 1),(n[4] == 0 || n[4] == 1) else { return nil }
                let end = xy(n[5],n[6])
                guard arc(n[0],n[1],n[2],n[3] == 1,n[4] == 1,end) else { return nil }
                p = end
            default: return nil
            }
            guard p.x.isFinite,p.y.isFinite,abs(p.x) <= 1_000_000,abs(p.y) <= 1_000_000 else { return nil }
            previous = upper
        }
        return moved ? path : nil
    }

    static func render(_ nodes: [Node],resolveColor: (UInt32)->UInt32?) -> Data? {
        render(nodes,resolvePaint:{ id in resolveColor(id).map { .solid($0) } })
    }

    static func render(_ nodes: [Node],resolvePaint: (UInt32)->APKComplexColor.Paint?) -> Data? {
        guard let root = nodes.first, root.name == "vector", !root.end,
              nodes.count <= 2048, nodes.last?.name == "vector", nodes.last?.end == true else { return nil }
        func number(_ a: [String:Attribute],_ key: String,_ fallback: Double) -> CGFloat? {
            guard let item = a[key] else { return CGFloat(fallback) }
            guard let n = item.number,n.isFinite,abs(n) <= 1_000_000 else { return nil }
            return CGFloat(n)
        }
        func paint(_ a: Attribute?) -> APKComplexColor.Paint? {
            guard let a else { return .solid(0) }
            return APKComplexColor.paint(a,resolve:resolvePaint)
        }
        func cg(_ c: UInt32,alpha: CGFloat) -> CGColor {
            CGColor(red:CGFloat((c>>16)&255)/255,green:CGFloat((c>>8)&255)/255,
                    blue:CGFloat(c&255)/255,alpha:CGFloat((c>>24)&255)/255*alpha)
        }
        var sampledGradients = 0
        func drawGradient(_ value: APKComplexColor.Gradient,alpha: CGFloat,ctx: CGContext) -> Bool {
            if value.kind == .sweep || value.tile != .clamp {
                guard sampledGradients < 32 else { return false }
                sampledGradients += 1
                return APKSampledGradient.draw(value,alpha:alpha,context:ctx)
            }
            let colors = value.stops.map { cg($0.color,alpha:alpha) }
            let locations = value.stops.map { CGFloat($0.offset) }
            guard let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),
                                            colors:colors as CFArray,locations:locations) else { return false }
            let start = CGPoint(x:value.startX,y:value.startY)
            let options: CGGradientDrawingOptions = [.drawsBeforeStartLocation,.drawsAfterEndLocation]
            switch value.kind {
            case .linear:
                ctx.drawLinearGradient(gradient,start:start,end:CGPoint(x:value.endX,y:value.endY),options:options)
            case .radial:
                ctx.drawRadialGradient(gradient,startCenter:start,startRadius:0,
                                       endCenter:start,endRadius:CGFloat(value.radius),options:options)
            case .sweep: return false
            }
            return true
        }
        let a = root.attributes
        guard let w = number(a,"viewportWidth",0),let h = number(a,"viewportHeight",0),
              w >= 0.001,h >= 0.001,w <= 10000,h <= 10000,
              let alpha = number(a,"alpha",1),(0...1).contains(alpha),
              a["tint"] == nil,a["tintMode"] == nil,
              let ctx = CGContext(data:nil,width:256,height:256,bitsPerComponent:8,bytesPerRow:0,
                                  space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x:0,y:256)
        ctx.scaleBy(x:256/w,y:-256/h)
        ctx.setAlpha(alpha)
        ctx.beginTransparencyLayer(auxiliaryInfo:nil)
        var stack: [String] = ["vector"], paths = 0, budget = 65536
        for node in nodes.dropFirst() {
            if node.end {
                guard stack.last == node.name else { return nil }
                stack.removeLast()
                if node.name == "group" { ctx.restoreGState() }
                continue
            }
            guard let parent = stack.last, parent == "group" || parent == "vector",stack.count < 32 else { return nil }
            stack.append(node.name)
            let a = node.attributes
            if node.name == "group" {
                guard let px = number(a,"pivotX",0),let py = number(a,"pivotY",0),
                      let tx = number(a,"translateX",0),let ty = number(a,"translateY",0),
                      let sx = number(a,"scaleX",1),let sy = number(a,"scaleY",1),
                      let rotation = number(a,"rotation",0),abs(sx) <= 100,abs(sy) <= 100 else { return nil }
                ctx.saveGState()
                ctx.translateBy(x:px+tx,y:py+ty)
                ctx.rotate(by:rotation*CGFloat.pi/180)
                ctx.scaleBy(x:sx,y:sy)
                ctx.translateBy(x:-px,y:-py)
                let transform = ctx.ctm
                guard [transform.a,transform.b,transform.c,transform.d,transform.tx,transform.ty].allSatisfy({ $0.isFinite && abs($0) <= 10_000_000 }) else { return nil }
                continue
            }
            guard node.name == "path" || node.name == "clip-path",
                  let data = a["pathData"]?.text,data.utf8.count <= budget,
                  let shape = path(data) else { return nil }
            budget -= data.utf8.count; paths += 1
            guard paths <= 256 else { return nil }
            let rule = a["fillType"]
            guard rule == nil || rule?.value == 0 || rule?.value == 1 else { return nil }
            let evenOdd = rule?.value == 1
            if node.name == "clip-path" {
                ctx.addPath(shape); ctx.clip(using:evenOdd ? .evenOdd : .winding)
                continue
            }
            guard let trimStart = number(a,"trimPathStart",0),trimStart == 0,
                  let trimEnd = number(a,"trimPathEnd",1),trimEnd == 1,
                  let trimOffset = number(a,"trimPathOffset",0),trimOffset == 0,
                  let fill = paint(a["fillColor"]),let stroke = paint(a["strokeColor"]),
                  let fa = number(a,"fillAlpha",1),(0...1).contains(fa),
                  let sa = number(a,"strokeAlpha",1),(0...1).contains(sa),
                  let width = number(a,"strokeWidth",0),width >= 0,width <= 10000,
                  let miter = number(a,"strokeMiterLimit",4),miter >= 1,miter <= 1000 else { return nil }
            if fa > 0 {
                switch fill {
                case .solid(let c):
                    if c>>24 != 0 {
                        ctx.setFillColor(cg(c,alpha:fa)); ctx.addPath(shape)
                        ctx.fillPath(using:evenOdd ? .evenOdd : .winding)
                    }
                case .gradient(let gradient):
                    ctx.saveGState()
                    ctx.addPath(shape); ctx.clip(using:evenOdd ? .evenOdd : .winding)
                    let ok = drawGradient(gradient,alpha:fa,ctx:ctx)
                    ctx.restoreGState()
                    guard ok else { return nil }
                }
            }
            if width > 0 && sa > 0 {
                let cap: CGLineCap, join: CGLineJoin
                switch a["strokeLineCap"]?.value ?? 0 { case 0: cap = .butt; case 1: cap = .round; case 2: cap = .square; default: return nil }
                switch a["strokeLineJoin"]?.value ?? 0 { case 0: join = .miter; case 1: join = .round; case 2: join = .bevel; default: return nil }
                switch stroke {
                case .solid(let c):
                    if c>>24 != 0 {
                        ctx.setStrokeColor(cg(c,alpha:sa)); ctx.setLineWidth(width)
                        ctx.setLineCap(cap); ctx.setLineJoin(join); ctx.setMiterLimit(miter)
                        ctx.addPath(shape); ctx.strokePath()
                    }
                case .gradient(let gradient):
                    ctx.saveGState()
                    ctx.setLineWidth(width); ctx.setLineCap(cap); ctx.setLineJoin(join); ctx.setMiterLimit(miter)
                    ctx.addPath(shape); ctx.replacePathWithStrokedPath(); ctx.clip()
                    let ok = drawGradient(gradient,alpha:sa,ctx:ctx)
                    ctx.restoreGState()
                    guard ok else { return nil }
                }
            }
        }
        guard stack.isEmpty,paths > 0 else { return nil }
        ctx.endTransparencyLayer()
        guard let image = ctx.makeImage() else { return nil }
        let bytes = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(bytes as CFMutableData,"public.png" as CFString,1,nil) else { return nil }
        CGImageDestinationAddImage(destination,image,nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return bytes as Data
    }
}
#endif
