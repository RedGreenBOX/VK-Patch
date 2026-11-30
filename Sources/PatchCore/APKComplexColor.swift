import Foundation

/// A deterministic preview of compiled Android complex colors. No theme
/// attributes, dynamic runtime state, resource overlays or color guessing.
enum APKComplexColor {
    typealias Attribute = APKVectorDrawable.Attribute
    typealias Node = APKVectorDrawable.Node
    struct Stop: Equatable {
        let offset: Double
        let color: UInt32
    }
    struct Gradient: Equatable {
        enum Kind: Equatable { case linear, radial, sweep }
        enum Tile: UInt32, Equatable { case clamp = 0, `repeat` = 1, mirror = 2 }
        let kind: Kind
        var tile: Tile = .clamp
        let startX: Double
        let startY: Double
        let endX: Double
        let endY: Double
        let radius: Double
        let stops: [Stop]
    }
    // Sample a gradient at a viewport point. Sweep uses Android's clockwise
    // angle from +X (viewport Y points down). Repeat/mirror use floor,
    // including negative linear coordinates. Interpolate straight RGBA.
    static func position(_ gradient: Gradient,x: Double,y: Double) -> Double? {
        let dx = x-gradient.startX, dy = y-gradient.startY
        let t: Double
        switch gradient.kind {
        case .linear:
            let vx = gradient.endX-gradient.startX, vy = gradient.endY-gradient.startY
            let length = vx*vx+vy*vy
            guard length > 0 else { return nil }
            t = (dx*vx+dy*vy)/length
        case .radial:
            guard gradient.radius > 0 else { return nil }
            t = hypot(dx,dy)/gradient.radius
        case .sweep:
            let a = atan2(dy,dx)/(2*Double.pi)
            t = a < 0 ? a+1 : a
        }
        guard t.isFinite else { return nil }
        switch gradient.tile {
        case .clamp: return min(1,max(0,t))
        case .repeat: return t-floor(t)
        case .mirror:
            let phase = t-2*floor(t/2)
            return phase <= 1 ? phase : 2-phase
        }
    }

    static func sample(_ stops: [Stop],at t: Double) -> UInt32 {
        guard let first = stops.first,let last = stops.last else { return 0 }
        if t < first.offset { return first.color }
        if t >= last.offset { return last.color }
        var lo = 0,hi = stops.count
        while lo < hi {
            let mid = lo+(hi-lo)/2
            if stops[mid].offset <= t { lo = mid+1 } else { hi = mid }
        }
        guard lo > 0,lo < stops.count else { return first.color }
        let a = stops[lo-1],b = stops[lo]
        let fraction = (t-a.offset)/(b.offset-a.offset)
        var color: UInt32 = 0
        for shift in [0,8,16,24] {
            let x = Double((a.color>>shift)&255),y = Double((b.color>>shift)&255)
            color |= UInt32(min(255,max(0,(x+(y-x)*fraction).rounded())))<<shift
        }
        return color
    }

    enum Paint: Equatable {
        case solid(UInt32)
        case gradient(Gradient)
        var solid: UInt32? {
            if case .solid(let c) = self { return c }
            return nil
        }
    }

