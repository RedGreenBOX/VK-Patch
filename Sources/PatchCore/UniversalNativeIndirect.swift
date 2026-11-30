import Foundation

/// A bounded pattern recognizer, not a register emulator.
/// Only adjacent instructions in the same known function are inspected.
/// Pointer contents must subsequently be resolved by the caller using ELF
/// relocation metadata. A mutable slot or alternate entry path can still
/// change runtime behavior. No virtual dispatch or execution is proven.
enum UniversalNativeIndirect {
    struct Pointer: Equatable {
        let slot: UInt64
        let fixedTable: Bool
    }
    static func isBLR(_ word: UInt32) -> Bool {
        word & 0xfffffc1f == 0xd63f0000 && (word>>5)&31 != 31
    }
    private static func page(_ instruction: UInt32, pc: UInt64) -> UInt64? {
        guard instruction&0x9f000000 == 0x90000000, instruction&31 != 31,
              pc <= UInt64(Int64.max) else { return nil }
        var imm = Int64(((instruction>>29)&3)|(((instruction>>5)&0x7ffff)<<2))
        if imm&0x100000 != 0 { imm -= 0x200000 }
        let (value,overflow) = Int64(pc & ~UInt64(4095)).addingReportingOverflow(imm<<12)
        return !overflow && value >= 0 ? UInt64(value) : nil
    }
    private static func add(_ a: UInt64,_ b: UInt64) -> UInt64? {
        let (sum,overflow) = a.addingReportingOverflow(b)
        return !overflow && sum <= UInt64(Int64.max) ? sum : nil
    }

    /// ADRP; LDR [base,#imm]; BLR, or ADRP; ADD; LDR [base,#imm]; BLR.
    /// The latter can describe a fixed table entry, but not a receiver's
    /// runtime vtable. Only the exact loaded register is accepted.
    static func pointer(_ previous: [UInt32],call: UInt32,pc: UInt64) -> Pointer? {
        guard isBLR(call), previous.count >= 2, let load = previous.last,
              load&0xffc00000 == 0xf9400000, load&31 == (call>>5)&31,
              (load>>5)&31 != 31 else { return nil }
        let base = (load>>5)&31, offset = UInt64((load>>10)&0xfff)*8
        let a = previous[previous.count-2]
        if pc >= 8, a&31 == base, let p = page(a,pc:pc-8), let slot = add(p,offset) {
            return .init(slot:slot,fixedTable:false)
        }
        guard previous.count >= 3, pc >= 12, a&0xffc00000 == 0x91000000,
              a&31 == base, (a>>5)&31 != 31 else { return nil }
        let adr = previous[previous.count-3]
        guard adr&31 == (a>>5)&31, let p = page(adr,pc:pc-12),
              let table = add(p,UInt64((a>>10)&0xfff)), let slot = add(table,offset) else { return nil }
        return .init(slot:slot,fixedTable:true)
    }

    /// LDR Xt,[x0]; LDR Xn,[Xt,#215*8]; BLR Xn.
    /// More specific than an isolated slot-215 load, but x0's runtime
    /// JNIEnv type, arguments and target class remain unknown.
    static func registrationShape(_ previous: [UInt32],call: UInt32) -> Bool {
        guard isBLR(call), previous.count >= 2 else { return false }
        let table = previous[previous.count-2], load = previous[previous.count-1]
        return table&0xffffffe0 == 0xf9400000 && table&31 != 31 &&
            load&0xffc00000 == 0xf9400000 && (load>>10)&0xfff == 215 &&
            (load>>5)&31 == table&31 && load&31 == (call>>5)&31
    }
}
