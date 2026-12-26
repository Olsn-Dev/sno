<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/hero-dark.jpg">
    <img src="docs/hero-light.jpg" alt="Snø, din læringspartner: studentlivet i ett fönster. Ett snömoln med mössa och svärd bredvid appens översikt.">
  </picture>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-26%2B-1A2340?style=flat-square" alt="macOS 26 eller senare">
  <img src="https://img.shields.io/badge/Apple_Silicon-arm64-1A2340?style=flat-square" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6-1A2340?style=flat-square" alt="Swift 6">
  <img src="https://img.shields.io/badge/licens-PolyForm_NC-98C3EC?style=flat-square" alt="Licens: PolyForm Noncommercial">
</p>

**Snø** är en macOS-app som samlar schema, uppgifter, mejl och tentaplugg på ett ställe, med en studielärare som
svarar utifrån ditt eget kursmaterial. Appen är på svenska och under tidig utveckling.

[Ladda ner](#ladda-ner) · [Bygg själv](#bygg-själv) · [Så hanteras dina uppgifter](docs/integritet.md)

![Översikten med kursframsteg, studiebelastning, fokustimer, veckans schema och dagens uppgifter. Demodata.](docs/dashboard.png)

## Det här kan Snø

| | |
| --- | --- |
| **Fokus** | Fokustimer med Pomodoro, 52/17, 90/20 eller egna tider, med fokustid per kurs. |
| **Notiser** | Påminnelse kvällen före deadlines och tentor. |
| **Säkerhetskopia** | Spara kurser, filer och uppgifter i en fil och återställ den senare. |
| **Uppgifter** | Skriv "CAD ska in på torsdag" så tolkas datumet. Läs in kurser och uppgifter från en skärmbild, få förslag från schemat och synka med TickTick. |
| **Kurser** | Varje kurs samlar sina uppgifter och filer. |
| **Schema** | Ditt schema från Apple Kalender, bara läsning. Klicka på en aktivitet för att se mer. |
| **Mejl** | Inkorgarna från Apples Mail, bara läsning. Reklam läggs för sig och läget Lugn visar bara det som verkar behöva dig. |
| **Plugg** | Chatt om ditt kursmaterial med källor, tentaanalys, rättning steg för steg, övningstentor, flashcards och studieplan. |
| **Snø** | Fråga maskoten från vilken sida som helst (⌘J). |

![Uppgiftssidan med försenade, dagens och kommande uppgifter. Demodata.](docs/tasks.png)

Canvas är byggt men avstängt ("kommer snart"). En egen mejlklient är en tanke för senare.

## Ladda ner

1. Hämta `Sno-<version>.zip` under [Releases](../../releases/latest) och packa upp den.
2. Dra **Snø** till mappen Program och öppna den.
3. Appen är inte notariserad av Apple, så macOS stoppar den första gången. Öppna **Systeminställningar →
   Integritet och säkerhet** och välj **Öppna ändå**.

När en ny version finns syns en ikon vid namnet. **Uppdatera och starta om** hämtar den, kontrollerar att filen
stämmer med den publicerade och byter ut appen.

Kräver macOS 26 eller senare på Apple Silicon. Studieläraren kräver dessutom
[Claude Code](https://code.claude.com), inloggad med ditt eget abonnemang.

## Bra att veta

- Det du frågar studieläraren om skickas till Claude. Händelser och mejlrubriker skickas bara om du har sagt ja.
- Appen körs **utan sandlåda**, eftersom den startar din egen installation av Claude Code. Den har samma åtkomst
  till dina filer som andra vanliga appar. Claude startas utan verktyg.
- Studieläraren kan ha fel. Kontrollera det som är viktigt.
- Studieläraren startar den oförändrade Claude Code som du själv har loggat in i. Snø hanterar varken din
  inloggning eller någon nyckel. Anthropics villkor begränsar hur andras appar får använda abonnemang, och det är
  inte bekräftat att de tillåter att en app som denna sprids. Snø hör inte ihop med Anthropic.

Mer om vad som lagras och skickas: [docs/integritet.md](docs/integritet.md).

## Bygg själv

Kräver Xcode 26 eller senare och [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project Sno.xcodeproj -scheme Sno -destination 'platform=macOS,arch=arm64' -derivedDataPath build test
open build/Build/Products/Debug/Sno.app
```

Ett vanligt bygge heter **Snø-test** och har egna inställningar och data, så att det aldrig rör den installerade
appen. Lägg till `-configuration Release` för att bygga den riktiga.

## Mappar

| Mapp | Innehåll |
| --- | --- |
| `App/` | Start, tillstånd, modeller och fönsterskal |
| `Design/` | Tema, bakgrund och återanvändbara komponenter |
| `Features/` | En mapp per sida |
| `Integrations/` | Canvas, TickTick och Mail |
| `Persistence/` | Lagring av kurser och uppgifter |
| `StudyKit/` | Studieläraren och tolkningen av text och skärmbilder |
| `Tests/` | Swift Testing |

Kod och kommentarer skrivs på engelska.

## Bidra och licens

Förslag och pull requests är välkomna. Läs [CONTRIBUTING.md](CONTRIBUTING.md) först. Säkerhetsproblem rapporteras
enligt [SECURITY.md](SECURITY.md).

[PolyForm Noncommercial 1.0.0](LICENSE). Du får använda, ändra och dela Snø för icke-kommersiella ändamål, så som
licensen definierar dem. Försäljning och annan kommersiell användning kräver en separat licens från Olsn-Dev.
Licensen ger inte rätt att använda namnet Snø eller maskoten som varumärke. Licenstexten på engelska är den som
gäller.
