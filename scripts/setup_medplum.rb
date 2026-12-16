#!/usr/bin/env ruby
# Creates a Medplum client for the test suite and prints the Authorization
# header to use in Inferno.
#
# Signs in as the admin user that Medplum creates on first start, then finds
# or creates a ClientApplication named "include-order-test-kit". Medplum
# accepts HTTP Basic auth with the client id and secret.
#
#   ruby scripts/setup_medplum.rb                         # http://localhost:8103
#   ruby scripts/setup_medplum.rb http://host:8103        # another server
#
# MEDPLUM_ADMIN_EMAIL and MEDPLUM_ADMIN_PASSWORD override the default admin
# (admin@example.com / medplum_admin).

require 'base64'
require 'digest'
require 'json'
require 'net/http'
require 'securerandom'
require 'uri'

CLIENT_NAME = 'include-order-test-kit'.freeze

server = (ARGV[0] || ENV.fetch('MEDPLUM_URL', 'http://localhost:8103')).chomp('/')
email = ENV.fetch('MEDPLUM_ADMIN_EMAIL', 'admin@example.com')
password = ENV.fetch('MEDPLUM_ADMIN_PASSWORD', 'medplum_admin')

def request(method, url, body: nil, form: nil, token: nil)
  uri = URI(url)
  req = Net::HTTP.const_get(method.capitalize).new(uri)
  req['Accept'] = 'application/fhir+json'
  req['Authorization'] = "Bearer #{token}" if token
  if form
    req.set_form_data(form)
  elsif body
    req['Content-Type'] = 'application/json'
    req.body = JSON.generate(body)
  end
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https') { |http| http.request(req) }
  unless response.is_a?(Net::HTTPSuccess)
    warn "#{method.upcase} #{url} returned #{response.code}: #{response.body.to_s[0, 500]}"
    exit 1
  end
  JSON.parse(response.body)
end

# 1. Sign in as the admin with PKCE and get an access token.
verifier = SecureRandom.urlsafe_base64(48)
challenge = Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false)

login = request(:post, "#{server}/auth/login",
                body: { email:, password:, scope: 'openid', codeChallenge: challenge,
                        codeChallengeMethod: 'S256' })
code = login['code']
if code.nil? && login['memberships']
  # More than one project: use the first one.
  profile = request(:post, "#{server}/auth/profile",
                    body: { login: login['login'], profile: login['memberships'].first['id'] })
  code = profile['code']
end
abort "Could not sign in as #{email}: #{login.inspect[0, 300]}" if code.nil?

tokens = request(:post, "#{server}/oauth2/token",
                 form: { grant_type: 'authorization_code', code:, code_verifier: verifier })
token = tokens['access_token']
project_id = tokens.dig('project', 'reference').to_s.delete_prefix('Project/')
abort "The token response names no project: #{tokens.keys.inspect}" if project_id.empty?

# 2. Find the client, or create it with the admin API, which also generates
#    the secret and adds the client to the project.
fhir = "#{server}/fhir/R4"
existing = request(:get, "#{fhir}/ClientApplication?name=#{CLIENT_NAME}", token:)
client = existing.fetch('entry', []).map { |entry| entry['resource'] }
  .find { |r| r['name'] == CLIENT_NAME && !r['secret'].to_s.empty? }
client ||= request(:post, "#{server}/admin/projects/#{project_id}/client",
                   body: { name: CLIENT_NAME, description: 'Client for the _include / _revinclude test kit' },
                   token:)

abort "The ClientApplication has no secret: #{client.inspect[0, 300]}" if client['secret'].to_s.empty?

header = "Basic #{Base64.strict_encode64("#{client['id']}:#{client['secret']}")}"

puts "FHIR Server Base URL: #{fhir}"
puts "Authorization header: #{header}"
puts
puts 'For the Medplum preset, set this before you start Inferno:'
puts "MEDPLUM_AUTHORIZATION='#{header}'"
