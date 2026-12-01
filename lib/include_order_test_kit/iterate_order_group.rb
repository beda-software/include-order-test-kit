require_relative 'search_helpers'

module IncludeOrderTestKit
  class IterateOrderGroup < Inferno::TestGroup
    id :include_order_iterate
    title 'Several :iterate parameters together'
    optional
    description <<~DESCRIPTION
      FHIR R4 does not define the order in which a server evaluates several
      `_include:iterate` and `_revinclude:iterate` parameters, or how many times
      it repeats them. The tests in this group are **optional**: a failure here
      does not mean the server breaks the specification. It shows that a client
      cannot rely on these queries on this server.

      * Query B is the obvious spec-based fix for query A: `_include:iterate=Task:focus`.
      * Query D adds one more step to query B (`_include:iterate=Consent:patient`),
        so the server must switch between include and revinclude 4 times.

      A server that repeats all `:iterate` parameters until it finds nothing new
      passes both. HAPI FHIR / Smile CDR runs `_revinclude:iterate` before
      `_include:iterate`, one time each, so the Consent search runs before the
      ServiceRequests arrive.
    DESCRIPTION

    test do
      id :include_order_query_b
      include SearchHelpers

      title 'Query B: _include:iterate and _revinclude:iterate are repeated together'
      description <<~DESCRIPTION
            GET [base]/Task?code=urn:repro:task-kind|order-group&_revinclude=Task:part-of&_include:iterate=Task:focus&_revinclude:iterate=Consent:data:ServiceRequest

        Expects 6 resources: the group Task (match), the 2 item Tasks, the 2
        ServiceRequests and the Consent.
      DESCRIPTION

      run do
        entries = search_tasks(
          {
            'code' => GROUP_CODE,
            '_revinclude' => 'Task:part-of',
            '_include:iterate' => 'Task:focus',
            '_revinclude:iterate' => 'Consent:data:ServiceRequest'
          }
        )
        info_entries(entries)

        assert_matches(entries, [GROUP_TASK])

        gaps = missing(entries, ITEM_TASKS + SERVICE_REQUESTS)
        assert gaps.empty?,
               "Missing #{gaps.join(', ')}. The server did not apply `_include:iterate=Task:focus` " \
               'to the item Tasks that `_revinclude` added.'

        assert entries.key?(CONSENT),
               "Missing #{CONSENT}. The server ran `_revinclude:iterate=Consent:data:ServiceRequest` before " \
               '`_include:iterate=Task:focus` added the ServiceRequests, and did not repeat it. ' \
               'This conforms to FHIR, but a client cannot get the Consent with this query.'
      end
    end

    test do
      id :include_order_query_d
      include SearchHelpers

      title 'Query D: a 4-step chain of :iterate parameters completes'
      description <<~DESCRIPTION
            GET [base]/Task?code=urn:repro:task-kind|order-group&_revinclude=Task:part-of&_include:iterate=Task:focus&_revinclude:iterate=Consent:data:ServiceRequest&_include:iterate=Consent:patient

        The Patient is reachable only from the Consent:
        `_revinclude` → `_include:iterate` → `_revinclude:iterate` → `_include:iterate`.

        Expects 7 resources: the 6 from query B and the Patient.
      DESCRIPTION

      run do
        entries = search_tasks(
          {
            'code' => GROUP_CODE,
            '_revinclude' => 'Task:part-of',
            '_include:iterate' => ['Task:focus', 'Consent:patient'],
            '_revinclude:iterate' => 'Consent:data:ServiceRequest'
          }
        )
        info_entries(entries)

        assert_matches(entries, [GROUP_TASK])

        expected = [GROUP_TASK] + ITEM_TASKS + SERVICE_REQUESTS + [CONSENT, PATIENT]
        gaps = missing(entries, expected)
        assert gaps.empty?,
               "Missing #{gaps.join(', ')}. The server did not repeat the `:iterate` parameters " \
               'until it found nothing new.'
      end
    end
  end
end
