require_relative 'search_helpers'

module IncludeOrderTestKit
  class ControlGroup < Inferno::TestGroup
    id :include_order_control
    title 'Control: search parameter support'
    description <<~DESCRIPTION
      Query C from the reproduction. It matches the item Tasks directly:

          GET [base]/Task?part-of=Task/f28d25ba-89ef-598b-854f-392130e61878&_include=Task:part-of&_include=Task:focus&_revinclude:iterate=Consent:data:ServiceRequest

      The group Task and the ServiceRequests come from matched resources, so this
      query does not depend on the evaluation order. Every server that supports
      `Task` `part-of`, `Task` `focus`, `Consent` `data` and `_revinclude:iterate`
      returns 6 resources.

      If this test fails, the results of the next groups do not mean anything.
    DESCRIPTION

    test do
      id :include_order_query_c
      include SearchHelpers

      title 'Query C returns the item Tasks, group Task, ServiceRequests and Consent'
      description <<~DESCRIPTION
        Expects 6 resources: the 2 item Tasks as matches, the group Task, the 2
        ServiceRequests and the Consent.
      DESCRIPTION

      run do
        entries = search_tasks(
          {
            'part-of' => GROUP_TASK,
            '_include' => ['Task:part-of', 'Task:focus'],
            '_revinclude:iterate' => 'Consent:data:ServiceRequest'
          }
        )
        info_entries(entries)

        assert_matches(entries, ITEM_TASKS)

        expected = ITEM_TASKS + [GROUP_TASK] + SERVICE_REQUESTS + [CONSENT]
        gaps = missing(entries, expected)
        assert gaps.empty?,
               "Missing #{describe_keys(gaps)}. The server does not support one of `Task` `part-of`, " \
               '`Task` `focus`, `Consent` `data` or `_revinclude:iterate`.'
      end
    end
  end
end
