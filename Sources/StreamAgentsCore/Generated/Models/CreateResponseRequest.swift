//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class CreateResponseRequest: Sendable, Encodable {
    let audio: AudioSource?
    /// A file for the agent to read: a PDF or a Word document. The router reads the text of the file before the turn starts. The agent can use the file in this turn and in later turns of the conversation. You cannot set both files and audio.
    let files: [FileSource]?
    let images: [ImageSourcePayload]?
    /// The maximum number of output tokens for this answer, reasoning included, and for the replies after its tool calls. By default, the session value applies. If a client device does not have the turn.settings permission, the response is a 403.
    let maxOutputTokens: Int?
    /// The reasoning effort for this answer and for the replies after its tool calls. It must be an effort that the LLM of the session accepts, for example "none", "minimal", "low", "medium", "high" or "max". By default, the session value applies. If a client device does not have the turn.settings permission, the response is a 403.
    let reasoningEffort: String?
    /// The ID of an earlier response to regenerate or edit, in a conversation in Stream Chat. With an empty text, the agent answers the question of that response again. With text, the text replaces the question. If you set replaces, you must set request_id. You cannot set replaces with images, audio, videos, files or ui_action.
    let replaces: String?
    /// A unique ID for each question. The SDKs make it. A retry with the same ID and content starts no new turn. You must set it in a conversation of an end user in Stream Chat. A session that is not stored in Stream Chat ignores it.
    let requestId: String?
    /// The text of the question. The agent answers it as if the person said it. It can be empty if you set audio, images, files or replaces.
    let text: String
    /// The action of the person in the generated UI of an earlier reply, for example a tap or a form submit. It is an object with the reply (message_id), the format of the UI (format), the action (name) and its data (payload). It must be 8 KB or smaller as JSON. The message of the person has it in custom.ai_ui_action. The model gets it after the text.
    let uiAction: [String: RawJSON]?
    /// Video clips for the agent. The router takes frames at equal intervals from each clip and gives them to the vision skill with their timestamps. If a client device does not have the session.video permission, the response is a 403.
    let videos: [VideoSource]?

    init(audio: AudioSource? = nil, files: [FileSource]? = nil, images: [ImageSourcePayload]? = nil, maxOutputTokens: Int? = nil, reasoningEffort: String? = nil, replaces: String? = nil, requestId: String? = nil, text: String, uiAction: [String: RawJSON]? = nil, videos: [VideoSource]? = nil) {
        self.audio = audio
        self.files = files
        self.images = images
        self.maxOutputTokens = maxOutputTokens
        self.reasoningEffort = reasoningEffort
        self.replaces = replaces
        self.requestId = requestId
        self.text = text
        self.uiAction = uiAction
        self.videos = videos
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(audio, forKey: .audio)
        try container.encodeIfPresent(files, forKey: .files)
        try container.encodeIfPresent(images, forKey: .images)
        try container.encodeIfPresent(maxOutputTokens, forKey: .maxOutputTokens)
        try container.encodeIfPresent(reasoningEffort, forKey: .reasoningEffort)
        try container.encodeIfPresent(replaces, forKey: .replaces)
        try container.encodeIfPresent(requestId, forKey: .requestId)
        try container.encode(text, forKey: .text)
        try container.encodeIfPresent(uiAction, forKey: .uiAction)
        try container.encodeIfPresent(videos, forKey: .videos)
    }

}
