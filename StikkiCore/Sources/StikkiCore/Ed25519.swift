import Foundation

/// SHA-512 and an Ed25519 verifier in the shape of TweetNaCl (`crypto_sign_open`).
/// License checks are rare, so the field arithmetic stays in 16-bit limbs instead of a faster radix.
enum SHA512Hash {
    private static let k: [UInt64] = [
        0x428a2f98d728ae22, 0x7137449123ef65cd, 0xb5c0fbcfec4d3b2f, 0xe9b5dba58189dbbc,
        0x3956c25bf348b538, 0x59f111f1b605d019, 0x923f82a4af194f9b, 0xab1c5ed5da6d8118,
        0xd807aa98a3030242, 0x12835b0145706fbe, 0x243185be4ee4b28c, 0x550c7dc3d5ffb4e2,
        0x72be5d74f27b896f, 0x80deb1fe3b1696b1, 0x9bdc06a725c71235, 0xc19bf174cf692694,
        0xe49b69c19ef14ad2, 0xefbe4786384f25e3, 0x0fc19dc68b8cd5b5, 0x240ca1cc77ac9c65,
        0x2de92c6f592b0275, 0x4a7484aa6ea6e483, 0x5cb0a9dcbd41fbd4, 0x76f988da831153b5,
        0x983e5152ee66dfab, 0xa831c66d2db43210, 0xb00327c898fb213f, 0xbf597fc7beef0ee4,
        0xc6e00bf33da88fc2, 0xd5a79147930aa725, 0x06ca6351e003826f, 0x142929670a0e6e70,
        0x27b70a8546d22ffc, 0x2e1b21385c26c926, 0x4d2c6dfc5ac42aed, 0x53380d139d95b3df,
        0x650a73548baf63de, 0x766a0abb3c77b2a8, 0x81c2c92e47edaee6, 0x92722c851482353b,
        0xa2bfe8a14cf10364, 0xa81a664bbc423001, 0xc24b8b70d0f89791, 0xc76c51a30654be30,
        0xd192e819d6ef5218, 0xd69906245565a910, 0xf40e35855771202a, 0x106aa07032bbd1b8,
        0x19a4c116b8d2d0c8, 0x1e376c085141ab53, 0x2748774cdf8eeb99, 0x34b0bcb5e19b48a8,
        0x391c0cb3c5c95a63, 0x4ed8aa4ae3418acb, 0x5b9cca4f7763e373, 0x682e6ff3d6b2b8a3,
        0x748f82ee5defb2fc, 0x78a5636f43172f60, 0x84c87814a1f0ab72, 0x8cc702081a6439ec,
        0x90befffa23631e28, 0xa4506cebde82bde9, 0xbef9a3f7b2c67915, 0xc67178f2e372532b,
        0xca273eceea26619c, 0xd186b8c721c0c207, 0xeada7dd6cde0eb1e, 0xf57d4f7fee6ed178,
        0x06f067aa72176fba, 0x0a637dc5a2c898a6, 0x113f9804bef90dae, 0x1b710b35131c471b,
        0x28db77f523047d84, 0x32caab7b40c72493, 0x3c9ebe0a15c9bebc, 0x431d67c49c100d4c,
        0x4cc5d4becb3e42b6, 0x597f299cfc657e2a, 0x5fcb6fab3ad6faec, 0x6c44198c4a475817,
    ]

