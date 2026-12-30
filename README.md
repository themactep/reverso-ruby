# Reverso Ruby Gem

A comprehensive Ruby client for the Reverso.net API, providing access to translation, context examples, spell checking, synonyms, and verb conjugation services.

[![Gem Version](https://badge.fury.io/rb/reverso-ruby.svg)](https://badge.fury.io/rb/reverso-ruby)
[![Build Status](https://github.com/themactep/reverso-ruby/workflows/CI/badge.svg)](https://github.com/themactep/reverso-ruby/actions)
[![Coverage Status](https://coveralls.io/repos/github/themactep/reverso-ruby/badge.svg?branch=main)](https://coveralls.io/github/themactep/reverso-ruby?branch=main)

## Features

- **Context Translation**: Get translations with real-world usage examples
- **Text Translation**: Basic text translation between supported languages
- **Spell Check**: Grammar and spelling correction with suggestions
- **Synonyms**: Find synonyms and related words
- **Verb Conjugation**: Complete verb conjugation for multiple languages
- **Language Detection**: Automatic source language detection
- **Batch Operations**: Process multiple texts efficiently
- **Comprehensive Error Handling**: Detailed error types and messages
- **Rate Limiting**: Built-in respect for API rate limits
- **Resilient Fallbacks**: Cloudflare `curl` transport fallback, HTML fallbacks for conjugation/synonyms, and Datamuse fallback for English synonyms

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'reverso-ruby'
```

And then execute:

    $ bundle install

Or install it yourself as:

    $ gem install reverso-ruby

## Quick Start

```ruby
require 'reverso'

# Create a client
client = Reverso.new

# Get translation with context examples
result = client.get_context("Hello world", "english", "french")
puts result[:translations]  # => ["Bonjour le monde", "Salut le monde"]
puts result[:examples].first[:source]  # => "Hello world"
puts result[:examples].first[:target]  # => "Bonjour le monde"

# Check spelling and grammar
spell_result = client.get_spell_check("Teh quick brown fox", "english")
puts spell_result[:corrections].first[:text]  # => "Teh"
puts spell_result[:corrections].first[:suggestions].first[:text]  # => "The"

# Find synonyms
synonyms = client.get_synonyms("beautiful", "english")
puts synonyms[:synonyms].map { |s| s[:synonym] }  # => ["lovely", "gorgeous", "stunning"]

# Conjugate verbs
conjugation = client.get_conjugation("go", "english")
conjugation[:verb_forms].each do |form|
  puts "#{form[:conjugation]}: #{form[:verbs].join(', ')}"
end
```

## Supported Languages

The gem supports 25+ languages including:

- **English** (en)
- **French** (fr) 
- **Spanish** (es)
- **German** (de)
- **Italian** (it)
- **Russian** (ru)
- **Chinese** (zh)
- **Japanese** (ja)
- **Arabic** (ar)
- **Portuguese** (pt)
- And many more...

You can use either language names (`"english"`) or ISO codes (`"en"`).

## API Reference

### Context Translation

Get translations with real-world usage examples:

```ruby
# Basic usage
result = client.get_context("meet me halfway", "english", "french")

# With options
result = client.get_context("example", "english", "spanish", {
  page: 2,           # Get specific page of results
  target_text: "",   # Pre-fill target text
  mode: 0           # Search mode
})

# Get all available examples (multiple pages)
all_examples = client.get_all_context_examples("hello", "english", "french", max_pages: 5)
```

**Response format:**
```ruby
{
  ok: true,
  text: "hello",
  source: "english", 
  target: "french",
  translations: ["bonjour", "salut"],
  examples: [
    {
      id: 1,
      source: "Hello world",
      target: "Bonjour le monde",
      source_highlighted: ["Hello"],
      target_highlighted: ["Bonjour"]
    }
  ],
  total_pages: 3
}
```

### Text Translation

Basic text translation with language detection:

```ruby
# Simple translation
result = client.get_translation("How are you?", "english", "spanish")

# With automatic language detection
result = client.get_translation_with_detection("Bonjour", "english")

# Batch translation
texts = ["Hello", "Goodbye", "Thank you"]
batch_result = client.get_batch_translation(texts, "english", "french")
```

### Spell Check

Grammar and spelling correction:

```ruby
# Full spell check (grammar + spelling)
result = client.get_spell_check("Teh quick brown fox jumps over teh lazy dog", "english")

# Spelling only
result = client.get_spelling_only("Teh quick brown fox", "english")

# Grammar only  
result = client.get_grammar_only("I are happy", "english")

# Apply corrections automatically
corrected = client.apply_corrections("Teh quick brown fox", "english")
puts corrected[:corrected_text]  # => "The quick brown fox"

# Get text statistics
stats = client.get_text_stats("Your text here", "english")
puts stats[:stats][:error_rate]  # => 12.5 (percentage)
```

### Synonyms

Find synonyms and related words:

```ruby
# Basic synonyms
result = client.get_synonyms("beautiful", "english")

# Synonyms grouped by part of speech
result = client.get_synonyms_by_pos("run", "english")

# Get antonyms (opposites)
antonyms = client.get_antonyms("hot", "english")

# Get all related words
related = client.get_related_words("example", "english")

# Search with similarity scoring
similar = client.search_similar_words("example", "english")
```

### Verb Conjugation

Complete verb conjugation:

```ruby
# Full conjugation
result = client.get_conjugation("hablar", "spanish")

# Specific tense
present = client.get_conjugation_by_tense("go", "english", "present")

# Organized by grammatical person
by_person = client.get_conjugation_by_person("être", "french")

# Check if verb is regular/irregular
regularity = client.check_verb_regularity("go", "english")
puts regularity[:is_regular]  # => false

# Get conjugation analysis
info = client.get_conjugation_info("hablar", "spanish")
puts info[:conjugation_info][:verb_type]  # => "ar_verb"
```

## Configuration

### Client Options

```ruby
# Custom timeout and headers
client = Reverso.new(
  timeout: 60,  # Request timeout in seconds
  headers: {
    "User-Agent" => "MyApp/1.0",
    "Accept-Language" => "en-US"
  }
)
```

### Transport and Fallbacks

- The primary HTTP transport is `Net::HTTP`. Responses are automatically decompressed (the client does not override `Accept-Encoding`).
- Reverso sometimes returns a Cloudflare challenge (`403` with `cf-mitigated: challenge`) to Net::HTTP. In that case the client retries through the `curl` CLI with the same headers and body, when `curl` is available on `PATH`. If `curl` is unavailable or also blocked, the original `APIError` is raised.
- Conjugation and synonyms try the Reverso JSON APIs first, then fall back to the corresponding Reverso HTML pages. Conjugation supports localized tense names; synonyms are grouped by part of speech when available.
- If Reverso's synonyms page is unavailable for English, the client falls back to Datamuse. Results from that fallback include `fallback_provider: 'datamuse'`.
- Unit tests use WebMock stubs and do not make live requests.

### Error Handling

The gem provides comprehensive error handling:

```ruby
begin
  result = client.get_context("test", "english", "french")
rescue Reverso::UnsupportedLanguageError => e
  puts "Language not supported: #{e.message}"
rescue Reverso::RateLimitError => e
  puts "Rate limited. Status: #{e.status_code}"
  sleep(60)  # Wait before retrying
rescue Reverso::NetworkError => e
  puts "Network error: #{e.message}"
rescue Reverso::APIError => e
  puts "API error #{e.status_code}: #{e.message}"
rescue Reverso::Error => e
  puts "General Reverso error: #{e.message}"
end
```

**Error Types:**
- `Reverso::NetworkError` - Network connectivity issues
- `Reverso::APIError` - API server errors (4xx, 5xx)
- `Reverso::RateLimitError` - Rate limiting (429)
- `Reverso::ServiceUnavailableError` - Service unavailable (5xx)
- `Reverso::ParseError` - Response parsing errors
- `Reverso::UnsupportedLanguageError` - Invalid language codes
- `Reverso::InvalidParameterError` - Invalid parameters

## Advanced Usage

### Language Detection

```ruby
# The gem includes basic script-based language detection
text = "Привет мир"
result = client.get_translation_with_detection(text, "english")
puts result[:detected_language]  # => "russian"

# Supported detection patterns:
# - Cyrillic script → Russian
# - Chinese characters → Chinese  
# - Hiragana/Katakana → Japanese
# - Hangul → Korean
# - Arabic script → Arabic
# - Hebrew script → Hebrew
# - Greek script → Greek
# - Thai script → Thai
# - Latin script → English (default)
```

### Batch Processing

```ruby
# Process multiple texts with error handling
texts = ["Hello", "Invalid text", "Goodbye"]
results = client.get_batch_translation(texts, "english", "french", delay: 0.2)

puts "Successful: #{results[:successful]}"
puts "Failed: #{results[:failed]}"

results[:results].each do |result|
  if result[:ok]
    puts "#{result[:original_text]} → #{result[:translations].first}"
  else
    puts "Failed: #{result[:original_text]} (#{result[:error]})"
  end
end
```

### Custom Request Options

```ruby
# Spell check with custom options
result = client.get_spell_check("text", "english", {
  auto_replace: true,      # Apply corrections automatically
  check_grammar: true,     # Check grammar (default: true)
  check_spelling: true,    # Check spelling (default: true) 
  check_style: false,      # Check style (default: false)
  interface_lang: "fr"     # Interface language for suggestions
})

# Synonyms with filters
synonyms = client.get_synonyms("run", "english", {
  part_of_speech: "verb",  # Filter by POS
  register: "formal",      # Formal/informal register
  domain: "sports"         # Domain-specific terms
})

# Conjugation options
conjugation = client.get_conjugation("hablar", "spanish", {
  all_forms: true,         # Get all forms (default: true)
  pronominal: false,       # Include pronominal forms
  model: "regular"         # Specific conjugation model
})
```

## Development

After checking out the repo, run `bundle install` to install dependencies. Then, run `bundle exec rspec` or `bundle exec rake spec` to run the tests.

To install this gem onto your local machine, run `bundle exec rake install`. To run the live examples:

```bash
bundle exec ruby examples/basic_usage.rb
bundle exec ruby examples/advanced_usage.rb
```

The examples make live network requests. Installing `curl` on the host enables the Cloudflare transport fallback.

### Running Tests

```bash
# Run all tests
bundle exec rspec

# Run with coverage
bundle exec rspec --format documentation

# Run specific test file
bundle exec rspec spec/reverso/context_spec.rb

# Run with VCR cassettes (records real API calls)
VCR_RECORD_MODE=once bundle exec rspec
```

### Code Quality

```bash
# Run RuboCop
bundle exec rubocop

# Auto-fix issues
bundle exec rubocop -a

# Generate documentation
bundle exec yard doc
```

## API Status

The gem connects to Reverso services with the following current status:

- ✅ **Context translation** - Working live; POST JSON API with Cloudflare `curl` fallback.
- ✅ **Basic translation** - Working live; POST JSON API with Cloudflare `curl` fallback.
- ✅ **Spell check** - Working live; supports documented options and current response fields.
- ✅ **Synonyms** - Reverso JSON endpoint returns 404 live; falls back to Reverso HTML pages with part-of-speech grouping, then Datamuse for English if needed.
- ✅ **Conjugation** - Reverso JSON endpoint returns 404 live; falls back to localized Reverso conjugation HTML pages.
- ✅ **Language detection** - Script-based detection (Latin script defaults to English).
- ✅ **Batch translation** - Working live with per-item error handling and delays.

**Note**: These are unofficial Reverso services subject to change, rate limits, and Cloudflare challenges. The gem handles the known cases with fallbacks, but production use should include caching, rate limiting, and graceful `Reverso::APIError` handling. Both live example scripts complete successfully in the current environment.

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/themactep/reverso-ruby.

1. Fork it
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create a new Pull Request

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Disclaimer

This gem is not officially affiliated with Reverso. It provides an unofficial interface to Reverso's services. Please respect Reverso's terms of service and rate limits when using this gem.

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for version history and changes.
