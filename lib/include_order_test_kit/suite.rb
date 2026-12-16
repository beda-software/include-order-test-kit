require_relative 'metadata'
require_relative 'test_data_group'
require_relative 'control_group'
require_relative 'non_iterate_group'
require_relative 'iterate_order_group'

module IncludeOrderTestKit
  class Suite < Inferno::TestSuite
    id :include_order
    title '_include / _revinclude Evaluation Order'
    short_title 'Include Order'
    version VERSION

    description <<~DESCRIPTION
      Checks how a FHIR R4 server evaluates `_include` and `_revinclude`, with and
      without `:iterate`, when a `_revinclude` already added other resources to
      the result.

      The suite uses only base FHIR R4 resources and search parameters:
      `Task` `code`, `Task` `part-of`, `Task` `focus` and `Consent` `data`.

      ## Groups

      1. **Test data** loads a transaction Bundle with fixed ids and reads it back.
      2. **Control** runs a query that does not depend on the evaluation order.
         If it fails, the server lacks a search parameter that the other groups need.
      3. **Without :iterate** checks the FHIR rule: `_include` and `_revinclude`
         without `:iterate` apply only to the matched resources.
      4. **Several :iterate parameters** checks that the server repeats
         `_include:iterate` and `_revinclude:iterate` together until it finds
         nothing new. FHIR does not define this order; this test kit requires it.

      ## Inputs

      * **FHIR Server Base URL**
      * **Authorization header** (optional), for example `Basic cm9vdDpzZWNyZXQ=`
        for Aidbox `root:secret`, or `Bearer <token>`.

      Use the *HAPI FHIR*, *Aidbox*, *WSO2 FHIR Server* or
      *Microsoft FHIR Server* preset to test the servers that come with this
      test kit's `docker-compose.yml`.
    DESCRIPTION

    input :url,
          title: 'FHIR Server Base URL'

    input :authorization_header,
          title: 'Authorization header',
          description: 'Sent as the `Authorization` header on every request. ' \
                       'Example: `Basic cm9vdDpzZWNyZXQ=` (root:secret).',
          optional: true

    fhir_client do
      url :url
      headers('Authorization' => authorization_header) if authorization_header.present?
    end

    group from: :include_order_test_data
    group from: :include_order_control
    group from: :include_order_non_iterate
    group from: :include_order_iterate
  end
end
