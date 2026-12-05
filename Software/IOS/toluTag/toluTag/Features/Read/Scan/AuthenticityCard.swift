//
//  AuthenticityCard.swift
//  toluTag
//
//  The scan result's authenticity check: whether NXP's signature holds, and
//  the facts it covers (unique id, origin). When it doesn't hold, it says why
//  and offers the chip's certificate to share.
//

import SwiftUI

struct AuthenticityCard: View {
    let authenticity: TagAuthenticity
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MonoLabel("authenticity", size: 10, color: statusColor, tracking: 1.8)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: authenticity.isVerified ? "checkmark.seal.fill" : "xmark.seal.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(statusColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(authenticity.isVerified ? "genuine nxp chip" : "not verified")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Tolu.Palette.text)
                    Text(authenticity.failureReason
                         ?? "the chip signed this answer with its factory key, and nxp's certificate vouches for that key.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Tolu.Palette.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)

            if let uniqueId = authenticity.uniqueId {
                InfoRow(label: "unique id · signed", value: uniqueId, valueColor: accent)
            }
            if let origin = authenticity.origin {
                InfoRow(label: "origin · signed", value: "\(origin.name) — \(origin.detail)", valueColor: origin.color)
            }
            if let note = authenticity.originNote {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundStyle(Tolu.Palette.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if authenticity.publicKeyMatches == true {
                InfoRow(label: "public key · signed", value: "matches the key read from the tag", valueColor: accent)
            }
            if let subject = authenticity.certificateSubject {
                InfoRow(label: "certificate", value: "\(subject) · \(certificateSource)")
            }
            if let issuer = authenticity.certificateIssuer {
                InfoRow(label: "issued by", value: issuer, valueColor: Tolu.Palette.mute)
            }
            if !authenticity.isVerified, let pem = authenticity.certificatePEM {
                ShareLink(item: pem) {
                    Label("share certificate", systemImage: "square.and.arrow.up")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(accent)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: Tolu.Radius.card, style: .continuous)
                .fill(Tolu.Palette.ink3)
                .overlay(
                    RoundedRectangle(cornerRadius: Tolu.Radius.card, style: .continuous)
                        .stroke(statusColor.opacity(0.35), lineWidth: 1)
                )
        )
    }

    private var statusColor: Color {
        authenticity.isVerified ? accent : Tolu.Palette.coral
    }

    private var certificateSource: String {
        if authenticity.certificateFromSavedCopy { return "saved copy" }
        return authenticity.certificateSaved ? "read from the tag, now saved" : "read from the tag"
    }
}

#Preview {
    var verified = TagAuthenticity()
    verified.failureReason = nil
    verified.uniqueId = "0x0000040050010001a20100000000000000000000"
    verified.origin = .onChip
    verified.publicKeyMatches = true
    verified.certificateSubject = "NXP Die ID-AUTH"
    verified.certificateIssuer = "CloudConn-Intermediate-040050010001A201-ECC"

    var failed = TagAuthenticity()
    failed.failureReason = "the answer isn't signed by the key in the chip's NXP certificate."
    failed.certificatePEM = "-----BEGIN CERTIFICATE-----"

    return VStack(spacing: 14) {
        AuthenticityCard(authenticity: verified, accent: Tolu.Palette.lime)
        AuthenticityCard(authenticity: failed, accent: Tolu.Palette.lime)
    }
    .padding()
    .background(Tolu.Palette.ink)
}
