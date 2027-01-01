import SwiftUI

/// A published version of Snø on GitHub.
struct Release: Equatable, Sendable {
    let version: String
    let notes: String
    /// The zip with the app, when the release has one.
    let asset: String?
    /// GitHub's SHA-256 of the zip, as "sha256:...".
    var digest: String?
}

enum Updates {
    static let repository = "Olsn-Dev/sno"

    /// A new issue with the two versions filled in, and nothing else.
    static var newIssue: URL {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        var parts = URLComponents(string: "https://github.com/\(repository)/issues/new")!
        parts.queryItems = [URLQueryItem(name: "body", value: """


        ---
        Snø \(currentVersion), macOS \(system.majorVersion).\(system.minorVersion).\(system.patchVersion)
        """)]
        return parts.url!
    }

    /// Shown for the version that is running. Add a line here for every new version.
    static var currentNews: [String] {
        [
            String(localized: "Snø kan lära känna dig. Slå på Lär känna mig under Snø och plugg, så minns Snø hur du lär dig bäst i alla kurser. Allt syns i profilen."),
            String(localized: "Texten är större och tydligare i hela appen, och du väljer storlek under Utseende. Skrivrutan i chatten är också större."),
            String(localized: "Dashboarden visar dagens nivåer först, och chatten har en enda knapprad. Guidat läge, minne och Ny chatt ligger i samma meny."),
            String(localized: "Ta bort en kurs genom att högerklicka på den under Kurser, eller under Mer."),
            String(localized: "Pluggkalendern visar en nivå som klar först när du har klarat den."),
            String(localized: "Snø kan rita figurer och grafer i chatten. Tryck på Rita det, eller slå på det under Snø och plugg."),
            String(localized: "Pluggkalendern i Kurser visar Snøs plan, vecka för vecka eller hela vägen till tentan. Dra en nivå till en annan dag för att flytta den."),
            String(localized: "Inställningarna är sorterade i grupper, och profilen visar din rang, din pluggtid och dina kurser."),
            String(localized: "Nästa nivå öppnar guidat läge direkt från Kurser, och inlämningar kan bockas av."),
            String(localized: "Chatten håller tråden när Snø söker på webben, och du väljer hur mycket Snø minns: Dansk, Svensk eller Norsk."),
            String(localized: "Koppla din kurskalender med en länk under Integrationer, så visas inlämningarna i Snø."),
            String(localized: "Skicka bilder och PDF i chatten, även från notchen med Till chatten."),
            String(localized: "En dag du avslutar med Klar för idag bryter inte sviten, och staplarna i notchen slår i takt."),
            String(localized: "En dag med en klarad nivå räknas nu även till rangen."),
            String(localized: "Översikt och Kurser går nu nästan lika snabbt att öppna som Inkorg."),
            String(localized: "Översikt och Kurser öppnas snabbt igen."),
            String(localized: "Klar för idag flyttar dagens nivåer i alla kurser."),
            String(localized: "Missade nivåer får nya dagar även efter ett pass."),
            String(localized: "Snø 1.0: dagens nivåer ligger först på översikten, och efter ett prov kan du ta en till direkt."),
            String(localized: "Du väljer nivåer per dag. Alla kurser tillsammans ger högst 6, vilket går att ändra."),
            String(localized: "Missade dagar tappar inga nivåer, och Klar för idag flyttar det du inte hann."),
            String(localized: "Pluggtiden räknas medan ett pass pågår, och passet pausas efter 15 minuter utan aktivitet."),
            String(localized: "Valfri påminnelse om dagens nivåer, och en missad dag i veckan bryter inte sviten."),
            String(localized: "Kurserna kan turas om, så att veckan blir lättare."),
            String(localized: "Missade nivåer läggs på den dag som passar bäst."),
            String(localized: "Säg till Snø om det är för mycket eller för lite plugg, så ändras planerna."),
            String(localized: "Rättningen av slutprovet är snäll igen."),
            String(localized: "Översikten visar hur det går i varje kurs."),
            String(localized: "Rättningen av slutprovet är mer balanserad."),
            String(localized: "Uppdateringsknappen ligger överst, så att den alltid syns."),
            String(localized: "Nivåerna är mycket kortare, omkring 10 minuter, så att det är lätt att ta en till."),
            String(localized: "Klarar du inte slutprovet kan du träna direkt på det du missade, och rättningen är snällare."),
            String(localized: "Välj själv hur snabbt notchen öppnar och stänger."),
            String(localized: "Staplarna i notchen gungar av sig själva. Slå på Följ musiken om de ska följa ljudet."),
            String(localized: "Musiken i notchen har lugnare staplar som följer ljudet och tar färg från omslaget."),
            String(localized: "Uppdateringen tar nu bort sin tomma mapp i Hämtade filer."),
            String(localized: "Snø kan nu bo vid skärmens överkant: skanna uppgifter, fråga om det du ser, snabbfråga och musik. Slå på Snø i notchen under Inställningar."),
            String(localized: "Rangkortets snö drar mycket mindre processorkraft."),
            String(localized: "Banan har blivit ett vinterlandskap, och slutprovet ger 1–5 stjärnor per uppgift med vad du kan göra bättre."),
            String(localized: "Välj Snøs röst och personlighet under Inställningar."),
            String(localized: "Nivåerna är kortare, planen följer din takt och en klarad nivå räcker för sviten."),
            String(localized: "Välj hur du vill lära dig, så läggs banan upp efter det. Varje nivå visar hur långt du har kommit."),
            String(localized: "Börja plugga med en knapp, och få det du hade svårast för repeterat i chatten."),
            String(localized: "Pausa eller stäng Snø mitt i ett pass och klicka Fortsätt sen. Varje nivå har sin egen chatt."),
            String(localized: "Välj din egen Snø under Profil. Professorn låser du upp vid Igloo."),
            String(localized: "Se pluggtiden för varje kurs under Studiebelastning."),
            String(localized: "Snø räknar pluggtiden själv, och du ser i chatten hur mycket av din gräns som är använd."),
            String(localized: "Nya rullmenyer, tydligare skrivfält och en tänkanimation som följer din rang."),
            String(localized: "Din rang har fått ett eget rörligt märke vid hälsningen som vecklas ut när du klickar."),
            String(localized: "Banan öppnas vid nästa nivå, och rubrikerna i kursmaterialet går att fälla ihop."),
            String(localized: "Översikten visar vilka nivåer du ska klara i dag, och en nivå bockas av när du klarat slutprovet."),
            String(localized: "Stjärnor, firande, svit och rang: ju bättre du håller planen, desto högre rang."),
            String(localized: "Snø leder dig när du lägger till en kurs, och allt om kursen finns nu i en flik."),
            String(localized: "Kurschatten sparas, du kan stoppa ett svar och standardkortkommandon som ⌘F fungerar."),
            String(localized: "Det du svarar fel på blir kort, och klarade nivåer kommer tillbaka efter två veckor."),
            String(localized: "En studiekarta med en nivå för varje ämne. Klara slutprovet för att klara nivån."),
            String(localized: "Guidat läge i chatten: Snø frågar och du räknar dig fram."),
            String(localized: "Chatten hittar rätt sidor bättre, och kan söka på webben när svaret saknas i materialet."),
            String(localized: "Avbryt ett pass utan att något bockas av, avrunda timmar och rapportera fel från Inställningar."),
            String(localized: "Inskannade PDF-sidor läses nu av på datorn, så att de går att söka i."),
            String(localized: "Guiden visar hur du installerar och loggar in i Claude eller Gemini."),
            String(localized: "Välj Claude eller Gemini (Antigravity) under Inställningar."),
            String(localized: "Inför tentan: planera först, se sedan läget och ta nästa steg."),
            String(localized: "Snø kommer nu ihåg vilka flikar du hade öppna."),
            String(localized: "Att plugga idag: se dagens ämnen på översikten och börja ett pass med timer och chatt."),
            String(localized: "Lägg in kursboken och fråga i vilka kapitel och på vilka sidor något står."),
            String(localized: "Utvärdera passet, testa dig med kort, bocka av dagar och flytta missade pass."),
            String(localized: "Staplar visar vilka områden som ofta kommer på tentorna och hur det går för dig."),
        ]
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static func isNewer(_ version: String, than current: String) -> Bool {
        func parts(_ text: String) -> [Int] {
            let numbers = text.drop { $0 == "v" }.split(separator: ".").map { Int($0) ?? 0 }
            return numbers + Array(repeating: 0, count: max(0, 3 - numbers.count))
        }
        return parts(current).lexicographicallyPrecedes(parts(version))
    }

    /// Nil when the reply is not a release with a plain version number. The names end up as arguments to a
    /// download, so anything unexpected is refused.
    static func release(from data: Data) -> Release? {
        struct Reply: Decodable {
            struct Asset: Decodable {
                let name: String
                let digest: String?
            }
            let tag_name: String
            let body: String?
            let assets: [Asset]?
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data),
              reply.tag_name.wholeMatch(of: /v?\d{1,4}(\.\d{1,4}){0,2}/) != nil else { return nil }
        let asset = reply.assets?.first { $0.name.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._\-]*\.zip/) != nil }
        return Release(version: reply.tag_name, notes: String((reply.body ?? "").prefix(3000)), asset: asset?.name,
                       digest: asset?.digest)
    }

    enum Check: Equatable {
        case latest(Release)
        case nonePublished
        case failed
    }

    /// GitHub's command line tool, which holds the student's own login. Snø never sees or stores a token.
    static var gitHubTool: URL? {
        ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"].map { URL(filePath: $0) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    /// Nil when the command fails.
    static func run(_ tool: URL, _ arguments: [String]) async -> (output: Data, status: Int32)? {
        await Task.detached {
            let process = Process()
            let pipe = Pipe()
            process.executableURL = tool
            process.arguments = arguments
            process.standardOutput = pipe
            process.standardError = pipe
            guard (try? process.run()) != nil else { return nil }
            let output = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (output, process.terminationStatus)
        }.value
    }

    /// Asks without any login first. A private repository answers "not found" to that.
    static func check() async -> Check {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!)
        request.setValue("Sno", forHTTPHeaderField: "User-Agent")
        if let (data, response) = try? await URLSession.shared.data(for: request),
           (response as? HTTPURLResponse)?.statusCode == 200, let release = release(from: data) {
            return .latest(release)
        }
        guard let tool = gitHubTool,
              let reply = await run(tool, ["api", "repos/\(repository)/releases/latest"]) else { return .failed }
        if reply.status == 0, let release = release(from: reply.output) { return .latest(release) }
        return String(decoding: reply.output, as: UTF8.self).contains("HTTP 404") ? .nonePublished : .failed
    }

    /// Saves the zip in Downloads. Nothing is opened or installed for the student.
    static func download(_ release: Release) async -> URL? {
        guard let asset = release.asset else { return nil }
        let folder = URL.downloadsDirectory.appending(path: "Sno-\(release.version)", directoryHint: .isDirectory)
        let file = folder.appending(path: asset)
        if let tool = gitHubTool,
           let reply = await run(tool, ["release", "download", release.version, "--repo", repository,
                                        "--pattern", asset, "--dir", folder.path, "--clobber"]),
           reply.status == 0 {
            return file
        }
        let source = URL(string: "https://github.com/\(repository)/releases/download/\(release.version)/\(asset)")!
        guard let (temporary, response) = try? await URLSession.shared.download(from: source),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: file)
        return (try? FileManager.default.moveItem(at: temporary, to: file)) == nil ? nil : file
    }
}

