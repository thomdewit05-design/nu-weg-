# Nu Weg

iPhone-app die uitrekent hoe laat je moet **klaarmaken** en hoe laat je **de deur uit** moet, per
vervoermiddel: lopen, fiets, e-bike, speed-pedelec, snorfiets, bromfiets, brommobiel en auto.
Met eigen navigatie voor de tweewielers en de brommobiel.

> **Stand van zaken.** Alle 13 fasen uit het bouwplan staan in code. De rekenkern is getest
> (72 unit tests, alle groen) en de app compileert op GitHub Actions voor de simulator.
> De app is **nog nooit gestart of op een toestel getest**: schermen, kaart, navigatie, advertenties
> en aankopen zijn dus niet in werking gezien.
>
> Geen Mac? Zie [`docs/TESTFLIGHT.md`](docs/TESTFLIGHT.md) om via GitHub Actions naar TestFlight te uploaden.

## In 6 stappen op je iPhone

1. Installeer **Xcode 26** en XcodeGen:

```bash
brew install xcodegen
```

2. Kopieer het voorbeeld met je eigen instellingen en vul het in (dit bestand komt niet in git):

```bash
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
```

3. Maak het Xcode-project en open het:

```bash
xcodegen generate
```

```bash
open NuWeg.xcodeproj
```

