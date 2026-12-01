import Foundation

/// Deliberately tiny whitelist grammar. No arbitrary method bodies, class
/// initialization, annotations, calls other than Object's constructor,
/// field access, object fields, inheritance, or external dependencies.
enum UniversalSDKUtilityClass {
    private static let invalid = PatchError("SDK: проверка сохранённых объявлений DEX не пройдена.")
    private static let field = try! NSRegularExpression(pattern:#"^\.field private static final [A-Za-z_][A-Za-z0-9_]{0,79}:[IZ] = (?:-?(?:0x[0-9a-fA-F]{1,8}|[0-9]{1,10})|true|false)$"#)
    private static let method = try! NSRegularExpression(pattern:#"^\.method private static ([A-Za-z_][A-Za-z0-9_]{0,79}\(\)[VIZ])$"#)
    private static let constant = try! NSRegularExpression(pattern:#"^const(?:/4|/16)? v0, -?(?:0x[0-9a-fA-F]{1,8}|[0-9]{1,10})$"#)
    private static func match(_ expression:NSRegularExpression,_ line:String) -> Bool {
        expression.firstMatch(in:line,range:NSRange(line.startIndex..<line.endIndex,in:line)) != nil
    }
    static func inspect(_ source:String,owner:String) -> Bool {
        guard source.utf8.count <= 16*1024 else { return false }
        let lines = source.split(whereSeparator:\.isNewline).map {
            $0.trimmingCharacters(in:.whitespacesAndNewlines)
        }.filter { !$0.isEmpty && !$0.hasPrefix("#") }
        guard (3...256).contains(lines.count),lines[0] == ".class public final "+owner,
              lines[1] == ".super Ljava/lang/Object;" else { return false }
        var i = 2, fields = Set<String>(), methods = Set<String>(), constructor = false
        if lines[i].hasPrefix(".source \""),lines[i].hasSuffix("\"") { i += 1 }
        while i < lines.count {
            let line = lines[i]
            if match(field,line) {
                let key = line.components(separatedBy:" = ")[0]
                guard fields.insert(key).inserted,fields.count <= 16 else { return false }
                i += 1; continue
            }
            guard let end = lines[(i+1)...].firstIndex(of:".end method"),
                  end-i <= 5 else { return false }
            let body = Array(lines[(i+1)..<end])
            if line == ".method private constructor <init>()V" {
                guard !constructor,body == [".locals 0","invoke-direct {p0}, Ljava/lang/Object;-><init>()V","return-void"] else { return false }
                constructor = true
            } else {
                guard match(method,line),methods.insert(line).inserted,methods.count <= 16 else { return false }
                if line.hasSuffix(")V") {
                    guard body == [".locals 0","return-void"] else { return false }
                } else {
                    guard body.count == 3,body[0] == ".locals 1",match(constant,body[1]),body[2] == "return v0" else { return false }
                    if line.hasSuffix(")Z") {
                        guard let literal = body[1].components(separatedBy:", ").last,
                              ["0","1","0x0","0x1"].contains(literal) else { return false }
                    }
                }
            }
            i = end+1
        }
        // Exclude empty final classes: the previous interface policy is
        // separate, and this policy must contain an actual field or method.
        return !fields.isEmpty || !methods.isEmpty
    }

    /// Use the same validated DEX parser as the existing full-inventory
    /// checker, but no app-specific MAX method-body logic. Bounded and
    /// fail-closed. Keep type IDs to reject remaining deleted references.
    static func snapshot(apk:URL,archive:APKArchive) throws -> GISMusicPruning.Snapshot {
        let names = archive.dex.sorted()
        guard !names.isEmpty,names.count <= 32 else { throw invalid }
        var result = GISMusicPruning.Snapshot(), bytes: UInt64 = 0, descriptorBytes = 0
        func account(_ key:String) throws {
            guard key.utf8.count <= 64*1024*1024-descriptorBytes else { throw invalid }
            descriptorBytes += key.utf8.count
        }
        for name in names {
            guard let size = archive.entries[name]?.size,size <= UInt64(GISMusicDEX.maxDexBytes),
                  size <= 128*1024*1024-bytes else { throw invalid }
            let data = try APKInspector.readDEX(apk,name:name,maxBytes:GISMusicDEX.maxDexBytes,expectedSize:size)
            guard UInt64(data.count) == size else { throw invalid }
            bytes += size
            var classes:[String] = [],types = Set<String>()
            _ = try GISMusicDEX.inspect(data,name:name,visitClass:{ classes.append($0) },
                visitType:{ types.insert(String($0.drop(while:{$0 == "["}))) },
                visitMethod:{ key,value in
                    guard result.methods.count < 200_000,result.methods[key] == nil else { throw invalid }
                    try account(key); result.methods[key] = value
                },visitField:{ key,value in
                    guard result.fields.count < 200_000,result.fields[key] == nil else { throw invalid }
                    try account(key); result.fields[key] = value
                },visitShape:{ key,value in
                    guard result.shapes.count < 50_000,result.shapes[key] == nil else { throw invalid }
                    try account(key)
                    if let superclass = value.superclass { try account(superclass) }
                    for type in value.interfaces { try account(type) }
                    result.shapes[key] = value
                },visitAllShapes:true,memberOwnerFilter:{ _ in true })
            for cls in classes {
                guard result.classes.count < 50_000,result.classes.insert(cls).inserted else { throw invalid }
                try account(cls)
            }
            for type in types where !result.types.contains(type) {
                guard result.types.count < 200_000 else { throw invalid }
                try account(type); result.types.insert(type)
            }
        }
        guard Set(result.shapes.keys) == result.classes,!result.classes.isEmpty else { throw invalid }
        return result
    }
    static func verify(original:GISMusicPruning.Snapshot,rebuilt:GISMusicPruning.Snapshot,removed:Set<String>) throws {
        try UniversalSDKMarkerPruning.verify(original:original,rebuilt:rebuilt,removed:removed)
        guard Set(original.shapes.keys) == original.classes,Set(rebuilt.shapes.keys) == rebuilt.classes else { throw invalid }
        // Check the removed definitions independently of the Smali parser.
        for owner in removed {
            guard let shape = original.shapes[owner],shape.superclass == "Ljava/lang/Object;",
                  shape.interfaces.isEmpty,shape.flags == 0x601 || shape.flags == 0x11 else { throw invalid }
            let fields = original.fields.filter{$0.key.hasPrefix(owner+"->")}
            let methods = original.methods.filter{$0.key.hasPrefix(owner+"->")}
            if shape.flags == 0x601 {
                guard fields.isEmpty,methods.isEmpty else { throw invalid }
            } else {
                guard fields.count <= 16,methods.count <= 17,
                      fields.allSatisfy({ $0.value.flags == 0x1a && $0.value.isStatic &&
                          ($0.key.hasSuffix(":I") || $0.key.hasSuffix(":Z")) }),
                      methods.allSatisfy({ key,value in
                          if key.hasSuffix("-><init>()V") { return value.flags == 0x10002 && value.codeUnits > 0 }
                          return value.flags == 0xa && value.codeUnits > 0 &&
                              (key.hasSuffix("()V") || key.hasSuffix("()I") || key.hasSuffix("()Z"))
                      }) else { throw invalid }
            }
        }
        // Exclusive cleanup mode permits no helper additions or member
        // removal in retained classes. Compare every declaration and flags.
        try GISMusicMembers.verify(original:original,actual:rebuilt,removed:removed)
    }
}