/// Shown next to the app's name only when there is a newer version.
struct UpdateButton: View {
    let release: Release
    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            Image(systemName: "arrow.down.circle.fill").font(.icon(15))
                .foregroundStyle(Paint.accentInk)
                .frame(width: 24, height: 24)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(Text("Ny version finns"))
        .accessibilityLabel(Text("Ny version finns"))
        .popover(isPresented: $shown) { UpdatePanel(check: .latest(release)).inOwnWindow() }
    }
}

extension AppState {
    /// Asks GitHub once at launch.
    func checkForUpdate() async {
        // Tests run inside the app and stay off the network.
        // The build being worked on is never offered the published app.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil, AppIdentity.id != "dev.olsn.sno.test"
        else { return }
        // Versions up to 0.3.8 left the folder of their download behind, so the new one takes it away.
        for name in ["Sno-v\(Updates.currentVersion)", "Sno-\(Updates.currentVersion)"] {
            Installer.removeIfEmpty(URL.downloadsDirectory.appending(path: name, directoryHint: .isDirectory))
        }
        guard case .latest(let release) = await Updates.check(),
              Updates.isNewer(release.version, than: Updates.currentVersion) else { return }
        update = release
    }
}

struct UpdatePanel: View {
    @State var check: Updates.Check?
    @State private var downloading = false
    @State private var downloadFailed = false
    @State private var installing = false
    @State private var installProblem: String?

