# frozen_string_literal: true

RSpec.describe Reverso::Context do
  let(:client) { Reverso::Client.new }

  describe '#get_context' do
    context 'with successful response' do
      before do
        stub_request(:post, 'https://context.reverso.net/bst-query-service')
          .with(
            body: {
              source_text: 'hello',
              target_text: '',
              source_lang: 'en',
              target_lang: 'fr',
              npage: 1,
              mode: 0
            }.to_json
          )
          .to_return(mock_successful_response(sample_context_response))
      end

      it 'returns context with translations and examples' do
        result = client.get_context('hello', 'english', 'french')

        expect(result[:ok]).to be true
        expect(result[:text]).to eq('hello')
        expect(result[:source]).to eq('english')
        expect(result[:target]).to eq('french')
        expect(result[:translations]).to be_an(Array)
        expect(result[:examples]).to be_an(Array)
      end

      it 'includes detailed translation information' do
        result = client.get_context('hello', 'english', 'french')

        expect(result[:detailed_translations]).to be_an(Array)
        expect(result[:detailed_translations].first).to include(
          :term, :frequency, :part_of_speech, :inflected_forms
        )
      end

      it 'extracts highlighted text from examples' do
        result = client.get_context('hello', 'english', 'french')

        example = result[:examples].first
        expect(example).to include(:source_highlighted, :target_highlighted)
        expect(example[:source_highlighted]).to include('hello')
        expect(example[:target_highlighted]).to include('bonjour')
      end
    end

    context 'with custom options' do
      before do
        stub_request(:post, 'https://context.reverso.net/bst-query-service')
          .with(
            body: {
              source_text: 'test',
              target_text: 'custom',
              source_lang: 'en',
              target_lang: 'es',
              npage: 2,
              mode: 1
            }.to_json
          )
          .to_return(mock_successful_response(sample_context_response))
      end

      it 'accepts custom options' do
        result = client.get_context('test', 'english', 'spanish', {
                                      target_text: 'custom',
                                      page: 2,
                                      mode: 1
                                    })

        expect(result[:ok]).to be true
      end
    end

    context 'with invalid language' do
      it 'raises UnsupportedLanguageError' do
        expect do
          client.get_context('hello', 'klingon', 'french')
        end.to raise_error(Reverso::UnsupportedLanguageError)
      end
    end
  end

  describe '#get_all_context_examples' do
    before do
      # Mock first page
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .with(body: hash_including(npage: 1))
        .to_return(mock_successful_response(sample_context_response))

      # Mock second page
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .with(body: hash_including(npage: 2))
        .to_return(mock_successful_response({
                                              'list' => [
                                                {
                                                  's_text' => 'Another <em>example</em>',
                                                  't_text' => 'Un autre <em>exemple</em>'
                                                }
                                              ]
                                            }))

      # Mock empty third page
      stub_request(:post, 'https://context.reverso.net/bst-query-service')
        .with(body: hash_including(npage: 3))
        .to_return(mock_successful_response({ 'list' => [] }))
    end

    it 'fetches multiple pages of examples' do
      result = client.get_all_context_examples('hello', 'english', 'french', max_pages: 3)

      expect(result[:ok]).to be true
      expect(result[:examples].length).to be >= 2
      expect(result[:total_examples]).to eq(result[:examples].length)
    end

    it 'respects max_pages limit' do
      result = client.get_all_context_examples('hello', 'english', 'french', max_pages: 1)

      expect(result[:examples].length).to eq(1)
    end
  end

  describe '#get_supported_context_languages' do
    it 'returns supported languages information' do
      result = client.get_supported_context_languages

      expect(result).to include(:source_languages, :target_languages, :popular_pairs)
      expect(result[:source_languages]).to be_an(Array)
      expect(result[:target_languages]).to be_an(Array)
      expect(result[:popular_pairs]).to be_an(Array)
    end

    it 'includes popular language pairs' do
      result = client.get_supported_context_languages

      expect(result[:popular_pairs]).to include(%w[english french])
      expect(result[:popular_pairs]).to include(%w[english spanish])
    end
  end

  describe 'private methods' do
    describe '#parse_inflected_forms' do
      it 'parses inflected forms correctly' do
        forms = [
          { 'term' => 'examples', 'alignFreq' => 80 },
          { 'term' => "example's", 'alignFreq' => 20 }
        ]

        result = client.send(:parse_inflected_forms, forms)

        expect(result).to be_an(Array)
        expect(result.length).to eq(2)
        expect(result.first).to include(term: 'examples', frequency: 80)
      end

      it 'handles empty or invalid input' do
        expect(client.send(:parse_inflected_forms, nil)).to eq([])
        expect(client.send(:parse_inflected_forms, [])).to eq([])
        expect(client.send(:parse_inflected_forms, 'invalid')).to eq([])
      end
    end

    describe '#extract_highlighted_text' do
      it 'extracts text within em tags' do
        html = 'This is an <em>example</em> with <em>multiple</em> highlights'
        result = client.send(:extract_highlighted_text, html)

        expect(result).to eq(%w[example multiple])
      end

      it 'handles text without highlights' do
        html = 'This is plain text'
        result = client.send(:extract_highlighted_text, html)

        expect(result).to eq([])
      end

      it 'handles nil input' do
        result = client.send(:extract_highlighted_text, nil)

        expect(result).to eq([])
      end
    end
  end
end
