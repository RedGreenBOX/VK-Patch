import Foundation

enum ToolDiagnostics {
    static func hint(_ output: String) -> String? {
        let text = output.lowercased()
        let rules: [(patterns: [String], hint: String)] = [
            (["outofmemoryerror", "java heap space", "gc overhead limit", "unable to create native thread"], "Недостаточно памяти JVM. Уменьшите число потоков, закройте другие приложения или используйте компьютер с большим объёмом ОЗУ."),
            (["no space left on device", "disk full", "enospc"], "Не хватает места на диске для временных файлов и APK."),
            (["invalid cen header", "zip exception", "zipexception", "unexpected end of zlib", "bad crc", "end-of-central-directory"], "Повреждённый или неподдерживаемый ZIP. Проверьте исходный APK или скачайте его заново."),
            (["can't find framework resources", "could not find framework", "framework resource", "could not decode attr value"], "Нужны соответствующие ресурсы framework исходной прошивки. Не подменяйте их случайными файлами."),
            (["invalid entry name", "resource name", "aaptinvoker", "aapt2: error", "failed linking", "failed to compile resource"], "Ошибка ресурсов AAPT2. Если не требуется менять манифест, используйте режим сохранения оригинальных ресурсов; иначе нужны совместимые ресурсы и компилятор."),
            (["could not smali", "invalid register", "register index", "method code too large", "unsigned short value out of range", "too many method references", "dexindexoverflow"], "Ошибка Smali/DEX. Нельзя отключать структурную проверку или автоматически удалять проблемные инструкции."),
            (["permission denied", "operation not permitted", "read-only file system", "could not set aapt binary", "bad cpu type", "aapt2 could not start", "aapt2 signature is invalid", "code signature invalid"], "Проверьте доступ к файлам, архитектуру инструментов и возможность запуска из папки Applications."),
            (["unsupportedclassversionerror", "unsatisfiedlinkerror", "could not create the java virtual machine", "classnotfoundexception"], "Несовместимая Java или повреждённый комплект инструментов."),
            (["keystore was tampered", "keystore password", "failed to load signer", "unrecoverablekeyexception", "alias does not exist"], "Проблема локального ключа подписи. Не удаляйте существующий ключ автоматически: он нужен для обновления ранее подписанных APK."),
            (["does not verify", "verification failed", "not aligned"], "Проверка подписи или выравнивания не пройдена. APK не будет опубликован.")
        ]
        return rules.first { rule in rule.patterns.contains { text.contains($0) } }?.hint
    }
}
