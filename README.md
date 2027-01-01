# FGF Mail

En mycket enkel mailapp för den som har svårt att läsa. Mejlen sammanfattas,
visas med stor text och läses upp. Svaret pratas in, skrivs rent och läses
tillbaka innan det skickas. Byggd i Swift för iPhone och iPad, iOS 17 och senare.

Appen har ingen server. Den pratar direkt med Gmail och OpenAI, med användarens
egna inloggningar.

## Så är den byggd

- `ios/Core` är all logik: Gmail, AI:n, utkorgen och gången från skärm till
  skärm (`Flode.swift`). Den har inget utseende och testas på Linux.
- `ios/App` är det som syns och hörs. Alla skärmar ritas av samma vy
  (`SkarmVy.swift`), så att knapparna alltid är på samma plats.

Några regler som koden håller på:

- Inget mejl skickas utan ett tryck på Skicka. AI:n kan bara välja ur en fast
  lista med handlingar, och ingen av dem skickar något.
- Ett godkänt mejl läggs först på disken och blir ett utkast i Gmail. Ett utkast
  går bara att skicka en gång, så ett mejl går aldrig iväg dubbelt.
- Tal i en sammanfattning som inte står i mejlet stoppas eller får en varning.
- Första gången räknas bara de senaste tre dagarnas mejl som nya.
- Svarar inte AI:n läses hela mejlet i stället.

## Prova och bygga

    cd ios/Core && swift test
    brew install xcodegen && cd ios && xcodegen generate

Starta appen med `-demo` för att prova med påhittade mejl, utan konton. Fler val
står i `ios/App/Demo.swift`.

Prova frågorna till AI:n mot riktiga OpenAI (kostar någon krona):

    cd ios/Core && FGF_OPENAI=<nyckel> swift test --filter riktigaSvar

## Ställa in appen på en telefon

Görs en gång av den som hjälper till. Appen frågar om en sak per skärm:

1. **Mejlen.** Logga in med Google, med det Gmail-konto som appen ska läsa.
2. **Hjälpen.** Logga in med ChatGPT. Kontot behöver ChatGPT Plus eller Pro, och
   mejlen sammanfattas då med det abonnemanget. Utan abonnemang går det bra med
   en egen nyckel från OpenAI i stället.
3. **Vem hjälper till?** Välj dig själv i kontakterna. Går något fel visas en
   knapp som ringer dig.
4. Svara ja på telefonens frågor om mikrofon, taligenkänning och kontakter. Gör
   sedan Kom igång tillsammans.

Sidan öppnas igen genom att hålla in rubriken på första skärmen i tre sekunder.

### Koden från Google

Google kräver att appen har en egen kod (ett klient-id). Den görs en gång:
öppna <https://console.cloud.google.com/auth/overview/personal> med det
Gmail-konto som appen ska läsa. Google kräver tvåstegsverifiering på kontot, och
det här läget (Personal) går inte att ändra efteråt. Välj typen iOS och paket-id
`se.goodstuff.fgfmail`, och slå sedan på Gmail API i samma projekt.

Koden är ingen hemlighet, men den ska inte stå i repot. Lägg den som hemligheten
`GOOGLE_CLIENT_ID` under Settings, Secrets and variables, Actions. Då följer den
med nästa bygge, och ingen behöver skriva in den. En kod i läget Personal gäller
bara för kontot som gjorde den.

### Föra över från en dator

Saknar bygget koden, eller ska en egen nyckel från OpenAI användas, öppna
`verktyg/forbered.html` i en webbläsare på datorn. Fyll i det som behövs och
rikta telefonens kamera mot rutan. Sidan skickar ingenting, och appen tar bara
emot en ruta medan den ställs in.

En nyckel från OpenAI skapas på <https://platform.openai.com> i ett eget projekt
med en låg kostnadsgräns. Nycklar och inloggningar sparas bara i telefonens
nyckelring.

## Leverans till TestFlight

`.github/workflows/testflight.yml` startas för hand under Actions, och bara när
ägaren har sagt till. Har appen inte klarat alla tryckprov körs de först, och
faller något laddas inget upp. Ett bygge i TestFlight går ut efter 90 dagar. Det
här görs en gång:

1. Fyra hemligheter i repot under Settings, Secrets and variables, Actions:
   `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` (hela `.p8`-filen) och
   `APPLE_TEAM_ID`. `GOOGLE_CLIENT_ID` är valfri, se ovan. Nyckeln till App Store Connect behöver rollen Admin.
2. Hos Apple: id:t `se.goodstuff.fgfmail` och en app-post i App Store Connect.

Typsnittet är Atkinson Hyperlegible från Braille Institute, med licensen i
`ios/App/Fonts/OFL.txt`.