4. Kies in Xcode bij beide targets (NuWeg en NuWegWidgets) je team onder *Signing & Capabilities*.
5. Zet in het [Apple Developer-portaal](https://developer.apple.com/account) voor je App ID aan:
   **WeatherKit**, **App Groups** (`group.<jouw bundle id>`) en **Time Sensitive Notifications**.
6. Sluit je iPhone aan en druk op ▶︎.

Routes voor fiets, scooter en brommobiel rekent de app uit **op het toestel zelf**. Daarvoor downloadt
de app één keer de kaartgegevens van Nederland; die bouwt de workflow *Kaartgegevens bouwen* en zet ze
bij de release `kaartdata`. Er is geen routedienst, sleutel of account nodig.

## Wat je zelf moet instellen

| Wat | Waar | Waarvoor |
| --- | --- | --- |
| Bundle-ID en team | `Config/Secrets.xcconfig` | Ondertekenen |
| WeatherKit, App Groups, Time Sensitive | Developer-portaal + Xcode | Weer, widget, meldingen |
| Kaartgegevens | Actions → Kaartgegevens bouwen | Routes op het toestel; draait ook elke maand vanzelf |
| AdMob-app en advertentieblokken | [admob.google.com](https://admob.google.com) → `Secrets.xcconfig` | Advertenties (nu staan Googles test-ID's erin) |
| Toestemmingsbericht (UMP) | AdMob → Privacy & messaging | Verplicht in de EU |
| Drie producten | App Store Connect | `nuweg.premium.monthly` €1,99, `nuweg.premium.yearly` €14,99, `nuweg.premium.lifetime` €29,99 |
| Privacybeleid en voorwaarden | `docs/` → GitHub Pages, daarna `PRIVACY_HOST` | Verplicht; vul eerst naam, e-mail en datum in |
| Privacylabels | App Store Connect | Locatie, advertentiegegevens, aankopen |

## Testen per fase

| Fase | Wat er is | Zo test je het |
| --- | --- | --- |
| 1 Basis | Welkom, thuisadres, vervoermiddelen, opslag | Eerste start doorlopen; app sluiten en openen: alles staat er nog |
| 2 Rekenmodel | `Calculator/` + unit tests | ⌘U in Xcode, of `swift test` |
| 3 Reistijden | Auto/lopen via Apple Kaarten, rest op het toestel berekend | Nieuwe afspraak → vergelijkingsscherm toont alle tijden |
| 4 Weer | Wind tegen, regen, vorst | Afspraak op een winderige dag: regel "wind tegen" onder de fiets |
| 5 Meldingen | 3 meldingen per afspraak | Afspraak over 15 minuten maken en de app sluiten |
| 6 Live-activiteit en widget | Aftelklok op vergrendelscherm, widget | Vervoermiddel kiezen → vergrendelscherm; widget toevoegen |
| 7 Routes | Valhalla-profielen per voertuig | De testset hieronder |
| 8 Navigatie | Rijmodus, spraak, herberekenen | Korte rit fietsen met de telefoon in een houder |
| 9 Agenda | Agenda-afspraken met adres (premium) | Agenda-afspraak met adres maken, in Instellingen aanzetten |
| 10 Lerend tempo | "Ik ben weg" / "Aangekomen" | Twee ritten loggen; tempofactor verandert in Instellingen |
| 11 Advertenties | Banner + interstitial, nooit tijdens navigatie | Gratis versie: banner op het beginscherm |
| 12 Premium | StoreKit 2 | Draait in Xcode met `NuWeg.storekit`, zonder echte betaling |
| 13 Afronden | Vertalingen NL/EN, privacy, voorwaarden | iPhone op Engels zetten |

### Testset routes (fase 7) – zelf rijden of op de kaart nalopen

Controleer per route of het pad mag voor het gekozen voertuig. Nog niet gedaan.

- [ ] Snorfiets door Amsterdam-centrum (rijbaanplicht binnen de ring)
- [ ] Snorfiets door Utrecht-centrum
- [ ] Bromfiets binnen de bebouwde kom: rijbaan, niet het fietspad
- [ ] Bromfiets buiten de bebouwde kom: fiets/bromfietspad
- [ ] Speed-pedelec binnen en buiten de bebouwde kom
- [ ] Brommobiel: nooit autoweg of snelweg (bijv. Amersfoort → Utrecht)
- [ ] Brommobiel over een dijkweg met 60 en een provinciale weg met 80
- [ ] Fiets door een voetgangersgebied en over een pont
- [ ] E-bike over een onverplicht fietspad
- [ ] Route met een fietstunnel of fietsbrug waar brommers niet mogen
- [ ] Tien eigen dagelijkse routes, elk met twee voertuigen

## Keuzes en afwijkingen van het bouwplan

Deze punten heb ik zelf ingevuld; zeg het als je het anders wilt.

- **iOS 17 als ondergrens**; AlarmKit (iOS 26) is daarom niet gebruikt. Meldingen zijn tijdgevoelig.
- **Routes op het toestel**: het routeprogramma Valhalla draait in de app (bibliotheek
  `valhalla-mobile`, een extra afhankelijkheid naast MapLibre en Ferrostar). De map `worker/` en de
  workflow *Routeproxy uitrollen* zijn daardoor optioneel.
- **Brommobiel** gebruikt het autoprofiel met topsnelheid 45 en zonder autosnelwegen, omdat de
  rekenmotor op het toestel geen brommobielprofiel heeft. Niet getest tegen de regels; autowegen
  worden mogelijk niet altijd vermeden.
- **Kaartbeeld** komt van OpenFreeMap en heeft internet nodig. Zonder bereik blijven de
  aanwijzingen en het herberekenen werken, maar zie je geen kaart.
- **Soort pad langs de route** komt uit de kaart en onderscheidt niet alle borden (G11, G12a, G13).
  Daarom is de snorfiets bèta en staat de waarschuwing in de app.
- **Bebouwde kom** wordt geschat uit de maximumsnelheid (50 of lager).
- **Advertenties**: banner en interstitial; native advertenties zijn niet gebouwd.
- **Tempofactor** wordt altijd geleerd, maar alleen met premium toegepast.
- **Taal** wissel je via de iOS-instellingen (de knop in de app opent die).
- **Gemelde plekken** ("Hier mag ik niet rijden") staan los van de vijf modellen in UserDefaults.
- **App Store-teksten en schermafbeeldingen** (fase 13) zijn nog niet gemaakt.

## Mappen

```
NuWeg/
  App/         start, configuratie, routering
  Models/      Place, TransportProfile, Trip, Estimate, TripLog (SwiftData)
  Calculator/  rekenmodel zonder netwerkcode (getest)
  Services/    reistijd, weer, meldingen, agenda, navigatie, aankopen, advertenties
  Views/       schermen
  Shared/      gedeeld met de widget
  Resources/   Info.plist, vertalingen, StoreKit-testbestand
NuWegWidgets/  widget en live-activiteit
NuWegTests/    unit tests
worker/        optionele routeproxy (Cloudflare Worker); niet nodig nu routes op het toestel worden berekend
docs/          privacybeleid en voorwaarden (NL + EN)
```

## Veiligheid

- Geen API-sleutel in de code of in de repository; voor routes is er geen sleutel meer nodig.
- Tijdens het navigeren: geen advertenties, geen pop-ups, één grote stopknop.
- De borden en regels op straat gaan altijd voor.
