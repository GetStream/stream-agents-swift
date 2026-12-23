//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

/// The default field rendered by ``MessageComposer``.
///
/// A rounded field that floats over the conversation: glass on iOS 26 and later, which the
/// conversation shows through, and before that filled, with an outline and a shadow
/// (`AIAppearance.colors.composerBackground` and `composerBorder`).
///
/// While it is empty and not focused it is one row: the leading view (``AddAttachmentsButton``),
/// the text field, the input trailing view (``SpeechToTextButton``) and the send button's place.
/// Once it is focused or has text, the text gets a row of its own above those buttons. The text
/// field is multi-line (a single line before iOS 16). Attachment thumbnails and the active
/// chat-option chip show above the text when those are present on the composer state.
///
/// It asks its ``MessageComposerFactory`` for the views of the slots:
/// ``MessageComposerFactory/makeLeadingComposerView(options:)``,
/// ``MessageComposerFactory/makeComposerInputTrailingView(options:)`` and
/// ``MessageComposerFactory/makeTrailingComposerView(options:)``.
///
/// The leading view's tap opens the attachment menu (``MessageComposerState/attachmentMenuShown``),
/// which grows out of it and hides it while it's open.
///
/// The send button's place holds the stop button while a response is generating, the send
/// button while there is something to send, and otherwise the factory's trailing view, such as
/// a button into voice mode.
///
/// While the ``SpeechHandler`` records, the field is one row in place of both layouts: a button
/// that cancels the dictation in the leading view's place, a waveform of how loud the microphone
/// is in the text's place, then the input trailing view (``SpeechToTextButton``'s stop button)
/// and the send button. Once it stops, a status takes the waveform's place until the last words
/// are transcribed, beside the cancel button and a disabled send button. What is heard goes into
/// the text meanwhile, and shows once the dictation is over. Cancelling puts back the text from before it started, and sending stops it and sends
/// what was heard.
///
/// `MessageComposerInputView` observes ``MessageComposerState/isTextFieldFocused`` and keeps
/// the keyboard in sync: set `isTextFieldFocused = true` to programmatically focus
/// the field and `false` to dismiss the keyboard. Sending sets it to `false`
/// (``MessageComposerState/clearAfterSending()``), so the keyboard goes down.
///
/// Override ``MessageComposerFactory/makeComposerInputView(options:)`` to replace this
/// view with your own implementation while keeping the rest of the composer intact.
@available(iOS 15.0, macOS 12.0, *)
public struct MessageComposerInputView<Factory: MessageComposerFactory>: View {
    private let factory: Factory
    @ObservedObject var composerState: MessageComposerState
    @ObservedObject var speechHandler: SpeechHandler

    @Injected(\.aiAppearance.colors) private var colors
    @Injected(\.aiAppearance.fonts) private var fonts
    @Injected(\.aiAppearance.images) private var images
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    private let placeholderText: String?

    var onMessageSend: (MessageData) -> Void
    var onStopGenerating: (() -> Void)?

    @FocusState var isFocused: Bool
    // What cancelling a dictation puts back, since what is heard replaces the text.
    @State private var textBeforeDictation = ""

