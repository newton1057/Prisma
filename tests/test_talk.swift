import Foundation

/// Hablarle a Prisma: fillers, technical terms, the check on the model's
/// rewrite and the order of fallbacks. No model or microphone is used.
@main
struct TalkTests {
    static var failures = 0

    static func check(_ condition: Bool, _ message: String) {
        if !condition { failures += 1; print("FAIL: \(message)") }
    }

    static func equal(_ actual: String, _ expected: String, _ message: String) {
        check(actual == expected, "\(message)\n  got:      \(actual)\n  expected: \(expected)")
    }

    static func main() async {
        testFillers()
        testTechnicalTerms()
        testSanitize()
        testReview()
        testNumbersAndCorrections()
        testInstructions()
        await testFallbacks()
        await testClaudeProcess()
        if failures > 0 { print("\(failures) talk checks failed"); exit(1) }
        print("Talk checks passed")
    }

    static func testFillers() {
        equal(TalkText.withoutFillers("eh quiero que que me me ayudes, o sea, con esto, ¿no?"),
              "Quiero que me ayudes, con esto", "fillers and stuttered words go")
        equal(TalkText.withoutFillers("Um, I want, you know, the the blue one"),
              "I want, the blue one", "English fillers go")
        equal(TalkText.withoutFillers("este archivo no me gusta como está"),
              "Este archivo no me gusta como está", "meaningful este, no and como stay")
        equal(TalkText.withoutFillers("Eh, mmm, ah"), "", "only fillers leave nothing")
        equal(TalkText.withoutFillers("el eje y el examen"), "El eje y el examen", "words that start like fillers stay")
        equal(TalkText.withoutFillers("nunca, nunca hagas push"), "Nunca hagas push", "an emphatic repetition is said once")
    }

    static func testTechnicalTerms() {
        func es(_ text: String) -> String { TalkText.withTechnicalTerms(text, spanish: true) }
        equal(es("haz con Meet pero no hagas bus"), "haz commit pero no hagas push", "commit and push by ear")
        equal(es("haz que Mick y sube a Heat hop"), "haz commit y sube a GitHub", "more spellings")
        equal(es("abre Claut Cot y crea un Power request"), "abre Claude Code y crea un pull request", "names of tools")
        equal(es("abre config punto json"), "abre config.json", "dictated file names")
        for ordinary in ["agenda la reunión con Meet", "toma el bus de las ocho", "pon música hip hop",
                         "llegamos al punto final", "trabajo con él en el back"] {
            equal(es(ordinary), ordinary, "ordinary Spanish is untouched")
        }
        equal(TalkText.withTechnicalTerms("read me the file", spanish: false), "read me the file", "English is not respelled")
    }

    static func testSanitize() {
        equal(TalkText.sanitized("  Mensaje: \"Borra la carpeta\" \n"), "Borra la carpeta", "labels and quotes go")
        equal(TalkText.sanitized("\"Hola\" y \"adiós\""), "\"Hola\" y \"adiós\"", "inner quotes stay")
    }

