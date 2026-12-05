//
//  LockTagView.swift
//  toluTag
//
//  Two-stage lock: explain what a factory reset is, pick who may still reset
//  the tag (nobody, a PIN, or this iPhone) and confirm, then one tap claims
//  the factory-reset credential and verifies.
//

import SwiftUI

struct LockTagView: View {
    @Environment(Router.self) private var router
    @State private var model = LockTagViewModel()

    private let accent = Tolu.Palette.amber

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
            MonoLabel(model.stage == .setup ? "lock · setup" : "lock",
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
            ToluHeading(text: "lock factory\nreset", accent: accent).padding(.bottom, 2)

            Text("a factory reset (deleteall) wipes every key and file on the tag, whatever their policy. this tag ships without the credential that allows it, so anyone holding the tag could create one and wipe it. locking claims that credential first, for the choice below.")
                .font(.system(size: 13.5)).foregroundStyle(Tolu.Palette.mute).lineSpacing(3)

            VStack(alignment: .leading, spacing: 12) {
                MonoLabel("who can still reset it", size: 9, color: Tolu.Palette.dim, tracking: 1.6)
                ToluTabs(options: FactoryResetLockMethod.allCases, selection: $model.method,
                         title: \.title, accent: accent)
                if model.method == .pin {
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
                }
                note(icon: methodIcon, color: accent, text: methodNote)
            }

            VStack(alignment: .leading, spacing: 12) {
                note(icon: "trash", color: Tolu.Palette.dim,
                     text: "single deletes still follow each object's own policy: objects created with \"allow delete\" can still be removed.")
                note(icon: "checkmark.seal", color: Tolu.Palette.dim,
                     text: "nxp's own objects (attestation key, unique id) were never erasable; this protects yours.")
            }

            ToluCheckbox(isOn: $model.confirmed, title: confirmation, accent: accent)

            if !model.isNfcAvailable {
                Text("nfc isn't available here — run on a real iphone.")
                    .font(.system(size: 12)).foregroundStyle(Tolu.Palette.amber)
            }
        }
    }

    private var methodIcon: String {
        switch model.method {
        case .random: "lock.shield"
        case .pin: "lock.fill"
        case .ecKey: "faceid"
        }
    }

    private var methodNote: String {
        switch model.method {
        case .random:
            "a random secret nobody keeps: nobody, including you, can ever factory-reset this tag."
        case .pin:
            "whoever knows this pin can factory-reset the tag. after \(model.pinAttempts) wrong tries it locks, and nobody ever can. the app doesn't save it."
        case .ecKey:
            "only this iphone, after face id, can factory-reset the tag. if this iphone's key is lost (a new or erased phone), nobody ever can."
        }
    }

    private var confirmation: String {
        switch model.method {
        case .random:
            "i understand this is permanent: nobody, including me, can ever factory-reset this tag."
        case .pin:
            "i understand only this pin can factory-reset the tag, and if i forget it nobody ever can."
        case .ecKey:
            "i understand only this iphone can factory-reset the tag, and if its key is lost nobody ever can."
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
                Text(error).font(.system(size: 12.5)).foregroundStyle(Tolu.Palette.coral)
                    .multilineTextAlignment(.center).padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        switch model.outcome {
        case .locked, .alreadyThisPhone: "locked"
        case .alreadySet: "already set"
        case nil: "hold the tag to\nthe top of your phone"
        }
    }

    private var message: String {
        switch model.outcome {
        case .locked(.random):
            "factory reset is locked on this tag for good. deleteall can never run on it."
        case .locked(.pin):
            "factory reset is locked to your pin. only that pin can wipe this tag (write › delete all)."
        case .locked(.ecKey):
            "factory reset is locked to this iphone. only this iphone, after face id, can wipe this tag (write › delete all)."
        case .alreadyThisPhone:
            "this tag's factory reset was already locked to this iphone. nothing changed."
        case .alreadySet(let type):
            "this tag already has a factory-reset credential (\(type.lowercased())). the app can't tell who set it: if it wasn't you, whoever did can still wipe the tag."
        case nil:
            "keep the tag still while it locks and verifies."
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
                    bigButton(model.actionTitle, icon: "lock.shield",
                              enabled: model.isNfcAvailable && !model.running, showsSpinner: model.running) {
                        model.runLock()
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
    NavigationStack { LockTagView().environment(Router()) }
        .preferredColorScheme(.dark)
        .tint(Tolu.Palette.amber)
}
