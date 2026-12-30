# frozen_string_literal: true

RSpec.describe Reverso::Client do
  let(:client) { described_class.new }

  describe '#initialize' do
    it 'creates a client with default options' do
      expect(client.timeout).to eq(30)
      expect(client.headers).to include('User-Agent')
      expect(client.headers).to include('Content-Type')
    end

    it 'accepts custom timeout and headers' do
      custom_client = described_class.new(
        timeout: 60,
        headers: { 'Custom-Header' => 'test' }
      )

      expect(custom_client.timeout).to eq(60)
      expect(custom_client.headers).to include('Custom-Header' => 'test')
    end
  end

  describe 'language validation' do
    it 'accepts supported languages' do
      expect { client.send(:validate_language!, 'english') }.not_to raise_error
      expect { client.send(:validate_language!, 'en') }.not_to raise_error
      expect { client.send(:validate_language!, 'french') }.not_to raise_error
      expect { client.send(:validate_language!, 'fr') }.not_to raise_error
    end

    it 'rejects unsupported languages' do
      expect { client.send(:validate_language!, 'klingon') }.to raise_error(Reverso::UnsupportedLanguageError)
      expect { client.send(:validate_language!, 'xyz') }.to raise_error(Reverso::UnsupportedLanguageError)
    end
  end

  describe 'language normalization' do
    it 'normalizes language names to codes' do
      expect(client.send(:normalize_language, 'english')).to eq('en')
      expect(client.send(:normalize_language, 'french')).to eq('fr')
      expect(client.send(:normalize_language, 'spanish')).to eq('es')
    end

    it 'keeps language codes as-is' do
      expect(client.send(:normalize_language, 'en')).to eq('en')
      expect(client.send(:normalize_language, 'fr')).to eq('fr')
    end

    it 'handles case insensitive input' do
      expect(client.send(:normalize_language, 'ENGLISH')).to eq('en')
      expect(client.send(:normalize_language, 'French')).to eq('fr')
    end
  end

  describe 'HTTP error handling' do
    before do
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .to_return(status: 500, body: 'Internal Server Error')
    end

    it 'raises ServiceUnavailableError for 5xx errors' do
      expect do
        client.get_context('test', 'english', 'french')
      end.to raise_error(Reverso::ServiceUnavailableError)
    end
  end

  describe 'rate limiting' do
    before do
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .to_return(status: 429, body: 'Rate limit exceeded')
    end

    it 'raises RateLimitError for 429 status' do
      expect do
        client.get_context('test', 'english', 'french')
      end.to raise_error(Reverso::RateLimitError)
    end
  end

  describe 'network errors' do
    before do
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .to_timeout
    end

    it 'raises NetworkError for timeouts' do
      expect do
        client.get_context('test', 'english', 'french')
      end.to raise_error(Reverso::NetworkError, /timed out/)
    end
  end

  describe 'JSON parsing errors' do
    before do
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .to_return(status: 200, body: 'invalid json')
    end

    it 'raises ParseError for invalid JSON' do
      expect do
        client.get_context('test', 'english', 'french')
      end.to raise_error(Reverso::ParseError)
    end
  end

  describe 'HTML tag stripping' do
    it 'removes HTML tags from text' do
      html_text = 'This is <em>emphasized</em> and <strong>strong</strong> text'
      clean_text = client.send(:strip_html_tags, html_text)
      expect(clean_text).to eq('This is emphasized and strong text')
    end

    it 'handles empty and nil input' do
      expect(client.send(:strip_html_tags, nil)).to eq('')
      expect(client.send(:strip_html_tags, '')).to eq('')
    end

    it 'handles text without HTML tags' do
      plain_text = 'This is plain text'
      expect(client.send(:strip_html_tags, plain_text)).to eq(plain_text)
    end
  end

  describe 'supported languages constant' do
    it 'includes major languages' do
      expect(Reverso::Client::SUPPORTED_LANGUAGES).to include(
        'english' => 'en',
        'french' => 'fr',
        'spanish' => 'es',
        'german' => 'de',
        'italian' => 'it',
        'russian' => 'ru',
        'chinese' => 'zh',
        'japanese' => 'ja'
      )
    end

    it 'has consistent format' do
      Reverso::Client::SUPPORTED_LANGUAGES.each do |name, code|
        expect(name).to be_a(String)
        expect(code).to be_a(String)
        expect(code.length).to eq(2)
        expect(name).to eq(name.downcase)
      end
    end
  end
end
