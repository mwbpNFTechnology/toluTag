//
//  NxpTrustAnchors.swift
//  toluTag
//
//  NXP's "Plug and Trust" ECC certificates, built into the app. A tag's
//  attestation certificate (0xF0000013) only counts when it chains up to one
//  of the roots below; a certificate the tag hands over is never trusted on
//  its own.
//
//  Sources:
//  - NXP Plug & Trust middleware, doc/demos/Certificate_Chains/SE051
//    (RootCAvE305.crt, Intermediate-4LayerCAvE205.crt,
//    CloudConn-Intermediate-ECC_OEF_A201.crt) and
//    akm/include/keymaster/se050_keymaster_certificate_chain.h (the SE050
//    A1F4 intermediate).
//  - NXP's CA server, https://www.gp-ca.nxp.com/CA/getCA?caid=… :
//    63709315050010 RootCAvE506 (the root NXP's AN13500 gives) and
//    63709315060023 Intermediate-AttestationCAvE206, which issues the
//    attestation certificates of newer chips (an SE051C, applet 7.2).
//  Each chain was checked with `openssl verify`, the last against a real
//  SE051C's certificate.
//

import Foundation
import Security

enum NxpTrustAnchors {
    /// NXP's roots: the only anchors the chain check accepts.
    static let rootDERs: [[UInt8]] = [
        // NXP RootCAvE305 (P-384, valid to 2037): SE050 and older SE051.
        // SHA-256 c2cd66dee26e4e28d3461c4bb79a75aea24cce7dd9d0b99f4a103b54e2a6d9b6
        der("""
        MIIB1jCCAVmgAwIBAgIBATAMBggqhkjOPQQDAwUAMEExFzAVBgNVBAsMDlBsdWcgYW5kIFRydXN0MQwwCgYDVQQKDANOWFAxGDAWBgNVBAMMD05YUCBSb290Q0F2RTMwNTAeFw0xOTAzMjAxNTI2MDRaFw0zNzAzMjAxNTI2MDRaMEExFzAVBgNVBAsMDlBsdWcgYW5kIFRydXN0MQwwCgYDVQQKDANOWFAxGDAWBgNVBAMMD05YUCBSb290Q0F2RTMwNTB2MBAGByqGSM49AgEGBSuBBAAiA2IABNRrkWrw7iwM3oTw1Ay8I1yzOF+gOTNFzqfn/93N1xcK8kNEA8wNuuVjzsDXKHx7O1jrGZfy7YLjKYTwZR5wURXrE7lpPIwwdWE3OokTmhiMiFXnzSgSHCgtb+VF6nv76aMjMCEwDwYDVR0TAQH/BAUwAwEB/zAOBgNVHQ8BAf8EBAMCAQYwDAYIKoZIzj0EAwMFAANpADBmAjEA7cCFz6PcBHKiHRtbE3qi0Lj9iqxe8/2w8XrLclAYhpMzZOQC05j3ZmgJ22B1bLk3AjEAhVnhuawOZh1Jqwf7zySh/rNJezFhGTyHAjQ9tTfY9eZAdc25feEN4j/Ad+7TF1Rg
        """),
        // NXP RootCAvE506 (P-521, valid to 2081): newer SE051 and A5000.
        // SHA-256 0f353c72ce51d0851f39c3bab7867834e625e9241a226dfd5a11b51e7211f49d
        der("""
            MIICJDCCAYOgAwIBAgIBBTAMBggqhkjOPQQDBAUAMEExFzAVBgNVBAsMDlBsdWcgYW5kIFRydXN0MQwwCgYDVQQKDANOWFAxGDAWBgNVBAMMD05YUCBSb290Q0F2RTUwNjAiGA8yMDIxMTIxNTExNDMyNloYDzIwODExMjE1MTE0MzI2WjBBMRcwFQYDVQQLDA5QbHVnIGFuZCBUcnVzdDEMMAoGA1UECgwDTlhQMRgwFgYDVQQDDA9OWFAgUm9vdENBdkU1MDYwgZswEAYHKoZIzj0CAQYFK4EEACMDgYYABABiD63wcZccqOcxdyj+uW3PLVyE1/oJgl/wMvdgEhmywny3HOoZGsWfA967gZqydcj6n/AYsc20rVOEGsBNYUP/HwFmoVPpLTBwfWlu0JxvnEXuW7lj9AEenRG+Bo5AjnZX/QlY6BkKhzjPcc62Jze9Bt0h6gr67RZHBPkL3leri0M466MjMCEwDwYDVR0TAQH/BAUwAwEB/zAOBgNVHQ8BAf8EBAMCAQYwDAYIKoZIzj0EAwQFAAOBjAAwgYgCQgEIZDkAOF43uv4UI7XEfnZQuMFnYsN6XaZmvo3R/oW0Jqa4+xTGjIIerXubsRiC07UvaKl8uwj4WTe90K+LtrZr5wJCAdAqKemLF6NjLC5p4wExu4ciPOw9K5cFcH83rYU9NSQTkchvxbe/wjX8HMLekqRYwMapF/dF0vtN/TCNmgE+wPBo
            """)
    ]

