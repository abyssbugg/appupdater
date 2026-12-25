import Testing
import Foundation
@testable import AppUpdaterCore

private final class NotesStubBox: @unchecked Sendable {
    var responses: [String: (status: Int, body: Data, headers: [String: String])] = [:]
}

private final class NotesStubURLProtocol: URLProtocol {
    static let box = NotesStubBox()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url?.absoluteString ?? ""
        guard let response = Self.box.responses[url] else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        guard let url = request.url,
              let http = HTTPURLResponse(
                url: url,
                statusCode: response.status,
                httpVersion: "HTTP/1.1",
                headerFields: response.headers) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: response.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Suite struct SoftwareUpdateNotesTests {
    private static let catalogGzipBase64 =
        "H4sIAG/2LWsC/31RW2+CMBR+1l/R9R2OMLeoqZhNWGLiNhJxyR6RVmyGhcBh6r9fkYuabHvqSb9rT9nsuE/It8gLmaoptcwBJUJFKZcqntJ18GKM6Mzpszv3" +
        "fR58+h7JElkg8dfPy8WcUAPgKcsSAeAGLvGXi1VAtAeA90YJ3SFmE4DD4WCGFcuM0n1FLMDP00zkeFpqM0MLTI6c6pja/aaOvuUyQqffY1/i5MxDDJM0/qgp" +
        "DKo7DUmFIha5YzFox0ago3gZYdFRG7catYa2MRrao4cWvuA1wdWFcrkpUad1HtesmuapWFffXQg9VulU7FRLKPQWuDYyCyw30GWajcqsMAaN4GwPty28IwrF" +
        "BX8VGC7UNv27SPPc4JSJX8qswm2Yy3+j/LRAN8QrdSu2B/ajYdmGbRFrPLkfTIbja6fOqB0u5/lbnf4PhywrIG0CAAA="

    private static let distXML = """
    <?xml version="1.0" encoding="UTF-8"?>
    <installer-gui-script minSpecVersion="1">
        <title>SU_TITLE</title>
        <choice id="su" description="SU_DESCRIPTION" versStr="SU_VERS" title="SU_TITLE"/>
        <strings language="English">"SU_TITLE" = "Safari";
    "SU_VERS" = "27.3.1";
    "SU_DESCRIPTION" = '&lt;p&gt;This update improves &lt;b&gt;security&lt;/b&gt; and stability.&lt;/p&gt;&lt;p&gt;Recommended for all users.&lt;/p&gt;';
        </strings>
    </installer-gui-script>
    """

    @Test func parseDistExtractsTitleVersionAndPlainText() {
        let note = SoftwareUpdateNotesService.parseDist(
            Self.distXML,
            url: URL(string: "https://dist.stub/safari.dist")!)
        #expect(note.title == "Safari")
        #expect(note.version == "27.3.1")
        let html = try? #require(note.descriptionHTML)
        #expect(html?.contains("security") == true)
        let plain = SoftwareUpdateNotesService.plainText(fromHTML: html ?? "")
        #expect(plain.contains("This update improves security and stability."))
        #expect(plain.contains("Recommended for all users."))
        #expect(!plain.contains("<b>"))
    }

    @Test func parseDistHandlesEscapedApostrophesAndStripsStyles() {
        let xml = """
        <installer-gui-script>
        "SU_TITLE" = "Safari";
        "SU_VERS" = "27.3.1";
        "SU_DESCRIPTION" = '&lt;html&gt;&lt;head&gt;&lt;style&gt;p {font: 11.0px \\'-apple-system\\';}&lt;/style&gt;&lt;/head&gt;&lt;body&gt;&lt;p&gt;Safari 27.3.1 delivers Apple\\'s fastest browser.&lt;/p&gt;&lt;/body&gt;';
        </installer-gui-script>
        """
        let note = SoftwareUpdateNotesService.parseDist(
            xml,
            url: URL(string: "https://dist.stub/safari.dist")!)
        let plain = SoftwareUpdateNotesService.plainText(fromHTML: note.descriptionHTML ?? "")
        #expect(plain.contains("Safari 27.3.1 delivers Apple's fastest browser."))
        #expect(!plain.contains("apple-system"))
        #expect(!plain.contains("font:"))
    }

    @Test func matchByVersionAndTitle() {
        let entry = SystemUpdateEntry(
            id: "macos|Safari-27.3.1",
            kind: .macOS,
            label: "Safari-27.3.1",
            title: "Safari",
            version: "27.3.1",
            installCommand: "sudo softwareupdate -i Safari-27.3.1",
            source: "Software Update")
        let note = SoftwareUpdateNotesService.DistNote(
            url: URL(string: "https://dist.stub/safari.dist")!,
            title: "Safari",
            version: "27.3.1",
            build: nil,
            descriptionHTML: "<p>Security fixes.</p>")
        let matched = SoftwareUpdateNotesService.match(entries: [entry], dists: [note])
        #expect(matched[entry.id] == "Security fixes.")
    }

    @Test func decompressGzipRoundTrip() throws {
        let gz = try #require(Data(base64Encoded: Self.catalogGzipBase64))
        let raw = try #require(SoftwareUpdateNotesService.decompressGzip(gz))
        let text = try #require(String(data: raw, encoding: .utf8))
        #expect(text.contains("142-84285"))
        #expect(text.contains("dist.stub"))
    }

    @Test func notesServiceFetchesCatalogAndDist() async throws {
        NotesStubURLProtocol.box.responses = [
            "https://catalog.stub/catalog.gz": (
                status: 200,
                body: try #require(Data(base64Encoded: Self.catalogGzipBase64)),
                headers: ["Content-Type": "application/gzip"]),
            "https://dist.stub/142-84285.English.dist": (
                status: 200,
                body: Data(Self.distXML.utf8),
                headers: ["Content-Type": "text/xml"]),
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NotesStubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let service = SoftwareUpdateNotesService(
            session: session,
            catalogURL: URL(string: "https://catalog.stub/catalog.gz"),
            cache: nil)
        let entry = SystemUpdateEntry(
            id: "macos|Safari-27.3.1",
            kind: .macOS,
            label: "Safari-27.3.1",
            title: "Safari",
            version: "27.3.1",
            installCommand: "sudo softwareupdate -i Safari-27.3.1",
            source: "Software Update")
        let notes = await service.notes(for: [entry])
        #expect(notes[entry.id]?.contains("security") == true)
    }
}
