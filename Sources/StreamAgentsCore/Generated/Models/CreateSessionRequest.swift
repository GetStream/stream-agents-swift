//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class CreateSessionRequest: Sendable, Encodable {
    /// The name of the agent config to start from. It must be the name of one of your agent configs. You cannot set both agent and config_id.
    let agent: String?
    /// The ID that groups the transcripts and statistics of the agent. Only a server-side caller can set it. By default, the router uses the agent_id of the agent config. Without one, a voice session of a server-side caller uses the call ID. Other sessions get a new ID.
    let agentId: String?
    /// If true, the agent makes short sounds of agreement while a participant speaks.
    let backchannel: Bool?
    /// An existing Stream call, by its type and ID.
    let call: SessionCall?
    /// The ID of the agent config to start from. The other fields of this request replace the values of the config. You cannot set both config_id and agent.
    let configId: String?
    /// The connections for the session connector bindings of the agent config. Each connection must be a connection of the verified caller to the connector of the binding. By default, a binding uses the only connection of the caller to its connector.
    let connectorBindings: [SessionConnectorBinding]?
    /// If true, the model context does not contain the older history.
    let contextTruncated: Bool?
    /// Your own data about the session. The router stores it and does not read it. You can query sessions by it.
    let custom: [String: RawJSON]?
    /// A long note about the conversation. A session search looks in it and in the title.
    let description: String?
    /// The model that controls the floor of an agent, and the maximum wait after the caller stops. With an empty object, the router uses its default rules. In an update, if you do not set it or set it to null, the stored value does not change. Any other value replaces the whole stored value.
    let floorControl: FloorControl?
    /// The first words of the agent when it joins, before a person speaks.
    let greeting: GreetingPayload?
    /// The previous messages of a conversation that your backend stores, oldest first. The model gets them before the first response. The router does not record them. The messages must have 60000 characters of text or fewer in total. Only a server-side caller can set it.
    let history: [HistoryMessage]?
    /// The ID of the session. It must have only the letters A-Z and a-z, digits, "-" and "_", and 64 characters or fewer. It must not be the ID of an earlier session. The router stores a UUID in lowercase. By default, the router makes a UUIDv7.
    let id: String?
    /// If true, the router records nothing about the session: no session record, turns, transcript or Stream Chat channel. You cannot fork the session. You cannot get it after it ends.
    let incognito: Bool?
    /// Instructions for the agent in this session only. They replace the instructions of the agent config. By default, the agent uses the instructions of the config. Only a server-side caller can set them.
    let instructions: String?
    /// Words of your business that the transcriber can get wrong. The list must have 100 items or fewer. A provider with no vocabulary support ignores them.
    let keyterms: [String]?
    /// Language hints for all modalities.
    let languages: [String]?
    /// The LLM, as provider/model or a capability shortcut. Only a server-side caller can set it. By default, the session uses the llm of the agent config, or llm-fast if there is no config.
    let llm: String?
    /// The maximum duration of a voice call on this session in seconds before the router ends it automatically. It replaces limits.max_duration_seconds of the agent config. Only a server-side caller can set it. By default, the session uses the limit of the config (1800 seconds). The value 0 means unlimited.
    let maxDurationSeconds: Int?
    /// The maximum number of tokens in one response of the model. Only a server-side caller can set it.
    let maxTokens: Int?
    /// The maximum number of tool rounds after the last user message. After them, the model gets no tools and must answer. With a negative number, the router never removes the tools. Only a server-side caller can set it. Defaults to 8. The value 0 means 8.
    let maxToolRounds: Int?
    /// The memory settings of a session.
    let memory: SessionMemory?
    /// The minimum confidence of the transcript for the agent to answer. Below it, the agent asks what the user meant.
    let minConfidence: Double?
    /// Model settings of one session. They replace the settings of the agent config.
    let modelOverwrites: ModelOverwritesPayload?
    /// If true, the agent placed the call. The agent waits until a recording ends and answers phone menus.
    let navigating: Bool?
    /// The phone number of a session. With it, the agent can transfer the call.
    let phone: SessionPhone?
    /// The project of the conversation. From a server-side caller, the router also adds it as the cost tag "project", unless tags or the agent config set that tag.
    let projectId: String?
    /// How the router gives a conversation back to the model when a session continues it.
    let resumeHistory: ResumeHistory?
    /// The page of your app that the browser returns to after a login or a consent that the chat requires. The browser gets connection_id and status in the query. By default, the browser goes back to the dashboard. The URL must follow the rules of return_url of createAuthorization.
    let returnUrl: String?
    /// The model for web search, or none for no search tool. Only a server-side caller can set it. By default, the session uses the search of the agent config, or search-fast if there is no config.
    let search: String?
    /// If true, voice starts when the session opens, as with startSessionVoice. The operation returns when the agent is on the call. If you set call, start_voice must be true.
    let startVoice: Bool?
    /// The speech-to-speech model. When voice starts, this model hears and speaks, and the session uses no stt, llm or tts. Only a server-side caller can set it. By default, the session uses the sts of the agent config.
    let sts: String?
    /// The speech-to-text model. Only a server-side caller can set it. By default, the session uses the stt of the agent config, or en-low-latency if there is no config.
    let stt: String?
    /// Cost labels that the router adds to each request of the session. The router merges them with the tags of the agent config. For a key in both, the router uses the value of the session. Only a server-side caller can set it.
    let tags: [String: String]?
    /// The team that the router counts the usage of the session under. The spend limits of the team apply. It must have only letters, digits, _, . and -. If the token has a team, the value must be that team. Only a server-side caller can set it. By default, the session uses the team of the token, or the team tag of the agent config.
    let team: String?
    /// The IANA time zone of the end user, for example Europe/Amsterdam. The agent uses it for dates in this session. If the user is not anonymous and the session is not incognito, the router also stores it as the time zone of the user. It must be a valid IANA time zone.
    let timezone: String?
    /// The title of the conversation. A person reads it in a list. The router can replace it with a title from the conversation of a persistent session. The model does not get it.
    let title: String?
    /// The maximum wait of the model for the result of a tool that the caller or a worker runs, in milliseconds. The timeout_ms of a tool replaces it for that tool. Defaults to 30000. The value 0 means 30000.
    let toolTimeoutMs: Int?
    let tools: [SessionTool]?
    /// The text-to-speech model. Only a server-side caller can set it. By default, the session uses the tts of the agent config, or en-low-latency if there is no config.
    let tts: String?
    /// If true, the model gets the ui_instructions of the agent config after the instructions. The value false does not remove UI blocks that the model writes. A continued session and a fork use the same value. Defaults to true.
    let ui: Bool?
    /// The user ID that the agent uses to join the call. This user does not own the session. Only a server-side caller can set it. By default, the router uses the user ID of the agent config, or vision-agent.
    let userId: String?
    /// The name of the agent on the call and in Chat messages. Only a server-side caller can set it. By default, the router uses the user name of the agent config, or Vision Agent.
    let userName: String?
    let video: SessionVideo?
    /// The voice of the agent: the voice ID of a provider, or the ID or name of one of your own voices. Add the prefix "custom:" to use only your own voices. A speech-to-speech session uses the voice name of the vendor, for example marin at OpenAI. Only a server-side caller can set it.
    let voice: String?

    init(agent: String? = nil, agentId: String? = nil, backchannel: Bool? = nil, call: SessionCall? = nil, configId: String? = nil, connectorBindings: [SessionConnectorBinding]? = nil, contextTruncated: Bool? = nil, custom: [String: RawJSON]? = nil, description: String? = nil, floorControl: FloorControl? = nil, greeting: GreetingPayload? = nil, history: [HistoryMessage]? = nil, id: String? = nil, incognito: Bool? = nil, instructions: String? = nil, keyterms: [String]? = nil, languages: [String]? = nil, llm: String? = nil, maxDurationSeconds: Int? = nil, maxTokens: Int? = nil, maxToolRounds: Int? = nil, memory: SessionMemory? = nil, minConfidence: Double? = nil, modelOverwrites: ModelOverwritesPayload? = nil, navigating: Bool? = nil, phone: SessionPhone? = nil, projectId: String? = nil, resumeHistory: ResumeHistory? = nil, returnUrl: String? = nil, search: String? = nil, startVoice: Bool? = nil, sts: String? = nil, stt: String? = nil, tags: [String: String]? = nil, team: String? = nil, timezone: String? = nil, title: String? = nil, toolTimeoutMs: Int? = nil, tools: [SessionTool]? = nil, tts: String? = nil, ui: Bool? = nil, userId: String? = nil, userName: String? = nil, video: SessionVideo? = nil, voice: String? = nil) {
        self.agent = agent
        self.agentId = agentId
        self.backchannel = backchannel
        self.call = call
        self.configId = configId
        self.connectorBindings = connectorBindings
        self.contextTruncated = contextTruncated
        self.custom = custom
        self.description = description
        self.floorControl = floorControl
        self.greeting = greeting
        self.history = history
        self.id = id
        self.incognito = incognito
        self.instructions = instructions
        self.keyterms = keyterms
        self.languages = languages
        self.llm = llm
        self.maxDurationSeconds = maxDurationSeconds
        self.maxTokens = maxTokens
        self.maxToolRounds = maxToolRounds
        self.memory = memory
        self.minConfidence = minConfidence
        self.modelOverwrites = modelOverwrites
        self.navigating = navigating
        self.phone = phone
        self.projectId = projectId
        self.resumeHistory = resumeHistory
        self.returnUrl = returnUrl
        self.search = search
        self.startVoice = startVoice
        self.sts = sts
        self.stt = stt
        self.tags = tags
        self.team = team
        self.timezone = timezone
        self.title = title
        self.toolTimeoutMs = toolTimeoutMs
        self.tools = tools
        self.tts = tts
        self.ui = ui
        self.userId = userId
        self.userName = userName
        self.video = video
        self.voice = voice
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(agent, forKey: .agent)
        try container.encodeIfPresent(agentId, forKey: .agentId)
        try container.encodeIfPresent(backchannel, forKey: .backchannel)
        try container.encodeIfPresent(call, forKey: .call)
        try container.encodeIfPresent(configId, forKey: .configId)
        try container.encodeIfPresent(connectorBindings, forKey: .connectorBindings)
        try container.encodeIfPresent(contextTruncated, forKey: .contextTruncated)
        try container.encodeIfPresent(custom, forKey: .custom)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(floorControl, forKey: .floorControl)
        try container.encodeIfPresent(greeting, forKey: .greeting)
        try container.encodeIfPresent(history, forKey: .history)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encodeIfPresent(incognito, forKey: .incognito)
        try container.encodeIfPresent(instructions, forKey: .instructions)
        try container.encodeIfPresent(keyterms, forKey: .keyterms)
        try container.encodeIfPresent(languages, forKey: .languages)
        try container.encodeIfPresent(llm, forKey: .llm)
        try container.encodeIfPresent(maxDurationSeconds, forKey: .maxDurationSeconds)
        try container.encodeIfPresent(maxTokens, forKey: .maxTokens)
        try container.encodeIfPresent(maxToolRounds, forKey: .maxToolRounds)
        try container.encodeIfPresent(memory, forKey: .memory)
        try container.encodeIfPresent(minConfidence, forKey: .minConfidence)
        try container.encodeIfPresent(modelOverwrites, forKey: .modelOverwrites)
        try container.encodeIfPresent(navigating, forKey: .navigating)
        try container.encodeIfPresent(phone, forKey: .phone)
        try container.encodeIfPresent(projectId, forKey: .projectId)
        try container.encodeIfPresent(resumeHistory, forKey: .resumeHistory)
        try container.encodeIfPresent(returnUrl, forKey: .returnUrl)
        try container.encodeIfPresent(search, forKey: .search)
        try container.encodeIfPresent(startVoice, forKey: .startVoice)
        try container.encodeIfPresent(sts, forKey: .sts)
        try container.encodeIfPresent(stt, forKey: .stt)
        try container.encodeIfPresent(tags, forKey: .tags)
        try container.encodeIfPresent(team, forKey: .team)
        try container.encodeIfPresent(timezone, forKey: .timezone)
        try container.encodeIfPresent(title, forKey: .title)
        try container.encodeIfPresent(toolTimeoutMs, forKey: .toolTimeoutMs)
        try container.encodeIfPresent(tools, forKey: .tools)
        try container.encodeIfPresent(tts, forKey: .tts)
        try container.encodeIfPresent(ui, forKey: .ui)
        try container.encodeIfPresent(userId, forKey: .userId)
        try container.encodeIfPresent(userName, forKey: .userName)
        try container.encodeIfPresent(video, forKey: .video)
        try container.encodeIfPresent(voice, forKey: .voice)
    }

}
