//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class SessionPayload: Sendable, Decodable {
    /// The name of the agent config that the session started from. It does not change when the config gets a new name.
    let agent: String?
    let agentId: String
    /// The ID of the call while voice runs. It is the session ID, unless the request set call. It is empty while the conversation is in text.
    let callId: String
    /// How the call that the router placed for a session ended.
    let callOutcome: SessionCallOutcome?
    let callType: String
    /// The time when the session ended. It is absent while the session runs.
    let closedAt: Date?
    /// The ID of the agent config of the session. It is absent for a session with no config.
    let configId: String?
    /// If true, the model context does not contain the older history.
    let contextTruncated: Bool?
    /// The Stream Chat channel of the conversation, for text and speech. It is empty for an incognito session.
    let conversationId: String?
    let createdAt: Date
    let custom: [String: RawJSON]?
    let description: String?
    /// The party that caused the end of a session. With none, the agent or the app ended it. With caller, the person on the call caused the end. With router, the router caused the end. With vendor, a model vendor caused the end. With carrier, the phone carrier caused the end. With customer_config, the configuration or the key of the app caused the end. With customer_credit, the credit or the spend limits of the organization caused the end.
    let endFault: SessionEndFault?
    /// The reason why the session ended. Each reason has a fault and a stage: agent_hangup, the agent hung up (fault none, stage conversation); transferred, the agent handed the caller to a person (fault none, stage conversation); hangup, the caller left (fault caller, stage conversation); alone, only the agent was connected to the call for too long (fault caller, stage conversation); max_duration, the voice session reached its maximum duration (fault none, stage conversation); idle, the voice session was idle for too long (fault caller, stage conversation); start, nobody joined the phone call in time (fault carrier, stage ringing); unanswered, the call placed was never answered (fault caller, stage ringing); voicemail, an answering machine picked up the call placed, and the agent left its message or hung up (fault none, stage ringing); closed, the session was closed through the API, or replaced by a newer one (fault none, stage conversation); shutdown, the router ended the session as it shut down (fault router, stage conversation); agent_failed, the agent left the call or answered no turn for a failure of the router's own (fault router, stage conversation); model_failed, a model vendor failed: the agent left the call or answered no turn (fault vendor, stage conversation); model_config_refused, the model failed on the customer's own key or model, or refused a setting, and the agent answered no turn (fault customer_config, stage conversation); model_no_credit, the credit or spend limits refused the model's work, and the agent answered no turn (fault customer_credit, stage conversation).
    let endReason: SessionEndReason?
    /// The stage of a session when it ended. With ringing, no person was on the line of the phone call yet. With conversation, the session was open.
    let endStage: SessionEndStage?
    /// The ID of the session that this session continues from. It is absent for a new session.
    let forkedFrom: String?
    let id: String
    /// If true, the router records nothing about the session.
    let incognito: Bool?
    /// The instructions of the agent: the instructions of the session or of its config. Only a server-side caller gets it.
    let instructions: String?
    /// The time of the last answer of the agent. Use it to sort conversations by recent use.
    let lastResponseAt: Date?
    /// The provider and model of the LLM, after routing selects one.
    let llm: String?
    /// The maximum duration of a voice call on this session in seconds, or 0 for unlimited. It is absent on a text-only session when neither the session nor its agent config set one.
    let maxDurationSeconds: Int?
    /// How the user takes part in the session. With text, the conversation is in text. With voice, it is on a call. With video, the agent receives video of the user. The value only goes from text or voice to video.
    let modality: SessionModality
    /// How the session hears and speaks. With cascade, it uses a transcriber, an LLM and a voice. With native, it uses one speech-to-speech model. With text, the conversation is in text.
    let mode: SessionMode?
    /// Model settings of one session. They replace the settings of the agent config.
    let modelOverwrites: ModelOverwritesPayload?
    /// The time when the session was pinned. It is absent if the session is not pinned.
    let pinnedAt: Date?
    let projectId: String?
    /// The shard that stores the session and its logs. It is present on a listed session of a deployment with shards.
    let region: String?
    /// The reasons for the review score. Only a server-side caller gets it.
    let reviewNotes: String?
    /// The review score of the conversation, from 1 to 5. The router writes it a few seconds after the conversation ends. Only a server-side caller gets it.
    let reviewScore: Int?
    /// Whether the session still runs.
    let state: SessionState
    /// The provider and model of a speech-to-speech conversation, after routing selects one.
    let sts: String?
    /// The provider and model of the transcriber, after the agent first hears a person.
    let stt: String?
    /// The provider and model of the subagent.
    let subagent: String?
    /// A summary of the conversation from a model. The router writes it a few seconds after the conversation ends. A session with no speech has no summary. Only a server-side caller gets it.
    let summary: String?
    /// The team that the usage of the session counts against. It is the team of the token. If the token has no team, it is the team of the request. If the request has no team, it is the team tag of the agent config. It is absent if the session counts against no team.
    let team: String?
    /// If true, the conversation is in text, with no call.
    let text: Bool?
    let title: String?
    /// The provider and model of the speech.
    let tts: String?
    /// The usage of all requests of a call, failed requests included. It is absent while the call runs.
    let usage: CallUsage?
    /// The user ID that the agent used to join the call. This user does not own the session.
    let userId: String
    let video: SessionVideo?
    /// The voice ID of the provider. If the session set no voice, it is the default voice of the provider.
    let voice: String?

    init(agent: String? = nil, agentId: String, callId: String, callOutcome: SessionCallOutcome? = nil, callType: String, closedAt: Date? = nil, configId: String? = nil, contextTruncated: Bool? = nil, conversationId: String? = nil, createdAt: Date, custom: [String: RawJSON]? = nil, description: String? = nil, endFault: SessionEndFault? = nil, endReason: SessionEndReason? = nil, endStage: SessionEndStage? = nil, forkedFrom: String? = nil, id: String, incognito: Bool? = nil, instructions: String? = nil, lastResponseAt: Date? = nil, llm: String? = nil, maxDurationSeconds: Int? = nil, modality: SessionModality, mode: SessionMode? = nil, modelOverwrites: ModelOverwritesPayload? = nil, pinnedAt: Date? = nil, projectId: String? = nil, region: String? = nil, reviewNotes: String? = nil, reviewScore: Int? = nil, state: SessionState, sts: String? = nil, stt: String? = nil, subagent: String? = nil, summary: String? = nil, team: String? = nil, text: Bool? = nil, title: String? = nil, tts: String? = nil, usage: CallUsage? = nil, userId: String, video: SessionVideo? = nil, voice: String? = nil) {
        self.agent = agent
        self.agentId = agentId
        self.callId = callId
        self.callOutcome = callOutcome
        self.callType = callType
        self.closedAt = closedAt
        self.configId = configId
        self.contextTruncated = contextTruncated
        self.conversationId = conversationId
        self.createdAt = createdAt
        self.custom = custom
        self.description = description
        self.endFault = endFault
        self.endReason = endReason
        self.endStage = endStage
        self.forkedFrom = forkedFrom
        self.id = id
        self.incognito = incognito
        self.instructions = instructions
        self.lastResponseAt = lastResponseAt
        self.llm = llm
        self.maxDurationSeconds = maxDurationSeconds
        self.modality = modality
        self.mode = mode
        self.modelOverwrites = modelOverwrites
        self.pinnedAt = pinnedAt
        self.projectId = projectId
        self.region = region
        self.reviewNotes = reviewNotes
        self.reviewScore = reviewScore
        self.state = state
        self.sts = sts
        self.stt = stt
        self.subagent = subagent
        self.summary = summary
        self.team = team
        self.text = text
        self.title = title
        self.tts = tts
        self.usage = usage
        self.userId = userId
        self.video = video
        self.voice = voice
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.agent = try container.decodeIfPresent(String.self, forKey: .agent)
        self.agentId = try container.decode(String.self, forKey: .agentId)
        self.callId = try container.decode(String.self, forKey: .callId)
        self.callOutcome = try container.decodeIfPresent(SessionCallOutcome.self, forKey: .callOutcome)
        self.callType = try container.decode(String.self, forKey: .callType)
        self.closedAt = try container.decodeIfPresent(Date.self, forKey: .closedAt)
        self.configId = try container.decodeIfPresent(String.self, forKey: .configId)
        self.contextTruncated = try container.decodeIfPresent(Bool.self, forKey: .contextTruncated)
        self.conversationId = try container.decodeIfPresent(String.self, forKey: .conversationId)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.custom = try container.decodeIfPresent([String: RawJSON].self, forKey: .custom)
        self.description = try container.decodeIfPresent(String.self, forKey: .description)
        self.endFault = try container.decodeIfPresent(SessionEndFault.self, forKey: .endFault)
        self.endReason = try container.decodeIfPresent(SessionEndReason.self, forKey: .endReason)
        self.endStage = try container.decodeIfPresent(SessionEndStage.self, forKey: .endStage)
        self.forkedFrom = try container.decodeIfPresent(String.self, forKey: .forkedFrom)
        self.id = try container.decode(String.self, forKey: .id)
        self.incognito = try container.decodeIfPresent(Bool.self, forKey: .incognito)
        self.instructions = try container.decodeIfPresent(String.self, forKey: .instructions)
        self.lastResponseAt = try container.decodeIfPresent(Date.self, forKey: .lastResponseAt)
        self.llm = try container.decodeIfPresent(String.self, forKey: .llm)
        self.maxDurationSeconds = try container.decodeIfPresent(Int.self, forKey: .maxDurationSeconds)
        self.modality = try container.decode(SessionModality.self, forKey: .modality)
        self.mode = try container.decodeIfPresent(SessionMode.self, forKey: .mode)
        self.modelOverwrites = try container.decodeIfPresent(ModelOverwritesPayload.self, forKey: .modelOverwrites)
        self.pinnedAt = try container.decodeIfPresent(Date.self, forKey: .pinnedAt)
        self.projectId = try container.decodeIfPresent(String.self, forKey: .projectId)
        self.region = try container.decodeIfPresent(String.self, forKey: .region)
        self.reviewNotes = try container.decodeIfPresent(String.self, forKey: .reviewNotes)
        self.reviewScore = try container.decodeIfPresent(Int.self, forKey: .reviewScore)
        self.state = try container.decode(SessionState.self, forKey: .state)
        self.sts = try container.decodeIfPresent(String.self, forKey: .sts)
        self.stt = try container.decodeIfPresent(String.self, forKey: .stt)
        self.subagent = try container.decodeIfPresent(String.self, forKey: .subagent)
        self.summary = try container.decodeIfPresent(String.self, forKey: .summary)
        self.team = try container.decodeIfPresent(String.self, forKey: .team)
        self.text = try container.decodeIfPresent(Bool.self, forKey: .text)
        self.title = try container.decodeIfPresent(String.self, forKey: .title)
        self.tts = try container.decodeIfPresent(String.self, forKey: .tts)
        self.usage = try container.decodeIfPresent(CallUsage.self, forKey: .usage)
        self.userId = try container.decode(String.self, forKey: .userId)
        self.video = try container.decodeIfPresent(SessionVideo.self, forKey: .video)
        self.voice = try container.decodeIfPresent(String.self, forKey: .voice)
    }

}
