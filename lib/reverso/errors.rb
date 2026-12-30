# frozen_string_literal: true

module Reverso
  # Base error class for all Reverso-related errors
  class Error < StandardError
    attr_reader :response

    def initialize(message = nil, response = nil)
      super(message)
      @response = response
    end
  end

  # Raised when the API request fails due to network issues
  class NetworkError < Error; end

  # Raised when the API returns an error response
  class APIError < Error
    attr_reader :status_code

    def initialize(message = nil, status_code = nil, response = nil)
      super(message, response)
      @status_code = status_code
    end
  end

  # Raised when the API response cannot be parsed
  class ParseError < Error; end

  # Raised when invalid parameters are provided
  class InvalidParameterError < Error; end

  # Raised when the requested language is not supported
  class UnsupportedLanguageError < InvalidParameterError; end

  # Raised when rate limiting occurs
  class RateLimitError < APIError; end

  # Raised when the service is temporarily unavailable
  class ServiceUnavailableError < APIError; end
end
