#!/usr/bin/env ruby
# Loads the test data into the icanbwell FHIR server and prints the
# Authorization header to use in Inferno.
#
# The server has no transaction support and accepts only resources with an
# owner security tag. The script gets a token from the Keycloak in
# docker-compose.icanbwell.yml, adds owner and access tags to each test
# resource, replaces the urn:uuid references with Type/id and loads the
# resources with the server's $merge operation.
#
#   ruby scripts/setup_icanbwell.rb
#
# ICANBWELL_URL (default http://localhost:3000/4_0_0) and ICANBWELL_TOKEN_URL
# (default http://localhost:8094/realms/fhir/protocol/openid-connect/token)
# point at other servers.

require 'json'
require 'net/http'
require 'uri'

BUNDLE_PATH = File.expand_path('../lib/include_order_test_kit/fixtures/bundle.json', __dir__)
TAG = 'include-order-test-kit'.freeze

fhir = ENV.fetch('ICANBWELL_URL', 'http://localhost:3000/4_0_0').chomp('/')
token_url = ENV.fetch('ICANBWELL_TOKEN_URL', 'http://localhost:8094/realms/fhir/protocol/openid-connect/token')

def check!(response, what)
  return if response.is_a?(Net::HTTPSuccess)

  warn "#{what} returned #{response.code}: #{response.body.to_s[0, 500]}"
  exit 1
end

# 1. Token for the test kit's Keycloak client (valid for 24 hours).
response = Net::HTTP.post_form(URI(token_url), grant_type: 'client_credentials',
                                               client_id: 'include-order-test-kit',
                                               client_secret: 'include-order-secret')
check!(response, "POST #{token_url}")
token = JSON.parse(response.body).fetch('access_token')

# 2. The test resources with tags and resolved references.
bundle = JSON.parse(File.read(BUNDLE_PATH))
references = bundle['entry'].to_h { |entry| [entry['fullUrl'], entry.dig('request', 'url')] }
json = JSON.generate(bundle['entry'].map { |entry| entry['resource'] })
references.each { |full_url, reference| json = json.gsub(%("#{full_url}"), %("#{reference}")) }
resources = JSON.parse(json).each do |resource|
  meta = resource['meta'] ||= {}
  meta['source'] = TAG
  meta['security'] = [
    { 'system' => 'https://www.icanbwell.com/owner', 'code' => TAG },
    { 'system' => 'https://www.icanbwell.com/access', 'code' => TAG }
  ]
end

# 3. Load them. $merge accepts resources of any type at any type's endpoint.
uri = URI("#{fhir}/Patient/$merge")
response = Net::HTTP.post(uri, JSON.generate(resources),
                          'Content-Type' => 'application/fhir+json',
                          'Accept' => 'application/fhir+json',
                          'Authorization' => "Bearer #{token}")
check!(response, "POST #{uri}")
outcomes = JSON.parse(response.body)
outcomes = [outcomes] unless outcomes.is_a?(Array)
# An unchanged resource comes back with neither created nor updated, and no issue.
failed = outcomes.select { |outcome| outcome['issue'] }
unless failed.empty?
  warn "Some resources were not loaded: #{JSON.generate(failed)[0, 500]}"
  exit 1
end

puts "Loaded #{outcomes.size} resources into #{fhir}"
puts "Authorization header: Bearer #{token}"
puts
puts 'For the icanbwell preset, set this before you start Inferno (the token is valid for 24 hours):'
puts "ICANBWELL_AUTHORIZATION='Bearer #{token}'"
