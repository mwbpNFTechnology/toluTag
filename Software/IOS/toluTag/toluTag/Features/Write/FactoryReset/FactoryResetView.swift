//
//  FactoryResetView.swift
//  toluTag
//
//  Delete all: pick how the tag's factory reset is unlocked (its PIN or this
//  iPhone's key), confirm, then one tap erases every key and file, writes
//  NXP's certificate back and, if asked, locks the reset again.
//

import SwiftUI

struct FactoryResetView: View {
    @Environment(Router.self) private var router
    @State private var model = FactoryResetViewModel()

    private let accent = Tolu.Palette.coral

    var body: some View {
        ZStack {
            ToluBackground()
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    Group {
                        switch model.stage {
                        case .setup: setupContent
                        case .run: runContent
                        }
                    }
                    .padding(.horizontal, Tolu.Spacing.screen)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)
                bottomBar
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var topBar: some View {
        ZStack {
            MonoLabel(model.stage == .setup ? "delete all · setup" : "delete all",
                      size: 11, color: Tolu.Palette.text, tracking: 2)
            HStack {
                Button {
                    if model.stage == .run && !model.running { model.backToSetup() } else { router.pop() }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .accessibilityLabel("Back")
                Spacer()
            }
        }
        .padding(.horizontal, Tolu.Spacing.screen).padding(.vertical, 10)
        .overlay(Rectangle().fill(Tolu.Palette.line).frame(height: 1), alignment: .bottom)
    }

    // MARK: - Setup

    private var setupContent: some View {
        @Bindable var model = model

        return VStack(alignment: .leading, spacing: 22) {
            ToluHeading(text: "wipe the\nwhole tag", accent: accent).padding(.bottom, 2)

            Text("delete all (factory reset) erases every key, pin, curve and file on the tag, whatever their policy. only nxp's own objects stay: the attestation key, the unique id and the session key. it needs the tag's factory-reset credential, set with write › lock factory reset.")
                .font(.system(size: 13.5)).foregroundStyle(Tolu.Palette.mute).lineSpacing(3)

            VStack(alignment: .leading, spacing: 12) {
                MonoLabel("unlock the factory reset with", size: 9, color: Tolu.Palette.dim, tracking: 1.6)
                ToluTabs(options: ProtectionMethod.allCases, selection: $model.method,
                         title: \.title, accent: accent)
                switch model.method {
                case .pin:
                    HStack {
                        MonoLabel("factory reset pin", size: 9, color: Tolu.Palette.dim, tracking: 1.6)
                        Spacer()
                        Button { model.pinVisible.toggle() } label: {
                            Image(systemName: model.pinVisible ? "eye.slash" : "eye")
                                .font(.system(size: 15)).foregroundStyle(Tolu.Palette.mute)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(model.pinVisible ? "Hide pin" : "Show pin")
                    }
                    PinBlockField(pin: $model.pinText, visible: model.pinVisible, accent: accent)
                    note(icon: "exclamationmark.triangle", color: Tolu.Palette.amber,
                         text: "each wrong pin counts. after \(Se05x.pinMaxAttempts) wrong tries the factory reset locks for good.")
                case .ecKey:
                    note(icon: "faceid", color: accent,
                         text: "for a tag locked to this iphone: face id opens the encrypted session that allows the reset.")
                }
            }

            lockAgainRow

            VStack(alignment: .leading, spacing: 12) {
                note(icon: "checkmark.seal", color: Tolu.Palette.dim,
                     text: "nxp's certificate (0xf0000013) is erased too. the app writes it back in the same tap, from the tag or this iphone's saved copy.")
                note(icon: "rectangle.stack", color: Tolu.Palette.dim,
                     text: "your key records for this tag are removed from the app, since their keys are gone.")
            }

            ToluCheckbox(isOn: $model.confirmed,
                         title: "i understand this erases every key and file on the tag, and can't be undone.",
                         accent: accent)

            if !model.isNfcAvailable {
                Text("nfc isn't available here — run on a real iphone.")
                    .font(.system(size: 12)).foregroundStyle(Tolu.Palette.amber)
            }
        }
    }

    private var lockAgainRow: some View {
        @Bindable var model = model

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                MonoLabel("lock again after", size: 9, color: Tolu.Palette.dim, tracking: 1.6)
                Spacer()
                Toggle("Lock again after", isOn: $model.lockAgain).labelsHidden().tint(accent)
            }
            note(icon: model.lockAgain ? "lock.shield" : "lock.open", color: model.lockAgain ? accent : Tolu.Palette.amber,
                 text: model.lockAgain
                 ? "delete all erases the factory-reset credential too. this claims it again with the same \(model.method == .pin ? "pin" : "iphone key"), so nobody else can."
                 : "the tag is left unlocked: anyone holding it could claim its factory reset and wipe it later.")
        }
    }

    private func note(icon: String, color: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(color).padding(.top, 2)
                .accessibilityHidden(true)
            Text(text).font(.system(size: 12.5)).foregroundStyle(Tolu.Palette.mute).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Run

    private var runContent: some View {
        VStack(spacing: 0) {
            NfcPulseMark(done: model.isComplete, accent: accent).padding(.top, 6)

            Text(title)
                .font(.toluTitle(26)).tracking(-1)
                .multilineTextAlignment(.center)
                .foregroundStyle(Tolu.Palette.text).padding(.top, 10)

            Text(message)
                .font(.system(size: 13.5)).foregroundStyle(Tolu.Palette.mute)
                .multilineTextAlignment(.center).lineSpacing(3)
                .frame(maxWidth: 320).padding(.top, 8)

            if let uniqueId = model.uniqueId {
                MonoLabel("tag \(uniqueId)", size: 9, color: Tolu.Palette.dim, tracking: 0.5)
                    .multilineTextAlignment(.center)
                    .padding(.top, 10)
            }

            stepsCard.padding(.top, 18)

            if let error = model.runError {
                Text(error).font(.system(size: 12.5)).foregroundStyle(accent)
                    .multilineTextAlignment(.center).padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        switch model.outcome {
        case .reset: "wiped"
        case .noCredential: "not locked"
        case nil: "hold the tag to\nthe top of your phone"
        }
    }

    private var message: String {
        switch model.outcome {
        case let .reset(restored, lockedAgain):
            var lines = ["every key and file on the tag was erased."]
            lines.append(restored
                         ? "nxp's certificate was written back."
                         : "nxp's certificate couldn't be written back; the chip can only be verified by a phone that saved it.")
            if lockedAgain {
                lines.append("the factory reset is locked again with the same \(model.method == .pin ? "pin" : "iphone key").")
            } else {
                lines.append("the factory reset is unlocked now: lock it again (write › lock factory reset).")
            }
            if model.recordsRemoved > 0 {
                lines.append("\(model.recordsRemoved) key record\(model.recordsRemoved == 1 ? "" : "s") for this tag removed from the app.")
            }
            return lines.joined(separator: " ")
        case .noCredential:
            return "this tag has no factory-reset credential, so nobody can wipe it yet. lock it first with a pin or this iphone's key (write › lock factory reset)."
        case nil:
            return "keep the tag still while it erases, restores and locks."
        }
    }

    private var stepsCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.steps.enumerated()), id: \.element.id) { index, step in
                StepRow(state: model.state(for: index), title: step.title, hint: step.hint, first: index == 0)
            }
        }
        .background(Tolu.Palette.ink2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Tolu.Palette.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        VStack(spacing: 0) {
            switch model.stage {
            case .setup:
                bigButton("Continue", icon: "arrow.right", enabled: model.canContinue) { model.goToRun() }
            case .run:
                if model.isComplete {
                    bigButton("Done", icon: "checkmark", enabled: true) { router.pop() }
                } else {
                    bigButton(model.actionTitle, icon: "arrow.counterclockwise",
                              enabled: model.isNfcAvailable && !model.running, showsSpinner: model.running) {
                        model.runReset()
                    }
                }
            }
        }
        .padding(.horizontal, Tolu.Spacing.screen).padding(.top, 8).padding(.bottom, 10)
    }

    private func bigButton(_ title: String, icon: String, enabled: Bool,
                           showsSpinner: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if showsSpinner { ProgressView().tint(Tolu.Palette.ink) }
                else { Image(systemName: icon).font(.system(size: 16, weight: .medium)) }
                Text(title).font(.system(size: 16, weight: .semibold))
            }
            .foregroundStyle(Tolu.Palette.ink)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(PressableCardStyle())
        .disabled(!enabled)
    }
}

#Preview {
    NavigationStack { FactoryResetView().environment(Router()) }
        .preferredColorScheme(.dark)
        .tint(Tolu.Palette.coral)
}
