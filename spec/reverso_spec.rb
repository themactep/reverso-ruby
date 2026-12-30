# frozen_string_literal: true

RSpec.describe Reverso do
  it 'has a version number' do
    expect(Reverso::VERSION).not_to be nil
    expect(Reverso::VERSION).to match(/\A\d+\.\d+\.\d+\z/)
  end

  describe '.new' do
    it 'creates a new client instance' do
      client = Reverso.new

      expect(client).to be_a(Reverso::Client)
    end

    it 'passes options to client' do
      client = Reverso.new(timeout: 60)

      expect(client.timeout).to eq(60)
    end

    it 'passes headers to client' do
      headers = { 'Custom-Header' => 'test-value' }
      client = Reverso.new(headers: headers)

      expect(client.headers).to include('Custom-Header' => 'test-value')
    end
  end

  describe 'module structure' do
    it 'defines the main Error class' do
      expect(defined?(Reverso::Error)).to be_truthy
      expect(Reverso::Error).to be < StandardError
    end

    it 'includes all necessary classes' do
      expect(defined?(Reverso::Client)).to be_truthy
      expect(defined?(Reverso::VERSION)).to be_truthy
    end
  end

  describe 'convenience methods' do
    it 'provides easy access to client functionality' do
      # Test that we can create a client and use it immediately
      client = Reverso.new

      expect(client).to respond_to(:get_context)
      expect(client).to respond_to(:get_translation)
      expect(client).to respond_to(:get_spell_check)
      expect(client).to respond_to(:get_synonyms)
      expect(client).to respond_to(:get_conjugation)
    end
  end

  describe 'integration' do
    let(:client) { Reverso.new }

    before do
      # Mock all API endpoints for integration test
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .to_return(status: 200, body: {
          dictionary_entry_list: [{ term: 'bonjour' }],
          list: [{ s_text: 'hello', t_text: 'bonjour' }]
        }.to_json)

      stub_request(:post, 'https://orthographe.reverso.net/api/v1/Spelling')
        .to_return(status: 200, body: {
          corrections: [],
          sentences: [{ startIndex: 0, endIndex: 5, status: 'ok' }],
          stats: { textLength: 5, wordCount: 1 }
        }.to_json)

      stub_request(:post, 'https://synonyms.reverso.net/api/v1/synonyms')
        .to_return(status: 200, body: {
          synonyms: [{ text: 'sample' }]
        }.to_json)

      stub_request(:post, 'https://conjugator.reverso.net/api/v1/conjugate')
        .to_return(status: 200, body: {
          infinitive: 'go',
          conjugations: [{ tense: 'Present', forms: %w[go goes] }]
        }.to_json)
    end

    it 'can perform all main operations' do
      # Context
      context_result = client.get_context('hello', 'english', 'french')
      expect(context_result[:ok]).to be true

      # Spell check
      spell_result = client.get_spell_check('hello', 'english')
      expect(spell_result[:ok]).to be true

      # Synonyms
      synonyms_result = client.get_synonyms('hello', 'english')
      expect(synonyms_result[:ok]).to be true

      # Conjugation
      conjugation_result = client.get_conjugation('go', 'english')
      expect(conjugation_result[:ok]).to be true
    end
  end
end
