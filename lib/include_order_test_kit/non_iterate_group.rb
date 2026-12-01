require_relative 'search_helpers'

module IncludeOrderTestKit
  class NonIterateGroup < Inferno::TestGroup
    id :include_order_non_iterate
    title '_include and _revinclude without :iterate'
    description <<~DESCRIPTION
      FHIR R4 [search](https://hl7.org/fhir/R4/search.html#revinclude): `_include`
      and `_revinclude` without the `:iterate` modifier apply only to the
      resources that match the search. They do not apply to resources that other
      `_include` or `_revinclude` parameters added.

      These tests check that rule in both directions:

      * Query A: `_include` must not start from resources that `_revinclude` added.
      * Query E: `_revinclude` must not start from resources that `_include:iterate` added.

      Smile CDR 2025.11 / HAPI FHIR 8.6.0 applied `_include` to the resources
      that `_revinclude` added (6 resources for query A). Smile CDR 2026.05.R01 /
      HAPI FHIR 8.10.0 follow the rule (3 resources).
    DESCRIPTION

    test do
      id :include_order_query_a
      include SearchHelpers

      title 'Query A: _include does not start from resources that _revinclude added'
      description <<~DESCRIPTION
            GET [base]/Task?code=urn:repro:task-kind|order-group&_revinclude=Task:part-of&_include=Task:focus&_revinclude:iterate=Consent:data:ServiceRequest

        The search matches only the group Task, which has no `focus`. The item
        Tasks come in only through `_revinclude=Task:part-of`, so
        `_include=Task:focus` finds nothing. The Consent search then has no
        ServiceRequest to start from.

        Expects 3 resources: the group Task (match) and the 2 item Tasks.
      DESCRIPTION

      run do
        entries = search_tasks(
          {
            'code' => GROUP_CODE,
            '_revinclude' => 'Task:part-of',
            '_include' => 'Task:focus',
            '_revinclude:iterate' => 'Consent:data:ServiceRequest'
          }
        )
        info_entries(entries)

        assert_matches(entries, [GROUP_TASK])

        gaps = missing(entries, ITEM_TASKS)
        assert gaps.empty?, "Missing #{gaps.join(', ')}. `_revinclude=Task:part-of` did not work."

        extra = unexpected(entries, [GROUP_TASK] + ITEM_TASKS)
        assert extra.empty?,
               "Returned #{extra.join(', ')}. The server applied `_include=Task:focus` (no `:iterate`) " \
               'to the item Tasks that `_revinclude` added. FHIR applies it only to the matched group Task. ' \
               'This is the Smile CDR 2025.11 / HAPI FHIR 8.6.0 behaviour.'
      end
    end

    test do
      id :include_order_query_e
      include SearchHelpers

      title 'Query E: _revinclude does not start from resources that _include:iterate added'
      description <<~DESCRIPTION
            GET [base]/Task?code=urn:repro:task-kind|order-group&_revinclude=Task:part-of&_include:iterate=Task:focus&_revinclude=Consent:data:ServiceRequest

        The ServiceRequests come in only through `_include:iterate=Task:focus`.
        `_revinclude=Consent:data:ServiceRequest` has no `:iterate`, so it starts
        only from the matched group Task and finds nothing.

        Expects 5 resources: the group Task (match), the 2 item Tasks and the 2
        ServiceRequests. No Consent.
      DESCRIPTION

      run do
        entries = search_tasks(
          {
            'code' => GROUP_CODE,
            '_revinclude' => ['Task:part-of', 'Consent:data:ServiceRequest'],
            '_include:iterate' => 'Task:focus'
          }
        )
        info_entries(entries)

        assert_matches(entries, [GROUP_TASK])

        gaps = missing(entries, ITEM_TASKS + SERVICE_REQUESTS)
        assert gaps.empty?,
               "Missing #{gaps.join(', ')}. The server did not apply `_include:iterate=Task:focus` " \
               'to the item Tasks that `_revinclude` added.'

        extra = unexpected(entries, [GROUP_TASK] + ITEM_TASKS + SERVICE_REQUESTS)
        assert extra.empty?,
               "Returned #{extra.join(', ')}. The server applied `_revinclude=Consent:data:ServiceRequest` " \
               '(no `:iterate`) to ServiceRequests that `_include:iterate` added. ' \
               'FHIR applies it only to the matched group Task.'
      end
    end
  end
end
