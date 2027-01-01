# FGF Mail

En mycket enkel mailapp för den som har svårt att läsa. Mejlen sammanfattas,
visas med stor text och läses upp. Svaret pratas in, skrivs rent och läses
tillbaka innan det skickas. Byggd i Swift för iPhone och iPad, iOS 17 och senare.

Appen har ingen server. Den pratar direkt med Gmail och OpenAI.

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

Görs en gång av den som hjälper till. Öppna sidan igen genom att hålla in
rubriken på första skärmen i tre sekunder.

1. **Google.** Logga in på <https://console.cloud.google.com> med det Gmail-konto
   som appen ska läsa. Skapa ett projekt och slå på Gmail API. Öppna Google Auth
   Platform och välj Personal som målgrupp. Det kräver tvåstegsverifiering på
   kontot, och valet går inte att ändra. Skapa sedan en klient av typen iOS med
   paket-id `se.goodstuff.fgfmail`. Klient-id:t klistras in i appen. Det är
   ingen hemlighet, men lägg det inte här.
2. **OpenAI.** Skapa en API-nyckel på <https://platform.openai.com> i ett eget
   projekt med en låg kostnadsgräns. Nyckeln klistras in i appen och sparas bara
   i telefonens nyckelring.
3. Fyll i namn och telefonnummer, tryck Klart och gör Kom igång tillsammans.

## Leverans till TestFlight

`.github/workflows/testflight.yml` startas för hand under Actions, och bara när
ägaren har sagt till. Har appen inte klarat alla tryckprov körs de först, och
faller något laddas inget upp. Ett bygge i TestFlight går ut efter 90 dagar. Det
här görs en gång:

1. Fyra hemligheter i repot under Settings, Secrets and variables, Actions:
   `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` (hela `.p8`-filen) och
   `APPLE_TEAM_ID`. Nyckeln till App Store Connect behöver rollen Admin.
2. Hos Apple: id:t `se.goodstuff.fgfmail` och en app-post i App Store Connect.

Typsnittet är Atkinson Hyperlegible från Braille Institute, med licensen i
`ios/App/Fonts/OFL.txt`.
