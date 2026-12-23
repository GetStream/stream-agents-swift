//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

@available(iOS 15.0, macOS 12.0, *)
public struct StreamingMessageView: View {
    var content: String
    var isGenerating: Bool
    
    private let letterInterval: TimeInterval?
    
    @State private var displayedText: String
    @State private var characterQueue: [Character] = []
    @State private var adaptiveStep: Int = 1
    @State private var typingTimer: Timer?
    // Whether the reply is finished, which the typing timer reads: it was made with an earlier
    // copy of the view, whose `isGenerating` it keeps.
    @State private var isFinished: Bool
    @StateObject private var codeHighlighting = CodeHighlighting()

    @Environment(\.aiThinkingTurn) private var turn
    @Environment(\.aiMarkdownImageLoading) private var imageLoading
    @Injected(\.aiAppearance.colors) private var colors
    @Injected(\.aiAppearance.fonts) private var fonts
    @Injected(\.aiAppearance.tokens.layout) private var layout
    
    // How long text that arrives takes to type out, when no fixed pace is given.
    private static let catchUpDuration: TimeInterval = 0.4
    // How often the text steps on when it keeps up with what arrives: about one frame.
    private static let frameInterval: TimeInterval = 1.0 / 60
    private static let supportedChartLanguages = ["json", "chart", "chartjs", "echarts", "highcharts", "vega-lite", "vegalite"]
    
    /// Creates a streaming Markdown view.
    ///
    /// - Parameters:
    ///   - content: Markdown text to display.
    ///   - isGenerating: Whether the reply is still streaming. When `false`, the initial text
    ///     shows immediately.
    ///   - letterInterval: Seconds per character for a fixed typing pace. When `nil` (the default),
    ///     the pace adapts to keep up with arriving chunks within about 0.4 seconds.
    public init(
        content: String,
        isGenerating: Bool,
        letterInterval: TimeInterval? = nil
    ) {
        self.content = content
        self.isGenerating = isGenerating
        self.letterInterval = letterInterval
        // A finished reply shows its text from its first layout: a row that starts out empty has
        // no height, so a list makes many more rows than fit, and they grow as they scroll in.
        _displayedText = State(initialValue: isGenerating ? "" : content)
        _isFinished = State(initialValue: !isGenerating)
    }
    
