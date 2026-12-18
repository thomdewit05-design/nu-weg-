# Naar TestFlight met GitHub Actions

Je hebt geen Mac nodig. GitHub bouwt de app op een Mac in de cloud, ondertekent hem met een
sleutel van App Store Connect en stuurt hem naar TestFlight.

Er zijn twee workflows:

- **Build** draait bij elke push: compileert de app voor de simulator en draait de tests. Geen geheimen nodig.
- **TestFlight** start je met de hand en uploadt een build.

## Eenmalig instellen

### 1. Apple Developer-account
Een betaald account (€ 99 per jaar) op [developer.apple.com](https://developer.apple.com/programs/).

### 2. App aanmaken
1. [Identifiers](https://developer.apple.com/account/resources/identifiers/list) → **+** → App IDs → App.
   Kies een bundle-ID, bijvoorbeeld `nl.jouwnaam.nuweg`. Vink aan: **App Groups**, **WeatherKit**
   (ook onder het tabblad *App Services*) en **Time Sensitive Notifications**.
2. Maak een tweede App ID voor de widget: dezelfde bundle-ID met `.widgets` erachter, met **App Groups**.
3. Identifiers → filter *App Groups* → **+** → `group.` gevolgd door je bundle-ID
   (bijvoorbeeld `group.nl.jouwnaam.nuweg`). Koppel deze groep aan beide App ID's.
4. [App Store Connect](https://appstoreconnect.apple.com) → Apps → **+** → Nieuwe app, met die bundle-ID.

### 3. API-sleutel
App Store Connect → Gebruikers en toegang → Integraties → App Store Connect API → **+**.
Kies de rol **Admin** (nodig om automatisch certificaten en profielen te laten aanmaken).
Download het `.p8`-bestand; dat kan maar één keer. Noteer de **Key ID** en de **Issuer ID**.

### 4. Geheimen in GitHub
Repository → Settings → Secrets and variables → Actions → **New repository secret**.

| Naam | Waarde | Verplicht |
| --- | --- | --- |
| `ASC_KEY_ID` | Key ID van de API-sleutel | ja |
| `ASC_ISSUER_ID` | Issuer ID | ja |
| `ASC_PRIVATE_KEY` (of `ASC_KEY_P8`) | De volledige inhoud van het `.p8`-bestand, inclusief de regels `-----BEGIN PRIVATE KEY-----` en `-----END PRIVATE KEY-----` | ja |
| `DEVELOPMENT_TEAM` (of `APPLE_TEAM_ID`) | Team ID (10 tekens, staat bij Membership in het Developer-portaal) | ja |
| `APP_BUNDLE_ID` | Je bundle-ID, bijvoorbeeld `nl.jouwnaam.nuweg` | ja |
| `ROUTE_PROXY_HOST` | Adres van je worker zonder `https://` | nee |
| `PRIVACY_HOST` | Waar `privacy.html` staat, zonder `https://` | nee |
| `ADMOB_APP_ID`, `ADMOB_BANNER_ID`, `ADMOB_INTERSTITIAL_ID` | Je eigen AdMob-ID's | nee |

Zonder de optionele geheimen bouwt de app met Googles test-advertenties en zonder routedienst.
Zet de sleutel nooit in een bestand in de repository.

## Uploaden

GitHub → **Actions** → **TestFlight** → **Run workflow**.

Na ongeveer 15 tot 30 minuten staat de build in App Store Connect onder TestFlight. Voeg jezelf daar
toe als interne tester en installeer de app TestFlight op je iPhone. Het buildnummer loopt vanzelf op.

## Als het misgaat

- **Geheimen ontbreken**: de eerste stap noemt welke.
- **No profiles / signing-fout**: de API-sleutel heeft niet de rol Admin, of een van de drie
  capabilities uit stap 2 ontbreekt bij een App ID.
- **Bundle-ID niet gevonden bij uploaden**: de app bestaat nog niet in App Store Connect (stap 2.4).
- **Compileerfout**: kijk eerst of de workflow **Build** groen is.
