// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import Common

final class ContentDispositionTests: XCTestCase {
    func testIsAttachment_attachmentType_isTrue() {
        XCTAssertTrue(ContentDisposition.isAttachment("attachment"))
        XCTAssertTrue(ContentDisposition.isAttachment("attachment; filename=\"a.pdf\""))
    }

    func testIsAttachment_differentCase_isTrue() {
        XCTAssertTrue(ContentDisposition.isAttachment("Attachment"))
        XCTAssertTrue(ContentDisposition.isAttachment("ATTACHMENT; filename=a.html"))
    }

    func testIsAttachment_surroundingWhitespace_isTrue() {
        XCTAssertTrue(ContentDisposition.isAttachment("  attachment"))
        XCTAssertTrue(ContentDisposition.isAttachment("\tattachment ;filename=a.pdf"))
    }

    func testIsAttachment_otherTypes_isFalse() {
        XCTAssertFalse(ContentDisposition.isAttachment("inline"))
        XCTAssertFalse(ContentDisposition.isAttachment("inline; filename=attachment.pdf"))
        XCTAssertFalse(ContentDisposition.isAttachment("attachmentfoo"))
        XCTAssertFalse(ContentDisposition.isAttachment("form-data; name=\"attachment\""))
    }

    func testIsAttachment_missingOrEmpty_isFalse() {
        XCTAssertFalse(ContentDisposition.isAttachment(nil as String?))
        XCTAssertFalse(ContentDisposition.isAttachment(""))
        XCTAssertFalse(ContentDisposition.isAttachment(";"))
    }

    func testIsAttachment_response_readsHeaderCaseInsensitively() {
        let url = URL(string: "https://example.com/file")!
        let attachment = HTTPURLResponse(url: url,
                                         statusCode: 200,
                                         httpVersion: "HTTP/2",
                                         headerFields: ["content-disposition": "Attachment; filename=a.pdf"])
        let inline = HTTPURLResponse(url: url,
                                     statusCode: 200,
                                     httpVersion: "HTTP/2",
                                     headerFields: ["Content-Disposition": "inline"])
        let nonHTTP = URLResponse(url: url, mimeType: "text/html", expectedContentLength: 0, textEncodingName: nil)

        XCTAssertTrue(ContentDisposition.isAttachment(attachment))
        XCTAssertFalse(ContentDisposition.isAttachment(inline))
        XCTAssertFalse(ContentDisposition.isAttachment(nonHTTP))
        XCTAssertFalse(ContentDisposition.isAttachment(nil as URLResponse?))
    }
}