    static func digest(_ message: [UInt8]) -> [UInt8] {
        var state: [UInt64] = [
            0x6a09e667f3bcc908, 0xbb67ae8584caa73b, 0x3c6ef372fe94f82b, 0xa54ff53a5f1d36f1,
            0x510e527fade682d1, 0x9b05688c2b3e6c1f, 0x1f83d9abfb41bd6b, 0x5be0cd19137e2179,
        ]
        var data = message
        let bitLength = UInt64(message.count) &* 8
        data.append(0x80)
        while data.count % 128 != 112 { data.append(0) }
        for shift in stride(from: 120, through: 0, by: -8) {
            if shift >= 64 {
                data.append(0)
            } else {
                data.append(UInt8((bitLength >> UInt64(shift)) & 0xff))
            }
        }
        for offset in stride(from: 0, to: data.count, by: 128) {
            var w = [UInt64](repeating: 0, count: 80)
            for index in 0..<16 {
                var value: UInt64 = 0
                for byte in 0..<8 {
                    value = (value << 8) | UInt64(data[offset + index * 8 + byte])
                }
                w[index] = value
            }
            for index in 16..<80 {
                let s0 = rotr(w[index - 15], 1) ^ rotr(w[index - 15], 8) ^ (w[index - 15] >> 7)
                let s1 = rotr(w[index - 2], 19) ^ rotr(w[index - 2], 61) ^ (w[index - 2] >> 6)
                w[index] = w[index - 16] &+ s0 &+ w[index - 7] &+ s1
            }
            var a = state[0], b = state[1], c = state[2], d = state[3]
            var e = state[4], f = state[5], g = state[6], h = state[7]
            for index in 0..<80 {
                let s1 = rotr(e, 14) ^ rotr(e, 18) ^ rotr(e, 41)
                let ch = (e & f) ^ (~e & g)
                let temp1 = h &+ s1 &+ ch &+ k[index] &+ w[index]
                let s0 = rotr(a, 28) ^ rotr(a, 34) ^ rotr(a, 39)
                let maj = (a & b) ^ (a & c) ^ (b & c)
                let temp2 = s0 &+ maj
                h = g
                g = f
                f = e
                e = d &+ temp1
                d = c
                c = b
                b = a
                a = temp1 &+ temp2
            }
            state[0] = state[0] &+ a
            state[1] = state[1] &+ b
            state[2] = state[2] &+ c
            state[3] = state[3] &+ d
            state[4] = state[4] &+ e
            state[5] = state[5] &+ f
            state[6] = state[6] &+ g
            state[7] = state[7] &+ h
        }
        var out = [UInt8]()
        out.reserveCapacity(64)
        for word in state {
            for shift in stride(from: 56, through: 0, by: -8) {
                out.append(UInt8((word >> UInt64(shift)) & 0xff))
            }
        }
        return out
    }

    private static func rotr(_ x: UInt64, _ n: UInt64) -> UInt64 {
        (x >> n) | (x << (64 &- n))
    }
}

enum Ed25519 {
    static func verify(message: [UInt8], signature: [UInt8], publicKey: [UInt8]) -> Bool {
        guard signature.count == 64, publicKey.count == 32 else { return false }
        guard let negated = unpackneg(publicKey) else { return false }
        var signedMessage = signature + message
        for index in 0..<32 { signedMessage[32 + index] = publicKey[index] }
        let hash = reduce(SHA512Hash.digest(signedMessage))
        var point = scalarmult(negated, hash)
        let base = basePoint()
        guard let base else { return false }
        let scalarBase = scalarmult(base, Array(signature[32..<64]))
        add(&point, scalarBase)
        let packed = pack(point)
        return equal32(Array(signature[0..<32]), packed)
    }

    private static let L: [Int64] = [
        0xed, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58, 0xd6, 0x9c, 0xf7, 0xa2, 0xde, 0xf9, 0xde, 0x14,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x10,
    ]
    private static let D: [Int64] = [0x78a3, 0x1359, 0x4dca, 0x75eb, 0xd8ab, 0x4141, 0x0a4d, 0x0070, 0xe898, 0x7779, 0x4079, 0x8cc7, 0xfe73, 0x2b6f, 0x6cee, 0x5203]
    private static let D2: [Int64] = [0xf159, 0x26b2, 0x9b94, 0xebd6, 0xb156, 0x8283, 0x149a, 0x00e0, 0xd130, 0xeef3, 0x80f2, 0x198e, 0xfce7, 0x56df, 0xd9dc, 0x2406]
    private static let I: [Int64] = [0xa0b0, 0x4a0e, 0x1b27, 0xc4ee, 0xe478, 0xad2f, 0x1806, 0x2f43, 0xd7a7, 0x3dfb, 0x0099, 0x2b4d, 0xdf0b, 0x4fc1, 0x2480, 0x2b83]
    private static var gf0: [Int64] { Array(repeating: 0, count: 16) }
    private static var gf1: [Int64] {
        var value = gf0
        value[0] = 1
        return value
    }

