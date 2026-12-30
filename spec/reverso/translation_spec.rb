# frozen_string_literal: true

RSpec.describe Reverso::Translation do
  let(:client) { Reverso::Client.new }

  describe '#get_translation' do
    context 'when direct translation API is available' do
      before do
        stub_request(:post, 'https://api.reverso.net/translate/v1/translation')
          .to_return(mock_successful_response({
                                                'translation' => ['bonjour'],
                                                'contextResults' => {
                                                  'results' => [
                                                    {
                                                      'sourceExamples' => ['Hello world'],
                                                      'targetExamples' => ['Bonjour le monde']
                                                    }
                                                  ]
                                                },
                                                'languageDetection' => {
                                                  'detectedLanguage' => 'en'
                                                }
                                              }))
      end

      it 'returns translation with context' do
        result = client.get_translation('hello', 'english', 'french')

        expect(result[:ok]).to be true
        expect(result[:text]).to eq('hello')
        expect(result[:translations]).to include('bonjour')
        expect(result[:context]).to be_a(Hash)
        expect(result[:detected_language]).to eq('en')
      end
    end

    context 'when falling back to context API' do
      before do
        # Mock direct translation API failure
        stub_request(:post, 'https://api.reverso.net/translate/v1/translation')
          .to_return(status: 404)

        # Mock context API success
        stub_request(:post, 'https://context.reverso.net/bst-query-service')
          .to_return(mock_successful_response(sample_context_response))
      end

      it 'falls back to context API' do
        result = client.get_translation('hello', 'english', 'french')

        expect(result[:ok]).to be true
        expect(result[:translations]).to be_an(Array)
      end
    end

    context 'with invalid languages' do
      it 'raises UnsupportedLanguageError for source language' do
        expect do
          client.get_translation('hello', 'klingon', 'french')
        end.to raise_error(Reverso::UnsupportedLanguageError)
      end

      it 'raises UnsupportedLanguageError for target language' do
        expect do
          client.get_translation('hello', 'english', 'klingon')
        end.to raise_error(Reverso::UnsupportedLanguageError)
      end
    end
  end

  describe '#get_translation_with_detection' do
    before do
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .to_return(mock_successful_response(sample_context_response))
    end

    it 'detects Russian text' do
      result = client.get_translation_with_detection('привет', 'english')

      expect(result[:detected_language]).to eq('russian')
    end

    it 'detects Chinese text' do
      result = client.get_translation_with_detection('你好', 'english')

      expect(result[:detected_language]).to eq('chinese')
    end

    it 'detects Japanese text' do
      result = client.get_translation_with_detection('こんにちは', 'english')

      expect(result[:detected_language]).to eq('japanese')
    end

    it 'defaults to English for Latin script' do
      result = client.get_translation_with_detection('hello', 'french')

      expect(result[:detected_language]).to eq('english')
    end

    it 'uses fallback language when detection fails' do
      result = client.get_translation_with_detection('🤔', 'french', fallback_source_lang: 'spanish')

      expect(result[:detected_language]).to be_nil
    end
  end

  describe '#get_batch_translation' do
    before do
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .to_return(mock_successful_response(sample_context_response))
    end

    it 'translates multiple texts' do
      texts = %w[hello world test]
      result = client.get_batch_translation(texts, 'english', 'french')

      expect(result[:ok]).to be true
      expect(result[:batch_size]).to eq(3)
      expect(result[:results]).to be_an(Array)
      expect(result[:results].length).to eq(3)
    end

    it 'handles individual translation failures' do
      texts = %w[hello world]

      # Use a counter to simulate different responses
      call_count = 0
      allow(client).to receive(:get_translation) do |text, source, target, _options|
        call_count += 1
        raise Reverso::ServiceUnavailableError.new('Service error', 500) unless call_count == 1

        # First call succeeds
        {
          ok: true,
          text: text,
          source: source,
          target: target,
          translations: ['bonjour'],
          detected_language: 'en'
        }

        # Second call fails
      end

      result = client.get_batch_translation(texts, 'english', 'french')

      expect(result[:successful]).to eq(1)
      expect(result[:failed]).to eq(1)
      expect(result[:results].first[:ok]).to be true
      expect(result[:results].last[:ok]).to be false
    end

    it 'includes original text and index in results' do
      texts = ['hello']
      result = client.get_batch_translation(texts, 'english', 'french')

      first_result = result[:results].first
      expect(first_result[:index]).to eq(0)
      expect(first_result[:original_text]).to eq('hello')
    end
  end

  describe 'language detection' do
    describe '#detect_language' do
      it 'detects various languages correctly' do
        expect(client.send(:detect_language, 'привет мир')).to eq('russian')
        expect(client.send(:detect_language, '你好世界')).to eq('chinese')
        expect(client.send(:detect_language, 'こんにちは世界')).to eq('japanese')
        expect(client.send(:detect_language, '안녕하세요')).to eq('korean')
        expect(client.send(:detect_language, 'مرحبا بالعالم')).to eq('arabic')
        expect(client.send(:detect_language, 'שלום עולם')).to eq('hebrew')
        expect(client.send(:detect_language, 'γεια σας κόσμος')).to eq('greek')
        expect(client.send(:detect_language, 'สวัสดีชาวโลก')).to eq('thai')
        expect(client.send(:detect_language, 'hello world')).to eq('english')
      end

      it 'returns nil for unknown scripts' do
        expect(client.send(:detect_language, '🤔🌍')).to be_nil
        expect(client.send(:detect_language, '123456')).to be_nil
      end

      it 'handles mixed scripts' do
        expect(client.send(:detect_language, 'hello мир')).to eq('english')
        expect(client.send(:detect_language, 'привет world')).to eq('russian')
      end
    end
  end

  describe 'private methods' do
    describe '#convert_context_to_translation' do
      it 'converts context result to translation format' do
        context_result = {
          ok: true,
          translations: %w[bonjour salut],
          examples: [{ source: 'hello', target: 'bonjour' }]
        }

        result = client.send(:convert_context_to_translation, context_result, 'hello', 'english', 'french')

        expect(result[:ok]).to be true
        expect(result[:text]).to eq('hello')
        expect(result[:translations]).to eq(%w[bonjour salut])
        expect(result[:context]).to be_a(Hash)
        expect(result[:context][:examples]).to be_an(Array)
      end

      it 'handles failed context result' do
        context_result = { ok: false, error: 'Failed' }

        result = client.send(:convert_context_to_translation, context_result, 'hello', 'english', 'french')

        expect(result[:ok]).to be false
      end
    end
  end
end
