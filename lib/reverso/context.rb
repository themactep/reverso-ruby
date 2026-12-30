# frozen_string_literal: true

require_relative 'constants'

module Reverso
  # Context API functionality for getting translation examples and context
  module Context
    include Constants
    # Enhanced context API implementation
    def get_context(text, source_lang, target_lang, options = {})
      validate_language!(source_lang)
      validate_language!(target_lang)

      data = {
        source_text: text.to_s,
        target_text: options[:target_text] || '',
        source_lang: normalize_language(source_lang),
        target_lang: normalize_language(target_lang),
        npage: options[:page] || 1,
        mode: options[:mode] || 0
      }

      response = post_request(QUERY_SERVICE_URL, data)
      parse_context_response(response, text, source_lang, target_lang)
    end

    # Get all available pages of context examples
    def get_all_context_examples(text, source_lang, target_lang, max_pages: 5)
      validate_language!(source_lang)
      validate_language!(target_lang)

      all_examples = []

      # Get first page to determine total pages
      first_page = get_context(text, source_lang, target_lang, page: 1)
      return first_page unless first_page[:ok]

      translations = first_page[:translations]
      all_examples.concat(first_page[:examples])

      # Get total pages from response (if available)
      total_pages = [max_pages, 10].min # Limit to prevent excessive requests

      # Get remaining pages
      (2..total_pages).each do |page|
        page_result = get_context(text, source_lang, target_lang, page: page)
        break unless page_result[:ok] && page_result[:examples].any?

        all_examples.concat(page_result[:examples])
        sleep(0.1) # Small delay to be respectful to the API
      rescue APIError => e
        # Stop if we hit an error (likely no more pages)
        break if e.status_code == 404

        raise e
      end

      {
        ok: true,
        text: text,
        source: source_lang,
        target: target_lang,
        translations: translations,
        examples: all_examples,
        total_examples: all_examples.length
      }
    end

    # Get supported language pairs for context translation
    def get_supported_context_languages
      # This would ideally be fetched from the API, but for now we'll use known pairs
      supported_langs = SUPPORTED_LANGUAGES
      {
        source_languages: supported_langs.keys,
        target_languages: supported_langs.keys,
        popular_pairs: [
          %w[english french],
          %w[english spanish],
          %w[english german],
          %w[english italian],
          %w[english russian],
          %w[french english],
          %w[spanish english],
          %w[german english],
          %w[russian english]
        ]
      }
    end

    private

    def parse_context_response(response, text, source_lang, target_lang)
      translations = []
      examples = []

      # Parse dictionary entries for translations
      if response['dictionary_entry_list']
        response['dictionary_entry_list'].each do |entry|
          translations << {
            term: entry['term'],
            frequency: entry['alignFreq'] || 0,
            part_of_speech: entry['pos'],
            inflected_forms: parse_inflected_forms(entry['inflectedForms'] || [])
          }
        end
      end

      # Parse examples with highlighted text
      if response['list']
        response['list'].each_with_index do |example, index|
          source_text = strip_html_tags(example['s_text'])
          target_text = strip_html_tags(example['t_text'])

          examples << {
            id: index + 1,
            source: source_text,
            target: target_text,
            source_highlighted: extract_highlighted_text(example['s_text']),
            target_highlighted: extract_highlighted_text(example['t_text'])
          }
        end
      end

      {
        ok: true,
        text: text,
        source: source_lang,
        target: target_lang,
        translations: translations.map { |t| t[:term] }, # Keep simple format for compatibility
        detailed_translations: translations, # Provide detailed format as well
        examples: examples,
        total_pages: response['npages'] || 1
      }
    end

    def parse_inflected_forms(forms)
      return [] unless forms.is_a?(Array)

      forms.map do |form|
        {
          term: form['term'],
          frequency: form['alignFreq'] || 0
        }
      end
    end

    def extract_highlighted_text(html_text)
      return [] unless html_text

      # Extract text within <em> tags (highlighted portions)
      highlighted = []
      html_text.scan(%r{<em>(.*?)</em>}) do |match|
        highlighted << match[0]
      end
      highlighted
    end
  end
end