    static func testReview() {
        let push = "pues borra la carpeta tmp este y luego haz commit pero no hagas push todavía eh espérate a que yo te diga"
        check(TalkText.review("Borra la carpeta tmp y luego haz commit, pero no hagas push todavía; espera a que yo te diga.", of: push) == .faithful,
              "a full rewrite is accepted")
        if case .missing(let part) = TalkText.review("Borra la carpeta tmp y haz commit.", of: push) {
            check(part.contains("no hagas push"), "the lost prohibition is named: \(part)")
        } else {
            check(false, "a lost prohibition must be caught")
        }
        check(TalkText.review("Borra la carpeta tmp y luego haz commit y haz push, espera a que yo te diga.", of: push) != .faithful,
              "a prohibition turned into an order must be caught")
        check(TalkText.review("Don't touch the tests, just refactor the login screen.",
                              of: "um refactor the login screen but like don't touch the tests") == .faithful,
              "English prohibitions are kept")
        check(TalkText.review("Refactor the login screen.", of: "um refactor the login screen but like don't touch the tests") != .faithful,
              "a lost English prohibition is caught")

        check(TalkText.review("París es la capital de Francia, una ciudad famosa por su arquitectura.",
                              of: "cuál es la capital de Francia") == .unrelated, "an answer is not a rewrite")
        check(TalkText.review("Refactoriza la pantalla de inicio y utiliza la nueva interfaz.",
                              of: "refactor the login screen and make it use the new API") == .unrelated, "a translation is not a rewrite")
        check(TalkText.review("", of: "hola") == .unrelated, "an empty answer is rejected")

        check(TalkText.review("Cambia el botón de guardar a color verde.",
                              of: "cambia el botón de guardar a color azul no perdón a color verde") == .faithful,
              "what the speaker took back may go")
        check(TalkText.review("Haz commit de los cambios.", of: "haz con Meet de los cambios") == .faithful,
              "a corrected technical term is not an invention")
        if case .missing = TalkText.review(
            "Revisa los pendientes.",
            of: "revisa los pendientes corre las pruebas completas publica la versión nueva y actualiza la documentación") {
        } else {
            check(false, "losing most of a dictation must be caught")
        }
    }

    static func testNumbersAndCorrections() {
        let port = "mata el proceso de node que está en el puerto tres mil eh no el tres mil uno"
        check(TalkText.review("Mata el proceso de Node que está en el puerto 3101.", of: port) == .unrelated,
              "an invented number is rejected")
        check(TalkText.review("Mata el proceso de Node que está en el puerto 3001.", of: port) == .faithful,
              "a spoken number may be written in digits")
        check(TalkText.review("Mata el proceso de Node que está en el puerto 3000.", of: port) != .faithful,
              "the corrected number cannot win")
        check(TalkText.review("Mata el proceso de Node del puerto tres mil uno.", of: port) == .faithful, "or stay in words")
        let change = "cambia el puerto a 8000, no, perdón, a 9000 y reinicia el backend"
        check(TalkText.review("Cambia el puerto a 9000 y reinicia el backend.", of: change) == .faithful, "a corrected number may go")
        check(TalkText.review("Cambia el puerto a 8000 y reinicia el backend.", of: change) != .faithful, "but not the final one")
        check(TalkText.review("Reinicia el puerto y avísame.", of: "reinicia el puerto 8080 y avísame") == .missing("8080"),
              "a number nobody took back must stay")
        check(TalkText.review("Hay 5 orbes lentos en pantalla.", of: "hay como cinco orbes lentos en pantalla") == .faithful, "small numbers")

        let meeting = "dile a Juan que la junta es el martes a las cuatro no el miércoles a las cinco y que lleve el reporte"
        check(TalkText.review("Dile a Juan que la junta es el martes a las cuatro y que lleve el reporte.", of: meeting) != .faithful,
              "keeping the option the speaker discarded is caught")
        check(TalkText.review("Dile a Juan que la junta es el miércoles a las cinco y que lleve el reporte.", of: meeting) == .faithful,
              "the final option is accepted")
        let logo = "este usa el el logo rojo no el azul y súbelo a la página"
        check(TalkText.review("Usa el logo rojo, no el azul, y súbelo a la página.", of: logo) == .faithful, "a contrast keeps both sides")
        check(TalkText.review("Usa el logo rojo y súbelo a la página.", of: logo) != .faithful, "and does not lose one")
        check(TalkText.review("Quiero que me entienda y que elimine las muletillas.",
                              of: "quiero que me entienda no y que quite las muletillas") == .faithful, "a filler no is not a correction")
        check(TalkText.review("¿Qué opinas de usar Redis o PostgreSQL para esto?",
                              of: "no sé si convenga usar redis o postgres para esto tú qué opinas") == .faithful, "nor is no sé")
        check(TalkText.review("Cambia el puerto al 35.", of: "cambia el puerto al treinta y cuatro no perdón al treinta y cinco") == .faithful
              && TalkText.review("Cambia el puerto al 34.", of: "cambia el puerto al treinta y cuatro no perdón al treinta y cinco") != .faithful,
              "compound numbers")
        check(TalkText.review("Use the green one.", of: "um use the blue one no actually the green one") == .faithful, "English corrections")
        check(TalkText.review("Use the blue one.", of: "um use the blue one no actually the green one") != .faithful, "and their mistakes")
    }

