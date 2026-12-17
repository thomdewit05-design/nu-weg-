// Het instellingenbestand van de app. De app haalt dit op via /config.json.
// Pas iets aan en voer `npx wrangler deploy` uit: de wijziging geldt direct, zonder nieuwe app-versie.
export default {
  // Zet op false om navigatie in de app tijdelijk uit te zetten (de app biedt dan Apple Kaarten aan).
  navigationEnabled: true,
  // Aantal genavigeerde ritten per dag in de gratis versie.
  freeNavigationsPerDay: 3,
  // Bovengrens voor premium als rem bij misbruik. 0 = onbeperkt.
  premiumNavigationsPerDay: 0,
  // Maximaal aantal keren herberekenen binnen één rit.
  maxReroutesPerTrip: 8,
  // Kaarttegels langs de route vooraf laden. Laat uit tot je de voorwaarden van Stadia Maps hebt nagelezen.
  prefetchTiles: false,
  // Optioneel: ander routeprofiel voor de brommobiel, bijvoorbeeld na de test van fase 7.
  // microcarCosting: "auto",
  // microcarOptions: { top_speed: 45, exclude_highways: true },
  // Optioneel bericht als navigatie uit staat.
  // messageNL: "Navigatie is vandaag even niet beschikbaar.",
  // messageEN: "Navigation is unavailable today.",
};
