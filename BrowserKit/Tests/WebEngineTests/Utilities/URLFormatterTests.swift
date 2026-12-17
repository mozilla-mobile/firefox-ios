// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import WebEngine

final class URLFormatterTests: XCTestCase {
    // MARK: - Valid cases

    func testGetURLGivenInternalURLThenValidURL() {
        let initialUrl = "internal://example.com"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenStandardURLThenValidInitialURL() {
        let initialUrl = "http://www.mozilla.org"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenAboutConfigURLThenValidInitialURL() {
        let initialUrl = "about:config"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenAboutConfigSpaceURLThenValidEscapedURL() throws {
        let initialUrl = "about: config"
        let subject = DefaultURLFormatter()
        let result = subject.getURL(entry: initialUrl)
        XCTAssertEqual(result?.absoluteString, "about:%20config")
    }

    func testGetURLGivenFileURLThenValidInitialURL() {
        let initialUrl = "file:///f/o/o"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenFtpURLThenValidInitialURL() {
        let initialUrl = "ftp://ftp.mozilla.org"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenNoHttpsURLThenValidURL() {
        let initialUrl = "foo.bar"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://\(initialUrl)")
    }

    func testGetURLGivenNoHttpsURLWithCapitalLetterThenValidURL() {
        let initialUrl = "foo.Bar"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://\(initialUrl)")
    }

    func testGetURLGivenNoHttpsWithSpaceURLThenValidURL() {
        let initialUrl = "foo.bar"
        let givenURL = " \(initialUrl)"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: givenURL)

        XCTAssertEqual(result?.absoluteString, "http://\(initialUrl)")
    }

    func testGetURLGivenIconicSydneyThenValidURL() {
        let initialUrl = "iconic.sydney"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://\(initialUrl)")
    }

    func testGetURLGivenLocalHostHtmlThenValidURL() {
        let initialUrl = "localhost:4242/test-fixture/test-example.html"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://\(initialUrl)")
    }

    func testGetURLGivenLocalHostOnlyThenValidURL() {
        let initialUrl = "localhost"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://\(initialUrl)")
    }

    func testGetURLGivenLocalHostWithPathAndCapitalLettersThenValidURL() {
        let initialUrl = "LoCalhOsT/foo"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://\(initialUrl)")
    }

    func testGetURLGivenMailtoSchemeURLThenValidURL() {
        let initialUrl = "mailto:jsmith@example.com"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenDNSSchemeURLThenValidURL() {
        let initialUrl = "dns://192.168.1.1/ftp.example.org?type=A"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenIPAddressThenValidURL() {
        let initialUrl = "192.168.1.1"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://192.168.1.1")
    }

    func testGetURLGivenIPAddressWithPortThenValidURL() {
        let initialUrl = "192.168.1.1:8080"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://192.168.1.1:8080")
    }

    func testGetURLGivenDomainWithPortThenValidURL() {
        let initialUrl = "mozilla.org:8080"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://mozilla.org:8080")
    }

    func testGetURLGivenHTTPIPAddressWithPortAndPathThenValidInitialURL() {
        let initialUrl = "http://192.168.178.2:8080/"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPSDomainWithPortAndPathThenValidInitialURL() {
        let initialUrl = "https://mozilla.org:8443/path?q=1"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenDomainWithPortAndPathThenValidURL() {
        let initialUrl = "mozilla.org:8080/path"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://mozilla.org:8080/path")
    }

    func testGetURLGivenHTTPDotlessHostThenValidInitialURL() {
        let initialUrl = "http://mozilla"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPSDotlessHostWithPortAndPathThenValidInitialURL() {
        let initialUrl = "https://intranet:8443/portal"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPLocalHostWithPortThenValidInitialURL() {
        let initialUrl = "http://localhost:3000"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPSLocalHostWithPathThenValidInitialURL() {
        let initialUrl = "https://localhost/"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPDotlessHostWithPathThenValidInitialURL() {
        let initialUrl = "http://router/"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenURLWithTrailingNewlineThenTrimmedURL() {
        let initialUrl = "https://mozilla.org\n"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "https://mozilla.org")
    }

    func testGetURLGivenURLWithSurroundingSpacesThenTrimmedURL() {
        let initialUrl = "  https://mozilla.org/path  "
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "https://mozilla.org/path")
    }

    func testGetURLGivenLocalHostWithTrailingSpaceThenTrimmedURL() {
        let initialUrl = "http://localhost:3000 "
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://localhost:3000")
    }

    func testGetURLGivenInternalURLWithSurroundingWhitespaceThenTrimmedURL() {
        let initialUrl = "\tinternal://example.com\n"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "internal://example.com")
    }

    func testGetURLGivenHTTPIPv6AddressWithDottedPathThenValidInitialURL() {
        let initialUrl = "http://[2001:db8::1]/index.html"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPUnderscoreHostWithDottedPathThenValidInitialURL() {
        let initialUrl = "http://my_server/page.html"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPIPv6AddressWithBracketsThenValidInitialURL() {
        let initialUrl = "http://[2001:db8:85a3::8a2e:370:7334]"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPIPv6AddressWithTrailingSlashThenValidInitialURL() {
        let initialUrl = "http://[2001:da8::2]/"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPSIPv6LoopbackWithPortAndPathThenValidInitialURL() {
        let initialUrl = "https://[::1]:8443/path"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPNumericHostThenValidInitialURL() {
        let initialUrl = "http://0123456789"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPUnderscoreHostThenValidInitialURL() {
        let initialUrl = "http://my_server/"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenHTTPShortIPv4ThenValidInitialURL() {
        let initialUrl = "http://127.1/"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, initialUrl)
    }

    func testGetURLGivenBracketedIPv6WithoutSchemeThenValidURL() {
        let initialUrl = "[::1]"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://\(initialUrl)")
    }

    func testGetURLGivenBracketedIPv6WithPortAndPathWithoutSchemeThenValidURL() {
        let initialUrl = "[2001:db8::1]:8080/path"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertEqual(result?.absoluteString, "http://\(initialUrl)")
    }

    // MARK: - Percent encoding before iOS 17

    func testPercentEncodedHTTPURLGivenSpaceInPathThenEncodedURL() {
        let subject = DefaultURLFormatter()

        let result = subject.percentEncodedHTTPURL(from: "https://example.com/a b")

        XCTAssertEqual(result?.absoluteString, "https://example.com/a%20b")
    }

    func testPercentEncodedHTTPURLGivenSpacesInQueryAndFragmentThenEncodedURL() {
        let subject = DefaultURLFormatter()

        let result = subject.percentEncodedHTTPURL(from: "http://example.com:8080?q=a b#frag ment")

        XCTAssertEqual(result?.absoluteString, "http://example.com:8080?q=a%20b#frag%20ment")
    }

    func testPercentEncodedHTTPURLGivenAlreadyEncodedPathThenUnchangedURL() {
        let subject = DefaultURLFormatter()

        let result = subject.percentEncodedHTTPURL(from: "https://example.com/a%20b?q=1")

        XCTAssertEqual(result?.absoluteString, "https://example.com/a%20b?q=1")
    }

    func testPercentEncodedHTTPURLGivenNoSchemeSeparatorThenInvalidURL() {
        let subject = DefaultURLFormatter()

        let result = subject.percentEncodedHTTPURL(from: "example.com/a b")

        XCTAssertNil(result)
    }

    // MARK: - Invalid cases

    func testGetURLGivenEmptyURLThenInvalidURL() {
        let initialUrl = ""
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenFooBarURLThenInvalidURL() {
        let initialUrl = "foobar"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenFooSpaceBarURLThenInvalidURL() {
        let initialUrl = "foo bar"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenURLWithSpaceBeforeTLDThenInvalidURL() {
        let initialUrl = "mozilla. org"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenNumbersThenInvalidURL() {
        let initialUrl = "123"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenPathThenInvalidURL() {
        let initialUrl = "a/b"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenChineseCharactersThenInvalidURL() {
        let initialUrl = "创业咖啡"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenChineseCharactersWithSpaceThenInvalidURL() {
        let initialUrl = "创业咖啡 中国"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenChineseCharactersWithDotAndSpaceThenInvalidURL() {
        let initialUrl = "创业咖啡. 中国"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenAboutSchemeThenInvalidURL() {
        let initialUrl = "about:"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenJavascriptSchemeThenInvalidURL() {
        let initialUrl = "javascript:"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenJavascriptAlertThenInvalidURL() {
        let initialUrl = "javascript:alert(%22hi%22)"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenFtpSchemeThenInvalidURL() {
        let initialUrl = "ftp:"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenNumberWithDotNumberThenInvalidURL() {
        let initialUrl = "127.1"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenNumberEndingWithDotThenInvalidURL() {
        let initialUrl = "999."
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenNegativeDecimalNumberThenInvalidURL() {
        let initialUrl = "-.05"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenPositiveDotsNumbersThenInvalidURL() {
        let initialUrl = "+2.1.0"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenSuffixNotPublicSuffixThenInvalidURL() {
        let initialUrl = "apple.iphone"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenUrlWithSpaceThenInvalidURL() {
        let initialUrl = "http:// shouldfail.com"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenNumbersWithDotsNotFullIPv4ThenInvalidURL() {
        let initialUrl = "1.2.3"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenBracketedInvalidIPv6WithoutSchemeThenInvalidURL() {
        let initialUrl = "[not:an:address]"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenSpaceInDomainThenInvalidURL() {
        let initialUrl = "mo zilla.com"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenSpaceBeforeTLDThenInvalidURL() {
        let initialUrl = "www.firefox .com"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenHTTPURLWithSpaceInDomainThenInvalidURL() {
        let initialUrl = "http://fire fox.com"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenWordThenInvalidURL() {
        let initialUrl = "mozilla"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenInvalidIPv6AddressWithBracketsThenInvalidURL() {
        let initialUrl = "http://[2001:db8::zz]/"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenSpecialCharsThenInvalidURL() {
        let initialUrl = ":/#?&@%+~"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenFirefoxSchemeThenInvalidURL() {
        let initialUrl = "firefox://"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenFeedSchemeURLThenInvalidURL() {
        let initialUrl = "feed://example.com/rss.xml"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenGitSchemeURLThenInvalidURL() {
        let initialUrl = "git://github.com/user/project-name.git"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenSmbSchemeURLThenInvalidURL() {
        let initialUrl = "smb://workgroup;user:password@server/share/folder/file.txt"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenViewSourceSchemeURLThenInvalidURL() {
        let initialUrl = "view-source:http://en.wikipedia.org/wiki/URI_scheme"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }

    func testGetURLGivenNoSchemeDotlessHostThenInvalidURL() {
        let initialUrl = "intranet/path"
        let subject = DefaultURLFormatter()

        let result = subject.getURL(entry: initialUrl)

        XCTAssertNil(result)
    }
}