    /// - Parameters:
    ///   - factory: Makes the views of the leading, input trailing and trailing slots.
    ///   - composerState: The draft, its attachments and chat option.
    ///   - speechHandler: The composer's dictation, which sending stops.
    ///   - placeholder: Shown while the field is empty, or nil for the default.
    ///   - onMessageSend: Called with what the person sends.
    ///   - onStopGenerating: Called when the person taps the stop button.
    public init(
        factory: Factory,
        composerState: MessageComposerState,
        speechHandler: SpeechHandler,
        placeholder: String? = nil,
        onMessageSend: @escaping (MessageData) -> Void,
        onStopGenerating: (() -> Void)? = nil
    ) {
        self.factory = factory
        self.composerState = composerState
        self.speechHandler = speechHandler
        self.placeholderText = placeholder
        self.onMessageSend = onMessageSend
        self.onStopGenerating = onStopGenerating
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !composerState.attachments.isEmpty {
                // It runs past the padding to the field's edges. Each photo keeps room of its own
                // around it for its remove button.
                SelectedAttachmentsRow(composerState: composerState, edgeInset: layout.spacingXs)
                    // The photos' scroll view would take any height it is offered, which leaves
                    // the field fewer lines. Only the field gives way when the screen is short.
                    .fixedSize(horizontal: false, vertical: true)
                    .padding([.top, .horizontal], layout.spacingXs)
            }

            if let selectedChatOption = composerState.selectedChatOption {
                SelectedChatOptionChip(option: selectedChatOption) {
                    withAnimation {
                        composerState.selectedChatOption = nil
                    }
                }
                .padding([.top, .horizontal], layout.spacingSm)
                .fixedSize(horizontal: false, vertical: true)
            }

            if isDictating {
                HStack(spacing: layout.spacingSm) {
                    cancelDictationButton
                        .padding(.horizontal, layout.spacingXs)
                    if speechHandler.isTranscribing {
                        TranscribingStatus()
                    } else {
                        DictationWaveform(levels: speechHandler.levels)
                    }
                    actions
                }
                .frame(minHeight: layout.buttonHitTargetMinHeight)
            } else {
                // The text field stays the same view in both layouts, so it keeps the keyboard as
                // the buttons move below it. The buttons are made again in their new place.
                HStack(spacing: 0) {
                    if !isExpanded {
                        leading
                    }
                    textField
                        .padding(.horizontal, isExpanded ? layout.spacingMd : 0)
                        .padding(.top, isExpanded ? layout.spacingSm + layout.spacingXxxs : 0)
                        .padding(.bottom, isExpanded ? layout.spacingXxxs : 0)
                    if !isExpanded {
                        actions
                    }
                }
                .frame(minHeight: isExpanded ? 0 : layout.buttonHitTargetMinHeight)

                if isExpanded {
                    HStack(spacing: 0) {
                        leading
                        Spacer(minLength: 0)
                        actions
                    }
                    .frame(minHeight: layout.buttonHitTargetMinHeight)
                }
            }
        }
        .modifier(FieldSurface(colors: colors, layout: layout))
        .onAppear {
            if composerState.isTextFieldFocused {
                isFocused = true
            }
        }
        .onChange(of: composerState.isTextFieldFocused) { newValue in
            isFocused = newValue
        }
        .onChange(of: isFocused) { newValue in
            // So setting it again focuses the field after the person dismissed the keyboard.
            if composerState.isTextFieldFocused != newValue {
                composerState.isTextFieldFocused = newValue
            }
        }
        .onChange(of: composerState.text) { newText in
            if newText.isEmpty {
                speechHandler.stop()
            }
        }
        .onChange(of: speechHandler.isRecording) { isRecording in
            if isRecording {
                textBeforeDictation = composerState.text
            }
        }
    }

    // What is heard goes into the text, but the field shows the waveform, and then that it's
    // transcribing, until the last words are in.
    private var isDictating: Bool {
        speechHandler.isRecording || speechHandler.isTranscribing
    }

    // One row while there is nothing to edit; the text above the buttons once there is.
    private var isExpanded: Bool {
        isFocused || !composerState.text.isEmpty
    }

    // At least as wide as the text's padding, so the text keeps clear of the edge without a
    // leading view.
    private var leading: some View {
        ZStack(alignment: .leading) {
            Color.clear.frame(width: layout.spacingMd, height: 0)
            factory.makeLeadingComposerView(options: .init(onTap: { composerState.attachmentMenuShown = true }))
                .padding(.horizontal, layout.spacingXs)
                // The attachment menu grows out of the "+", so it goes at once, and comes back as
                // the menu folds almost to a circle on it.
                .opacity(composerState.attachmentMenuShown ? 0 : 1)
                .animation(
                    composerState.attachmentMenuShown ? .easeOut(duration: 0.06) : .easeInOut(duration: 0.1).delay(0.16),
                    value: composerState.attachmentMenuShown
                )
        }
    }

    // At least as wide as the text's padding, as the leading view is.
    private var actions: some View {
        ZStack(alignment: .trailing) {
            Color.clear.frame(width: layout.spacingMd, height: 0)
            HStack(spacing: speechHandler.isTranscribing ? 0 : layout.spacingXs) {
                // Out of sight while it transcribes, but still there: the dictation button is what
                // puts the last words into the text.
                factory.makeComposerInputTrailingView(
                    options: .init(composerState: composerState, speechHandler: speechHandler)
                )
                .frame(width: speechHandler.isTranscribing ? 0 : nil)
                .opacity(speechHandler.isTranscribing ? 0 : 1)
                .allowsHitTesting(!speechHandler.isTranscribing)
                .accessibilityHidden(speechHandler.isTranscribing)
                primaryAction
            }
            .padding(.trailing, layout.spacingXs)
        }
    }

    private var cancelDictationButton: some View {
        Button {
            speechHandler.stop()
            composerState.text = textBeforeDictation
        } label: {
            images.composerCancelDictation
                .font(fonts.composerIcon)
                .foregroundStyle(Color(colors.composerIcon))
                .frame(width: layout.iconSizeMd, height: layout.iconSizeMd)
                .padding(layout.buttonPaddingYSm)
                .background(Circle().fill(Color(tokenColors.buttonSecondaryBackground)))
                .contentShape(Circle())
        }
        .accessibilityLabel(L10n.Composer.cancelDictation)
    }

    // Before iOS 16 a text field can't grow as its text wraps, so it stays one line.
    @ViewBuilder
    private var textField: some View {
        let label = placeholderText ?? L10n.Composer.placeholderAskAnything
        Group {
            if #available(iOS 16, *) {
                TextField(text: $composerState.text, prompt: placeholder, axis: .vertical) {
                    Text(label)
                }
                .lineLimit(1...5)
            } else {
                TextField(text: $composerState.text, prompt: placeholder) {
                    Text(label)
                }
            }
        }
        .textFieldStyle(.plain)
        .font(fonts.composerInput)
        .focused($isFocused)
    }

    private var placeholder: Text {
        Text(placeholderText ?? L10n.Composer.placeholderAskAnything)
            .foregroundColor(Color(colors.composerPlaceholder))
    }

    // The stop button while a response is generating, the send button once there is something
    // to send or while dictating (disabled while the last words are transcribed), and the factory's trailing view otherwise.
    @ViewBuilder
    private var primaryAction: some View {
        if composerState.isGenerating {
            Button {
                onStopGenerating?()
            } label: {
                images.composerStopGenerating
                    .font(fonts.composerIcon)
                    .foregroundStyle(Color(colors.composerSendButtonIcon))
                    .frame(width: layout.iconSizeMd, height: layout.iconSizeMd)
                    .padding(layout.buttonPaddingYSm)
                    .background(Circle().fill(Color(colors.composerSendButtonBackground)))
                    .contentShape(Circle())
            }
            .accessibilityLabel(L10n.Composer.stopGenerating)
        } else if canSend || isDictating {
            Button {
                send()
            } label: {
                images.composerSend
                    .resizable()
                    .scaledToFit()
                    .font(fonts.composerSendButtonIcon)
                    .foregroundStyle(Color(speechHandler.isTranscribing ? tokenColors.textDisabled : colors.composerSendButtonIcon))
                    .frame(width: layout.iconSizeMd, height: layout.iconSizeMd)
                    .padding(layout.buttonPaddingYSm)
                    .background(
                        Circle().fill(Color(speechHandler.isTranscribing ? tokenColors.backgroundUtilityDisabled : colors.composerSendButtonBackground))
                    )
                    .contentShape(Circle())
            }
            .disabled(speechHandler.isTranscribing)
            .accessibilityLabel(L10n.Composer.send)
        } else {
            factory.makeTrailingComposerView(options: .init())
        }
    }

    private func send() {
        // Stopped first, also while it is starting, so what it hears doesn't come back into the
        // empty composer. With nothing heard yet, sending only stops the dictation.
        speechHandler.stop()
        guard canSend else { return }
        onMessageSend(.init(text: text, attachments: composerState.attachments, chatOption: composerState.selectedChatOption))
        composerState.clearAfterSending()
    }

    var text: String {
        composerState.text
    }

    // Something to send: text, or files without text.
    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !composerState.attachments.isEmpty
    }
}

