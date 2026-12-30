# frozen_string_literal: true

require_relative 'constants'

module Reverso
  # Conjugation API functionality for verb conjugation
  module Conjugation
    include Constants

    # Get verb conjugation for all tenses and forms
    def get_conjugation(verb, language, options = {})
      validate_language!(language)

      normalized_lang = normalize_language(language)
      supported_languages = %w[en fr es de it pt ru ar he]

      unless supported_languages.include?(normalized_lang)
        raise UnsupportedLanguageError.new("Conjugation not supported for language: #{language}")
      end

      data = {
        verb: verb.to_s.strip,
        language: normalized_lang,
        all: options.fetch(:all_forms, true)
      }
      data[:pronominal] = options[:pronominal] unless options[:pronominal].nil?
      data[:model] = options[:model] if options[:model]

      begin
        response = post_request(CONJUGATION_API_URL, data)
        parse_conjugation_response(response, verb, language)
      rescue APIError => e
        if [403, 404].include?(e.status_code)
          begin
            url = conjugation_page_url(verb, normalized_lang)
            return parse_conjugation_html_response(get_request(url), verb, language)
          rescue APIError, NetworkError
            # Fall through to the original API error below.
          end
        end

        if e.status_code == 404
          raise APIError.new("Conjugation page not found. The verb may not exist or language may not be supported.", e.status_code, e.response)
        elsif e.status_code == 403
          raise APIError.new("Conjugation access forbidden. The server is blocking requests (status: #{e.status_code}). URL: #{CONJUGATION_API_URL}", e.status_code, e.response)
        else
          raise APIError.new("Conjugation API error (status: #{e.status_code}). URL: #{CONJUGATION_API_URL}. Message: #{e.message}", e.status_code, e.response)
        end
      end
    end

    # Get conjugation for specific tense
    def get_conjugation_by_tense(verb, language, tense, options = {})
      full_result = get_conjugation(verb, language, options)
      return full_result unless full_result[:ok]

      tense_forms = full_result[:verb_forms].select do |form|
        form[:conjugation].downcase.include?(tense.to_s.downcase)
      end

      full_result.merge(
        requested_tense: tense,
        verb_forms: tense_forms,
        available_tenses: full_result[:verb_forms].map { |f| f[:conjugation] }.uniq
      )
    end

    # Get conjugation patterns and rules
    def get_conjugation_info(verb, language, options = {})
      result = get_conjugation(verb, language, options)
      return result unless result[:ok]

      # Analyze conjugation patterns
      patterns = analyze_conjugation_patterns(result[:verb_forms], verb, language)

      result.merge(
        conjugation_info: {
          verb_type: determine_verb_type(verb, language),
          irregular: patterns[:irregular],
          patterns: patterns[:patterns],
          stem: extract_verb_stem(verb, language),
          endings: patterns[:endings]
        }
      )
    end

    # Get verb forms for specific persons (I, you, he/she, etc.)
    def get_conjugation_by_person(verb, language, options = {})
      result = get_conjugation(verb, language, options)
      return result unless result[:ok]

      by_person = {}

      result[:verb_forms].each do |form|
        form[:verbs].each_with_index do |conjugated_verb, index|
          person_key = get_person_key(index, language)
          by_person[person_key] ||= {}
          by_person[person_key][form[:conjugation]] = conjugated_verb
        end
      end

      result.merge(
        by_person: by_person,
        persons: by_person.keys
      )
    end

    # Check if a verb is regular or irregular
    def check_verb_regularity(verb, language)
      result = get_conjugation(verb, language)
      return { ok: false, error: 'Conjugation failed' } unless result[:ok]

      verb_type = determine_verb_type(verb, language)
      patterns = analyze_conjugation_patterns(result[:verb_forms], verb, language)

      {
        ok: true,
        verb: verb,
        language: language,
        is_regular: !patterns[:irregular],
        verb_type: verb_type,
        irregularities: patterns[:irregularities] || [],
        confidence: patterns[:confidence] || 0.8
      }
    end

    private

    def conjugation_page_url(verb, normalized_lang)
      language_names = {
        'en' => 'english', 'fr' => 'french', 'es' => 'spanish', 'de' => 'german',
        'it' => 'italian', 'pt' => 'portuguese', 'ru' => 'russian',
        'ar' => 'arabic', 'he' => 'hebrew'
      }
      lang_name = language_names[normalized_lang]
      raise UnsupportedLanguageError, "Conjugation not supported for language: #{normalized_lang}" unless lang_name

      "#{CONJUGATION_URL}-#{lang_name}-verb-#{URI.encode_www_form_component(verb.to_s.strip)}.html"
    end

    def parse_conjugation_html_response(html_content, verb, language)
      html = html_content.to_s
      verb_forms = []

      group = nil
      raw_forms = []
      html.scan(%r{<h4>([^<]+)</h4>|<div class="blue-box-wrap"[^>]*mobile-title="([^"]+)"[^>]*>\s*<p>([^<]+)</p>(.*?)</ul>}m) do |heading, _mobile_title, tense, list_html|
        if heading
          group = heading.strip
          next
        end

        verbs = list_html.scan(%r{<li>(.*?)</li>}m).filter_map do |li_match|
          li = li_match[0].gsub(%r{<i class="graytxt">.*?</i>}m, '')
          text = li.gsub(/<[^>]+>/, '').gsub('&nbsp;', ' ').gsub(/\s+/, ' ').strip
          text.empty? ? nil : text
        end
        next if verbs.empty?

        raw_forms << { group: group, tense: tense.strip, verbs: verbs }
      end

      tense_counts = raw_forms.map { |f| f[:tense] }.tally
      used_titles = Hash.new(0)
      raw_forms.each do |form|
        title = form[:tense]
        title = "#{form[:group]} #{title}" if form[:group] && tense_counts[form[:tense]] > 1
        title = "#{title} (#{used_titles[title] + 1})" if used_titles[title].positive?
        used_titles[title] += 1

        verb_forms << {
          id: verb_forms.length,
          conjugation: title,
          verbs: form[:verbs]
        }
      end

      infinitive = verb
      if (title_match = html.match(%r{<title>\s*Conjugation\s+([^<|]+)}i))
        candidate = title_match[1].strip.split(/\s+/).first
        infinitive = candidate unless candidate.nil? || candidate.empty?
      end

      {
        ok: true,
        infinitive: infinitive,
        language: language,
        verb_forms: verb_forms,
        total_forms: verb_forms.length
      }
    end

    def parse_conjugation_response(response, verb, language)
      return { ok: false, error: 'Invalid response format' } unless response.is_a?(Hash)

      verb_forms = []

      # Parse conjugation data from different possible response formats
      if response['conjugations']
        response['conjugations'].each_with_index do |conjugation, index|
          tense_name = conjugation['tense'] || conjugation['name'] || 'Unknown'
          forms = conjugation['forms'] || conjugation['verbs'] || []

          verb_forms << {
            id: index + 1,
            conjugation: tense_name,
            verbs: forms.is_a?(Array) ? forms : [forms.to_s]
          }
        end
      elsif response['tenses']
        # Alternative response format
        response['tenses'].each_with_index do |tense_data, index|
          verb_forms << {
            id: index + 1,
            conjugation: tense_data['name'] || "Tense #{index + 1}",
            verbs: tense_data['forms'] || []
          }
        end
      elsif response['forms']
        # Simple forms format
        response['forms'].each_with_index do |(tense, forms), index|
          verb_forms << {
            id: index + 1,
            conjugation: tense.to_s,
            verbs: forms.is_a?(Array) ? forms : [forms.to_s]
          }
        end
      end

      # Extract infinitive if provided
      infinitive = response['infinitive'] || response['verb'] || verb

      {
        ok: true,
        infinitive: infinitive,
        verb_forms: verb_forms,
        language: language,
        total_forms: verb_forms.length
      }
    end

    def analyze_conjugation_patterns(verb_forms, base_verb, language = 'english')
      patterns = { irregular: false, patterns: [], endings: [], irregularities: [] }

      return patterns if verb_forms.empty?

      # Simple pattern analysis
      stem = extract_verb_stem(base_verb, language)

      verb_forms.each do |form|
        form[:verbs].each do |conjugated|
          next if conjugated.empty?

          matching_word = conjugated.split.find { |word| word.start_with?(stem) }

          # Check if the conjugated form follows regular patterns
          if matching_word.nil? && stem.length > 2
            patterns[:irregular] = true
            patterns[:irregularities] << {
              expected_stem: stem,
              actual_form: conjugated,
              tense: form[:conjugation]
            }
          end

          # Extract ending patterns
          if matching_word && matching_word.length > stem.length
            ending = matching_word[stem.length..-1]
            patterns[:endings] << ending unless patterns[:endings].include?(ending)
          end
        end
      end

      patterns[:confidence] = patterns[:irregular] ? 0.6 : 0.9
      patterns
    end

    def determine_verb_type(verb, language)
      # Basic verb type determination based on endings
      case normalize_language(language)
      when 'en', 'english'
        return 'regular' if verb.end_with?('ed') || verb.end_with?('ing')
        return 'irregular' if %w[be have do go].include?(verb.downcase)

        'regular'
      when 'es', 'spanish'
        return 'ar_verb' if verb.end_with?('ar')
        return 'er_verb' if verb.end_with?('er')
        return 'ir_verb' if verb.end_with?('ir')

        'unknown'
      when 'fr', 'french'
        return 'er_verb' if verb.end_with?('er')
        return 'ir_verb' if verb.end_with?('ir')
        return 're_verb' if verb.end_with?('re')

        'irregular'
      when 'de', 'german'
        return 'weak_verb' if verb.end_with?('en')
        return 'strong_verb' if verb.end_with?('en')

        'unknown'
      else
        'unknown'
      end
    end

    def extract_verb_stem(verb, language)
      # Basic stem extraction
      case normalize_language(language)
      when 'en', 'english'
        verb.chomp('ing').chomp('ed').chomp('s')
      when 'es', 'spanish'
        verb.chomp('ar').chomp('er').chomp('ir')
      when 'fr', 'french'
        verb.chomp('er').chomp('ir').chomp('re')
      when 'de', 'german'
        verb.chomp('en')
      else
        # Generic approach - remove common endings
        verb.chomp('ing').chomp('ed').chomp('er').chomp('en')
      end
    end

    def get_person_key(index, language)
      # Map conjugation index to person
      case normalize_language(language)
      when 'en', 'english'
        %w[I you he/she we you_plural they][index] || 'unknown'
      when 'es', 'spanish'
        %w[yo tú él/ella nosotros vosotros ellos/ellas][index] || 'unknown'
      when 'fr', 'french'
        %w[je tu il/elle nous vous ils/elles][index] || 'unknown'
      when 'de', 'german'
        %w[ich du er/sie wir ihr sie][index] || 'unknown'
      else
        "person_#{index + 1}"
      end
    end
  end
end
