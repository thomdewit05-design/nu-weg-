# Controleert de App Store Connect API-sleutel zonder iets geheims te tonen:
# eerst de vorm van de drie waarden, daarna een echte aanmelding bij Apple.
require "openssl"
require "base64"
require "json"
require "net/http"

key_id = ENV.fetch("ASC_KEY_ID", "")
issuer = ENV.fetch("ASC_ISSUER_ID", "")
path = ARGV[0]
problems = []

problems << "ASC_KEY_ID hoort 10 tekens te zijn (letters en cijfers); dit zijn er #{key_id.length}." unless key_id.match?(/\A[A-Z0-9]{10}\z/)
unless issuer.match?(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
  problems << "ASC_ISSUER_ID hoort een code met streepjes te zijn (8-4-4-4-12 tekens); dit zijn #{issuer.length} tekens. " \
              "Staat hier misschien de Key ID of de Team ID?"
end

key = nil
begin
  key = OpenSSL::PKey.read(File.read(path))
  problems << "De sleutel is geen EC-sleutel van Apple." unless key.is_a?(OpenSSL::PKey::EC)
rescue StandardError
  problems << "De inhoud van het .p8-bestand is niet leesbaar als sleutel. Plak het hele bestand opnieuw, " \
              "inclusief de regels BEGIN PRIVATE KEY en END PRIVATE KEY."
end

if problems.empty?
  enc = ->(data) { Base64.urlsafe_encode64(data, padding: false) }
  now = Time.now.to_i
  input = enc.call({ alg: "ES256", kid: key_id, typ: "JWT" }.to_json) + "." +
          enc.call({ iss: issuer, iat: now, exp: now + 600, aud: "appstoreconnect-v1" }.to_json)
  der = key.sign(OpenSSL::Digest.new("SHA256"), input)
  r, s = OpenSSL::ASN1.decode(der).value.map { |n| n.value.to_s(2).rjust(32, "\x00".b) }
  token = "#{input}.#{enc.call(r + s)}"
  get = lambda do |path|
    uri = URI("https://api.appstoreconnect.apple.com#{path}")
    Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
      request = Net::HTTP::Get.new(uri)
      request["Authorization"] = "Bearer #{token}"
      http.request(request)
    end
  end

  response = get.call("/v1/apps?limit=1")
  case response.code
  when "200"
    puts "Apple accepteert de API-sleutel."
  when "401"
    problems << "Apple weigert de sleutel (401). De drie waarden horen niet bij elkaar: het .p8-bestand moet van " \
                "dezelfde sleutel zijn als ASC_KEY_ID, en ASC_ISSUER_ID moet de Issuer ID van hetzelfde account zijn. " \
                "Is de sleutel ingetrokken of is het een individuele sleutel in plaats van een teamsleutel?"
  when "403"
    problems << "Apple herkent de sleutel maar geeft geen toegang (403). Geef de sleutel de rol Admin en controleer " \
                "of alle overeenkomsten in App Store Connect zijn geaccepteerd."
  else
    problems << "Onverwacht antwoord van Apple: #{response.code}."
  end

  if problems.empty?
    team = ENV.fetch("DEVELOPMENT_TEAM", "")
    bundle = ENV.fetch("APP_BUNDLE_ID", "")
    problems << "De Team ID hoort 10 tekens te zijn (letters en cijfers); dit zijn er #{team.length}." unless team.match?(/\A[A-Z0-9]{10}\z/)

    certificates = get.call("/v1/certificates?limit=200")
    if certificates.code == "200"
      types = JSON.parse(certificates.body)["data"].map { |c| c.dig("attributes", "certificateType") }
      puts "Certificaten in het account: #{types.tally.map { |type, count| "#{count}x #{type}" }.join(", ")}#{types.empty? ? "geen" : ""}"
    else
      problems << "De sleutel mag geen certificaten beheren (antwoord #{certificates.code}). Maak een teamsleutel met de rol Admin."
    end

    devices = get.call("/v1/devices?limit=1")
    puts "Geregistreerde testtoestellen opvragen: antwoord #{devices.code}, aantal op deze pagina #{devices.code == "200" ? JSON.parse(devices.body)["data"].length : "?"}"

    [bundle, "#{bundle}.widgets"].each do |identifier|
      found = get.call("/v1/bundleIds?filter[identifier]=#{identifier}&include=bundleIdCapabilities&limit=200")
      if found.code != "200"
        problems << "Bundle-ID's opvragen lukt niet (antwoord #{found.code})."
        next
      end
      json = JSON.parse(found.body)
      match = json["data"].find { |item| item.dig("attributes", "identifier") == identifier }
      label = identifier == bundle ? "de app" : "de widget (bundle-ID + .widgets)"
      if match.nil?
        problems << "Er is geen App ID voor #{label} in het Developer-portaal met precies deze bundle-ID."
        next
      end
      seed = match.dig("attributes", "seedId").to_s
      problems << "De Team ID in GitHub is niet het team van deze App ID (#{label})." unless seed.empty? || seed == team
      capabilities = (json["included"] || [])
                     .select { |item| item["type"] == "bundleIdCapabilities" }
                     .map { |item| item.dig("attributes", "capabilityType") }
      puts "App ID voor #{label}: gevonden, capabilities op deze pagina: #{capabilities.uniq.sort.join(", ")}"
    end

    apps = get.call("/v1/apps?filter[bundleId]=#{bundle}&limit=1")
    if apps.code == "200" && JSON.parse(apps.body)["data"].empty?
      problems << "Er is nog geen app in App Store Connect met deze bundle-ID (Apps → + → Nieuwe app)."
    end
  end
end

unless problems.empty?
  problems.each { |problem| puts "::error::#{problem}" }
  exit 1
end