    static func testInstructions() {
        for spanish in [true, false] {
            let text = TalkText.instructions(spanish: spanish)
            check(text.contains("Claude Code"), "the model knows the vocabulary")
            check(TalkText.prompt(for: "hola", spanish: spanish).contains("hola"), "the prompt carries the dictation")
        }
        check(ClaudeRewriter.arguments.contains("-p"), "one-shot runs never get their own orb")
        let settings = ClaudeRewriter.arguments.firstIndex(of: "--setting-sources").map { ClaudeRewriter.arguments[$0 + 1] }
        let tools = ClaudeRewriter.arguments.firstIndex(of: "--tools").map { ClaudeRewriter.arguments[$0 + 1] }
        check(settings == "" && tools == "", "Claude runs without hooks or tools")
    }

    static func testFallbacks() async {
        let said = "eh abre el archivo de de configuración"
        let clear = "Abre el archivo de configuración."

        var refiner = TalkRefiner(claude: nil, apple: { _, _ in clear })
        check(await refiner.refine(said, spanish: true) == .init(text: clear, source: .apple), "the model's rewrite is used")

        refiner = TalkRefiner(claude: nil, apple: { _, _ in nil })
        check(await refiner.refine(said, spanish: true) == .init(text: "Abre el archivo de configuración", source: .rules),
              "without a model the user's words are kept")

        refiner = TalkRefiner(claude: ClaudeRewriter(executable: { nil }), apple: { _, _ in clear })
        check(await refiner.refine(said, spanish: true).source == .apple, "without Claude Code the local model answers")

        refiner = TalkRefiner(claude: nil, apple: { _, _ in "should not be asked" })
        check(await refiner.refine("eh sí", spanish: true) == .init(text: "Sí", source: .rules), "short answers skip the model")
    }

    /// A stand-in for the CLI checks how Prisma talks to it.
    static func testClaudeProcess() async {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("prisma-talk-test-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        func cli(_ name: String, _ body: String) -> ClaudeRewriter {
            let file = folder.appendingPathComponent(name)
            try! "#!/bin/bash\n\(body)\n".write(to: file, atomically: true, encoding: .utf8)
            try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            return ClaudeRewriter(executable: { file.path }, timeout: 1)
        }
        let said = "este abre el archivo de configuración"

        let good = cli("good", "input=$(cat); [[ \"$input\" == *'abre el archivo'* && \"$*\" != *'abre el archivo de configuración'* ]] && echo 'Abre el archivo de configuración.'")
        check(await good.rewrite(said, spanish: true) == "Abre el archivo de configuración.", "the dictation goes through stdin, not arguments")
        check(await cli("bad", "cat >/dev/null; echo 'Claro, aquí tienes una explicación larga sobre archivos y carpetas'").rewrite(said, spanish: true) == nil,
              "an answer instead of a rewrite is rejected")
        check(await cli("fail", "cat >/dev/null; echo 'Abre el archivo de configuración.'; exit 1").rewrite(said, spanish: true) == nil,
              "a failed run is ignored")
        let start = Date()
        check(await cli("slow", "exec sleep 20").rewrite(said, spanish: true) == nil, "a stuck run is ignored")
        check(Date().timeIntervalSince(start) < 5, "a stuck run is stopped")
    }
}
