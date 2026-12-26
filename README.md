<p align="center">
  <img src="docs/logo.png" alt="Snøs logga: ett litet snömoln med stickad mössa och svärd" width="260">
</p>

<p align="center">En macOS-app som samlar studentlivet i ett fönster.</p>

![Snøs översikt med demodata](docs/screenshot.jpg)

## Status

Tidig utveckling. Appen är på svenska.

**Det här fungerar:**

- En kort guide med Snø första gången, som går att öppna igen i Inställningar
- Kurser som sparas på din Mac
- Uppladdning av PDF:er som gamla tentor, anteckningar eller övrigt material
- Chatt med studieläraren **Snø** om kursmaterialet, med källor du kan klicka på
- Formler som skrivs ut läsbart
- Tentaanalys: vad gamla tentor har innehållit och hur många poäng det gav
- Rättning steg för steg, även från ett foto av dina uträkningar. Välj en uppladdad tenta så hämtas uppgiften
  och poängen därifrån, eller rätta hela tentan och se vad den hade gett
- **Fråga Snø** från alla sidor, genom att klicka på maskoten eller trycka ⌘J, om vad du har framför dig. Knapparna svaras direkt av appen utan AI.
  Skrivna frågor skickas till Claude med uppgifter, deadlines och händelser, och mejlrubriker bara om du frågar om mejl
- När det finns en nyare version syns en ikon vid namnet, som visar vad som är nytt och kan ladda ner den. Appen
  frågar GitHub en gång vid start. Så länge repot är privat används din egen inloggning i `gh`
- Ditt schema från Apple Kalender (bara läsning). Appen kan inte skapa, ändra eller ta bort händelser, och
  händelser skickas till Claude bara om du har sagt ja
- Canvas (kommer snart): bara läsning, med din egen åtkomsttoken, kurser, inlämningar, betyg, anslag och kursfiler som du väljer.
  Bara för eget bruk: Canvas regler förbjuder att be andra skapa nycklar åt en app
- Uppgifter som sparas på din Mac, med en symbol och färg per kurs som du kan byta
- Skriv uppgiften som du säger den ("CAD ska in på torsdag"), så tolkas datumet
- Lägg in kurser från en skärmbild av kurslistan. Bilden läses på datorn och sparas inte
- Lägg in en kurs uppgifter från en skärmbild, och rätta titel och datum innan de sparas
- Förslag på uppgifter utifrån ditt schema (labbar, övningar, tentor). Du väljer vilka som läggs till
- TickTick (valfritt) med en personlig API-nyckel: hämtar uppgifter, lägger in nya och bockar av. Appen ändrar och
  raderar inget annat. I delade listor visas bara det som är tilldelat dig. Nyckeln sparas i Nyckelhanteraren
- Notiser i appen om försenade uppgifter, dagens händelser och mejl som behöver dig
- Inkorgarna från Apples Mail-app (bara läsning). Appen raderar, flyttar, markerar och skickar ingenting. Är Mail
  stängt startas det dolt i bakgrunden, och
  ämnesrader skickas till Claude bara om du har sagt ja
- Reklam läggs under en egen flik, och läget Lugn visar bara mejl som verkar behöva något av dig. Sorteringen
  görs av Apples modell och fasta regler på datorn. Den kan ha fel, och inget flyttas eller raderas
- Plugg: kursmaterial, chatt, övningar och tentaträning för varje kurs på en sida
- Småsysslor görs av Apples modell på datorn, som inte drar av din gräns. Den föreslår och letar, men bedömer aldrig
- Övningstentor, muntlig träning i text, flashcards med repetition, studieplan och begreppskarta

Appen visar bara dina egna uppgifter, händelser och mejl. Det du inte har kopplat står tomt.

## Teman

Väljs i Inställningar: **Nysnö** (ljust), **Polarnatt** (mörkt), **Stugan** (gräddvitt och rött) eller
automatiskt, som följer utseendet i macOS.

## Planerat

| Steg | Vad det ger |
| --- | --- |
| Canvas | Kurser, inlämningar, anslag och betyg |
| Egen mejlklient | Mejl utan Apples Mail-app |

