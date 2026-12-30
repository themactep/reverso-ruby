# frozen_string_literal: true

RSpec.describe Reverso::SpellCheck do
  let(:client) { Reverso::Client.new }

  describe '#get_spell_check' do
    context 'with successful response' do
      before do
        stub_request(:post, 'https://orthographe.reverso.net/api/v1/Spelling')
          .with(
            body: {
              text: 'teh quick brown fox',
              language: 'eng',
              autoReplace: false,
              getCorrectionDetails: true,
              origin: 'interactive',
              isHtml: false,
              checkGrammar: true,
              checkSpelling: true,
              checkStyle: false,
              interfaceLang: 'en'
            }.to_json
          )
          .to_return(mock_successful_response(sample_spell_check_response))
      end

      it 'returns spell check results' do
        result = client.get_spell_check('teh quick brown fox', 'english')

        expect(result[:ok]).to be true
        expect(result[:text]).to eq('teh quick brown fox')
        expect(result[:language]).to eq('english')
        expect(result[:corrections]).to be_an(Array)
        expect(result[:sentences]).to be_an(Array)
        expect(result[:stats]).to be_a(Hash)
      end

      it 'parses corrections with suggestions' do
        result = client.get_spell_check('teh quick brown fox', 'english')

        correction = result[:corrections].first
        expect(correction).to include(:id, :text, :type, :suggestions)
        expect(correction[:text]).to eq('teh')
        expect(correction[:type]).to eq('spelling')
        expect(correction[:suggestions]).to be_an(Array)
        expect(correction[:suggestions].first[:text]).to eq('the')
      end
    end

    context 'with custom options' do
      before do
        stub_request(:post, 'https://orthographe.reverso.net/api/v1/Spelling')
          .with(
            body: hash_including(
              autoReplace: true,
              checkGrammar: false,
              checkStyle: true
            )
          )
          .to_return(mock_successful_response(sample_spell_check_response))
      end

      it 'accepts custom options' do
        result = client.get_spell_check('test', 'english', {
                                          auto_replace: true,
                                          check_grammar: false,
                                          check_style: true
                                        })

        expect(result[:ok]).to be true
      end
    end

    context 'with invalid language' do
      it 'raises UnsupportedLanguageError' do
        expect do
          client.get_spell_check('test', 'klingon')
        end.to raise_error(Reverso::UnsupportedLanguageError)
      end
    end
  end

  describe '#get_spelling_only' do
    before do
      stub_request(:post, 'https://orthographe.reverso.net/api/v1/Spelling')
        .with(body: hash_including(checkGrammar: false, checkStyle: false))
        .to_return(mock_successful_response(sample_spell_check_response))
    end

    it 'checks only spelling' do
      result = client.get_spelling_only('teh test', 'english')

      expect(result[:ok]).to be true
    end
  end

  describe '#get_grammar_only' do
    before do
      stub_request(:post, 'https://orthographe.reverso.net/api/v1/Spelling')
        .with(body: hash_including(checkSpelling: false, checkStyle: false))
        .to_return(mock_successful_response(sample_spell_check_response))
    end

    it 'checks only grammar' do
      result = client.get_grammar_only('I are happy', 'english')

      expect(result[:ok]).to be true
    end
  end

  describe '#apply_corrections' do
    before do
      stub_request(:post, 'https://orthographe.reverso.net/api/v1/Spelling')
        .to_return(mock_successful_response({
                                              'corrections' => [
                                                {
                                                  'text' => 'teh',
                                                  'type' => 'spelling',
                                                  'startIndex' => 0,
                                                  'endIndex' => 3,
                                                  'suggestions' => [
                                                    { 'text' => 'the' }
                                                  ]
                                                }
                                              ]
                                            }))
    end

    it 'applies corrections to text' do
      result = client.apply_corrections('teh quick brown fox', 'english')

      expect(result[:ok]).to be true
      expect(result[:original_text]).to eq('teh quick brown fox')
      expect(result[:corrected_text]).to eq('the quick brown fox')
      expect(result[:corrections_applied]).to be_an(Array)
      expect(result[:total_corrections]).to eq(1)
    end

    it 'includes correction details' do
      result = client.apply_corrections('teh quick brown fox', 'english')

      correction = result[:corrections_applied].first
      expect(correction).to include(:original, :corrected, :type, :position)
      expect(correction[:original]).to eq('teh')
      expect(correction[:corrected]).to eq('the')
      expect(correction[:type]).to eq('spelling')
    end
  end

  describe '#get_text_stats' do
    before do
      stub_request(:post, 'https://orthographe.reverso.net/api/v1/Spelling')
        .to_return(mock_successful_response(sample_spell_check_response))
    end

    it 'returns comprehensive text statistics' do
      result = client.get_text_stats('The quick brown fox jumps.', 'english')

      expect(result[:ok]).to be true
      expect(result[:stats]).to include(
        :text_length, :word_count, :sentence_count,
        :average_word_length, :average_sentence_length,
        :error_count, :error_rate
      )
    end

    it 'includes corrections summary' do
      result = client.get_text_stats('The quick brown fox jumps.', 'english')

      expect(result[:corrections_summary]).to be_a(Hash)
      expect(result[:corrections_summary]).to include(:total, :by_type)
    end
  end

  describe 'private methods' do
    describe '#summarize_corrections' do
      it 'summarizes correction types' do
        corrections = [
          { type: 'spelling' },
          { type: 'spelling' },
          { type: 'grammar' },
          { type: 'style' }
        ]

        result = client.send(:summarize_corrections, corrections)

        expect(result[:total]).to eq(4)
        expect(result[:by_type]).to eq({
                                         'spelling' => 2,
                                         'grammar' => 1,
                                         'style' => 1
                                       })
        expect(result[:most_common_type]).to eq('spelling')
      end

      it 'handles empty corrections' do
        result = client.send(:summarize_corrections, [])

        expect(result).to eq({})
      end
    end

    describe '#parse_spell_check_response' do
      it 'handles various response formats' do
        response = {
          'corrections' => [
            {
              'text' => 'error',
              'type' => 'spelling',
              'suggestions' => ['correction']
            }
          ],
          'sentences' => [
            { 'startIndex' => 0, 'endIndex' => 10 }
          ]
        }

        result = client.send(:parse_spell_check_response, response, 'test', 'english')

        expect(result[:ok]).to be true
        expect(result[:corrections]).to be_an(Array)
        expect(result[:sentences]).to be_an(Array)
      end

      it 'handles invalid response format' do
        result = client.send(:parse_spell_check_response, 'invalid', 'test', 'english')

        expect(result[:ok]).to be false
        expect(result[:error]).to eq('Invalid response format')
      end
    end
  end
end
