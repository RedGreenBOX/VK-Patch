import Foundation

/// Dedicated terminal revenue-report dispatchers. Keep the original reporter
/// initialization and queue execution; remove only the void analytics call.
enum YandexAdRevenueDispatchProfile {
    struct Target {
        let owner: String
        let signature: String
        let locals: Int
        let parameters: Int
        let expected: [String]
    }

    static let targets: [Target] = [
        Target(owner: "Lio/appmetrica/analytics/impl/be;", signature: "runSafety()V", locals: 2, parameters: 1, expected: [
            "iget-object v0, v2, Lio/appmetrica/analytics/impl/be;->a:Lio/appmetrica/analytics/impl/he;",
            "invoke-static {v0}, Lio/appmetrica/analytics/impl/he;->a(Lio/appmetrica/analytics/impl/he;)Lio/appmetrica/analytics/impl/hb;",
            "move-result-object v0",
            "iget-object v1, v2, Lio/appmetrica/analytics/impl/be;->b:Lio/appmetrica/analytics/AdRevenue;",
            "iget-boolean v2, v2, Lio/appmetrica/analytics/impl/be;->c:Z",
            "invoke-interface {v0, v1, v2}, Lio/appmetrica/analytics/IModuleReporter;->reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;Z)V",
            "return-void"
        ]),
        Target(owner: "Lio/appmetrica/analytics/impl/Hj;", signature: "run()V", locals: 3, parameters: 1, expected: [
            "iget-object v0, v3, Lio/appmetrica/analytics/impl/Hj;->b:Lio/appmetrica/analytics/impl/Yj;",
            "iget-object v1, v0, Lio/appmetrica/analytics/impl/Yj;->a:Lio/appmetrica/analytics/impl/G0;",
            "iget-object v2, v0, Lio/appmetrica/analytics/impl/Yj;->d:Landroid/content/Context;",
            "iget-object v0, v0, Lio/appmetrica/analytics/impl/Yj;->e:Lio/appmetrica/analytics/ReporterConfig;",
            "invoke-static {v1, v2, v0}, Lio/appmetrica/analytics/impl/Yj;->a(Lio/appmetrica/analytics/impl/G0;Landroid/content/Context;Lio/appmetrica/analytics/ReporterConfig;)Lio/appmetrica/analytics/impl/nb;",
            "move-result-object v0",
            "iget-object v3, v3, Lio/appmetrica/analytics/impl/Hj;->a:Lio/appmetrica/analytics/AdRevenue;",
            "invoke-interface {v0, v3}, Lio/appmetrica/analytics/IReporter;->reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;)V",
            "return-void"
        ]),
        Target(owner: "Lio/appmetrica/analytics/impl/Oj;", signature: "run()V", locals: 3, parameters: 1, expected: [
            "iget-object v0, v3, Lio/appmetrica/analytics/impl/Oj;->c:Lio/appmetrica/analytics/impl/Yj;",
            "iget-object v1, v0, Lio/appmetrica/analytics/impl/Yj;->a:Lio/appmetrica/analytics/impl/G0;",
            "iget-object v2, v0, Lio/appmetrica/analytics/impl/Yj;->d:Landroid/content/Context;",
            "iget-object v0, v0, Lio/appmetrica/analytics/impl/Yj;->e:Lio/appmetrica/analytics/ReporterConfig;",
            "invoke-static {v1, v2, v0}, Lio/appmetrica/analytics/impl/Yj;->a(Lio/appmetrica/analytics/impl/G0;Landroid/content/Context;Lio/appmetrica/analytics/ReporterConfig;)Lio/appmetrica/analytics/impl/nb;",
            "move-result-object v0",
            "iget-object v1, v3, Lio/appmetrica/analytics/impl/Oj;->a:Lio/appmetrica/analytics/AdRevenue;",
            "iget-boolean v3, v3, Lio/appmetrica/analytics/impl/Oj;->b:Z",
            "invoke-interface {v0, v1, v3}, Lio/appmetrica/analytics/IModuleReporter;->reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;Z)V",
            "return-void"
        ]),
        Target(owner: "Lio/appmetrica/analytics/impl/Xl;", signature: "a(Lio/appmetrica/analytics/impl/nb;)V", locals: 0, parameters: 2, expected: [
            "iget-object v0, v0, Lio/appmetrica/analytics/impl/Xl;->a:Lio/appmetrica/analytics/AdRevenue;",
            "invoke-interface {v1, v0}, Lio/appmetrica/analytics/IReporter;->reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;)V",
            "return-void"
        ]),
        Target(owner: "Lio/appmetrica/analytics/impl/em;", signature: "a(Lio/appmetrica/analytics/impl/nb;)V", locals: 1, parameters: 2, expected: [
            "iget-object v0, v1, Lio/appmetrica/analytics/impl/em;->a:Lio/appmetrica/analytics/AdRevenue;",
            "iget-boolean v1, v1, Lio/appmetrica/analytics/impl/em;->b:Z",
            "invoke-interface {v2, v0, v1}, Lio/appmetrica/analytics/IModuleReporter;->reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;Z)V",
            "return-void"
        ])
    ]
    static let rules: [PrivacyProfile.Rule] = targets.map {
        .init(patch: .yandexMetrica, owner: $0.owner, signature: $0.signature, action: .yandexAdRevenueDispatch)
    }

    static func transform(owner: String, signature: String, registers: String, code: [String]) -> [String]? {
        guard let target = targets.first(where: { $0.owner == owner && $0.signature == signature }),
              [".locals \(target.locals)", ".registers \(target.locals + target.parameters)"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        var indices: [Int] = [], instructions: [String] = []
        for (index, raw) in code.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix(".") {
                guard [".line ", ".local ", ".end local ", ".restart local ", ".prologue", ".epilogue"].contains(where: { line.hasPrefix($0) }) else { return nil }
                continue
            }
            let boundary = line.range(of: ", L")?.lowerBound ?? line.endIndex
            var operands = String(line[..<boundary])
            for p in 0..<target.parameters {
                operands = operands.replacingOccurrences(of: #"(?<=[{ ,])p"# + String(p) + #"(?=\s*[,}]|$)"#, with: "v" + String(target.locals + p), options: .regularExpression)
            }
            instructions.append(operands + String(line[boundary...]))
            indices.append(index)
        }
        guard instructions == target.expected, instructions.count >= 2,
              instructions.last == "return-void",
              instructions[instructions.count - 2].hasPrefix("invoke-interface "),
              instructions[instructions.count - 2].contains("->reportAdRevenue(") else { return nil }
        var result = code
        result[indices[indices.count - 2]] = "    nop"
        return result
    }
}
