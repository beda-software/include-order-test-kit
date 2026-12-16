module IncludeOrderTestKit
  # The test data uses UUIDs as ids, because some servers accept no other ids.
  PATIENT = 'Patient/a96ecb55-85fe-57bd-a36c-230ca942972c'.freeze
  ORGANIZATION = 'Organization/460f843d-4247-5e8b-ae97-796ce6862792'.freeze
  SERVICE_REQUESTS = ['ServiceRequest/7b6e3b88-0295-505e-a988-b606b2884e61',
                      'ServiceRequest/b45fab7a-000e-54b2-b588-751982aea80b'].freeze
  GROUP_TASK = 'Task/f28d25ba-89ef-598b-854f-392130e61878'.freeze
  ITEM_TASKS = ['Task/c8b75c39-fd71-55dc-98e9-f547df8e3fbe',
                'Task/c58921f6-4b6d-54e2-8311-02b61f50c27c'].freeze
  CONSENT = 'Consent/1dc12247-8d4e-5bee-ae1a-932886af4b44'.freeze

  # Names for the test resources in messages, because the ids say nothing.
  LABELS = {
    PATIENT => 'Patient',
    ORGANIZATION => 'Organization',
    SERVICE_REQUESTS[0] => 'ServiceRequest 1',
    SERVICE_REQUESTS[1] => 'ServiceRequest 2',
    GROUP_TASK => 'group Task',
    ITEM_TASKS[0] => 'item Task 1',
    ITEM_TASKS[1] => 'item Task 2',
    CONSENT => 'Consent'
  }.freeze

  GROUP_CODE = 'urn:repro:task-kind|order-group'.freeze

  # `Task/f28d...` (group Task)
  def self.describe(key)
    label = LABELS[key]
    label ? "`#{key}` (#{label})" : "`#{key}`"
  end

  def self.describe_all(keys)
    keys.map { |key| describe(key) }.join(', ')
  end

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

      entries.sort_by { |key, _| LABELS.keys.index(key) || LABELS.size }
        .map { |key, mode| "#{IncludeOrderTestKit.describe(key)}: #{mode || 'no mode'}" }.join(', ')
    end

    def info_entries(entries)
      info "Returned #{entries.size} resource(s): #{describe_entries(entries)}"
    end

    def assert_matches(entries, expected_matches)
      actual = entries.select { |_, mode| mode == 'match' }.keys.sort
      assert actual == expected_matches.sort,
             "Expected the matches to be #{describe_keys(expected_matches)}, " \
             "got #{actual.empty? ? 'none' : describe_keys(actual)}."
    end

    def describe_keys(keys)
      IncludeOrderTestKit.describe_all(keys)
    end

    def missing(entries, expected)
      expected - entries.keys
    end

    def unexpected(entries, expected)
      entries.keys - expected
    end
  end
end
