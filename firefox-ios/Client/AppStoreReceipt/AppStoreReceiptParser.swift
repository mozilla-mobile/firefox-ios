// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import SwiftASN1

/// Reads the original build number from the cached App Store receipt without verifying its signature.
///
/// The parser reads the first three entries of the signed container in order.
///
/// 1. Format version
/// 2. Hash algorithms
/// 3. Receipt data
///    - Field 19 holds the original build number.
struct AppStoreReceiptParser {
    /// Both content types are defined in PKCS #7.
    /// https://www.rfc-editor.org/rfc/rfc2315.html#section-14
    private let signedContainerType: ASN1ObjectIdentifier = [1, 2, 840, 113549, 1, 7, 2]
    private let receiptDataType: ASN1ObjectIdentifier = [1, 2, 840, 113549, 1, 7, 1]

    /// Apple stores the original `CFBundleVersion` in field 19.
    /// https://developer.apple.com/library/archive/releasenotes/General/ValidateAppStoreReceipt/Chapters/ReceiptFields.html#//apple_ref/doc/uid/TP40010573-CH106-SW_9
    private let originalAppVersionField = 19

    /// Returns the original build number, or `nil` if it’s missing, empty, or unreadable.
    func originalAppVersion(in data: Data) -> String? {
        var fields = receiptFields(from: data)?.makeIterator()
        while let node = fields?.next(), let field = decodeField(node) {
            if field.number == originalAppVersionField {
                return buildNumber(from: field.value)
            }
        }
        return nil
    }

    private func decodeField(_ node: ASN1Node) -> (number: Int, value: ASN1OctetString)? {
        try? BER.sequence(node, identifier: .sequence) { nodes in
            let number = try Int(berEncoded: &nodes)
            _ = try Int(berEncoded: &nodes) // Field format version
            let value = try ASN1OctetString(berEncoded: &nodes)
            return (number, value)
        }
    }

    private func buildNumber(from value: ASN1OctetString) -> String? {
        // The type and length come before the text.
        if let text = try? ASN1UTF8String(derEncoded: value.bytes),
           let buildNumber = String(bytes: text.bytes, encoding: .utf8),
           !buildNumber.isEmpty {
            return buildNumber
        }
        return nil
    }

    private func receiptFields(from data: Data) -> ASN1NodeCollection? {
        if let container = try? BER.parse(Array(data)),
           let signedData = content(in: container, expectedType: signedContainerType),
           let entries = childNodes(in: signedData, expectedType: .sequence),
           let receipt = embeddedReceipt(in: entries),
           let payload = try? BER.parse(receipt.bytes) {
            return childNodes(in: payload, expectedType: .set)
        }
        return nil
    }

    /// The receipt follows the format version and the list of hash functions.
    /// https://www.rfc-editor.org/rfc/rfc2315.html#section-9.1
    private func embeddedReceipt(in entries: ASN1NodeCollection) -> ASN1OctetString? {
        var nodes = entries.makeIterator()
        let formatVersion = try? Int(berEncoded: &nodes)
        let hashAlgorithms = nodes.next()
        let receiptContainer = nodes.next()

        if formatVersion != nil,
           hashAlgorithms?.identifier == .set,
           let receiptContainer,
           let receipt = content(in: receiptContainer, expectedType: receiptDataType) {
            return try? ASN1OctetString(berEncoded: receipt)
        }
        return nil
    }

    private func childNodes(in node: ASN1Node, expectedType: ASN1Identifier) -> ASN1NodeCollection? {
        if node.identifier == expectedType, case .constructed(let children) = node.content {
            return children
        }
        return nil
    }

    /// Both containers use tag 0 for their content.
    /// https://www.rfc-editor.org/rfc/rfc2315.html#section-7
    private func content(in container: ASN1Node, expectedType: ASN1ObjectIdentifier) -> ASN1Node? {
        try? BER.sequence(container, identifier: .sequence) { nodes in
            let contentType = try ASN1ObjectIdentifier(berEncoded: &nodes)
            if contentType == expectedType {
                return try BER.explicitlyTagged(&nodes, tagNumber: 0, tagClass: .contextSpecific) { content in content }
            }
            return nil
        }
    }
}