@available(iOS 15.0, macOS 12.0, *)
public extension MessageComposerInputView where Factory == DefaultMessageComposerFactory {
    /// Creates the input with the default factory's views: ``AddAttachmentsButton`` and
    /// ``SpeechToTextButton`` inside the field.
    init(
        composerState: MessageComposerState,
        speechHandler: SpeechHandler,
        placeholder: String? = nil,
        onMessageSend: @escaping (MessageData) -> Void,
        onStopGenerating: (() -> Void)? = nil
    ) {
        self.init(
            factory: .shared,
            composerState: composerState,
            speechHandler: speechHandler,
            placeholder: placeholder,
            onMessageSend: onMessageSend,
            onStopGenerating: onStopGenerating
        )
    }
}

// Glass where the system has it, which the conversation shows through and which answers a
// touch. Before, the field is filled, with an outline and a shadow.
@available(iOS 15.0, macOS 12.0, *)
private struct FieldSurface: ViewModifier {
    let colors: AIAppearance.Colors
    let layout: DesignSystemTokens.Layout

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: layout.radius3xl)
        if #available(iOS 26, macOS 26, *) {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            content
                .background(
                    shape
                        .fill(Color(colors.composerBackground))
                        .elevation(light: layout.lightElevation3, dark: layout.darkElevation3)
                )
                .overlay(shape.strokeBorder(Color(colors.composerBorder)))
        }
    }
}
