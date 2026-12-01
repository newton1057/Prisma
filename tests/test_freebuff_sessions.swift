import Foundation

@main
struct TestFreebuffSessions {
    static func main() {
        var failures = 0

        func check(_ condition: Bool, _ message: String) {
            if !condition {
                failures += 1
                print("FAIL: \(message)")
            }
        }

        let fm = FileManager.default
        let home = URL(fileURLWithPath: "/Users/example")

        // The CLI's own config directory, with FREEBUFF_CONFIG_DIR winning only
        // when it is absolute, as the CLI itself requires.
        check(FreebuffSessions.configRoot(environment: [:], home: home).path
                == "/Users/example/.config/manicode", "default config root")
        check(FreebuffSessions.configRoot(environment: ["FREEBUFF_CONFIG_DIR": "/tmp/freebuff"], home: home).path
                == "/tmp/freebuff", "FREEBUFF_CONFIG_DIR overrides the default")
        check(FreebuffSessions.configRoot(environment: ["FREEBUFF_CONFIG_DIR": "relative/dir"], home: home).path
                == "/Users/example/.config/manicode", "a relative config dir is ignored")

        // Turn state comes from the order of the markers in the log.
        let start = """
        {"pid":4242,"timestamp":"T1","msg":"[send-message] Sending message with sdk run config"}
        {"pid":4242,"timestamp":"T2","msg":"Start agent base2-free-catalog step 1 (abc)"}
        {"pid":4242,"timestamp":"T3","msg":"End agent base2-free-catalog step 1 (abc)"}
        """
        let running = FreebuffSessions.parseLog(start)
        check(running.pid == 4242, "the pid comes from the log")
        check(running.working, "a started turn is running")
        check(running.finishMarker == nil, "a running turn has no finish marker")

        let finish = #"{"pid":4242,"timestamp":"T4","msg":"Main prompt finished"}"#
        let finished = FreebuffSessions.parseLog(start + "\n" + finish)
        check(!finished.working, "the finish marker ends the turn")
        check(finished.finishMarker?.contains("Main prompt finished") == true,
              "the finish marker identifies the turn")

        let interrupted = FreebuffSessions.parseLog(
            start + "\n" + #"{"pid":4242,"timestamp":"T5","msg":"[response interrupted] user pressed escape"}"#
        )
        check(!interrupted.working, "an interruption ends the turn")

        let restarted = FreebuffSessions.parseLog(
            start + "\n" + finish + "\n"
                + #"{"pid":4242,"timestamp":"T6","msg":"[send-message] next message"}"#
        )
        check(restarted.working, "a new turn after a finish is running")
        check(restarted.finishMarker == nil, "the previous finish is not spoken again")

        // A line cut in half by the tail read is skipped, not treated as a marker.
        check(FreebuffSessions.parseLog("{\"pid\":4242,\"msg\":\"Start ag\n" + finish).pid == 4242,
              "a truncated line does not hide the rest of the log")
        check(FreebuffSessions.parseLog("").pid == nil, "an empty log has no pid")

        // The spoken reply is the last assistant message, or its ForPrisma block.
        func reply(_ json: String) -> String? {
            FreebuffSessions.replyText(fromMessages: Data(json.utf8))
        }
        check(reply(#"[{"variant":"user","content":"hola"},{"variant":"ai","content":"Primera"}]"#) == "Primera",
              "the last assistant message is the reply")
        check(reply(#"[{"variant":"ai","content":"Texto <ForPrisma>Resumen hablado.</ForPrisma>"}]"#)
                == "Resumen hablado.", "the ForPrisma block wins")
        check(reply(#"[{"variant":"ai","content":"<ForPrima>Otra vez.</ForPrima>"}]"#) == "Otra vez.",
              "the misspelled block is accepted")
        check(reply(#"[{"variant":"ai","content":"   "},{"variant":"ai","content":"Segunda"}]"#) == "Segunda",
              "blank messages are skipped")
        check(reply(#"[{"variant":"user","content":"solo usuario"}]"#) == nil, "there is no reply yet")
        check(reply(#"[{"variant":"assistant","content":[{"type":"text","text":"Con bloques."}]}]"#)
                == "Con bloques.", "text blocks are read")
        check(reply("not json") == nil, "a broken transcript has no reply")
        // Freebuff does not write ForPrisma blocks: a long answer is cut to its
        // opening sentences instead of being read out in full.
        check(reply(#"[{"variant":"ai","content":"Primera frase. Segunda frase. Tercera frase."}]"#)
                == "Primera frase. Segunda frase.", "only the opening sentences are spoken")
        check(reply(#"[{"variant":"ai","content":"Para que se hable: <ForPrisma>Bloque corto.</ForPrisma> y nada más."}]"#)
                == "Bloque corto.", "the ForPrisma block is used when present")
        let longSentence = String(repeating: "palabra ", count: 80)
        let capped = FreebuffSessions.openingSentences(longSentence)
        check(capped.count <= 322 && capped.hasSuffix("…"), "a long opening is capped at a word boundary")

        // Chat folders: only live conversations with a transcript count.
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("prisma-freebuff-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let chat = root.appendingPathComponent("projects/Demo/chats/c1", isDirectory: true)
        try? fm.createDirectory(at: chat, withIntermediateDirectories: true)
        try? (start + "\n" + finish + "\n").write(
            to: chat.appendingPathComponent("log.jsonl"), atomically: true, encoding: .utf8
        )
        try? Data(#"[{"variant":"ai","content":"Listo."}]"#.utf8)
            .write(to: chat.appendingPathComponent("chat-messages.json"))

        let live = FreebuffSessions.chats(root: root, alive: { $0 == 4242 })
        check(live.count == 1, "one live chat is found")
        check(live.first?.project == "Demo", "the project folder names the chat")
        check(live.first?.id == "c1", "the chat folder identifies the conversation")
        check(live.first?.pid == 4242, "the chat carries its CLI process")
        check(live.first?.working == false, "a finished chat is not working")
        check(live.first?.finishMarker != nil, "a finished chat has a marker to speak once")

        check(FreebuffSessions.chats(root: root, alive: { _ in false }).isEmpty,
              "a chat whose process is gone is not live")
        check(FreebuffSessions.chats(root: root, maxAge: 0, alive: { $0 == 4242 }).isEmpty,
              "an old chat is left as history")
        check(FreebuffSessions.chats(
            root: root, alive: { $0 == 4242 }
        ).first.map { FreebuffSessions.replyText(in: $0.directory) } == "Listo.",
              "the reply is read from the chat transcript")

        try? fm.removeItem(at: chat.appendingPathComponent("chat-messages.json"))
        check(FreebuffSessions.chats(root: root, alive: { $0 == 4242 }).isEmpty,
              "a chat without a transcript is ignored")

        if failures > 0 {
            print("\(failures) freebuff check(s) failed")
            exit(1)
        }
        print("Freebuff sessions passed")
    }
}
