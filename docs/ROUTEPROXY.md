# Routeproxy uitrollen met GitHub Actions

De navigatie voor fiets, e-bike, speed-pedelec, snorfiets, bromfiets en brommobiel werkt pas als
de routeproxy online staat. Die proxy bewaart de sleutel van de routedienst, zodat hij niet in de
app zit. Je hoeft niets op je eigen computer te installeren.

## 1. Stadia Maps (routes en kaart)

1. Maak een account op https://client.stadiamaps.com/signup/
2. Maak een **Property** aan (naam bijvoorbeeld `Nu Weg`).
3. Klik bij die property op **Add API Key** en kopieer de sleutel.

Het gratis plan is voor niet-commercieel gebruik en testen. Voor de App Store heb je een betaald plan nodig.

## 2. Cloudflare (waar de proxy draait)

1. Maak een account op https://dash.cloudflare.com/sign-up
2. Open links **Workers & Pages** één keer en kies een subdomein (bijvoorbeeld `jouwnaam`).
   Je proxy krijgt dan het adres `nuweg-proxy.jouwnaam.workers.dev`.
3. **Account ID**: staat rechts op de pagina Workers & Pages onder *Account details*.
4. **API-token**: profielicoon rechtsboven → **My Profile** → **API Tokens** → **Create Token** →
   sjabloon **Edit Cloudflare Workers** → **Use template** → kies bij *Account Resources* je account
   en bij *Zone Resources* **All zones** → **Continue to summary** → **Create Token**.
   Kopieer het token; je ziet het maar één keer.

## 3. Geheimen in GitHub

Repository → Settings → Secrets and variables → Actions → **New repository secret**.

| Naam (exact zo) | Waarde |
| --- | --- |
| `STADIA_API_KEY` | De API-sleutel van Stadia Maps |
| `CLOUDFLARE_ACCOUNT_ID` | Account ID van Cloudflare (32 tekens) |
| `CLOUDFLARE_API_TOKEN` | Het API-token van Cloudflare |

## 4. Uitrollen

GitHub → **Actions** → **Routeproxy uitrollen** → **Run workflow**.

De workflow rolt de proxy uit, zet de sleutel erin en test een fietsroute door Amsterdam. Onderaan
de run staat het adres van je proxy. Dat adres moet in de app komen: als regel
`ROUTE_PROXY_HOST = ...` in `Config/Shared.xcconfig` (het adres is niet geheim) of als geheim
`ROUTE_PROXY_HOST`. Maak daarna een nieuwe TestFlight-build.

## Instellingen later aanpassen

Pas `worker/src/config.js` aan (daglimiet, navigatie aan of uit) en start de workflow opnieuw.
