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
        {"pid":4242,"timestamp":"2026-12-01T03:00:00.000Z","msg":"[send-message] Sending message with sdk run config"}
        {"pid":4242,"timestamp":"2026-12-01T03:00:01.000Z","msg":"Start agent base2-free-catalog step 1 (abc)"}
        {"pid":4242,"timestamp":"2026-12-01T03:00:02.000Z","msg":"End agent base2-free-catalog step 1 (abc)"}
        """
        let running = FreebuffSessions.parseLog(start)
        check(running.pid == 4242, "the pid comes from the log")
        check(running.working, "a started turn is running")
        check(running.finish == nil, "a running turn has no finish")
        check(running.turnStartedAt != nil, "turn start timestamp is parsed")

        let finish = #"{"pid":4242,"timestamp":"2026-12-01T03:00:10.000Z","msg":"Main prompt finished"}"#
        let finished = FreebuffSessions.parseLog(start + "\n" + finish)
        check(!finished.working, "the finish marker ends the turn")
        check(finished.finish?.completed == true, "Main prompt finished is a completed reply")
        check(finished.finish?.marker.contains("Main prompt finished") == true,
              "the finish marker identifies the turn")

        let interrupted = FreebuffSessions.parseLog(
            start + "\n" + #"{"pid":4242,"timestamp":"2026-12-01T03:00:11.000Z","msg":"[response interrupted] user pressed escape"}"#
        )
        check(!interrupted.working, "an interruption ends the turn")
        check(interrupted.finish?.completed == false, "an interruption is not spoken")

        // An idle "Freebuff session over" notice does not create a finish.
        let idleOver = FreebuffSessions.parseLog(
            #"{"pid":4242,"timestamp":"2026-12-01T02:59:00.000Z","msg":"[chat-runtime] Freebuff session over; holding queued messages until rejoin"}"#
        )
        check(!idleOver.working && idleOver.finish == nil,
              "an idle session-over line does not pretend a turn finished")

        // Error/abort lines under [send-message] end the turn silently instead of starting one.
        let failedClient = FreebuffSessions.parseLog(
            start + "\n" + #"{"pid":4242,"timestamp":"2026-12-01T03:00:05.000Z","msg":"[send-message] Failed to create Codebuff client"}"#
        )
        check(!failedClient.working && failedClient.finish?.completed == false,
              "a send-message failure stops thinking silently")
        let afterAbort = FreebuffSessions.parseLog(
            start + "\n" + #"{"pid":4242,"timestamp":"2026-12-01T03:00:05.000Z","msg":"[send-message] Ignoring error after abort"}"#
        )
        check(!afterAbort.working && afterAbort.finish?.completed == false,
              "an abort log stops thinking instead of starting a turn")

        let restarted = FreebuffSessions.parseLog(
            start + "\n" + finish + "\n"
                + #"{"pid":4242,"timestamp":"2026-12-01T03:01:00.000Z","msg":"[send-message] next message"}"#
        )
        check(restarted.working, "a new turn after a finish is running")
        check(restarted.finish == nil, "the previous finish is not spoken again")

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
        check(reply(#"[{"variant":"ai","content":"Primera frase. Segunda frase. Tercera frase."}]"#)
                == "Primera frase. Segunda frase.", "only the opening sentences are spoken")
        check(reply(#"[{"variant":"ai","content":"Para que se hable: <ForPrisma>Bloque corto.</ForPrisma> y nada más."}]"#)
                == "Bloque corto.", "the ForPrisma block is used when present")
        let longSentence = String(repeating: "palabra ", count: 80)
        let capped = FreebuffSessions.openingSentences(longSentence)
        check(capped.count <= 322 && capped.hasSuffix("…"), "a long opening is capped at a word boundary")

        // Real Freebuff `blocks` format: reasoning is ignored, tools split runs,
        // system/divider notices are skipped, and quoted tags do not hijack the reply.
        let realBlocks = #"""
        [
          {"id":"sys-1796093725769","variant":"ai","content":"DeepSeek notice."},
          {"id":"user-1796093763926","variant":"user","content":"hola"},
          {"id":"ai-1796093765737-abc","variant":"ai","content":"","isComplete":true,"blocks":[
            {"type":"text","textType":"reasoning","content":"Internal English reasoning."},
            {"type":"text","textType":"text","content":"Usando `<ForPrisma>` en prosa y <ForPrisma>Ignora paso viejo</ForPrisma>."},
            {"type":"tool","toolName":"read_file","content":""},
            {"type":"text","textType":"reasoning","content":"More internal reasoning."},
            {"type":"text","textType":"text","content":"```xml\n<ForPrisma>Ignora ejemplo</ForPrisma>\n```\n\n## Cambios\nActualicé `FreebuffSessions.swift` correctamente.\n\n- Detalle uno\n\n<ForPrisma>Todo listo y probado.</ForPrisma>"}
          ]}
        ]
        """#
        check(reply(realBlocks) == "Todo listo y probado.",
              "reads real blocks, ignores reasoning and code examples, and picks the final block")

        let noTagBlocks = #"""
        [
          {"id":"user-1796093763926","variant":"user","content":"hola"},
          {"id":"ai-1796093765737-abc","variant":"ai","content":"","isComplete":true,"blocks":[
            {"type":"text","textType":"reasoning","content":"Internal reasoning."},
            {"type":"text","textType":"text","content":"Primer paso antes de tool."},
            {"type":"tool","toolName":"code_search"},
            {"type":"text","textType":"text","content":"## Resultado\nActualicé `FreebuffSessions.swift` hoy.\n\n- Primer ítem."}
          ]}
        ]
        """#
        check(reply(noTagBlocks) == "Actualicé FreebuffSessions.swift hoy.",
              "without ForPrisma, skips headings and lists and preserves inline code names")

        let staleBlocks = #"""
        [
          {"id":"sys-1796093725769","variant":"ai","content":"System message"},
          {"id":"divider-1796093763926","variant":"ai","content":"","blocks":[{"type":"mode-divider","mode":"LITE"}]}
        ]
        """#
        check(FreebuffSessions.reply(fromMessages: Data(staleBlocks.utf8)) == .pending,
              "sys- and divider- notices are not treated as assistant answers")

        let incomplete = #"[{"variant":"user","content":"hola"},{"id":"ai-1796093765737-a","variant":"ai","isComplete":false,"blocks":[{"type":"text","textType":"text","content":"Parcial"}]}]"#
        check(FreebuffSessions.reply(fromMessages: Data(incomplete.utf8)) == .pending,
              "an incomplete reply stays pending")

        let interruptedReply = #"[{"variant":"user","content":"hola"},{"id":"ai-1796093765737-a","variant":"ai","isComplete":true,"blocks":[{"type":"text","textType":"text","content":"Texto parcial [response interrupted]"}]}]"#
        check(FreebuffSessions.reply(fromMessages: Data(interruptedReply.utf8)) == .silent,
              "an interrupted answer stays silent")

        let oldTurnDate = Date(timeIntervalSince1970: 1_796_093_800)
        let oldAnswer = #"[{"variant":"user","content":"viejo"},{"id":"ai-1796093765000-old","variant":"ai","isComplete":true,"blocks":[{"type":"text","textType":"text","content":"Viejo"}]}]"#
        check(FreebuffSessions.reply(fromMessages: Data(oldAnswer.utf8), turnStartedAt: oldTurnDate) == .pending,
              "an answer older than the active turn stays pending")

        // Incremental LogReader handles huge (>16 KB) lines and partial appends.
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("prisma-freebuff-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let chat = root.appendingPathComponent("projects/Demo/chats/c1", isDirectory: true)
        try? fm.createDirectory(at: chat, withIntermediateDirectories: true)

        let hugePadding = String(repeating: "x", count: 40_000)
        let hugeLine = #"{"pid":4242,"timestamp":"2026-12-01T03:00:03.000Z","msg":"End agent base3 step 1 \#(hugePadding)"}"#
        let logURL = chat.appendingPathComponent("log.jsonl")
        try? (start + "\n" + hugeLine + "\n").write(to: logURL, atomically: true, encoding: .utf8)

        let reader = FreebuffSessions.LogReader()
        let firstScan = FreebuffSessions.chats(root: root, reader: reader, alive: { $0 == 4242 })
        check(firstScan.count == 1, "a window without chat-messages.json yet still gets a waiting orb")
        check(firstScan.first?.working == true, "huge (>16 KB) log lines do not hide the running turn or pid")

        // Append finish in two halves (no trailing newline yet, then completed).
        if let handle = FileHandle(forWritingAtPath: logURL.path) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(#"{"pid":4242,"timestamp":"2026-12-01T03:00:10.000Z","msg":"Main"#.utf8))
            try? handle.close()
        }
        let partialScan = FreebuffSessions.chats(root: root, reader: reader, alive: { $0 == 4242 })
        check(partialScan.first?.working == true, "a partial appended line waits for its newline")

        if let handle = FileHandle(forWritingAtPath: logURL.path) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(" prompt finished\"}\n".utf8))
            try? handle.close()
        }
        try? Data(#"[{"variant":"user","content":"hola"},{"id":"ai-1796094000000-1","variant":"ai","isComplete":true,"blocks":[{"type":"text","textType":"text","content":"<ForPrisma>Listo.</ForPrisma>"}]}]"#.utf8)
            .write(to: chat.appendingPathComponent("chat-messages.json"))

        let live = FreebuffSessions.chats(root: root, reader: reader, alive: { $0 == 4242 })
        check(live.count == 1, "one live chat is found")
        check(live.first?.project == "Demo", "the project folder names the chat")
        check(live.first?.id == "c1", "the chat folder identifies the conversation")
        check(live.first?.pid == 4242, "the chat carries its CLI process")
        check(live.first?.working == false, "a finished chat is not working")
        check(live.first?.finish?.completed == true, "a finished chat has a completed finish")
        check(live.first.map { FreebuffSessions.replyText(in: $0.directory) } == "Listo.",
              "the reply is read from the chat transcript")

        check(FreebuffSessions.chats(root: root, reader: reader, alive: { _ in false }).isEmpty,
              "a chat whose process is gone is not live")
        check(FreebuffSessions.chats(root: root, maxAge: 0, reader: reader, alive: { $0 == 4242 }).isEmpty,
              "an old chat is left as history")

        if failures > 0 {
            print("\(failures) freebuff check(s) failed")
            exit(1)
        }
        print("Freebuff sessions passed")
    }
}
