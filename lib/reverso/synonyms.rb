# frozen_string_literal: true

require_relative 'constants'

module Reverso
  # Synonyms API functionality for finding word synonyms
  module Synonyms
    include Constants

    # Get synonyms for a word or phrase
    def get_synonyms(word, language, options = {})
      validate_language!(language)

      # Map language names to the codes expected by the synonyms website
      normalized_lang = normalize_language(language)
      language_codes = {
        'en' => 'en',
        'fr' => 'fr',
        'de' => 'de',
        'ru' => 'ru',
        'it' => 'it',
        'pl' => 'pl',
        'es' => 'es',
        'ar' => 'ar',
        'he' => 'he',
        'ja' => 'ja',
        'nl' => 'nl',
        'pt' => 'pt',
        'ro' => 'ro'
      }

      unless language_codes.key?(normalized_lang)
        raise UnsupportedLanguageError.new("Synonyms not supported for language: #{language}")
      end

      data = {
        text: word.to_s.strip,
        language: normalized_lang
      }
      data[:pos] = options[:part_of_speech] if options[:part_of_speech]
      data[:register] = options[:register] if options[:register]
      data[:domain] = options[:domain] if options[:domain]

      begin
        response = post_request(SYNONYMS_API_URL, data)
        parse_synonyms_response(response, word, language)
      rescue APIError, NetworkError => e
        fallback = fallback_synonyms(word, normalized_lang, language)
        return fallback if fallback

        if e.is_a?(APIError) && e.status_code == 404
          raise APIError.new("Synonyms page not found. The word may not exist or language may not be supported.", e.status_code, e.response)
        end

        raise e
      end
    end

    # Get synonyms grouped by part of speech
    def get_synonyms_by_pos(word, language, options = {})
      result = get_synonyms(word, language, options)
      return result unless result[:ok]

      grouped_synonyms = {}

      result[:synonyms].each do |synonym|
        pos = synonym[:part_of_speech] || 'unknown'
        grouped_synonyms[pos] ||= []
        grouped_synonyms[pos] << synonym
      end

      result.merge(
        synonyms_by_pos: grouped_synonyms,
        available_pos: grouped_synonyms.keys
      )
    end

    # Get antonyms (opposites) for a word
    def get_antonyms(word, language, options = {})
      # Antonyms might be available through the same API with a different parameter
      data = {
        text: word.to_s.strip,
        language: normalize_language(language),
        type: 'antonyms'
      }.merge(options)

      begin
        response = post_request(SYNONYMS_API_URL, data)
        parse_antonyms_response(response, word, language)
      rescue APIError, NetworkError
        # If antonyms API is not available, return empty result
        {
          ok: true,
          text: word,
          source: language,
          antonyms: [],
          message: 'Antonyms not available for this word'
        }
      end
    end

    # Get related words (synonyms, antonyms, related terms)
    def get_related_words(word, language, options = {})
      synonyms_result = get_synonyms(word, language, options)
      antonyms_result = get_antonyms(word, language, options)

      {
        ok: true,
        text: word,
        source: language,
        synonyms: synonyms_result[:synonyms] || [],
        antonyms: antonyms_result[:antonyms] || [],
        total_synonyms: (synonyms_result[:synonyms] || []).length,
        total_antonyms: (antonyms_result[:antonyms] || []).length,
        has_synonyms: (synonyms_result[:synonyms] || []).any?,
        has_antonyms: (antonyms_result[:antonyms] || []).any?
      }
    end

    # Search for words with similar meaning
    def search_similar_words(word, language, options = {})
      # This could use a fuzzy search or semantic similarity
      base_result = get_synonyms(word, language, options)
      return base_result unless base_result[:ok]

      # Add similarity scoring (basic implementation)
      scored_synonyms = base_result[:synonyms].map do |synonym|
        similarity_score = calculate_similarity(word, synonym[:synonym])
        synonym.merge(similarity_score: similarity_score)
      end

      # Sort by similarity score
      scored_synonyms.sort_by! { |s| -s[:similarity_score] }

      base_result.merge(
        synonyms: scored_synonyms,
        search_term: word,
        similarity_threshold: options[:similarity_threshold] || 0.5
      )
    end

    private

    def parse_synonyms_html_response(html_content, word, language)
      # Parse HTML to extract synonyms grouped by part of speech when available
      html = html_content.to_s
      parsed = []
      link_pattern = /<a[^>]*class="[^"]*synonym[^"]*relevant[^"]*"[^>]*>([^<]+)<\/a>/i

      html.scan(%r{<div class="wrap-hold-prop"[^>]*>(.*?)(?=<div class="wrap-hold-prop"|\z)}m) do |block_match|
        block = block_match[0]
        pos = block[%r{<h2>([^<]+)</h2>}, 1]&.strip&.downcase
        block.scan(link_pattern) do |match|
          synonym = match[0].strip
          next if synonym.empty?

          parsed << { synonym: synonym, part_of_speech: pos }
        end
      end

      if parsed.empty?
        html.scan(link_pattern) do |match|
          synonym = match[0].strip
          parsed << { synonym: synonym, part_of_speech: nil } unless synonym.empty?
        end
      end

      parsed = parsed.uniq { |item| [item[:synonym], item[:part_of_speech]] }.first(50)
      synonyms = parsed.map.with_index do |item, index|
        {
          id: index,
          synonym: item[:synonym],
          frequency: 0,
          part_of_speech: item[:part_of_speech],
          register: nil
        }
      end

      {
        ok: true,
        text: word,
        source: language,
        synonyms: synonyms,
        total_synonyms: synonyms.length,
        has_synonyms: synonyms.any?
      }
    end

    def fallback_synonyms(word, normalized_lang, language)
      html_fallback = fetch_synonyms_from_html(word, normalized_lang, language)
      return html_fallback if html_fallback && html_fallback[:synonyms].any?

      fetch_datamuse_synonyms(word, language)
    end

    def fetch_synonyms_from_html(word, normalized_lang, language)
      url = "#{SYNONYMS_URL}/#{normalized_lang}/#{URI.encode_www_form_component(word.to_s.strip)}"
      parse_synonyms_html_response(get_request(url), word, language)
    rescue APIError, NetworkError
      nil
    end

    # Public fallback when Reverso's synonyms service is unavailable.
    def fetch_datamuse_synonyms(word, language)
      return nil unless normalize_language(language) == 'en'

      encoded_word = URI.encode_www_form_component(word.to_s.strip)
      url = "https://api.datamuse.com/words?rel_syn=#{encoded_word}&max=20&md=p"
      items = JSON.parse(get_request(url))
      return nil unless items.is_a?(Array)

      synonyms = items.map.with_index do |item, index|
        {
          id: index,
          synonym: item['word'],
          frequency: item['score'] || 0,
          part_of_speech: datamuse_part_of_speech(item['tags'])
        }
      end

      {
        ok: true,
        text: word,
        source: language,
        synonyms: synonyms,
        total_synonyms: synonyms.length,
        has_synonyms: synonyms.any?,
        fallback_provider: 'datamuse'
      }
    rescue APIError, NetworkError, JSON::ParserError
      nil
    end

    def datamuse_part_of_speech(tags)
      tags = Array(tags)
      return 'adjective' if tags.include?('adj')
      return 'adverb' if tags.include?('adv')
      return 'noun' if tags.include?('n')
      return 'verb' if tags.include?('v')

      nil
    end

    def parse_synonyms_response(response, word, language)
      unless response.is_a?(Hash)
        return {
          ok: false,
          error: 'Invalid response format',
          text: word,
          source: language,
          synonyms: []
        }
      end

      synonyms = []

      # Parse synonyms from different possible response formats
      if response['synonyms']
        response['synonyms'].each_with_index do |synonym_data, index|
          synonyms << if synonym_data.is_a?(String)
                        {
                          id: index + 1,
                          synonym: synonym_data,
                          frequency: 0,
                          part_of_speech: nil,
                          register: nil
                        }
                      elsif synonym_data.is_a?(Hash)
                        {
                          id: index + 1,
                          synonym: synonym_data['text'] || synonym_data['synonym'] || synonym_data.to_s,
                          frequency: synonym_data['frequency'] || 0,
                          part_of_speech: synonym_data['pos'] || synonym_data['partOfSpeech'],
                          register: synonym_data['register'],
                          domain: synonym_data['domain'],
                          definition: synonym_data['definition']
                        }
                      else
                        # Handle case where synonym_data is the entire hash
                        {
                          id: index + 1,
                          synonym: synonym_data,
                          frequency: 0,
                          part_of_speech: nil,
                          register: nil
                        }
                      end
        end
      elsif response['results']
        # Alternative response format
        response['results'].each_with_index do |result, index|
          next unless result['synonyms']

          result['synonyms'].each_with_index do |syn, syn_index|
            synonyms << {
              id: index * 100 + syn_index + 1,
              synonym: syn['text'] || syn,
              frequency: syn['frequency'] || 0,
              part_of_speech: result['pos'],
              register: syn['register']
            }
          end
        end
      end

      {
        ok: true,
        text: word,
        source: language,
        synonyms: synonyms,
        total_synonyms: synonyms.length,
        has_synonyms: synonyms.any?
      }
    end

    def parse_antonyms_response(response, word, language)
      return { ok: false, error: 'Invalid response format' } unless response.is_a?(Hash)

      antonyms = []

      if response['antonyms']
        response['antonyms'].each_with_index do |antonym_data, index|
          if antonym_data.is_a?(String)
            antonyms << {
              id: index + 1,
              antonym: antonym_data,
              frequency: 0
            }
          elsif antonym_data.is_a?(Hash)
            antonyms << {
              id: index + 1,
              antonym: antonym_data['text'] || antonym_data['antonym'],
              frequency: antonym_data['frequency'] || 0,
              part_of_speech: antonym_data['pos']
            }
          end
        end
      end

      {
        ok: true,
        text: word,
        source: language,
        antonyms: antonyms
      }
    end

    def calculate_similarity(word1, word2)
      # Simple similarity calculation based on string similarity
      # In a real implementation, you might use more sophisticated algorithms

      return 1.0 if word1.downcase == word2.downcase

      # Levenshtein distance-based similarity
      distance = levenshtein_distance(word1.downcase, word2.downcase)
      max_length = [word1.length, word2.length].max

      return 0.0 if max_length == 0

      1.0 - (distance.to_f / max_length)
    end

    def levenshtein_distance(str1, str2)
      # Simple Levenshtein distance implementation
      matrix = Array.new(str1.length + 1) { Array.new(str2.length + 1) }

      (0..str1.length).each { |i| matrix[i][0] = i }
      (0..str2.length).each { |j| matrix[0][j] = j }

      (1..str1.length).each do |i|
        (1..str2.length).each do |j|
          cost = str1[i - 1] == str2[j - 1] ? 0 : 1
          matrix[i][j] = [
            matrix[i - 1][j] + 1,     # deletion
            matrix[i][j - 1] + 1,     # insertion
            matrix[i - 1][j - 1] + cost # substitution
          ].min
        end
      end

      matrix[str1.length][str2.length]
    end
  end
end
