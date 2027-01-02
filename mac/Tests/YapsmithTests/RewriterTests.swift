import Foundation
import Testing
@testable import Yapsmith

struct RewriterTests {
    @Test("Versions are read from a model's reply") func versionsAreReadFromAModelsReply() {
        #expect(Rewriter.parseVersions(#"{"versions":["A","B","C"]}"#) == ["A", "B", "C"])
        #expect(Rewriter.parseVersions("Sure! ```json\n{\"versions\": [\" One \", \"\"]}\n```") == ["One"], "trims, drops empties, ignores prose")
        #expect(Rewriter.parseVersions("Just plain text") == ["Just plain text"], "falls back to the raw reply")
        #expect(Rewriter.parseVersions("{\"versions\": [\"- a\n- b\", \"- c\"]}") == ["- a\n- b", "- c"], "raw line breaks inside strings")
        #expect(Rewriter.parseVersions(#"{"versions":["A"]} Note: {not json}"#) == ["A"], "prose with braces after the JSON")
        #expect(Rewriter.parseVersions("```\n```").isEmpty)
    }

    @Test("Best model first") func bestModelFirst() {
        #expect(Rewriter.better("gemini-3-flash", than: "gemini-3-flash-lite", .gemini), "stable before lite")
        #expect(Rewriter.better("gemini-3-flash", than: "gemini-2.5-flash", .gemini), "newest first")
        #expect(Rewriter.better("openai/gpt-oss-120b", than: "qwen/qwen3.8-27b", .groq), "preferred family first")
    }

    @Test("OpenAI uses the newest Luna") func openAIUsesTheNewestLuna() {
        let ids = ["gpt-5.6-luna", "gpt-6.3-astra", "gpt-6-luna-healthcare", "gpt-6-luna", "dall-e-3"]
        #expect(Rewriter.usable(ids, .openAI) == ["gpt-6-luna", "gpt-5.6-luna"])
        #expect(Provider.openAI.fallbackModel == "gpt-6-luna")
    }

    @Test("OpenRouter falls back to another free model") func openRouterFallback() {
        let models = { Rewriter.body(.openRouter, model: $0, system: "", text: "")["models"] as? [String] }
        let gemma = Provider.openRouter.fallbackModel
        #expect(models(gemma) == [gemma, "google/gemma-4-26b-a4b-it:free"], "never itself twice")
        #expect(models("nvidia/nemotron-3-ultra-550b-a55b:free")?.last == gemma)
    }

    @Test("Dictation cleanup thinks as little as each model allows") func cleanupDoesNotThink() {
        let effort = { (provider: Provider, model: String) in
            Rewriter.body(provider, model: model, system: "", text: "", thinks: false)["reasoning_effort"] as? String
        }
        #expect(effort(.openAI, "gpt-6-luna") == "none")
        #expect(effort(.groq, "qwen/qwen3.8-27b") == "none")
        #expect(effort(.groq, "openai/gpt-oss-120b") == "low", "can't stop thinking")
        #expect(effort(.gemini, "gemini-2.5-flash") == "none")
        #expect(effort(.gemini, "gemini-3-flash") == "low", "can't stop thinking")
        #expect(effort(.openRouter, "google/gemma-4-31b-it:free") == nil, "doesn't think unless asked")
        #expect(effort(.openAI, "gpt-4o") == nil && effort(.custom, "any") == nil, "might refuse it")
    }

    @Test("Low reasoning only for models that take it") func lowReasoningOnlyForModelsThatTakeIt() {
        let effort = { (provider: Provider, model: String) in
            Rewriter.body(provider, model: model, system: "", text: "")["reasoning_effort"] as? String
        }
        #expect(effort(.openAI, "gpt-6-luna") == "low")
        #expect(effort(.groq, "openai/gpt-oss-120b") == "low")
        #expect(effort(.openAI, "gpt-4o") == nil, "a typed-in model that can't reason would refuse it")
        #expect(effort(.gemini, "gemini-2.5-flash") == nil)
        #expect(Rewriter.body(.openAI, model: "gpt-6-luna", system: "", text: "")["model"] as? String == "gpt-6-luna")
    }

    @Test("OpenAI's limit message points to billing") func openAIsLimitMessagePointsToBilling() {
        #expect(Rewriter.problem(429, .openAI, detail: nil).contains("billing"))
        #expect(Rewriter.problem(429, .groq, detail: nil).contains("free Groq limit"))
        #expect(Rewriter.problem(401, .openAI, detail: nil).contains("didn't accept"))
        #expect(Rewriter.problem(400, .openAI, detail: "Bad model") == "Bad model")
    }

