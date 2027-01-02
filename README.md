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

Första gången varnar Google för att appen inte är granskad. Tryck på Avancerat och
sedan på länken längst ner, och kryssa i rutorna om Gmail.

### Appens kod hos Google

Den som använder appen möter aldrig Google Cloud. Appen har en enda kod (ett
klient-id) som är samma för alla och följer med varje bygge. Den görs en gång, i
ett vanligt Google-projekt: External, In production, med Gmail API påslaget och
en klient av typen iOS med paket-id `se.goodstuff.fgfmail`. Ogranskad räcker den
till 100 användare. Står projektet kvar i Testing loggas alla ut efter sju dagar.

Koden är ingen hemlighet, men den står inte i repot. Den ligger som
`GOOGLE_CLIENT_ID` under Settings, Secrets and variables, Actions. Saknas den
stannar leveransen innan något byggs.

### Föra över från en dator

Ska en egen nyckel från OpenAI användas går den att klistra in i appen, eller
föra över med `verktyg/forbered.html`. Öppna sidan i en webbläsare på datorn och
rikta telefonens kamera mot rutan. Sidan skickar ingenting, och appen tar bara
emot en ruta medan den ställs in.

En nyckel från OpenAI skapas på <https://platform.openai.com> i ett eget projekt
med en låg kostnadsgräns. Nycklar och inloggningar sparas bara i telefonens
nyckelring.

## Leverans till TestFlight

`.github/workflows/testflight.yml` startas för hand under Actions, och bara när
ägaren har sagt till. Har appen inte klarat alla tryckprov körs de först, och
faller något laddas inget upp. Ett bygge i TestFlight går ut efter 90 dagar.

Leveransen är delad, så att nyckeln till App Store Connect aldrig finns där kod
hämtas, byggs eller provas:

| Jobb | Gör | Har |
| --- | --- | --- |
| Kontroll före leveransen | Ser att skyddet och Google-koden finns | Google-koden |
| Alla prov | Logiken, tryckproven och skärmbilderna | inget |
| Arkivet | Bygger appen och kontrollerar paketet på en ny maskin | Google-koden och lagets id |
| Signera och ladda upp | Jämför paketets avtryck, signerar och laddar upp | Apples nyckel, bara i sista steget |

Alla jobb utgår från samma revision av `main`. Verktygen är låsta till fasta
revisioner. Etiketten `prova arkivet` på en pull request provar jobbet Arkivet
utan hemligheter, med en påhittad Google-kod.

Det här görs en gång:

1. Fem hemligheter i repot under Settings, Secrets and variables, Actions:
   `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` (hela `.p8`-filen),
   `APPLE_TEAM_ID` och `GOOGLE_CLIENT_ID`. Nyckeln till App Store Connect behöver rollen Admin.
2. Miljön `testflight` under Settings, Environments, där bara grenen `main`
   släpps in. Saknas den stannar leveransen innan något byggs.
3. Hos Apple: id:t `se.goodstuff.fgfmail` och en app-post i App Store Connect.

Typsnittet är Atkinson Hyperlegible från Braille Institute, med licensen i
`ios/App/Fonts/OFL.txt`.
