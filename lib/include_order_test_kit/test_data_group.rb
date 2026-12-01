module IncludeOrderTestKit
  class TestDataGroup < Inferno::TestGroup
    id :include_order_test_data
    title 'Test data'
    description <<~DESCRIPTION
      Loads the test data and checks that every resource can be read.

      The data is a transaction Bundle of base FHIR R4 resources. Each entry uses
      `PUT` with a fixed id, so the Bundle can be loaded again without duplicates.

      | Resource | id | Notes |
      | -------- | -- | ----- |
      | Patient | `repro-patient` | Synthetic |
      | Organization | `repro-lab` | Synthetic |
      | ServiceRequest | `repro-sr-1`, `repro-sr-2` | One order with two tests |
      | Task | `repro-group` | `code` = `urn:repro:task-kind#order-group`. It has **no `focus`** |
      | Task | `repro-item-1`, `repro-item-2` | `code` = `urn:repro:task-kind#order-item`. `partOf` = `repro-group`. `focus` = `repro-sr-1` / `repro-sr-2` |
      | Consent | `repro-consent` | `provision.data.reference` = `ServiceRequest/repro-sr-1` |

      The chain is: group Task ← item Task (`partOf`) → ServiceRequest (`focus`) ← Consent (`provision.data`).

      Set **Load test data** to *No* if the data is already on the server and the
      server does not accept transactions from Inferno.
    DESCRIPTION

    BUNDLE_PATH = File.join(__dir__, 'fixtures', 'bundle.json')

    RESOURCES = [
      'Patient/repro-patient',
      'Organization/repro-lab',
      'ServiceRequest/repro-sr-1',
      'ServiceRequest/repro-sr-2',
      'Task/repro-group',
      'Task/repro-item-1',
      'Task/repro-item-2',
      'Consent/repro-consent'
    ].freeze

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

        assert missing.empty?, "These test resources could not be read: #{missing.join(', ')}"
      end
    end
  end
end
