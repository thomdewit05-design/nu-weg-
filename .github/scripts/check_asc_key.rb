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
  uri = URI("https://api.appstoreconnect.apple.com/v1/apps?limit=1")
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
    request = Net::HTTP::Get.new(uri)
    request["Authorization"] = "Bearer #{input}.#{enc.call(r + s)}"
    http.request(request)
  end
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
end

unless problems.empty?
  problems.each { |problem| puts "::error::#{problem}" }
  exit 1
end
