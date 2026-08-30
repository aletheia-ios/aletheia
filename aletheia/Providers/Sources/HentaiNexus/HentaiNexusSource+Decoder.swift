//
//  HentaiNexusSource+Decoder.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation

extension HentaiNexusSource {
    enum Decoder {
        enum Failure: Error {
            case malformedBase64
            case truncated
        }

        static func decode(_ blob: String) throws -> Data {
            guard var data = Data(base64Encoded: blob).map(Array.init) else {
                throw Failure.malformedBase64
            }
            guard data.count > keyLength else { throw Failure.truncated }

            for (index, byte) in host.utf8.enumerated() {
                data[index] ^= byte
            }

            let keystream = Array(data[..<keyLength])
            let ciphertext = Array(data[keyLength...])
            var digest = Array(UInt8(0)...UInt8(255)).map(Int.init)

            var primeIndex = 0
            for byte in keystream {
                primeIndex ^= Int(byte)
                for _ in 0..<8 {
                    primeIndex =
                        primeIndex & 1 != 0
                        ? (primeIndex >> 1) ^ polynomial
                        : primeIndex >> 1
                }
            }
            primeIndex &= 7

            var key = 0
            for index in 0..<256 {
                key = (key + digest[index] + Int(keystream[index % keyLength])) % 256
                digest.swapAt(index, key)
            }

            let step = primes[primeIndex]
            var k = 0
            var n = 0
            var p = 0
            var mask = 0
            var plaintext = [UInt8]()
            plaintext.reserveCapacity(ciphertext.count)

            for byte in ciphertext {
                k = (k + step) % 256
                n = (p + digest[(n + digest[k]) % 256]) % 256
                p = (p + k + digest[k]) % 256
                digest.swapAt(k, n)
                mask = digest[(n + digest[(k + digest[(mask + p) % 256]) % 256]) % 256]
                plaintext.append(byte ^ UInt8(mask))
            }

            return Data(plaintext)
        }

        static let reference = (
            blob:
                "tef7w5xvryvA4WKjuCv9uP0oWNi3O1l1kPoW0kXvGzGUWBWNrIWmUzVaP/X8WfskEszKttznYjXPZxHRlUJ/7QRzSvMpDk19MYqIZwlGFuggkEUlT6HDmz3WLfxD4y4g5hZpL6txqJyDobv+vq/NZw==",
            plaintext: #"[{"image_avif":"https:\/\/images.hentainexus.com"#
        )

        static var reproducesReference: Bool {
            guard let data = try? decode(reference.blob) else { return false }
            return String(decoding: data, as: UTF8.self) == reference.plaintext
        }

        private static let host = "hentainexus.com"
        private static let keyLength = 64
        private static let polynomial = 12
        private static let primes = [2, 3, 5, 7, 11, 13, 17, 19]
    }
}
