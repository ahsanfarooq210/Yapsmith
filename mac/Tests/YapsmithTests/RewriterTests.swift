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

    @Test("Prompt for several shorter versions") func promptForSeveralShorterVersions() {
        let prompt = Rewriter.systemPrompt(Action.rewrite[1], length: .shorter, count: 3, notes: "")
        #expect(prompt.contains("3 clearly different versions") && prompt.contains("shorter than the input"))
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
}
