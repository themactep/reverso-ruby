# frozen_string_literal: true

require_relative 'constants'

module Reverso
  # Spell Check API functionality for grammar and spelling correction
  module SpellCheck
    include Constants
    SPELL_CHECK_API_URL = 'https://orthographe.reverso.net/api/v1/Spelling'

    # Get spell check and grammar corrections for text
    def get_spell_check(text, language, options = {})
      validate_language!(language)

      # Map language names to the codes expected by the API
      normalized_lang = normalize_language(language)
      language_codes = {
        'en' => 'eng',
        'fr' => 'fra',
        'it' => 'ita',
        'es' => 'spa'
      }

      lang_code = language_codes[normalized_lang]
      raise UnsupportedLanguageError.new("Spell check not supported for language: #{language}") unless lang_code

      data = {
        text: text.to_s,
        language: lang_code,
        autoReplace: options.fetch(:auto_replace, false),
        getCorrectionDetails: options.fetch(:get_correction_details, true),
        origin: options[:origin] || 'interactive',
        isHtml: options.fetch(:is_html, false),
        checkGrammar: options.fetch(:check_grammar, true),
        checkSpelling: options.fetch(:check_spelling, true),
        checkStyle: options.fetch(:check_style, false),
        interfaceLang: options[:interface_lang] || 'en'
      }

      begin
        response = post_request(SPELL_CHECK_API_URL, data)
        parse_spell_check_response(response, text, language)
      rescue APIError => e
        if e.status_code == 400
          raise APIError.new("Spell check API returned Bad Request. This endpoint may require authentication or different parameters.", e.status_code, e.response)
        else
          raise e
        end
      end
    end

    # Get only spelling corrections (no grammar)
    def get_spelling_only(text, language, options = {})
      get_spell_check(text, language, options.merge(check_grammar: false, check_style: false))
    end

    # Get only grammar corrections (no spelling)
    def get_grammar_only(text, language, options = {})
      get_spell_check(text, language, options.merge(check_spelling: false, check_style: false))
    end

    # Apply automatic corrections to text
    def apply_corrections(text, language, options = {})
      result = get_spell_check(text, language, options.merge(auto_replace: true))

      return { ok: false, error: 'Spell check failed' } unless result[:ok]

      corrected_text = text.dup
      corrections_applied = []

      # Apply corrections in reverse order to maintain positions
      result[:corrections].reverse.each do |correction|
        next unless correction[:suggestions] && correction[:suggestions].any?

        # Use the first suggestion as the correction
        suggestion = correction[:suggestions].first
        start_pos = correction[:start_index] || 0
        original = correction[:text].to_s
        end_pos = correction[:end_index]
        if end_pos
          if corrected_text[start_pos...end_pos] != original &&
             corrected_text[start_pos..end_pos] == original
            end_pos += 1
          elsif corrected_text[start_pos...end_pos] != original
            end_pos = start_pos + original.length
          end
        else
          end_pos = start_pos + original.length
        end

        # Apply the correction
        corrected_text[start_pos...end_pos] = suggestion[:text]
        corrections_applied << {
          original: correction[:text],
          corrected: suggestion[:text],
          type: correction[:type],
          position: start_pos
        }
      end

      {
        ok: true,
        original_text: text,
        corrected_text: corrected_text,
        corrections_applied: corrections_applied.reverse,
        total_corrections: corrections_applied.length
      }
    end

    # Get text statistics and readability metrics
    def get_text_stats(text, language)
      result = get_spell_check(text, language)
      return { ok: false, error: 'Analysis failed' } unless result[:ok]

      stats = result[:stats] || {}

      # Calculate additional metrics
      words = text.split(/\s+/)
      sentences = text.split(/[.!?]+/).reject(&:empty?)

      enhanced_stats = {
        text_length: text.length,
        word_count: words.length,
        sentence_count: sentences.length,
        average_word_length: words.empty? ? 0 : words.map(&:length).sum.to_f / words.length,
        average_sentence_length: if sentences.empty?
                                   0
                                 else
                                   sentences.map do |s|
                                     s.split(/\s+/).length
                                   end.sum.to_f / sentences.length
                                 end,
        longest_sentence: sentences.map { |s| s.split(/\s+/).length }.max || 0,
        error_count: result[:corrections].length,
        error_rate: words.empty? ? 0 : (result[:corrections].length.to_f / words.length * 100).round(2)
      }.merge(stats)

      {
        ok: true,
        text: text,
        language: language,
        stats: enhanced_stats,
        corrections_summary: summarize_corrections(result[:corrections])
      }
    end

    private

    def parse_spell_check_response(response, text, language)
      return { ok: false, error: 'Invalid response format' } unless response.is_a?(Hash)

      corrections = []
      sentences = []

      # Parse corrections
      if response['corrections']
        response['corrections'].each_with_index do |correction, index|
          suggestions = []

          if correction['suggestions']
            correction['suggestions'].each do |suggestion|
              suggestions << {
                text: suggestion['text'] || suggestion,
                definition: suggestion['definition'],
                category: suggestion['category']
              }
            end
          end

          corrections << {
            id: index + 1,
            text: correction['text'] || correction['mistakeText'],
            type: (correction['type'] || 'spelling').to_s.downcase,
            explanation: correction['explanation'] || correction['longDescription'] || correction['shortDescription'],
            corrected: correction['corrected'] || correction['correctionText'],
            start_index: correction['startIndex'],
            end_index: correction['endIndex'],
            suggestions: suggestions
          }
        end
      end

      # Parse sentence analysis
      if response['sentences']
        response['sentences'].each do |sentence|
          sentences << {
            start_index: sentence['startIndex'] || 0,
            end_index: sentence['endIndex'] || 0,
            status: sentence['status'] || 'ok'
          }
        end
      end

      # Parse statistics
      stats = response['stats'] || {}

      {
        ok: true,
        text: text,
        language: language,
        sentences: sentences,
        stats: {
          text_length: stats['textLength'] || text.length,
          word_count: stats['wordCount'] || text.split(/\s+/).length,
          sentence_count: stats['sentenceCount'] || sentences.length,
          longest_sentence: stats['longestSentence'] || 0
        },
        corrections: corrections
      }
    end

    def summarize_corrections(corrections)
      return {} if corrections.empty?

      types = corrections.group_by { |c| c[:type] }

      {
        total: corrections.length,
        by_type: types.transform_values(&:length),
        most_common_type: types.max_by { |_, v| v.length }&.first,
        severity_distribution: {
          critical: corrections.count { |c| c[:type] == 'grammar' },
          moderate: corrections.count { |c| c[:type] == 'spelling' },
          minor: corrections.count { |c| c[:type] == 'style' }
        }
      }
    end
  end
end
