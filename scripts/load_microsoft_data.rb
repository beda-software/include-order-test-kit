#!/usr/bin/env ruby
# Loads the test data into Microsoft FHIR Server.
#
# The script rewrites every `urn:uuid:...` reference in the fixture Bundle to
# the entry's `request.url` (for example `Task/f28d25ba-89ef-598b-854f-392130e61878`), then POSTs the
# transaction to the server. Run the suite afterwards with the
# "Microsoft FHIR Server (docker compose)" preset, which does not load the data.
#
#   ruby scripts/load_microsoft_data.rb                    # http://localhost:8091
#   ruby scripts/load_microsoft_data.rb http://host:8080   # another base URL

require 'json'
require 'net/http'
require 'uri'

BUNDLE_PATH = File.expand_path('../lib/include_order_test_kit/fixtures/bundle.json', __dir__)

base_url = (ARGV[0] || ENV.fetch('MICROSOFT_FHIR_URL', 'http://localhost:8091')).chomp('/')

bundle = JSON.parse(File.read(BUNDLE_PATH))
references = bundle['entry'].to_h { |entry| [entry['fullUrl'], entry.dig('request', 'url')] }

replace_references = lambda do |node|
  case node
  when Hash
    node.each do |key, value|
      if key == 'reference' && references.key?(value)
        node[key] = references[value]
      else
        replace_references.call(value)
      end
    end
  when Array
    node.each { |value| replace_references.call(value) }
  end
end
bundle['entry'].each { |entry| replace_references.call(entry['resource']) }

uri = URI(base_url)
response = Net::HTTP.post(uri, JSON.generate(bundle),
                          'Content-Type' => 'application/fhir+json',
                          'Accept' => 'application/fhir+json')

unless response.is_a?(Net::HTTPSuccess)
  warn "POST #{uri} returned #{response.code}: #{response.body.to_s[0, 500]}"
  exit 1
end

statuses = JSON.parse(response.body).fetch('entry', []).map { |entry| entry.dig('response', 'status').to_s }
failed = statuses.reject { |status| status.start_with?('200', '201') }
unless failed.empty?
  warn "Some transaction entries did not succeed: #{failed.join(', ')}"
  exit 1
end

puts "Loaded #{statuses.size} resources into #{base_url}"
