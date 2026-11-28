import XCTest
@testable import YanMacLauncher

final class YanMacLauncherTests: XCTestCase {
    override func setUp() {
        L10n.refresh(for: .spanish)
    }

    func testVersionComparisonIsNumeric() {
        XCTAssertTrue(GameManager.isVersion("v1.10", newerThan: "1.9"))
        XCTAssertTrue(GameManager.isVersion("1.0.1", newerThan: "1.0"))
        XCTAssertFalse(GameManager.isVersion("1.0", newerThan: "1.0.0"))
        XCTAssertFalse(GameManager.isVersion("v0.9", newerThan: "1.0"))
    }

    func testParsePercentage() {
        XCTAssertEqual(GameManager.parsePercentage(from: "######## 73.2%"), 0.732)
        XCTAssertEqual(GameManager.parsePercentage(from: "150%"), 1.0)
        XCTAssertNil(GameManager.parsePercentage(from: "sin porcentaje"))
    }

    func testCurlFailureMessages() {
        XCTAssertTrue(GameManager.curlFailureMessage(6).contains("conexión"))
        XCTAssertTrue(GameManager.curlFailureMessage(23).contains("espacio"))
        XCTAssertTrue(GameManager.curlFailureMessage(60).contains("certificado"))
        XCTAssertTrue(GameManager.curlFailureMessage(99).contains("99"))
    }

    func testEveryProfileMatchesItsOwnSettings() {
        for profile in GraphicsProfile.allCases {
            XCTAssertLessThan(profile.graphicsModeIndex, graphicsModes.count)
        }
        // Dos perfiles no deben ser indistinguibles, o la tarjeta "seleccionada" sería ambigua.
        let combos = Set(GraphicsProfile.allCases.map { "\($0.graphicsModeIndex)-\($0.reduceMetalValidation)" })
        XCTAssertEqual(combos.count, GraphicsProfile.allCases.count)
    }
}

extension YanMacLauncherTests {
    func testUnsafeZipEntriesAreDetected() {
        XCTAssertEqual(GameManager.unsafeZipEntry(in: ["ok/a.txt", "../evil"]), "../evil")
        XCTAssertEqual(GameManager.unsafeZipEntry(in: ["a/../../b"]), "a/../../b")
        XCTAssertEqual(GameManager.unsafeZipEntry(in: ["/etc/passwd"]), "/etc/passwd")
        XCTAssertNil(GameManager.unsafeZipEntry(in: ["mod/data/file..txt", "mod/b.dll"]))
    }

    func testExtractionRejectsPathTraversalZip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("yanmac-zip-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let zip = dir.appendingPathComponent("evil.zip")
        let make = Process()
        make.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        make.arguments = ["-c", "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1],'w'); z.writestr('../escaped.txt','x'); z.close()", zip.path]
        try make.run()
        make.waitUntilExit()
        let dest = dir.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        XCTAssertThrowsError(try GameManager.unzipWithProgress(zip.path, to: dest.path) { _, _ in })
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("escaped.txt").path))
    }

    func testSha256OfKnownContent() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("yanmac-sha-test.txt")
        try "abc".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(GameManager.sha256Hex(of: url),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testEnglishTranslationIsUsed() {
        L10n.refresh(for: .english)
        defer { L10n.refresh(for: .spanish) }
        XCTAssertEqual(L10n.t("Descarga cancelada."), "Download cancelled.")
        XCTAssertEqual(String(format: L10n.t("✔ Juego instalado en %@"), "/tmp"), "✔ Game installed at /tmp")
    }
}
