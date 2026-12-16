#!/usr/bin/env ruby
# Writes the results of `inferno execute --outputter json` to the README
# results table.
#
#   ruby scripts/update_readme_results.rb cells RESULTS_JSON
#     Prints the cells of queries C, A, E, B and D for one run.
#
#   ruby scripts/update_readme_results.rb update JOBS_JSON RESULTS_DIR README
#     Updates the README from a run of the Inferno workflow. JOBS_JSON is the
#     GitHub API list of the run's jobs ({"jobs": [...]}). RESULTS_DIR has one
#     folder per server job with name.txt (the matrix name) and
#     inferno-results.json. The row whose server starts with that name gets the
#     results, and the name links to the job's log. A failed job without
#     results gets "not run". A job that skipped the tests (Aidbox without a
#     license) leaves its row as it is.

require 'date'
require 'json'

QUERIES = %w[c a e b d].freeze
TEST_STEP = 'Run the Inferno tests'.freeze
LINK = /\A\| \[([^\]]+)\]\([^)]*\)/
DATE_LINE = /\ARun with this test kit on \d{4}-\d{2}-\d{2}\./

def load_results(path)
  output = File.read(path)
  start = output.index('[')
  return {} unless start

  JSON.parse(output[start..]).select { |r| r['test_id'] }.to_h { |r| [r['test_id'].split('-').last, r] }
rescue JSON::ParserError
  {}
end

def types_in(text)
  text.scan(%r{`([A-Z][A-Za-z]+)/[^`]+`}).flatten.uniq.join(', ')
end

def cell(result)
  return 'not run' if result.nil? || %w[skip omit].include?(result['result'])

  count = (result['messages'] || []).map { |m| m['message'] }.grep(/\AReturned \d+ resource/).first&.[](/\d+/)
  return "pass (#{count})" if result['result'] == 'pass'

  "**#{failure(result, count)}**"
end

def failure(result, count)
  message = result['result_message'].to_s
  return "error: HTTP #{message[/received (\d+)/, 1]}" if message.start_with?('Unexpected response status')
  return 'fail: next page' if message.include?('more than one page')
  return 'error' if result['result'] == 'error'

  details = [count]
  details << "no #{types_in(message[/\AMissing (.*?)\.(\s|\z)/, 1].to_s)}" if message.start_with?('Missing ')
  details << "extra #{types_in(message[/\AReturned (.*?)\.(\s|\z)/, 1].to_s)}" if message.start_with?('Returned ')
  details.compact!
  details.empty? ? 'fail' : "fail (#{details.join(', ')})"
end

def cells(results)
  QUERIES.map { |q| cell(results["include_order_query_#{q}"]) }
end

def job_info(jobs_path)
  JSON.parse(File.read(jobs_path))['jobs'].filter_map do |job|
    name = job['name'][/\Ainferno \((.+)\)\z/, 1]
    next unless name

    step = (job['steps'] || []).find { |s| s['name'] == TEST_STEP }
    ran = step && !%w[skipped cancelled].include?(step['conclusion'])
    [name, { url: job['html_url'], ran: ran, failed: job['conclusion'] == 'failure' }]
  end.to_h
end

def run_results(results_dir)
  Dir.glob(File.join(results_dir, '*', 'name.txt')).to_h do |name_file|
    results_file = File.join(File.dirname(name_file), 'inferno-results.json')
    [File.read(name_file).strip, File.exist?(results_file) ? load_results(results_file) : {}]
  end
end

def table_rows(lines)
  start = lines.index { |line| line.start_with?('| Server | C |') } or abort 'No results table in the README'
  ((start + 2)...lines.size).take_while { |i| lines[i].start_with?('| ') }
end

def row_for(lines, rows, name)
  matches = rows.select { |i| lines[i].sub(LINK, '| \1').start_with?("| #{name}") }
  abort "Expected one results row for #{name}, found #{matches.size}" unless matches.size == 1

  matches.first
end

def update(jobs_path, results_dir, readme_path)
  results = run_results(results_dir)
  lines = File.readlines(readme_path)
  rows = table_rows(lines)

  job_info(jobs_path).each do |name, job|
    next unless job[:ran] || job[:failed]

    i = row_for(lines, rows, name)
    server = lines[i].sub(LINK, '| \1').split(' | ').first.delete_prefix('| ')
    run = results.fetch(name, {})
    new_cells = run.empty? ? Array.new(QUERIES.size, '**not run**') : cells(run)
    lines[i] = "| #{server.sub(name, "[#{name}](#{job[:url]})")} | #{new_cells.join(' | ')} |\n"
    puts "#{name}: #{new_cells.join(', ')}"
  end

  date = lines.index { |line| line.match?(DATE_LINE) }
  lines[date] = lines[date].sub(DATE_LINE, "Run with this test kit on #{Date.today.iso8601}.") if date
  File.write(readme_path, lines.join)
end

case ARGV[0]
when 'cells'
  abort "Usage: #{$PROGRAM_NAME} cells RESULTS_JSON" unless ARGV[1]
  QUERIES.zip(cells(load_results(ARGV[1]))).each { |q, c| puts "Query #{q.upcase}: #{c.delete('*')}" }
when 'update'
  abort "Usage: #{$PROGRAM_NAME} update JOBS_JSON RESULTS_DIR README" unless ARGV[3]
  update(*ARGV[1, 3])
else
  abort "Usage: #{$PROGRAM_NAME} cells RESULTS_JSON | update JOBS_JSON RESULTS_DIR README"
end