    private static func car(_ o: inout [Int64]) {
        for index in 0..<16 {
            o[index] += 1 << 16
            let c = o[index] >> 16
            let slot = index < 15 ? index + 1 : 0
            let extra: Int64 = index == 15 ? 37 * (c - 1) : 0
            o[slot] += c - 1 + extra
            o[index] -= c << 16
        }
    }

    private static func sel(_ p: inout [Int64], _ q: inout [Int64], _ b: Int) {
        let c: Int64 = ~(Int64(b) - 1)
        for index in 0..<16 {
            let t = c & (p[index] ^ q[index])
            p[index] ^= t
            q[index] ^= t
        }
    }

    private static func pack25519(_ n: [Int64]) -> [UInt8] {
        var t = n
        car(&t); car(&t); car(&t)
        for _ in 0..<2 {
            var m = gf0
            m[0] = t[0] - 0xffed
            for index in 1..<15 {
                m[index] = t[index] - 0xffff - ((m[index - 1] >> 16) & 1)
                m[index - 1] &= 0xffff
            }
            m[15] = t[15] - 0x7fff - ((m[14] >> 16) & 1)
            let bit = Int((m[15] >> 16) & 1)
            m[14] &= 0xffff
            sel(&t, &m, 1 - bit)
        }
        var out = [UInt8](repeating: 0, count: 32)
        for index in 0..<16 {
            out[2 * index] = UInt8(t[index] & 0xff)
            out[2 * index + 1] = UInt8((t[index] >> 8) & 0xff)
        }
        return out
    }

    private static func unpack25519(_ n: [UInt8]) -> [Int64] {
        var o = gf0
        for index in 0..<16 {
            o[index] = Int64(n[2 * index]) + (Int64(n[2 * index + 1]) << 8)
        }
        o[15] &= 0x7fff
        return o
    }

    private static func add(_ a: [Int64], _ b: [Int64]) -> [Int64] { zip(a, b).map(+) }
    private static func sub(_ a: [Int64], _ b: [Int64]) -> [Int64] { zip(a, b).map(-) }

    private static func mul(_ a: [Int64], _ b: [Int64]) -> [Int64] {
        var t = [Int64](repeating: 0, count: 31)
        for i in 0..<16 {
            for j in 0..<16 {
                t[i + j] += a[i] * b[j]
            }
        }
        for index in 0..<15 { t[index] += 38 * t[index + 16] }
        var o = Array(t[0..<16])
        car(&o); car(&o)
        return o
    }

    private static func square(_ a: [Int64]) -> [Int64] { mul(a, a) }

    private static func inverse(_ i: [Int64]) -> [Int64] {
        var c = i
        for step in stride(from: 253, through: 0, by: -1) {
            c = square(c)
            if step != 2 && step != 4 { c = mul(c, i) }
        }
        return c
    }

    private static func pow2523(_ i: [Int64]) -> [Int64] {
        var c = i
        for step in stride(from: 250, through: 0, by: -1) {
            c = square(c)
            if step != 1 { c = mul(c, i) }
        }
        return c
    }

    private static func equal32(_ x: [UInt8], _ y: [UInt8]) -> Bool {
        guard x.count == 32, y.count == 32 else { return false }
        var difference = 0
        for index in 0..<32 { difference |= Int(x[index] ^ y[index]) }
        return ((1 & ((difference - 1) >> 8)) - 1) == 0
    }

    private static func notEqual(_ a: [Int64], _ b: [Int64]) -> Bool {
        !equal32(pack25519(a), pack25519(b))
    }

    private static func parity(_ a: [Int64]) -> Int { Int(pack25519(a)[0] & 1) }

