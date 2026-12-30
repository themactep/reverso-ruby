# frozen_string_literal: true

module Reverso
  # Shared constants for all Reverso modules
  module Constants
    BASE_URL = 'https://context.reverso.net'
    QUERY_SERVICE_URL = "#{BASE_URL}/bst-query-service"
    TRANSLATION_URL = 'https://www.reverso.net/text-translation'
    TRANSLATION_API_URL = 'https://api.reverso.net/translate/v1/translation'

    # Note: The following endpoints may require authentication or may not be publicly available
    # They are based on reverse engineering and may return 400/404 errors
    SPELL_CHECK_URL = 'https://orthographe.reverso.net/api/v1/Spelling'
    SPELL_CHECK_API_URL = 'https://orthographe.reverso.net/api/v1/Spelling'
    SYNONYMS_URL = 'https://synonyms.reverso.net/synonym'
    SYNONYMS_API_URL = 'https://synonyms.reverso.net/api/v1/synonyms'
    CONJUGATION_URL = 'https://conjugator.reverso.net/conjugation'
    CONJUGATION_API_URL = 'https://conjugator.reverso.net/api/v1/conjugate'

    DEFAULT_HEADERS = {
      'User-Agent' => 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36',
      'Content-Type' => 'application/json; charset=UTF-8',
      'Accept' => 'application/json',
      'Accept-Language' => 'en-US,en;q=0.9',
      'Connection' => 'keep-alive',
      'Upgrade-Insecure-Requests' => '1'
    }.freeze

    SUPPORTED_LANGUAGES = {
      'arabic' => 'ar',
      'chinese' => 'zh',
      'czech' => 'cs',
      'danish' => 'da',
      'dutch' => 'nl',
      'english' => 'en',
      'french' => 'fr',
      'german' => 'de',
      'greek' => 'el',
      'hebrew' => 'he',
      'hindi' => 'hi',
      'hungarian' => 'hu',
      'italian' => 'it',
      'japanese' => 'ja',
      'korean' => 'ko',
      'polish' => 'pl',
      'portuguese' => 'pt',
      'romanian' => 'ro',
      'russian' => 'ru',
      'slovak' => 'sk',
      'spanish' => 'es',
      'swedish' => 'sv',
      'thai' => 'th',
      'turkish' => 'tr',
      'ukrainian' => 'uk'
    }.freeze
  end
end