    var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                Text("Snø \(Updates.currentVersion)").font(.headline)
                // Above the news, so that the button is never pushed off the screen.
                status
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Updates.currentNews, id: \.self) { Text(verbatim: "• \($0)") }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 220)
            }
            .font(.icon(12))
            .frame(width: 320, alignment: .leading)
            .padding(14)
            .task { if check == nil { check = await Updates.check() } }
    }

    @ViewBuilder private var status: some View {
        switch check {
        case nil:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Söker efter nyare version …")
            }
        case .failed:
            Text("Kunde inte nå GitHub. Är repot privat behöver gh vara installerat och inloggat.")
        case .nonePublished:
            Text("Ingen version har publicerats på GitHub än.")
        case .latest(let release) where !Updates.isNewer(release.version, than: Updates.currentVersion):
            Text("Du har den senaste versionen.")
        case .latest(let release):
            Text("Ny version: \(release.version)").font(.headline)
            ScrollView { Text(verbatim: release.notes).frame(maxWidth: .infinity, alignment: .leading) }
                .frame(maxHeight: 160)
            if release.asset == nil {
                Text("Versionen har ingen fil att ladda ner.")
            } else if Installer.canInstall {
                Button("Uppdatera och starta om") {
                    installing = true
                    installProblem = nil
                    Task {
                        do {
                            try await Installer.install(release)
                        } catch {
                            installProblem = error.localizedDescription
                            installing = false
                        }
                    }
                }
                .disabled(installing)
                if installing {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Hämtar och kontrollerar …")
                    }
                }
                if let installProblem { Text(verbatim: installProblem).foregroundStyle(.red) }
            } else {
                Button("Ladda ner") {
                    downloading = true
                    Task {
                        let file = await Updates.download(release)
                        downloading = false
                        downloadFailed = file == nil
                        if let file { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                    }
                }
                .disabled(downloading)
                Text("Filen sparas i Hämtade filer. Avsluta Snø och ersätt appen själv.")
                if downloadFailed { Text("Nedladdningen misslyckades.") }
            }
        }
    }
}
