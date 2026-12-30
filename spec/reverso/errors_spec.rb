# frozen_string_literal: true

RSpec.describe Reverso::Error do
  describe 'base error class' do
    it 'can be instantiated with message and response' do
      response = { 'error' => 'test error' }
      error = described_class.new('Test message', response)

      expect(error.message).to eq('Test message')
      expect(error.response).to eq(response)
    end

    it 'can be instantiated with just message' do
      error = described_class.new('Test message')

      expect(error.message).to eq('Test message')
      expect(error.response).to be_nil
    end

    it 'inherits from StandardError' do
      expect(described_class.ancestors).to include(StandardError)
    end
  end
end

RSpec.describe Reverso::NetworkError do
  it 'inherits from Reverso::Error' do
    expect(described_class.ancestors).to include(Reverso::Error)
  end

  it 'can be raised and caught' do
    expect do
      raise described_class, 'Network timeout'
    end.to raise_error(described_class, 'Network timeout')
  end
end

RSpec.describe Reverso::APIError do
  it 'inherits from Reverso::Error' do
    expect(described_class.ancestors).to include(Reverso::Error)
  end

  it 'stores status code' do
    response = { 'error' => 'API error' }
    error = described_class.new('API failed', 500, response)

    expect(error.message).to eq('API failed')
    expect(error.status_code).to eq(500)
    expect(error.response).to eq(response)
  end

  it 'can be instantiated without status code' do
    error = described_class.new('API failed')

    expect(error.message).to eq('API failed')
    expect(error.status_code).to be_nil
  end
end

RSpec.describe Reverso::ParseError do
  it 'inherits from Reverso::Error' do
    expect(described_class.ancestors).to include(Reverso::Error)
  end

  it 'can be raised for JSON parsing errors' do
    expect do
      raise described_class, 'Invalid JSON response'
    end.to raise_error(described_class, 'Invalid JSON response')
  end
end

RSpec.describe Reverso::InvalidParameterError do
  it 'inherits from Reverso::Error' do
    expect(described_class.ancestors).to include(Reverso::Error)
  end

  it 'can be raised for invalid parameters' do
    expect do
      raise described_class, 'Invalid parameter value'
    end.to raise_error(described_class, 'Invalid parameter value')
  end
end

RSpec.describe Reverso::UnsupportedLanguageError do
  it 'inherits from Reverso::InvalidParameterError' do
    expect(described_class.ancestors).to include(Reverso::InvalidParameterError)
  end

  it 'can be raised for unsupported languages' do
    expect do
      raise described_class, "Language 'klingon' is not supported"
    end.to raise_error(described_class, "Language 'klingon' is not supported")
  end
end

RSpec.describe Reverso::RateLimitError do
  it 'inherits from Reverso::APIError' do
    expect(described_class.ancestors).to include(Reverso::APIError)
  end

  it 'can be raised for rate limiting' do
    expect do
      raise described_class.new('Rate limit exceeded', 429)
    end.to raise_error(described_class) do |error|
      expect(error.message).to eq('Rate limit exceeded')
      expect(error.status_code).to eq(429)
    end
  end
end

RSpec.describe Reverso::ServiceUnavailableError do
  it 'inherits from Reverso::APIError' do
    expect(described_class.ancestors).to include(Reverso::APIError)
  end

  it 'can be raised for service unavailability' do
    expect do
      raise described_class.new('Service temporarily unavailable', 503)
    end.to raise_error(described_class) do |error|
      expect(error.message).to eq('Service temporarily unavailable')
      expect(error.status_code).to eq(503)
    end
  end
end

RSpec.describe 'Error hierarchy' do
  it 'maintains proper inheritance chain' do
    # All errors should inherit from Reverso::Error
    [
      Reverso::NetworkError,
      Reverso::APIError,
      Reverso::ParseError,
      Reverso::InvalidParameterError,
      Reverso::UnsupportedLanguageError,
      Reverso::RateLimitError,
      Reverso::ServiceUnavailableError
    ].each do |error_class|
      expect(error_class.ancestors).to include(Reverso::Error)
    end

    # Specific inheritance relationships
    expect(Reverso::UnsupportedLanguageError.ancestors).to include(Reverso::InvalidParameterError)
    expect(Reverso::RateLimitError.ancestors).to include(Reverso::APIError)
    expect(Reverso::ServiceUnavailableError.ancestors).to include(Reverso::APIError)
  end

  it 'allows catching all Reverso errors' do
    expect do
      raise Reverso::NetworkError, 'Network error'
    end.to raise_error(Reverso::Error)

    expect do
      raise Reverso::UnsupportedLanguageError, 'Language error'
    end.to raise_error(Reverso::Error)
  end

  it 'allows catching specific error types' do
    expect do
      raise Reverso::RateLimitError.new('Rate limited', 429)
    end.to raise_error(Reverso::APIError)

    expect do
      raise Reverso::UnsupportedLanguageError, 'Bad language'
    end.to raise_error(Reverso::InvalidParameterError)
  end
end