    static func paint(_ attribute: Attribute?,resolve: (UInt32)->Paint?) -> Paint? {
        guard let attribute else { return nil }
        if attribute.type == 1 || attribute.type == 7 { return resolve(attribute.value) }
        return attribute.color.map { .solid($0) }
    }
    static func number(_ a: [String:Attribute],_ key: String,_ fallback: Double) -> Double? {
        guard let value = a[key] else { return fallback }
        guard let n = value.number,n.isFinite,abs(n) <= 1_000_000 else { return nil }
        return n
    }
    static func enumValue(_ a: [String:Attribute],_ key: String,_ fallback: UInt32) -> UInt32? {
        guard let attr = a[key] else { return fallback }
        guard attr.type == 0x10 || attr.type == 0x11 else { return nil }
        return attr.value
    }
    private static func items(_ nodes: [Node],root: String) -> [Node]? {
        guard nodes.count >= 2,nodes.count <= 132,
              nodes.first?.name == root,nodes.first?.end == false,
              nodes.last?.name == root,nodes.last?.end == true,
              (nodes.count-2)%2 == 0 else { return nil }
        var result: [Node] = []
        for i in stride(from:1,to:nodes.count-1,by:2) {
            guard nodes[i].name == "item",!nodes[i].end,
                  nodes[i+1].name == "item",nodes[i+1].end else { return nil }
            result.append(nodes[i])
        }
        return result
    }
    static func parse(_ nodes: [Node],resolve: (UInt32)->Paint?) -> Paint? {
        guard let root = nodes.first,!root.end else { return nil }
        if root.name == "selector" {
            guard let children = items(nodes,root:"selector"),!children.isEmpty else { return nil }
            // Empty state set: every positive state fails, every negative
            // state matches. Keep Android's first-match ordering.
            for child in children {
                let a = child.attributes
                var matches = true
                for (key,value) in a where key != "color" && key != "alpha" && key != "lStar" {
                    guard key.hasPrefix("state_"),value.type == 0x12 else { return nil }
                    if value.value != 0 { matches = false }
                }
                if !matches { continue }
                guard a["lStar"] == nil,
                      let c = paint(a["color"],resolve:resolve)?.solid,
                      let alpha = number(a,"alpha",1),(0...1).contains(alpha) else { return nil }
                let adjusted = UInt32((Double(c>>24)*alpha).rounded())
                return .solid((c&0x00ffffff) | adjusted<<24)
            }
            return nil
        }
        guard root.name == "gradient",let children = items(nodes,root:"gradient") else { return nil }
        let a = root.attributes
        guard let type = enumValue(a,"type",0),type <= 2,
              let rawTile = enumValue(a,"tileMode",0),let tile = Gradient.Tile(rawValue:rawTile) else { return nil }
        var stops: [Stop] = []
        if children.isEmpty {
            guard let start = paint(a["startColor"],resolve:resolve)?.solid,
                  let end = paint(a["endColor"],resolve:resolve)?.solid else { return nil }
            stops.append(.init(offset:0,color:start))
            if a["centerColor"] != nil {
                guard let center = paint(a["centerColor"],resolve:resolve)?.solid else { return nil }
                stops.append(.init(offset:0.5,color:center))
            }
            stops.append(.init(offset:1,color:end))
        } else {
            guard (2...64).contains(children.count) else { return nil }
            for child in children {
                guard child.attributes["offset"] != nil,
                      let offset = number(child.attributes,"offset",-1),
                      (0...1).contains(offset),
                      let color = paint(child.attributes["color"],resolve:resolve)?.solid,
                      stops.last.map({ $0.offset <= offset }) ?? true else { return nil }
                stops.append(.init(offset:offset,color:color))
            }
            if let first = stops.first,first.offset > 0 { stops.insert(.init(offset:0,color:first.color),at:0) }
            if let last = stops.last,last.offset < 1 { stops.append(.init(offset:1,color:last.color)) }
        }
        if type == 0 {
            guard let x1 = number(a,"startX",0),let y1 = number(a,"startY",0),
                  let x2 = number(a,"endX",0),let y2 = number(a,"endY",0),
                  x1 != x2 || y1 != y2 else { return nil }
            return .gradient(.init(kind:.linear,tile:tile,startX:x1,startY:y1,endX:x2,endY:y2,radius:0,stops:stops))
        }
        guard let x = number(a,"centerX",0),let y = number(a,"centerY",0) else { return nil }
        if type == 2 {
            return .gradient(.init(kind:.sweep,tile:.clamp,startX:x,startY:y,endX:x,endY:y,radius:0,stops:stops))
        }
        guard let radius = number(a,"gradientRadius",0),radius >= 0.001,radius <= 100_000 else { return nil }
        return .gradient(.init(kind:.radial,tile:tile,startX:x,startY:y,endX:x,endY:y,radius:radius,stops:stops))
    }
}
