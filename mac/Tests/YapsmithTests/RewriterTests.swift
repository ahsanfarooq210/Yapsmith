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
