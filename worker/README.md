# Routeproxy voor Nu Weg

De app mag de sleutel van de routedienst (Stadia Maps) niet bevatten: iedereen kan een app
uitpakken en de sleutel eruit halen. Daarom praat de app alleen met deze kleine Cloudflare
Worker. De worker bewaart de sleutel als geheim, stuurt routevragen door, en levert het
instellingenbestand (`/config.json`) waarmee je de daglimiet aanpast of navigatie tijdelijk uitzet.

## Eenmalig instellen

1. Maak een gratis account op [stadiamaps.com](https://stadiamaps.com) en maak een API-sleutel aan.
   Lees de voorwaarden voor commercieel gebruik (het gratis plan is niet voor commerciële apps).
2. Maak een gratis account op [cloudflare.com](https://cloudflare.com).
3. In deze map:

```bash
npx wrangler login
```

```bash
npx wrangler secret put STADIA_API_KEY
```

```bash
npx wrangler deploy
```

4. Wrangler toont het adres, bijvoorbeeld `nuweg-proxy.jouwnaam.workers.dev`.
   Zet dat (zonder `https://`) in `Config/Secrets.xcconfig` bij `ROUTE_PROXY_HOST`.

## Dagelijkse bovengrens (aanbevolen)

```bash
npx wrangler kv namespace create COUNTERS
```

Zet het id in `wrangler.toml`, haal de `#` weg bij het blok `kv_namespaces` en deploy opnieuw.
`DAILY_ROUTE_LIMIT` bepaalt hoeveel routes per dag alle gebruikers samen mogen opvragen.
Is de grens bereikt of is het tegoed op, dan biedt de app vanzelf Apple Kaarten aan.

## Instellingen aanpassen zonder nieuwe app-versie

Pas `src/config.js` aan en voer `npx wrangler deploy` uit.

## Beperkingen

- De rem per IP-adres telt per worker-instantie en is dus een grove rem, geen harde grens.
- De dagteller in KV kan bij gelijktijdige verzoeken een paar routes te veel doorlaten.
- De kop `X-NuWeg-Client` houdt alleen toevallige bezoekers tegen; het is geen beveiliging.
  De echte bescherming is dat de sleutel hier blijft en dat de dagteller het tegoed begrenst.
