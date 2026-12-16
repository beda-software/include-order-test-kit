RSpec.describe IncludeOrderTestKit::Suite do
  let(:suite_id) { 'include_order' }
  let(:url) { 'http://example.com/fhir' }

  let(:group_task) { 'Task/repro-group' }
  let(:items) { ['Task/repro-item-1', 'Task/repro-item-2'] }
  let(:service_requests) { ['ServiceRequest/repro-sr-1', 'ServiceRequest/repro-sr-2'] }
  let(:consent) { 'Consent/repro-consent' }
  let(:patient) { 'Patient/repro-patient' }

  def searchset(matches, includes)
    entries = matches.map { |key| entry(key, 'match') } + includes.map { |key| entry(key, 'include') }
    { 'resourceType' => 'Bundle', 'type' => 'searchset', 'entry' => entries }.to_json
  end

  def entry(key, mode)
    type, id = key.split('/')
    { 'resource' => { 'resourceType' => type, 'id' => id }, 'search' => { 'mode' => mode } }
  end

  def stub_task_search(body)
    stub_request(:get, %r{\A#{Regexp.escape(url)}/Task\?})
      .to_return(status: 200, body:, headers: { 'Content-Type' => 'application/fhir+json' })
  end

  def find_test(group_id, test_id)
    group = suite.groups.find { |g| g.id.end_with?(group_id) }
    group.tests.find { |t| t.id.end_with?(test_id) }
  end

  describe 'control (query C)' do
    let(:test) { find_test('include_order_control', 'include_order_query_c') }

    it 'passes with all 6 resources' do
      stub_task_search(searchset(items, [group_task] + service_requests + [consent]))
      result = run(test, url:)
      expect(result.result).to eq('pass'), result.result_message
    end

    it 'fails without the Consent' do
      stub_task_search(searchset(items, [group_task] + service_requests))
      result = run(test, url:)
      expect(result.result).to eq('fail')
      expect(result.result_message).to include(consent)
    end

    it 'fails, not errors, when the server returns an HTML page' do
      stub_request(:get, %r{\A#{Regexp.escape(url)}/Task\?})
        .to_return(status: 200, body: '<!DOCTYPE html><html></html>', headers: { 'Content-Type' => 'text/html' })
      result = run(test, url:)
      expect(result.result).to eq('fail')
      expect(result.result_message).to include('not JSON')
    end

    it 'sends the Authorization header' do
      request = stub_task_search(searchset(items, [group_task] + service_requests + [consent]))
        .with(headers: { 'Authorization' => 'Basic abc' })
      run(test, url:, authorization_header: 'Basic abc')
      expect(request).to have_been_made
    end
  end

  describe 'query A' do
    let(:test) { find_test('include_order_non_iterate', 'include_order_query_a') }

    it 'passes with only the group Task and item Tasks' do
      stub_task_search(searchset([group_task], items))
      result = run(test, url:)
      expect(result.result).to eq('pass'), result.result_message
    end

    it 'fails when _include was applied to revincluded resources' do
      stub_task_search(searchset([group_task], items + service_requests + [consent]))
      result = run(test, url:)
      expect(result.result).to eq('fail')
      expect(result.result_message).to include('to the item Tasks that `_revinclude` added')
    end
  end

  describe 'query E' do
    let(:test) { find_test('include_order_non_iterate', 'include_order_query_e') }

    it 'passes without the Consent' do
      stub_task_search(searchset([group_task], items + service_requests))
      result = run(test, url:)
      expect(result.result).to eq('pass'), result.result_message
    end

    it 'fails with the Consent' do
      stub_task_search(searchset([group_task], items + service_requests + [consent]))
      result = run(test, url:)
      expect(result.result).to eq('fail')
    end
  end

  describe 'query B' do
    let(:test) { find_test('include_order_iterate', 'include_order_query_b') }

    it 'passes with the Consent' do
      stub_task_search(searchset([group_task], items + service_requests + [consent]))
      result = run(test, url:)
      expect(result.result).to eq('pass'), result.result_message
    end

    it 'fails with 5 resources and explains the pass order' do
      stub_task_search(searchset([group_task], items + service_requests))
      result = run(test, url:)
      expect(result.result).to eq('fail')
      expect(result.result_message).to include('did not repeat it')
    end
  end

  describe 'query D' do
    let(:test) { find_test('include_order_iterate', 'include_order_query_d') }

    it 'passes with the Patient' do
      stub_task_search(searchset([group_task], items + service_requests + [consent, patient]))
      result = run(test, url:)
      expect(result.result).to eq('pass'), result.result_message
    end

    it 'fails without the Patient' do
      stub_task_search(searchset([group_task], items + service_requests + [consent]))
      result = run(test, url:)
      expect(result.result).to eq('fail')
    end
  end

  describe 'iterate group' do
    it 'is required' do
      group = suite.groups.find { |g| g.id.end_with?('include_order_iterate') }
      expect(group).to be_required
    end
  end
end
