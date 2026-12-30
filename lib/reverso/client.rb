# frozen_string_literal: true

require 'net/http'
require 'json'
require 'uri'
require 'open3'
require_relative 'constants'
require_relative 'context'
require_relative 'translation'
require_relative 'spell_check'
require_relative 'synonyms'
require_relative 'conjugation'

module Reverso
  # Main client class for interacting with Reverso API
  class Client
    include Constants
    include Context
    include Translation
    include SpellCheck
    include Synonyms
    include Conjugation

    attr_reader :timeout, :headers

    def initialize(timeout: 30, headers: {})
      @timeout = timeout
      @headers = DEFAULT_HEADERS.merge(headers)
    end

    private

    CurlResponse = Struct.new(:code, :body, :message)
    CURL_STATUS_MARKER = "\n__REVERSO_STATUS__"

    def post_request(url, data)
      response = perform_request(:post, url, @headers, data.to_json)
      handle_response(response)
    rescue Net::ReadTimeout, Net::OpenTimeout => e
      raise NetworkError, "Request timed out: #{e.message}"
    rescue NetworkError, APIError, RateLimitError, ServiceUnavailableError, ParseError => e
      # Re-raise specific API errors without wrapping
      raise e
    rescue StandardError => e
      raise NetworkError, "Network error: #{e.message}"
    end

    def get_request(url)
      html_headers = @headers.merge({
        'Accept' => 'text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8',
        'Content-Type' => 'text/html; charset=UTF-8'
      })

      response = perform_request(:get, url, html_headers)
      handle_response_html(response)
    rescue Net::ReadTimeout, Net::OpenTimeout => e
      raise NetworkError, "Request timed out: #{e.message}"
    rescue NetworkError, APIError, RateLimitError, ServiceUnavailableError, ParseError => e
      # Re-raise specific API errors without wrapping
      raise e
    rescue StandardError => e
      raise NetworkError, "Network error: #{e.message}"
    end

    def perform_request(method, url, headers, body = nil)
      uri = URI(url)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.read_timeout = @timeout
      http.open_timeout = @timeout

      request = method == :post ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
      headers.each { |key, value| request[key] = value }
      request.body = body if body

      response = http.request(request)
      return response unless cloudflare_challenge?(response)

      curl_response = curl_request(method, url, headers, body)
      curl_response || response
    end

    def cloudflare_challenge?(response)
      response.code.to_i == 403 && response['cf-mitigated'].to_s.downcase == 'challenge'
    rescue StandardError
      false
    end

    # Net::HTTP is challenged by Cloudflare on some Reverso endpoints. Curl's
    # TLS fingerprint is accepted, so use it as a fallback when available.
    def curl_request(method, url, headers, body = nil)
      return nil if @curl_available == false

      args = ['curl', '-sS', '--compressed', '--connect-timeout', @timeout.to_s,
              '--max-time', @timeout.to_s, '-X', method.to_s.upcase, url]

      headers.each do |key, value|
        next if key.to_s.downcase == 'accept-encoding'

        args << '-H' << "#{key}: #{value}"
      end

      if body
        args << '--data-binary' << '@-'
      end
      args << '--write-out' << "#{CURL_STATUS_MARKER}%{http_code}"

      stdout, _stderr, status = Open3.capture3(*args, stdin_data: body.to_s)
      unless status.success?
        if status.exitstatus == 28
          raise NetworkError, 'Request timed out: curl operation timed out'
        end

        return nil
      end

      @curl_available = true
      response_body, marker, code = stdout.rpartition(CURL_STATUS_MARKER)
      return nil if marker.empty?

      code = code.strip
      CurlResponse.new(code, response_body, status_message(code))
    rescue Errno::ENOENT
      @curl_available = false
      nil
    end

    def status_message(code)
      {
        '200' => 'OK', '400' => 'Bad Request', '403' => 'Forbidden',
        '404' => 'Not Found', '429' => 'Too Many Requests',
        '500' => 'Internal Server Error', '502' => 'Bad Gateway',
        '503' => 'Service Unavailable'
      }.fetch(code, "HTTP #{code}")
    end

    def handle_response(response)
      case response.code.to_i
      when 200..299
        begin
          JSON.parse(response.body)
        rescue JSON::ParserError => e
          raise ParseError, "Failed to parse response: #{e.message}"
        end
      when 429
        raise RateLimitError.new('Rate limit exceeded', response.code.to_i, response)
      when 500..599
        raise ServiceUnavailableError.new('Service unavailable', response.code.to_i, response)
      else
        raise APIError.new("API error: #{response.message}", response.code.to_i, response)
      end
    end

    def handle_response_html(response)
      case response.code.to_i
      when 200..299
        response.body
      when 429
        raise RateLimitError.new('Rate limit exceeded', response.code.to_i, response)
      when 500..599
        raise ServiceUnavailableError.new('Service unavailable', response.code.to_i, response)
      else
        raise APIError.new("API error: #{response.message}", response.code.to_i, response)
      end
    end

    def validate_language!(language)
      if language.nil? || language.to_s.strip.empty?
        raise InvalidParameterError, 'Language cannot be empty'
      end

      normalized = normalize_language(language)
      return if SUPPORTED_LANGUAGES.value?(normalized) || SUPPORTED_LANGUAGES.key?(language.to_s.downcase)

      raise UnsupportedLanguageError, "Unsupported language: #{language}"
    end

    def normalize_language(language)
      lang_str = language.to_s.downcase
      SUPPORTED_LANGUAGES[lang_str] || lang_str
    end

    def strip_html_tags(html_string)
      return '' unless html_string

      html_string.gsub(/<[^>]*>/, '').strip
    end
  end
end
