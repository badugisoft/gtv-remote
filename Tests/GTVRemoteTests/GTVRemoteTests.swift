import Foundation
import Testing
@testable import GTVRemote

private func makeTempCertDir() -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GTVRemoteTests-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

@Test func generatedCertificatesHaveDistinctUniqueCommonNames() throws {
    let dir1 = makeTempCertDir()
    let dir2 = makeTempCertDir()
    defer {
        try? FileManager.default.removeItem(at: dir1)
        try? FileManager.default.removeItem(at: dir2)
    }

    let mgr1 = CertificateManager(directory: dir1)
    let mgr2 = CertificateManager(directory: dir2)
    mgr1.generateCertificate()
    mgr2.generateCertificate()

    let cn1 = try #require(mgr1.clientCertificateCommonName())
    let cn2 = try #require(mgr2.clientCertificateCommonName())

    #expect(cn1.hasPrefix("\(CertificateManager.legacyCommonName)-"))
    #expect(cn2.hasPrefix("\(CertificateManager.legacyCommonName)-"))
    #expect(cn1 != CertificateManager.legacyCommonName)
    #expect(cn1 != cn2)
}

@Test func upgradeLegacyCertificateLeavesUniqueCertUntouched() throws {
    let dir = makeTempCertDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let mgr = CertificateManager(directory: dir)
    mgr.generateCertificate()

    let originalCN = try #require(mgr.clientCertificateCommonName())
    let originalDER = try #require(mgr.clientCertificateDER())

    let upgraded = mgr.upgradeLegacyCertificateIfNeeded()

    #expect(upgraded == false)
    #expect(mgr.clientCertificateCommonName() == originalCN)
    #expect(mgr.clientCertificateDER() == originalDER)
}

@Test func upgradeLegacyCertificateReplacesLegacyCertWithUniqueCN() throws {
    let dir = makeTempCertDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let mgr = CertificateManager(directory: dir)
    mgr.generateCertificate(commonName: CertificateManager.legacyCommonName)

    #expect(mgr.clientCertificateCommonName() == CertificateManager.legacyCommonName)
    let legacyDER = try #require(mgr.clientCertificateDER())

    let upgraded = mgr.upgradeLegacyCertificateIfNeeded()

    #expect(upgraded == true)
    let newCN = try #require(mgr.clientCertificateCommonName())
    let newDER = try #require(mgr.clientCertificateDER())

    #expect(newCN.hasPrefix("\(CertificateManager.legacyCommonName)-"))
    #expect(newCN != CertificateManager.legacyCommonName)
    #expect(newDER != legacyDER)
}

@Test func resetCertificatesAlwaysGeneratesFreshUniqueCert() throws {
    let dir = makeTempCertDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let mgr = CertificateManager(directory: dir)
    mgr.generateCertificate()

    let firstCN = try #require(mgr.clientCertificateCommonName())
    let firstDER = try #require(mgr.clientCertificateDER())

    mgr.resetCertificates()

    let secondCN = try #require(mgr.clientCertificateCommonName())
    let secondDER = try #require(mgr.clientCertificateDER())

    #expect(secondCN.hasPrefix("\(CertificateManager.legacyCommonName)-"))
    #expect(secondCN != CertificateManager.legacyCommonName)
    #expect(secondCN != firstCN)
    #expect(secondDER != firstDER)
}