    private static func unpackneg(_ p: [UInt8]) -> [[Int64]]? {
        let z = gf1
        let y = unpack25519(p)
        var num = square(y)
        var den = mul(num, D)
        num = sub(num, z)
        den = add(z, den)
        let den2 = square(den)
        let den4 = square(den2)
        let den6 = mul(den4, den2)
        var t = mul(den6, num)
        t = mul(t, den)
        t = pow2523(t)
        t = mul(t, num)
        t = mul(t, den)
        t = mul(t, den)
        var x = mul(t, den)
        var check = mul(square(x), den)
        if notEqual(check, num) { x = mul(x, I) }
        check = mul(square(x), den)
        if notEqual(check, num) { return nil }
        if parity(x) == Int(p[31] >> 7) { x = sub(gf0, x) }
        let tCoord = mul(x, y)
        return [x, y, z, tCoord]
    }

    private static func basePoint() -> [[Int64]]? {
        let packed = [UInt8](hex: "5866666666666666666666666666666666666666666666666666666666666666")
        guard var point = unpackneg(packed) else { return nil }
        point[0] = sub(gf0, point[0])
        point[3] = sub(gf0, point[3])
        return point
    }

    private static func pack(_ p: [[Int64]]) -> [UInt8] {
        let zi = inverse(p[2])
        let tx = mul(p[0], zi)
        let ty = mul(p[1], zi)
        var r = pack25519(ty)
        r[31] ^= UInt8(parity(tx) << 7)
        return r
    }

    private static func cswap(_ p: inout [[Int64]], _ q: inout [[Int64]], _ b: Int) {
        for index in 0..<4 { sel(&p[index], &q[index], b) }
    }

    private static func add(_ p: inout [[Int64]], _ q: [[Int64]]) {
        let a = mul(sub(p[1], p[0]), sub(q[1], q[0]))
        let b = mul(add(p[0], p[1]), add(q[0], q[1]))
        let c = mul(mul(p[3], q[3]), D2)
        let d = add(mul(p[2], q[2]), mul(p[2], q[2]))
        let e = sub(b, a)
        let f = sub(d, c)
        let g = add(d, c)
        let h = add(b, a)
        p[0] = mul(e, f)
        p[1] = mul(h, g)
        p[2] = mul(g, f)
        p[3] = mul(e, h)
    }

    private static func scalarmult(_ qIn: [[Int64]], _ s: [UInt8]) -> [[Int64]] {
        var p = [gf0, gf1, gf1, gf0]
        var q = qIn
        guard s.count >= 32 else { return p }
        for bit in stride(from: 255, through: 0, by: -1) {
            let b = Int((s[bit / 8] >> (bit & 7)) & 1)
            cswap(&p, &q, b)
            add(&q, p)
            add(&p, p)
            cswap(&p, &q, b)
        }
        return p
    }

    private static func reduce(_ hash: [UInt8]) -> [UInt8] {
        var x = hash.map { Int64($0) }
        var r = [UInt8](repeating: 0, count: 32)
        modL(&r, &x)
        return r
    }

    private static func modL(_ r: inout [UInt8], _ x: inout [Int64]) {
        if x.count < 64 { x += Array(repeating: 0, count: 64 - x.count) }
        for i in stride(from: 63, through: 32, by: -1) {
            var carry: Int64 = 0
            var j = i - 32
            while j < i - 12 {
                x[j] += carry - 16 * x[i] * L[j - (i - 32)]
                carry = (x[j] + 128) >> 8
                x[j] -= carry << 8
                j += 1
            }
            x[j] += carry
            x[i] = 0
        }
        var carry: Int64 = 0
        for j in 0..<32 {
            x[j] += carry - (x[31] >> 4) * L[j]
            carry = x[j] >> 8
            x[j] &= 255
        }
        for j in 0..<32 { x[j] -= carry * L[j] }
        for i in 0..<32 {
            x[i + 1] += x[i] >> 8
            r[i] = UInt8(x[i] & 255)
        }
    }
}

private extension Array where Element == UInt8 {
    init(hex: String) {
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            bytes.append(UInt8(hex[index..<next], radix: 16) ?? 0)
            index = next
        }
        self = bytes
    }
}
