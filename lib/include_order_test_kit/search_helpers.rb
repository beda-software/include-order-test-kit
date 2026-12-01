module IncludeOrderTestKit
  GROUP_TASK = 'Task/repro-group'.freeze
  ITEM_TASKS = ['Task/repro-item-1', 'Task/repro-item-2'].freeze
  SERVICE_REQUESTS = ['ServiceRequest/repro-sr-1', 'ServiceRequest/repro-sr-2'].freeze
  CONSENT = 'Consent/repro-consent'.freeze
  PATIENT = 'Patient/repro-patient'.freeze

  GROUP_CODE = 'urn:repro:task-kind|order-group'.freeze

  # Shared helpers to run a search and compare what came back with an expected
  # set of resources.
  module SearchHelpers
    # Runs a Task search and returns { 'Type/id' => 'match' | 'include' }.
    # OperationOutcome entries (search.mode = outcome) are ignored.
    def search_tasks(params, name: nil)
      fhir_search(:task, params:, name:)
      assert_response_status(200)
      assert_fhir_json
      assert_resource_type(:bundle)
      assert resource.link.none? { |l| l.relation == 'next' },
             'The searchset has more than one page. This suite expects all results on the first page.'

      entries_by_key(resource)
    end

    # A server can redirect to an HTML page (for example a login page) and the
    # client follows the redirect, so a 200 response is not always FHIR.
    def assert_fhir_json
      assert_valid_json(request.response_body,
                        'The response is not JSON. Check the FHIR Server Base URL and the Authorization header. ' \
                        "Response starts with: #{request.response_body.to_s[0, 80].inspect}")
    end

    def entries_by_key(bundle)
      (bundle.entry || []).each_with_object({}) do |entry, result|
        next if entry.resource.nil? || entry.resource.resourceType == 'OperationOutcome'

        key = "#{entry.resource.resourceType}/#{entry.resource.id}"
        result[key] = entry.search&.mode
      end
    end

    def describe_entries(entries)
      return '(no entries)' if entries.empty?

      entries.sort.map { |key, mode| "`#{key}` (#{mode || 'no mode'})" }.join(', ')
    end

    def info_entries(entries)
      info "Returned #{entries.size} resource(s): #{describe_entries(entries)}"
    end

    def assert_matches(entries, expected_matches)
      actual = entries.select { |_, mode| mode == 'match' }.keys.sort
      assert actual == expected_matches.sort,
             "Expected the matches to be #{expected_matches.sort.join(', ')}, " \
             "got #{actual.empty? ? 'none' : actual.join(', ')}."
    end

    def missing(entries, expected)
      expected - entries.keys
    end

    def unexpected(entries, expected)
      entries.keys - expected
    end
  end
end