## Bygga appen

Kräver macOS 26 eller senare på Apple Silicon, Xcode 26 eller senare och [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
```

```bash
xcodegen generate
```

```bash
xcodebuild -project Sno.xcodeproj -scheme Sno -destination 'platform=macOS,arch=arm64' -derivedDataPath build test
```

```bash
open build/Build/Products/Debug/Sno.app
```

Bygget signeras lokalt (ad hoc). `Sno.xcodeproj` skapas från `project.yml` och checkas inte in.

## Studieläraren

Snø körs genom din egen inloggning i [Claude Code](https://code.claude.com) (`claude auth login`) och räknas
mot ditt abonnemangs gräns. Anslutningstestet körs med Haiku, annars används Sonnet, eller Opus om du väljer
den. Snø hanterar ingen API-nyckel. Det här är för eget bruk: att sprida en app som körs på användarnas
abonnemang är inte tillåtet utan godkännande från Anthropic.

En fråga skickar bara de relevanta sidorna i kursen, som text och en bild av de två bäst matchande. Claude
svarar utifrån det materialet, och Snø kontrollerar i koden att varje citerad passage finns på sidan innan den
visas som källa. Formler ritas av en liten inbyggd tolk för de vanligaste delarna av LaTeX. Det den inte
förstår visas som det är skrivet.

Tentaanalysen skickar varje gammal tenta till Claude en gång. Bara uppgifter vars citerade text finns på sidan
behålls, poängen tas enbart från den texten och räkningen görs i koden. Den visar vad gamla tentor har
innehållit, inte vad nästa kommer att innehålla.

Rättningen skickar uppgiften, din lösning och eventuella foton. Foton ritas om i mindre storlek före, så plats
och annan metadata följer inte med. Övningsuppgifter skrivs av AI och kan innehålla fel; slutsvaret räknas om i
koden när det går. Flashcards och kopplingar i begreppskartan sparas bara om citatet finns på sidan.
Repetitionsschemat och studieplanen räknas ut i koden, utan Claude.

## Ingen sandlåda

Appen körs **utan sandlåda**, eftersom den startar din egen installation av Claude Code. Den har därför samma
åtkomst till dina filer som andra vanliga appar. Claude startas utan några verktyg.

## Hemligheter

Checka aldrig in API-nycklar, åtkomsttoken eller klienthemligheter. Allt en användare behöver ange skrivs in i
appen och sparas i macOS nyckelring.

## Mappar

| Mapp | Innehåll |
| --- | --- |
| `App/` | Start, tillstånd, modeller, demodata och fönsterskal |
| `Design/` | Tema, bakgrund, glas och återanvändbara komponenter |
| `Features/` | En mapp per sida |
| `Integrations/` | En mapp per tjänst (inte påbörjat) |
| `Persistence/` | Lagring med SwiftData |
| `StudyKit/` | Studieläraren: kursmaterial, chatt, tentaanalys, rättning, övningar, repetition och studieplan |
| `Tests/` | Swift Testing |

Kod och kommentarer skrivs på engelska.

## Design

- Bara fönsterskalet använder Liquid Glass. Kort och reglage är genomskinliga fyllningar, eftersom glas inte
  kan spegla annat glas.
- Minska genomskinlighet och Minska rörelse respekteras.
- Vinterbakgrunderna ritas i kod. Färgerna är roller som slås upp i det valda temat (`Design/Theme.swift`).
- `xcodebuild` skriver inte tillbaka nya strängar till strängkatalogen. Det gör däremot ett bygge i Xcode.

## Bidra

Förslag och pull requests är välkomna. Läs [CONTRIBUTING.md](CONTRIBUTING.md) först.

## Licens

[PolyForm Noncommercial 1.0.0](LICENSE). Du får använda, ändra och dela Snø för icke-kommersiella ändamål,
så som licensen definierar dem. Försäljning och annan kommersiell användning kräver en separat licens från
Olsn-Dev. Licensen ger inte rätt att använda namnet Snø eller maskoten, som också heter Snø, som varumärke. Licenstexten på engelska
är den som gäller.
