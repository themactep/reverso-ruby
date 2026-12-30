# frozen_string_literal: true

require_relative 'constants'

module Reverso
  # Translation API functionality for basic text translation
  module Translation
    include Constants
    TRANSLATION_API_URL = 'https://api.reverso.net/translate/v1/translation'

    # Enhanced translation method with better API integration
    def get_translation(text, source_lang, target_lang, options = {})
      validate_language!(source_lang)
      validate_language!(target_lang)

      # Try the dedicated translation API first, fall back to context API
      begin
        translation_result = get_direct_translation(text, source_lang, target_lang, options)
        return translation_result if translation_result[:ok]
      rescue APIError, NetworkError => e
        # Fall back to context API if direct translation fails
        warn("Direct translation failed, falling back to context API: #{e.message}") if $VERBOSE
      end

      # Fallback to context API
      context_result = get_context(text, source_lang, target_lang)
      convert_context_to_translation(context_result, text, source_lang, target_lang)
    end

    # Get translation with language detection
    def get_translation_with_detection(text, target_lang, options = {})
      validate_language!(target_lang)

      # Try to detect the source language first
      detected_lang = detect_language(text)
      source_lang = detected_lang || options[:fallback_source_lang] || 'english'

      result = get_translation(text, source_lang, target_lang, options)
      result[:detected_language] = detected_lang
      result[:detection_confidence] = options[:detection_confidence] || 0.8

      result
    end

    # Batch translation for multiple texts
    def get_batch_translation(texts, source_lang, target_lang, options = {})
      validate_language!(source_lang)
      validate_language!(target_lang)

      results = []
      delay = options[:delay] || 0.1 # Small delay between requests

      texts.each_with_index do |text, index|
        result = get_translation(text, source_lang, target_lang, options)
        results << result.merge(index: index, original_text: text)

        # Add delay to be respectful to the API
        sleep(delay) if index < texts.length - 1
      rescue StandardError => e
        results << {
          ok: false,
          index: index,
          original_text: text,
          error: e.message,
          error_type: e.class.name
        }
      end

      {
        ok: true,
        batch_size: texts.length,
        successful: results.count { |r| r[:ok] },
        failed: results.count { |r| !r[:ok] },
        results: results
      }
    end

    private

    def get_direct_translation(text, source_lang, target_lang, options = {})
      data = {
        input: text.to_s,
        from: normalize_language(source_lang),
        to: normalize_language(target_lang),
        format: options[:format] || 'text',
        options: {
          sentenceSplitter: options[:sentence_splitter] || false,
          origin: 'translation.web',
          contextResults: options[:context_results] || true,
          languageDetection: options[:language_detection] || true
        }
      }

      response = post_request(TRANSLATION_API_URL, data)
      parse_direct_translation_response(response, text, source_lang, target_lang)
    end

    def parse_direct_translation_response(response, text, source_lang, target_lang)
      return { ok: false, error: 'Invalid response format' } unless response.is_a?(Hash)

      translations = []
      context_examples = []

      # Parse main translation
      if response['translation']
        translations = response['translation'].is_a?(Array) ? response['translation'] : [response['translation']]
      end

      # Parse context if available
      if response['contextResults'] && response['contextResults']['results']
        response['contextResults']['results'].each_with_index do |example, index|
          context_examples << {
            id: index + 1,
            source: example['sourceExamples']&.first || '',
            target: example['targetExamples']&.first || ''
          }
        end
      end

      # Parse detected language
      detected_language = response['languageDetection'] && response['languageDetection']['detectedLanguage']

      {
        ok: true,
        text: text,
        source: source_lang,
        target: target_lang,
        translations: translations,
        context: context_examples.any? ? { examples: context_examples, rude: false } : nil,
        detected_language: detected_language || normalize_language(source_lang),
        voice: response['voice'] # TTS URL if available
      }
    end

    def convert_context_to_translation(context_result, text, source_lang, target_lang)
      return context_result unless context_result[:ok]

      {
        ok: true,
        text: text,
        source: source_lang,
        target: target_lang,
        translations: context_result[:translations] || [],
        context: if context_result[:examples].any?
                   {
                     examples: context_result[:examples],
                     rude: false
                   }
                 end,
        detected_language: normalize_language(source_lang),
        voice: nil
      }
    end

    def detect_language(text)
      # Simple language detection based on character patterns
      # This is a basic implementation - in production you might want to use a proper detection service

      # Count characters for each script to determine dominant language
      latin_count = text.scan(/[a-z]/i).length
      cyrillic_count = text.scan(/[а-яё]/i).length
      chinese_count = text.scan(/[\u4e00-\u9fff]/).length
      japanese_count = text.scan(/[\u3040-\u309f\u30a0-\u30ff]/).length
      korean_count = text.scan(/[\uac00-\ud7af]/).length
      arabic_count = text.scan(/[\u0600-\u06ff]/).length
      hebrew_count = text.scan(/[\u0590-\u05ff]/).length
      greek_count = text.scan(/[\u0370-\u03ff]/).length
      thai_count = text.scan(/[\u0e00-\u0e7f]/).length

      # Return the script with the highest count
      counts = {
        'japanese' => japanese_count,
        'korean' => korean_count,
        'chinese' => chinese_count,
        'thai' => thai_count,
        'arabic' => arabic_count,
        'hebrew' => hebrew_count,
        'greek' => greek_count,
        'russian' => cyrillic_count,
        'english' => latin_count
      }

      # Find the language with the most characters
      max_language = counts.max_by { |_, count| count }
      return max_language[0] if max_language[1] > 0

      nil # Unknown language
    end
  end
end
