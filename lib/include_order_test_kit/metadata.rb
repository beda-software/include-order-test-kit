require_relative 'version'

module IncludeOrderTestKit
  class Metadata < Inferno::TestKit
    id :include_order_test_kit
    title '_include / _revinclude Evaluation Order Test Kit'
    description <<~DESCRIPTION
      Checks how a FHIR R4 server evaluates `_include` and `_revinclude`, with
      and without `:iterate`, when a `_revinclude` already added other resources
      to the result.

      <!-- break -->

      The test kit comes with a Docker Compose file that also starts HAPI FHIR
      and Aidbox, and a preset for each.

      FHIR R4 says `_include` and `_revinclude` without `:iterate` apply only to
      the matched resources. It does not say in which order a server evaluates
      several `:iterate` parameters. Servers differ on both points, so a query
      that works on one server can lose resources on another.
    DESCRIPTION

    suite_ids [:include_order]
    tags ['FHIR Search']
    last_updated LAST_UPDATED
    version VERSION
    maturity 'Low'
    authors ['Beda Software']
  end
end
