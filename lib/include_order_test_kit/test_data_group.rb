require_relative 'search_helpers'

module IncludeOrderTestKit
  class TestDataGroup < Inferno::TestGroup
    id :include_order_test_data
    title 'Test data'
    description <<~DESCRIPTION
      Loads the test data and checks that every resource can be read.

      The data is a transaction Bundle of base FHIR R4 resources. Each entry uses
      `PUT` with a fixed id, so the Bundle can be loaded again without duplicates.
      The ids are UUIDs, because some servers accept no other ids.

      | Resource | Name | id | Notes |
      | -------- | ---- | -- | ----- |
      | Patient | Patient | `a96ecb55-85fe-57bd-a36c-230ca942972c` | Synthetic |
      | Organization | Organization | `460f843d-4247-5e8b-ae97-796ce6862792` | Synthetic |
      | ServiceRequest | ServiceRequest 1 | `7b6e3b88-0295-505e-a988-b606b2884e61` | One order with two tests |
      | ServiceRequest | ServiceRequest 2 | `b45fab7a-000e-54b2-b588-751982aea80b` | |
      | Task | group Task | `f28d25ba-89ef-598b-854f-392130e61878` | `code` = `urn:repro:task-kind#order-group`. It has **no `focus`** |
      | Task | item Task 1 | `c8b75c39-fd71-55dc-98e9-f547df8e3fbe` | `code` = `urn:repro:task-kind#order-item`. `partOf` = group Task. `focus` = ServiceRequest 1 |
      | Task | item Task 2 | `c58921f6-4b6d-54e2-8311-02b61f50c27c` | `code` = `urn:repro:task-kind#order-item`. `partOf` = group Task. `focus` = ServiceRequest 2 |
      | Consent | Consent | `1dc12247-8d4e-5bee-ae1a-932886af4b44` | `provision.data` = ServiceRequest 1 |

      The chain is: group Task ← item Task (`partOf`) → ServiceRequest (`focus`) ← Consent (`provision.data`).

      Set **Load test data** to *No* if the data is already on the server and the
      server does not accept transactions from Inferno.
    DESCRIPTION

    BUNDLE_PATH = File.join(__dir__, 'fixtures', 'bundle.json')

    RESOURCES = LABELS.keys.freeze

    test do
      id :include_order_load_data
      title 'Server accepts the test data transaction'
      description 'POSTs the transaction Bundle to the server base URL. Expects a 200 response.'

      input :load_test_data,
            title: 'Load test data',
            type: 'radio',
            default: 'true',
            options: {
              list_options: [
                { label: 'Yes', value: 'true' },
                { label: 'No, the data is already loaded', value: 'false' }
              ]
            }

      run do
        omit_if load_test_data != 'true', 'The tester chose not to load the test data.'

        bundle = FHIR::Bundle.new(JSON.parse(File.read(BUNDLE_PATH)))
        fhir_transaction(bundle)

        assert_response_status(200)
        assert_valid_json(request.response_body,
                          'The response is not JSON. Check the FHIR Server Base URL and the Authorization header.')
        assert_resource_type(:bundle)

        statuses = resource.entry.map { |entry| entry.response&.status.to_s }
        failed = statuses.reject { |status| status.start_with?('200', '201') }
        assert failed.empty?, "Some transaction entries did not succeed: #{failed.join(', ')}"
      end
    end

    test do
      id :include_order_read_data
      title 'Server returns every test resource from a read'
      description 'Reads each test resource by id. Expects a 200 response for each.'

      run do
        missing = RESOURCES.reject do |reference|
          type, id = reference.split('/')
          fhir_read(type.to_sym, id)
          next false unless response[:status] == 200

          body = JSON.parse(response[:body])
          body['resourceType'] == type && body['id'] == id
        rescue JSON::ParserError
          false
        end

        assert missing.empty?, "These test resources could not be read: #{IncludeOrderTestKit.describe_all(missing)}"
      end
    end
  end
end
