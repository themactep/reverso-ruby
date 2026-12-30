# frozen_string_literal: true

RSpec.describe Reverso::Synonyms do
  let(:client) { Reverso::Client.new }

  describe '#get_synonyms' do
    context 'with successful response' do
      before do
        stub_request(:post, 'https://synonyms.reverso.net/api/v1/synonyms')
          .with(
            body: {
              text: 'example',
              language: 'en'
            }.to_json
          )
          .to_return(mock_successful_response(sample_synonyms_response))
      end

      it 'returns synonyms for a word' do
        result = client.get_synonyms('example', 'english')

        expect(result[:ok]).to be true
        expect(result[:text]).to eq('example')
        expect(result[:source]).to eq('english')
        expect(result[:synonyms]).to be_an(Array)
        expect(result[:total_synonyms]).to be > 0
        expect(result[:has_synonyms]).to be true
      end

      it 'includes synonym details' do
        result = client.get_synonyms('example', 'english')

        synonym = result[:synonyms].first
        expect(synonym).to include(:id, :synonym, :frequency)
        expect(synonym[:synonym]).to be_a(String)
        expect(synonym[:frequency]).to be_a(Numeric)
      end
    end

    context 'with custom options' do
      before do
        stub_request(:post, 'https://synonyms.reverso.net/api/v1/synonyms')
          .with(
            body: {
              text: 'run',
              language: 'en',
              pos: 'verb',
              register: 'formal'
            }.to_json
          )
          .to_return(mock_successful_response(sample_synonyms_response))
      end

      it 'accepts part of speech and register options' do
        result = client.get_synonyms('run', 'english', {
                                       part_of_speech: 'verb',
                                       register: 'formal'
                                     })

        expect(result[:ok]).to be true
      end
    end

    context 'with invalid language' do
      it 'raises UnsupportedLanguageError' do
        expect do
          client.get_synonyms('test', 'klingon')
        end.to raise_error(Reverso::UnsupportedLanguageError)
      end
    end
  end

  describe '#get_synonyms_by_pos' do
    before do
      stub_request(:post, 'https://synonyms.reverso.net/api/v1/synonyms')
        .to_return(mock_successful_response({
                                              'synonyms' => [
                                                { 'text' => 'sample', 'pos' => 'noun' },
                                                { 'text' => 'demonstrate', 'pos' => 'verb' },
                                                { 'text' => 'instance', 'pos' => 'noun' }
                                              ]
                                            }))
    end

    it 'groups synonyms by part of speech' do
      result = client.get_synonyms_by_pos('example', 'english')

      expect(result[:ok]).to be true
      expect(result[:synonyms_by_pos]).to be_a(Hash)
      expect(result[:synonyms_by_pos]['noun']).to be_an(Array)
      expect(result[:synonyms_by_pos]['verb']).to be_an(Array)
      expect(result[:available_pos]).to include('noun', 'verb')
    end
  end

  describe '#get_antonyms' do
    context 'when antonyms are available' do
      before do
        stub_request(:post, 'https://synonyms.reverso.net/api/v1/synonyms')
          .with(body: hash_including(type: 'antonyms'))
          .to_return(mock_successful_response({
                                                'antonyms' => [
                                                  { 'text' => 'different', 'frequency' => 90 }
                                                ]
                                              }))
      end

      it 'returns antonyms for a word' do
        result = client.get_antonyms('same', 'english')

        expect(result[:ok]).to be true
        expect(result[:antonyms]).to be_an(Array)
        expect(result[:antonyms].first[:antonym]).to eq('different')
      end
    end

    context 'when antonyms API is not available' do
      before do
        stub_request(:post, 'https://synonyms.reverso.net/api/v1/synonyms')
          .to_return(status: 404)
      end

      it 'returns empty result with message' do
        result = client.get_antonyms('test', 'english')

        expect(result[:ok]).to be true
        expect(result[:antonyms]).to eq([])
        expect(result[:message]).to include('not available')
      end
    end
  end

  describe '#get_related_words' do
    before do
      stub_request(:post, 'https://synonyms.reverso.net/api/v1/synonyms')
        .to_return(mock_successful_response(sample_synonyms_response))
        .then.to_return(status: 404) # Antonyms not available
    end

    it 'returns both synonyms and antonyms' do
      result = client.get_related_words('example', 'english')

      expect(result[:ok]).to be true
      expect(result[:synonyms]).to be_an(Array)
      expect(result[:antonyms]).to be_an(Array)
      expect(result[:total_synonyms]).to be_a(Numeric)
      expect(result[:total_antonyms]).to be_a(Numeric)
      expect(result[:has_synonyms]).to be_a(TrueClass).or be_a(FalseClass)
      expect(result[:has_antonyms]).to be_a(TrueClass).or be_a(FalseClass)
    end
  end

  describe '#search_similar_words' do
    before do
      stub_request(:post, 'https://synonyms.reverso.net/api/v1/synonyms')
        .to_return(mock_successful_response({
                                              'synonyms' => [
                                                { 'text' => 'sample' },
                                                { 'text' => 'instance' },
                                                { 'text' => 'case' }
                                              ]
                                            }))
    end

    it 'returns synonyms with similarity scores' do
      result = client.search_similar_words('example', 'english')

      expect(result[:ok]).to be true
      expect(result[:synonyms]).to be_an(Array)
      expect(result[:synonyms].first).to include(:similarity_score)
      expect(result[:search_term]).to eq('example')
    end

    it 'sorts synonyms by similarity score' do
      result = client.search_similar_words('example', 'english')

      scores = result[:synonyms].map { |s| s[:similarity_score] }
      expect(scores).to eq(scores.sort.reverse)
    end
  end

  describe 'private methods' do
    describe '#calculate_similarity' do
      it 'calculates similarity between words' do
        similarity = client.send(:calculate_similarity, 'example', 'example')
        expect(similarity).to eq(1.0)

        similarity = client.send(:calculate_similarity, 'example', 'sample')
        expect(similarity).to be_between(0, 1)

        similarity = client.send(:calculate_similarity, 'example', 'completely_different')
        expect(similarity).to be < 0.5
      end
    end

    describe '#levenshtein_distance' do
      it 'calculates edit distance correctly' do
        distance = client.send(:levenshtein_distance, 'kitten', 'sitting')
        expect(distance).to eq(3)

        distance = client.send(:levenshtein_distance, 'same', 'same')
        expect(distance).to eq(0)

        distance = client.send(:levenshtein_distance, '', 'test')
        expect(distance).to eq(4)
      end
    end

    describe '#parse_synonyms_response' do
      it 'handles string array format' do
        response = { 'synonyms' => %w[sample instance case] }
        result = client.send(:parse_synonyms_response, response, 'example', 'english')

        expect(result[:ok]).to be true
        expect(result[:synonyms].length).to eq(3)
        expect(result[:synonyms].first[:synonym]).to eq('sample')
      end

      it 'handles hash array format' do
        response = {
          'synonyms' => [
            { 'text' => 'sample', 'frequency' => 90, 'pos' => 'noun' }
          ]
        }
        result = client.send(:parse_synonyms_response, response, 'example', 'english')

        expect(result[:ok]).to be true
        expect(result[:synonyms].first).to include(
          synonym: 'sample',
          frequency: 90,
          part_of_speech: 'noun'
        )
      end

      it 'handles alternative response format' do
        response = {
          'results' => [
            {
              'pos' => 'noun',
              'synonyms' => [
                { 'text' => 'sample', 'frequency' => 90 }
              ]
            }
          ]
        }
        result = client.send(:parse_synonyms_response, response, 'example', 'english')

        expect(result[:ok]).to be true
        expect(result[:synonyms]).to be_an(Array)
      end

      it 'handles invalid response format' do
        result = client.send(:parse_synonyms_response, 'invalid', 'example', 'english')

        expect(result[:ok]).to be false
        expect(result[:error]).to eq('Invalid response format')
      end
    end
  end
end