    @Test("Only Haiku models from Anthropic's list, in its order") func onlyHaikuModels() {
        let list: [[String: Any]] = [["id": "claude-opus-5-6", "line": "opus"], ["id": "claude-haiku-5-5", "line": "haiku"],
                                     ["id": "claude-other", "line": NSNull()], ["id": "claude-haiku-4-5-20251001", "line": "haiku"]]
        #expect(Rewriter.haikus(list) == ["claude-haiku-5-5", "claude-haiku-4-5-20251001"])
    }

    @Test("Each Claude model gets only the settings it takes") func claudeSettings() {
        let body = { (model: String, thinks: Bool) in Rewriter.body(.anthropic, model: model, system: "S", text: "T", thinks: thinks) }
        let effort = { (model: String) in (body(model, false)["output_config"] as? [String: String])?["effort"] }
        let thinking = { (model: String, thinks: Bool) in (body(model, thinks)["thinking"] as? [String: String])?["type"] }
        let haiku = body("claude-haiku-5-5", true)
        #expect(haiku["system"] as? String == "S" && haiku["max_tokens"] as? Int == 16000)
        #expect(haiku["messages"] as? [[String: String]] == [["role": "user", "content": "T"]], "the system prompt isn't a message")
        #expect(haiku["reasoning_effort"] == nil, "OpenAI's name for it")
        #expect(effort("claude-haiku-5-5") == "low")
        #expect(thinking("claude-haiku-5-5", false) == "disabled" && thinking("claude-haiku-5-5", true) == nil)
        #expect(effort("claude-haiku-4-5-20251001") == nil && thinking("claude-haiku-4-5-20251001", false) == nil, "refuses effort, doesn't think")
        #expect(effort("claude-3-5-haiku-20241022") == nil, "older names put the number first")
        #expect(effort("claude-haiku-6") == "low" && thinking("claude-haiku-6", false) == nil, "might refuse to stop thinking")
        #expect(effort("claude-sonnet-4-5") == nil && thinking("claude-opus-5-6", false) == nil, "typed in, might refuse either")
    }

    @Test("Claude's answer is read without its thinking") func claudesAnswer() throws {
        let content: [[String: Any]] = [["type": "thinking", "thinking": ""], ["type": "text", "text": "Hello"]]
        #expect(try Rewriter.reply(["content": content, "stop_reason": "end_turn"], .anthropic) == "Hello")
        for reason in ["refusal", "max_tokens"] {
            #expect(throws: YapsmithError.self, "a partial answer must not replace the text") {
                try Rewriter.reply(["content": content, "stop_reason": reason], .anthropic)
            }
        }
        #expect(try Rewriter.reply(["choices": [["message": ["content": "Hi"]]]], .groq) == "Hi")
        #expect(!Rewriter.problem(429, .anthropic, detail: nil).contains("free"), "there's no free tier")
    }

    @Test("Prompt for several shorter versions") func promptForSeveralShorterVersions() {
        let prompt = Rewriter.systemPrompt(Action.rewrite[1], length: .shorter, count: 3, notes: "")
        #expect(prompt.contains("3 clearly different versions") && prompt.contains("clearly shorter"))
    }

    @Test("Prompts for writing, custom requests and rewrites") func promptsForWritingCustomRequestsAndRewrites() {
        let write = Rewriter.systemPrompt(.custom("reply to Ali"), length: .same, count: 3, notes: "", hasText: false)
        #expect(write.contains("reply to Ali") && !write.contains("only rewrite"), "nothing selected: write it")
        #expect(!Rewriter.systemPrompt(.custom("answer this"), length: .same, count: 1, notes: "").contains("Never answer"), "custom does what it says")
        #expect(Rewriter.systemPrompt(Action.rewrite[0], length: .same, count: 1, notes: "").contains("only rewrite"), "presets stay rewrites")
    }

    @Test("Prompt Engineer and replies") func promptEngineerAndReplies() {
        let brief = Rewriter.systemPrompt(Action.promptEngineer, length: .same, count: 1, notes: "")
        #expect(brief.contains("Done when") && brief.contains("in English"), "Prompt Engineer writes an English brief")
        #expect(!Rewriter.systemPrompt(Action.reply, length: .same, count: 1, notes: "").contains("only rewrite"), "a reply isn't a rewrite")
    }

    @Test("A cut-off answer never replaces the text") func cutOffAnswers() throws {
        for reason in ["length", "content_filter"] {
            #expect(throws: YapsmithError.self) {
                try Rewriter.reply(["choices": [["message": ["content": "Hi"], "finish_reason": reason]]], .groq)
            }
        }
        #expect(try Rewriter.reply(["choices": [["message": ["content": "Hi"], "finish_reason": "stop"]]], .groq) == "Hi")
        #expect(Rewriter.parseVersions(#"{"versions": ["Half a sent"#).isEmpty, "half the JSON isn't an answer")
    }
}
