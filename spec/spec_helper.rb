# frozen_string_literal: true

require 'bundler/setup'
require 'reverso'
require 'webmock/rspec'
require 'vcr'

RSpec.configure do |config|
  # Enable flags like --only-failures and --next-failure
  config.example_status_persistence_file_path = '.rspec_status'

  # Disable RSpec exposing methods globally on Module and main
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  # Configure WebMock
  config.before(:each) do
    WebMock.reset!
  end
end

# Configure VCR for recording HTTP interactions
VCR.configure do |config|
  config.cassette_library_dir = 'spec/fixtures/vcr_cassettes'
  config.hook_into :webmock
  config.configure_rspec_metadata!
  config.default_cassette_options = {
    record: :once,
    match_requests_on: %i[method uri body]
  }

  # Allow HTTP connections when no cassette is in use (for testing with WebMock)
  config.allow_http_connections_when_no_cassette = true

  # Filter sensitive data
  config.filter_sensitive_data('<API_KEY>') { ENV['REVERSO_API_KEY'] }
  config.filter_sensitive_data('<USER_AGENT>') do |interaction|
    interaction.request.headers['User-Agent']&.first
  end
end

# Helper methods for tests
module ReversoTestHelpers
  def mock_successful_response(body)
    {
      status: 200,
      body: body.to_json,
      headers: { 'Content-Type' => 'application/json' }
    }
  end

  def mock_error_response(status, message)
    {
      status: status,
      body: { error: message }.to_json,
      headers: { 'Content-Type' => 'application/json' }
    }
  end

  def sample_context_response
    {
      'dictionary_entry_list' => [
        {
          'term' => 'example',
          'alignFreq' => 100,
          'pos' => 'noun',
          'inflectedForms' => [
            { 'term' => 'examples', 'alignFreq' => 80 }
          ]
        }
      ],
      'list' => [
        {
          's_text' => 'This is an <em>hello</em>',
          't_text' => 'Ceci est un <em>bonjour</em>'
        }
      ],
      'npages' => 1
    }
  end

  def sample_spell_check_response
    {
      'corrections' => [
        {
          'text' => 'teh',
          'type' => 'spelling',
          'explanation' => 'Possible spelling mistake',
          'startIndex' => 0,
          'endIndex' => 3,
          'suggestions' => [
            { 'text' => 'the', 'definition' => 'definite article' }
          ]
        }
      ],
      'sentences' => [
        { 'startIndex' => 0, 'endIndex' => 10, 'status' => 'ok' }
      ],
      'stats' => {
        'textLength' => 10,
        'wordCount' => 2,
        'sentenceCount' => 1
      }
    }
  end

  def sample_synonyms_response
    {
      'synonyms' => [
        { 'text' => 'sample', 'frequency' => 90, 'pos' => 'noun' },
        { 'text' => 'instance', 'frequency' => 75, 'pos' => 'noun' }
      ]
    }
  end

  def sample_conjugation_response
    {
      'infinitive' => 'go',
      'conjugations' => [
        {
          'tense' => 'Present',
          'forms' => %w[go go goes go go go]
        },
        {
          'tense' => 'Past',
          'forms' => %w[went went went went went went]
        }
      ]
    }
  end
end

RSpec.configure do |config|
  config.include ReversoTestHelpers
end
