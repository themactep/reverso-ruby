# frozen_string_literal: true

RSpec.describe Reverso::Conjugation do
  let(:client) { Reverso::Client.new }

  describe '#get_conjugation' do
    context 'with successful response' do
      before do
        stub_request(:post, 'https://conjugator.reverso.net/api/v1/conjugate')
          .with(
            body: hash_including(
              verb: 'go',
              language: 'en',
              all: true
            )
          )
          .to_return(mock_successful_response(sample_conjugation_response))
      end

      it 'returns verb conjugation' do
        result = client.get_conjugation('go', 'english')

        expect(result[:ok]).to be true
        expect(result[:infinitive]).to eq('go')
        expect(result[:language]).to eq('english')
        expect(result[:verb_forms]).to be_an(Array)
        expect(result[:total_forms]).to be > 0
      end

      it 'includes conjugation details' do
        result = client.get_conjugation('go', 'english')

        form = result[:verb_forms].first
        expect(form).to include(:id, :conjugation, :verbs)
        expect(form[:conjugation]).to be_a(String)
        expect(form[:verbs]).to be_an(Array)
      end
    end

    context 'with custom options' do
      before do
        stub_request(:post, 'https://conjugator.reverso.net/api/v1/conjugate')
          .with(
            body: {
              verb: 'hablar',
              language: 'es',
              all: false,
              pronominal: true
            }.to_json
          )
          .to_return(mock_successful_response(sample_conjugation_response))
      end

      it 'accepts custom options' do
        result = client.get_conjugation('hablar', 'spanish', {
                                          all_forms: false,
                                          pronominal: true
                                        })

        expect(result[:ok]).to be true
      end
    end

    context 'with invalid language' do
      it 'raises UnsupportedLanguageError' do
        expect do
          client.get_conjugation('test', 'klingon')
        end.to raise_error(Reverso::UnsupportedLanguageError)
      end
    end
  end

  describe '#get_conjugation_by_tense' do
    before do
      stub_request(:post, 'https://conjugator.reverso.net/api/v1/conjugate')
        .to_return(mock_successful_response({
                                              'infinitive' => 'go',
                                              'conjugations' => [
                                                {
                                                  'tense' => 'Present Simple',
                                                  'forms' => %w[go go goes go go go]
                                                },
                                                {
                                                  'tense' => 'Past Simple',
                                                  'forms' => %w[went went went went went went]
                                                }
                                              ]
                                            }))
    end

    it 'filters conjugation by specific tense' do
      result = client.get_conjugation_by_tense('go', 'english', 'present')

      expect(result[:ok]).to be true
      expect(result[:requested_tense]).to eq('present')
      expect(result[:verb_forms].length).to eq(1)
      expect(result[:verb_forms].first[:conjugation]).to include('Present')
      expect(result[:available_tenses]).to include('Present Simple', 'Past Simple')
    end
  end

  describe '#get_conjugation_info' do
    before do
      stub_request(:post, 'https://conjugator.reverso.net/api/v1/conjugate')
        .to_return(mock_successful_response(sample_conjugation_response))
    end

    it 'returns conjugation analysis' do
      result = client.get_conjugation_info('go', 'english')

      expect(result[:ok]).to be true
      expect(result[:conjugation_info]).to be_a(Hash)
      expect(result[:conjugation_info]).to include(
        :verb_type, :irregular, :patterns, :stem, :endings
      )
    end

    it 'analyzes verb patterns' do
      result = client.get_conjugation_info('go', 'english')

      info = result[:conjugation_info]
      expect(info[:verb_type]).to be_a(String)
      expect(info[:irregular]).to be_a(TrueClass).or be_a(FalseClass)
      expect(info[:stem]).to be_a(String)
    end
  end

  describe '#get_conjugation_by_person' do
    before do
      stub_request(:post, 'https://conjugator.reverso.net/api/v1/conjugate')
        .to_return(mock_successful_response(sample_conjugation_response))
    end

    it 'organizes conjugation by grammatical person' do
      result = client.get_conjugation_by_person('go', 'english')

      expect(result[:ok]).to be true
      expect(result[:by_person]).to be_a(Hash)
      expect(result[:persons]).to be_an(Array)
      expect(result[:by_person]['I']).to be_a(Hash) if result[:by_person]['I']
    end
  end

  describe '#check_verb_regularity' do
    before do
      stub_request(:post, 'https://conjugator.reverso.net/api/v1/conjugate')
        .to_return(mock_successful_response(sample_conjugation_response))
    end

    it 'determines if verb is regular or irregular' do
      result = client.check_verb_regularity('go', 'english')

      expect(result[:ok]).to be true
      expect(result[:verb]).to eq('go')
      expect(result[:is_regular]).to be_a(TrueClass).or be_a(FalseClass)
      expect(result[:verb_type]).to be_a(String)
      expect(result[:confidence]).to be_between(0, 1)
    end
  end

  describe 'private methods' do
    describe '#determine_verb_type' do
      it 'determines English verb types' do
        expect(client.send(:determine_verb_type, 'walk', 'english')).to eq('regular')
        expect(client.send(:determine_verb_type, 'be', 'english')).to eq('irregular')
        expect(client.send(:determine_verb_type, 'have', 'english')).to eq('irregular')
      end

      it 'determines Spanish verb types' do
        expect(client.send(:determine_verb_type, 'hablar', 'spanish')).to eq('ar_verb')
        expect(client.send(:determine_verb_type, 'comer', 'spanish')).to eq('er_verb')
        expect(client.send(:determine_verb_type, 'vivir', 'spanish')).to eq('ir_verb')
      end

      it 'determines French verb types' do
        expect(client.send(:determine_verb_type, 'parler', 'french')).to eq('er_verb')
        expect(client.send(:determine_verb_type, 'finir', 'french')).to eq('ir_verb')
        expect(client.send(:determine_verb_type, 'vendre', 'french')).to eq('re_verb')
      end

      it 'handles unknown languages' do
        expect(client.send(:determine_verb_type, 'test', 'unknown')).to eq('unknown')
      end
    end

    describe '#extract_verb_stem' do
      it 'extracts stems for different languages' do
        expect(client.send(:extract_verb_stem, 'walking', 'english')).to eq('walk')
        expect(client.send(:extract_verb_stem, 'hablar', 'spanish')).to eq('habl')
        expect(client.send(:extract_verb_stem, 'parler', 'french')).to eq('parl')
        expect(client.send(:extract_verb_stem, 'sprechen', 'german')).to eq('sprech')
      end
    end

    describe '#get_person_key' do
      it 'maps indices to persons for English' do
        expect(client.send(:get_person_key, 0, 'english')).to eq('I')
        expect(client.send(:get_person_key, 1, 'english')).to eq('you')
        expect(client.send(:get_person_key, 2, 'english')).to eq('he/she')
      end

      it 'maps indices to persons for Spanish' do
        expect(client.send(:get_person_key, 0, 'spanish')).to eq('yo')
        expect(client.send(:get_person_key, 1, 'spanish')).to eq('tú')
        expect(client.send(:get_person_key, 2, 'spanish')).to eq('él/ella')
      end

      it 'handles unknown languages' do
        expect(client.send(:get_person_key, 0, 'unknown')).to eq('person_1')
      end
    end

    describe '#analyze_conjugation_patterns' do
      it 'analyzes regular verb patterns' do
        verb_forms = [
          { conjugation: 'Present', verbs: %w[walk walk walks] }
        ]

        result = client.send(:analyze_conjugation_patterns, verb_forms, 'walk')

        expect(result).to include(:irregular, :patterns, :endings)
        expect(result[:irregular]).to be_a(TrueClass).or be_a(FalseClass)
      end

      it 'handles empty verb forms' do
        result = client.send(:analyze_conjugation_patterns, [], 'test')

        expect(result[:irregular]).to be false
        expect(result[:patterns]).to eq([])
        expect(result[:endings]).to eq([])
      end
    end

    describe '#parse_conjugation_response' do
      it 'handles conjugations format' do
        response = {
          'infinitive' => 'go',
          'conjugations' => [
            {
              'tense' => 'Present',
              'forms' => %w[go goes]
            }
          ]
        }

        result = client.send(:parse_conjugation_response, response, 'go', 'english')

        expect(result[:ok]).to be true
        expect(result[:infinitive]).to eq('go')
        expect(result[:verb_forms]).to be_an(Array)
      end

      it 'handles tenses format' do
        response = {
          'verb' => 'go',
          'tenses' => [
            {
              'name' => 'Present',
              'forms' => %w[go goes]
            }
          ]
        }

        result = client.send(:parse_conjugation_response, response, 'go', 'english')

        expect(result[:ok]).to be true
        expect(result[:verb_forms]).to be_an(Array)
      end

      it 'handles forms hash format' do
        response = {
          'forms' => {
            'present' => %w[go goes],
            'past' => ['went']
          }
        }

        result = client.send(:parse_conjugation_response, response, 'go', 'english')

        expect(result[:ok]).to be true
        expect(result[:verb_forms].length).to eq(2)
      end

      it 'handles invalid response format' do
        result = client.send(:parse_conjugation_response, 'invalid', 'go', 'english')

        expect(result[:ok]).to be false
        expect(result[:error]).to eq('Invalid response format')
      end
    end
  end
end
