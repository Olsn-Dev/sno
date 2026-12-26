# Så hanteras dina uppgifter

Snø har ingen server och samlar inte in något. Det du lägger in sparas på din Mac.

## Vad som lämnar datorn

| Till | Vad | När |
| --- | --- | --- |
| Claude (Anthropic) | Frågan, relevanta sidor ur kursmaterialet, och för rättning din lösning och foton | När du använder studieläraren |
| Claude | Varje gammal tenta i sin helhet, en gång | När du analyserar gamla tentor |
| Claude | Utvalda sidor, ämnen och citat ur gamla tentor, och dina svar | Övningstentor, muntlig träning, flashcards och begreppskarta. Är materialet litet kan alla sidor skickas |
| Claude | Ditt önskemål, ämnena, hur det går och pluggplanen | Bara om du trycker **Fråga Claude** när du ändrar planen |
| Claude | Uppgifter, deadlines och händelser | När du skriver en fråga till Snø. Händelser bara om du har sagt ja |
| Claude | Mejlrubriker | Bara om du frågar om mejl och har sagt ja |
| TickTick | Nya och avbockade uppgifter | Bara om du har kopplat TickTick |
| GitHub | En fråga om det finns en ny version, och nedladdningen av den | En gång vid start, och när du trycker Uppdatera |

Studieläraren körs genom din egen inloggning i Claude Code och räknas mot ditt abonnemangs gräns. Snø hanterar
ingen API-nyckel.

## Det appen bara läser

- **Kalendern:** appen kan inte skapa, ändra eller ta bort händelser. Anteckningar visas när du öppnar en händelse och skickas inte vidare.
- **Mail:** appen raderar, flyttar, markerar och skickar ingenting. Är Mail stängt startas det dolt i bakgrunden.
- **Skärmbilder:** texten läses med Apples textigenkänning på datorn. Bilden sparas inte.

## Vad TickTick-kopplingen ändrar

Den lägger in nya uppgifter och bockar av dem. Den ändrar eller raderar inget annat. I delade listor visas bara
det som är tilldelat dig. Nyckeln sparas i Nyckelhanteraren.

## Det som görs av Apples modell på datorn

Sortering av mejl och mindre gissningar, utan att dra av din Claude-gräns. Den kan ha fel, och inget flyttas
eller raderas.

## Så hålls studieläraren till materialet

Varje citerad passage kontrolleras i koden mot sidan innan den visas som källa. Poäng i tentaanalysen tas bara
från tentans egen text, och räkningen görs i koden. Foton ritas om i mindre storlek före, så plats och annan
metadata följer inte med. Övningsuppgifter skrivs av AI och kan innehålla fel.

## Säkerhetskopia

Säkerhetskopian sparas där du väljer. Den innehåller kurser, filer, uppgifter, fokustid och utseende, men inga
nycklar, mejl eller kopplingar. Filen är **inte krypterad**, så förvara den där bara du kommer åt den.