    public var body: some View {
        let spacing = layout.spacingSm
        Markdown(MarkdownContent(displayedText).loadingImages(imageLoading))
            // The basic theme is a web page's: headings up to twice the text's size, and an em or
            // more between blocks. A reply's blocks are 12 pt apart, its headings 20, 17 and 15 pt
            // beside its 17 pt text. The theme styles each heading level on its own.
            .markdownBlockStyle(\.paragraph) { configuration in
                configuration.label
                    .fixedSize(horizontal: false, vertical: true)
                    .markdownMargin(top: 0, bottom: spacing)
            }
            .markdownBlockStyle(\.heading1) { Self.heading($0, level: 1, spacing: spacing) }
            .markdownBlockStyle(\.heading2) { Self.heading($0, level: 2, spacing: spacing) }
            .markdownBlockStyle(\.heading3) { Self.heading($0, level: 3, spacing: spacing) }
            .markdownBlockStyle(\.heading4) { Self.heading($0, level: 4, spacing: spacing) }
            .markdownBlockStyle(\.heading5) { Self.heading($0, level: 5, spacing: spacing) }
            .markdownBlockStyle(\.heading6) { Self.heading($0, level: 6, spacing: spacing) }
            // The text's own bullet an em before the item, rather than a drawn disc 1.5 em before it.
            .markdownBulletedListMarker(BlockStyle { _ in
                Text("•").relativeFrame(minWidth: .em(1), alignment: .trailing)
            })
            .markdownBlockStyle(\.codeBlock) { cfg in
                if #available(iOS 16.0, *), let spec = Self.chartSpec(cfg) {
                    USpecChartView(spec: spec)
                } else {
                    // Not a chart language, not valid ChartSpec JSON, or Swift Charts is unavailable: render as code block
                    CodeBlockView(configuration: cfg, highlighting: codeHighlighting)
                }
            }
            .markdownBlockStyle(\.table) { cfg in
                // A table shows from iOS 16, as its grid does.
                if #available(iOS 16.0, *) {
                    TableBlockView(configuration: cfg)
                }
            }
            .modifier(StreamingAppearanceModifier(colors: colors, fonts: fonts))
            .onAppear {
                isFinished = !isGenerating
                if !isGenerating {
                    self.characterQueue = []
                    self.displayedText = content
                    return
                }
                // The text shown before it disappeared stays: only the rest is typed.
                queueRest(of: content)
                startTypingTimer()
            }
            .onDisappear {
                stopTypingTimer()
            }
            .transformPreference(AnswerWritingKey.self) { writing in
                writing = (writing ?? false) || isGenerating || !characterQueue.isEmpty
            }
            .onChange(of: characterQueue, perform: { _ in
                if characterQueue.isEmpty && !isGenerating {
                    finishTyping()
                }
            })
            .addChangeListeners(
                content: content,
                isGenerating: isGenerating,
                onContentChange: { _, newValue in
                    // A finished reply can still change, such as when its last words arrive late.
                    if !isGenerating && characterQueue.isEmpty {
                        self.displayedText = newValue
                    } else {
                        queueRest(of: newValue)
                    }
                },
                onIsGeneratingChange: { oldValue, newValue in
                    isFinished = !newValue
                    if newValue {
                        queueRest(of: content)
                        if typingTimer == nil {
                            startTypingTimer()
                        }
                    } else if oldValue {
                        queueRest(of: content)
                        if characterQueue.isEmpty {
                            finishTyping()
                        }
                    }
                }
            )
    }

    // What `newText` adds after the text it shares with `oldText`. It compares Unicode scalars,
    // since a chunk can end inside a character, such as an emoji and its skin tone.
    func getNewChunk(oldText: String, newText: String) -> String {
        let old = oldText.unicodeScalars
        let new = newText.unicodeScalars
        var oldIndex = old.startIndex
        var newIndex = new.startIndex
        while oldIndex != old.endIndex, newIndex != new.endIndex, old[oldIndex] == new[newIndex] {
            old.formIndex(after: &oldIndex)
            new.formIndex(after: &newIndex)
        }
        return String(String.UnicodeScalarView(new[newIndex...]))
    }

    // Queues what `text` adds to the text shown and queued. Text that doesn't carry on from what
    // is shown replaces it at once.
    private func queueRest(of text: String) {
        let typed = displayedText + String(characterQueue)
        if text.unicodeScalars.starts(with: typed.unicodeScalars) {
            characterQueue.append(contentsOf: getNewChunk(oldText: typed, newText: text))
        } else if text.unicodeScalars.starts(with: displayedText.unicodeScalars) {
            characterQueue = Array(getNewChunk(oldText: displayedText, newText: text))
        } else {
            characterQueue = []
            displayedText = text
        }
        if letterInterval == nil {
            adaptiveStep = Self.adaptiveCharactersPerTick(queuedCount: characterQueue.count)
        }
    }

    private func finishTyping() {
        if displayedText != content {
            displayedText = content
        }
        stopTypingTimer()
    }

    func startTypingTimer() {
        typingTimer?.invalidate()
        let fixedCount = letterInterval.map { Self.charactersPerTick(letterInterval: $0) }
        let interval = letterInterval.map { Self.tickInterval(letterInterval: $0) } ?? Self.frameInterval
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            // Scheduled on the main run loop.
            MainActor.assumeIsolated {
                guard !self.characterQueue.isEmpty else {
                    // Typed out after the reply finished, in case that went by between updates.
                    if self.isFinished {
                        self.stopTypingTimer()
                    }
                    return
                }
                let count = fixedCount ?? self.adaptiveStep
                let next = self.characterQueue.prefix(count)
                self.displayedText.append(contentsOf: next)
                self.characterQueue.removeFirst(next.count)
            }
        }
        // In a list, an answer waits for the reasoning above it to show and fold first.
        if let start = turn.flatMap({ $0.clock.answerStart(in: $0.key) }), start > Date() {
            timer.fireDate = start
        }
        typingTimer = timer
    }

    private func stopTypingTimer() {
        typingTimer?.invalidate()
        typingTimer = nil
    }

    // Without a fixed `letterInterval`, each queued batch types out within `catchUpDuration`.
    static func adaptiveCharactersPerTick(queuedCount: Int) -> Int {
        guard queuedCount > 0 else { return 1 }
        let frames = (catchUpDuration / frameInterval).rounded()
        let count = (Double(queuedCount) / frames).rounded(.up)
        return max(1, Int(min(count, 10000)))
    }

    // The text is shown at most once a frame, a few letters at a time, at the pace of
    // `letterInterval`: a tick lasts as long as the letters it shows.
    static func tickInterval(letterInterval: TimeInterval) -> TimeInterval {
        guard letterInterval.isFinite, letterInterval > 0 else { return frameInterval }
        return max(letterInterval * Double(charactersPerTick(letterInterval: letterInterval)), frameInterval)
    }

    static func charactersPerTick(letterInterval: TimeInterval) -> Int {
        guard letterInterval > 0, letterInterval.isFinite else { return letterInterval > 0 ? 1 : .max }
        let count = (frameInterval / letterInterval).rounded(.up)
        return Int(min(count, 10000))
    }

    // The sizes of the heading levels from the first, beside the text's 17 pt: 20, 17 and 15 pt,
    // growing with it. A level past the last takes the last.
    private static let headingSizes: [CGFloat] = [20 / 17, 1, 15 / 17]

    // A semibold heading of `level`, from 1.
    @MainActor
    private static func heading(_ configuration: BlockConfiguration, level: Int, spacing: CGFloat) -> some View {
        configuration.label
            .markdownMargin(top: 0, bottom: spacing)
            .markdownTextStyle {
                FontWeight(.semibold)
                FontSize(.em(headingSizes[min(level, headingSizes.count) - 1]))
            }
    }

    /// The chart a code block describes: its language is one charts are written in, and its
    /// JSON is a chart spec.
    private static func chartSpec(_ configuration: CodeBlockConfiguration) -> USpec? {
        guard let language = configuration.language, supportedChartLanguages.contains(language.lowercased()),
              let data = configuration.content.data(using: .utf8) else { return nil }
        return try? ChartSpecParser.parse(data)
    }
}

@available(iOS 15.0, macOS 12.0, *)
private struct StreamingAppearanceModifier: ViewModifier {
    let colors: AIAppearance.Colors
    let fonts: AIAppearance.Fonts

    func body(content: Content) -> some View {
        content
            .foregroundStyle(Color(colors.assistantMessageText))
            .tint(Color(colors.assistantMessageLink))
            .markdownTextStyle {
                if let bodyFont = fonts.assistantMessage {
                    FontFamily(.font(bodyFont))
                }
            }
            .markdownTextStyle(\.code) {
                if let codeFont = fonts.inlineCode {
                    FontFamily(.font(codeFont))
                } else {
                    FontFamilyVariant(.monospaced)
                    FontSize(.em(0.94))
                }
                if let bg = colors.inlineCodeBackground {
                    BackgroundColor(Color(bg))
                }
            }
    }
}