    /// Intermediates that help build the path to a root. They add no trust
    /// of their own: the roots above are the only anchors.
    static let intermediateDERs: [[UInt8]] = [
        // NXP Intermediate-4LayerCAvE205, issued by RootCAvE305.
        // SHA-256 3fb8226e424157daa6f6095c5cd31f5b8aca61a7a6b61d9f6a426a7e5184bcc8
        der("""
            MIIByjCCAU6gAwIBAgIBBDAMBggqhkjOPQQDAgUAMEExFzAVBgNVBAsMDlBsdWcgYW5kIFRydXN0MQwwCgYDVQQKDANOWFAxGDAWBgNVBAMMD05YUCBSb290Q0F2RTMwNTAeFw0xOTAzMjAxNTQyNTRaFw0zNDAzMjAxNTQyNTRaMFAxFzAVBgNVBAsMDlBsdWcgYW5kIFRydXN0MQwwCgYDVQQKDANOWFAxJzAlBgNVBAMMHk5YUCBJbnRlcm1lZGlhdGUtNExheWVyQ0F2RTIwNTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABO+dHK3Oa4FnkKN9/1JQpR2KarpxmwNRaEG6Zb+kzTwnXRw4Cvknd8IAcjXHqb93VfX5rO+4MjX/gzqYagJByWejJjAkMBIGA1UdEwEB/wQIMAYBAf8CAQEwDgYDVR0PAQH/BAQDAgEGMAwGCCqGSM49BAMCBQADaAAwZQIxAPvXuvlW+zkSBbz0NyyzpgFP1rCjIZOHpfZhaERw/DEj+4aAESa5vgtiR3CspIP5pAIwRsD1Z9fdBnPSlaVMmNAXjAlZFPhbV7A0OXydSYhI8M5uTENrdqzvsYYr2jfqIEcp
            """),
        // CloudConn-Intermediate-040050010001A201-ECC (SE051 dev kit, OEF A201).
        // SHA-256 7fc473a29dc410680d9ca27c90c868773bf945901152286e4c48b2d92ae0db6e
        der("""
            MIIBujCCAWGgAwIBAgIKBABQAQABogEAADAKBggqhkjOPQQDAjBQMRcwFQYDVQQLDA5QbHVnIGFuZCBUcnVzdDEMMAoGA1UECgwDTlhQMScwJQYDVQQDDB5OWFAgSW50ZXJtZWRpYXRlLTRMYXllckNBdkUyMDUwHhcNMTkwNTE1MDAwMDAwWhcNMzQwNTExMDAwMDAwWjBdMRcwFQYDVQQLDA5QbHVnIGFuZCBUcnVzdDEMMAoGA1UECgwDTlhQMTQwMgYDVQQDDCtDbG91ZENvbm4tSW50ZXJtZWRpYXRlLTA0MDA1MDAxMDAwMUEyMDEtRUNDMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEeEU5NJJXLvoO0NY8kquOVZluA+pQBPMxONWqVqxob/wXXjwxfcG7Jxla4yACIyyAR8Um6yhkDcK4T7gtf28rHKMWMBQwEgYDVR0TAQH/BAgwBgEB/wIBADAKBggqhkjOPQQDAgNHADBEAiAXmSyR388EKFo40juspNEHhhLbFvlsa5hpEJTxii/xGQIgL9mWlD18LvnA9qutAmBE7UnA2tC5GoX30IwBQENAWTo=
            """),
        // CloudConn-Intermediate-040050010004A1F4-ECC (SE050, OEF A1F4).
        // SHA-256 103948fcfdaaf2b712a07f47a6168f390845b1cf9d4dd7e907320924ceaa6cfd
        der("""
            MIIBujCCAWGgAwIBAgIKBABQAQAEofQAADAKBggqhkjOPQQDAjBQMRcwFQYDVQQLDA5QbHVnIGFuZCBUcnVzdDEMMAoGA1UECgwDTlhQMScwJQYDVQQDDB5OWFAgSW50ZXJtZWRpYXRlLTRMYXllckNBdkUyMDUwHhcNMTkwNjE4MDAwMDAwWhcNMzQwNjE0MDAwMDAwWjBdMRcwFQYDVQQLDA5QbHVnIGFuZCBUcnVzdDEMMAoGA1UECgwDTlhQMTQwMgYDVQQDDCtDbG91ZENvbm4tSW50ZXJtZWRpYXRlLTA0MDA1MDAxMDAwNEExRjQtRUNDMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAENi7KN2Z6tbFuhjRrqgHbxzUWSCUrdPmFP8xpsIOEHM8WJPvj8D+MCeu6Y2WU/ILhxp1Y3TJ2hGZtV4foO3pqNqMWMBQwEgYDVR0TAQH/BAgwBgEB/wIBADAKBggqhkjOPQQDAgNHADBEAiB0waPl4dcbmqbLUfQRscoPVzSeqT2dfdwg0W0g/FlaPgIgS2ppnaRASzc5rCOeVk5AeMb2j7IKeHDyeMRP0wlaptU=
            """),
        // NXP Intermediate-AttestationCAvE206, issued by RootCAvE506.
        // SHA-256 62f4ad2a78cfd694d249ee9c576333efe0079d76c7f14a1b9fde211ce18a41fa
        der("""
            MIIB+DCCAVegAwIBAgIBBDAMBggqhkjOPQQDAgUAMEExFzAVBgNVBAsMDlBsdWcgYW5kIFRydXN0MQwwCgYDVQQKDANOWFAxGDAWBgNVBAMMD05YUCBSb290Q0F2RTUwNjAiGA8yMDIxMTIxNTExNTQzNVoYDzIwNzExMjE1MTE1NDM1WjBVMRcwFQYDVQQLDA5QbHVnIGFuZCBUcnVzdDEMMAoGA1UECgwDTlhQMSwwKgYDVQQDDCNOWFAgSW50ZXJtZWRpYXRlLUF0dGVzdGF0aW9uQ0F2RTIwNjBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABJmeN0Nf+9xwePE6PgBbqdumxvib0VDXeZA9r/hLJSDN7gUBVb6tST9iX4lOsEpUMV6GhE7kpYx4Rx6cphSRY7SjJjAkMBIGA1UdEwEB/wQIMAYBAf8CAQAwDgYDVR0PAQH/BAQDAgEGMAwGCCqGSM49BAMCBQADgYwAMIGIAkIBJUshKqhKjOmeMY82+gYPM3he9EKozqsEghTmR51op4zKcT+FFLGyNE73nMVUqIHSaGJl+DWQ+IyDdV6vHmymcS0CQgFWl3Hln19zYZLo6f/kN3uCA45XqbCFnxybFrPTWVOUeR5q5y/RBVEiCVxBYhTBHiVEGOdJcTAH0efLligSnyp0Zg==
            """)
    ]

    static var roots: [SecCertificate] {
        rootDERs.compactMap { SecCertificateCreateWithData(nil, Data($0) as CFData) }
    }

    static var intermediates: [SecCertificate] {
        intermediateDERs.compactMap { SecCertificateCreateWithData(nil, Data($0) as CFData) }
    }

    private static func der(_ base64: String) -> [UInt8] {
        [UInt8](Data(base64Encoded: base64.filter { !$0.isWhitespace }) ?? Data())
    }
}
