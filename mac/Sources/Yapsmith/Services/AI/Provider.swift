import Foundation

/// AI services with an OpenAI-style API, most with a free key. The user brings their own key; Yapsmith has no server.
enum Provider: String, CaseIterable {
    case groq, gemini, openRouter, openAI, custom

    var name: String {
        switch self {
        case .gemini: "Google Gemini"
        case .groq: "Groq"
        case .openRouter: "OpenRouter"
        case .openAI: "OpenAI"
        case .custom: "Other (OpenAI-compatible)"
        }
    }

    /// The short name, for tight spots.
    var label: String {
        switch self {
        case .gemini: "Gemini"
        case .custom: "Other"
        case .groq, .openRouter, .openAI: name
        }
    }

    var hint: String {
        switch self {
        case .gemini: "Best with Urdu. Free key with a Google account."
        case .groq: "Fastest replies. Free key, no card."
        case .openRouter: "Many free models, including DeepSeek and Gemma."
        case .openAI: "GPT-6 Luna, quick and very cheap. Needs credit on your OpenAI account."
        case .custom: "Any service with an OpenAI-style API."
        }
    }
    /// The ones the setup guide offers.
    static let free: [Provider] = [.groq, .gemini, .openRouter]

    var keyLinkTitle: String { self == .openAI ? "Get a key" : "Get a free key" }

    /// Where the user gets a key.
    var keyPage: URL? {
        switch self {
        case .gemini: URL(string: "https://aistudio.google.com/apikey")
        case .groq: URL(string: "https://console.groq.com/keys")
        case .openRouter: URL(string: "https://openrouter.ai/keys")
        case .openAI: URL(string: "https://platform.openai.com/api-keys")
        case .custom: nil
        }
    }

    /// Debug builds only: --dictation-test can point Groq somewhere unreachable, to test a VPN or a dropped connection.
    /// Never in a release, where any program could launch Yapsmith with it and be sent the user's key.
    private static var groqURL: String {
        #if DEBUG
        if CommandLine.arguments.contains("--dictation-test"), let url = ProcessInfo.processInfo.environment["YAPSMITH_TEST_GROQ_URL"] { return url }
        #endif
        return "https://api.groq.com/openai/v1/"
    }

    var baseURL: String {
        switch self {
        case .gemini: "https://generativelanguage.googleapis.com/v1beta/openai/"
        case .groq: Self.groqURL
        case .openRouter: "https://openrouter.ai/api/v1/"
        case .openAI: "https://api.openai.com/v1/"
        case .custom: Settings.shared.customURL.hasSuffix("/") ? Settings.shared.customURL : Settings.shared.customURL + "/"
        }
    }

    /// Picked when the user hasn't chosen one; "Load models" replaces it with what the key can really use.
    var fallbackModel: String {
        switch self {
        case .gemini: "gemini-2.5-flash"
        case .groq: "openai/gpt-oss-120b"
        case .openRouter: "minimax/minimax-m3.1-flash:free"
        case .openAI: "gpt-6-luna"
        case .custom: ""
        }
    }

    /// Best first, matched as substrings of the live model list.
    var preferred: [String] {
        switch self {
        case .gemini: ["flash"]
        case .groq: ["gpt-oss-120b", "gpt-oss-20b", "qwen"]
        case .openRouter: ["minimax-m3.1-flash:free", "gemma-4-31b-it:free", "deepseek", ":free"]
        case .openAI, .custom: [] // OpenAI lists only Luna, newest first
        }
    }
}
