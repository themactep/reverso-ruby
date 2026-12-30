# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-30

### Changed
- Renamed the gem to `reverso-ruby` to avoid the existing `reverso` gem name on RubyGems
- Updated the VCR development dependency to 6.4 for Ruby 4.0 compatibility
- Removed duplicate development dependency declarations from the Gemfile
- Added a curl-based fallback for Cloudflare-challenged requests
- Added HTML and Datamuse fallbacks when Reverso synonyms endpoints are unavailable
- Updated handoff, status, README, and Rails integration documentation for current behavior

### Fixed
- Fixed gzip response decoding by letting Net::HTTP negotiate and decompress responses
- Restored the documented POST API paths and request options for synonyms and conjugation
- Fixed spell-check parsing for current Reverso response fields and inclusive correction offsets
- Improved conjugation HTML parsing and regular/irregular verb analysis
- Raise InvalidParameterError for empty language values

## [0.1.0] - 2025-01-07

### Added
- Initial release of the Reverso Ruby gem
- Context translation API with usage examples
- Text translation with language detection
- Spell check and grammar correction
- Synonyms and antonyms lookup
- Verb conjugation for multiple languages
- Comprehensive error handling with specific error types
- Batch processing capabilities
- Language detection for common scripts
- Rate limiting respect with automatic delays
- Full test suite with RSpec and WebMock
- VCR integration for HTTP interaction recording
- Comprehensive documentation and examples

### Features
- **Context API**: Get translations with real-world usage examples
- **Translation API**: Basic text translation with fallback mechanisms
- **Spell Check API**: Grammar and spelling correction with suggestions
- **Synonyms API**: Find synonyms, antonyms, and related words
- **Conjugation API**: Complete verb conjugation analysis
- **Language Support**: 25+ languages including major European, Asian, and Middle Eastern languages
- **Error Handling**: Specific error types for different failure scenarios
- **Batch Operations**: Process multiple texts efficiently
- **Language Detection**: Automatic detection of source language
- **Customization**: Configurable timeouts, headers, and API options

### Technical Details
- Ruby 2.7+ compatibility
- Net::HTTP for HTTP requests (no external dependencies)
- JSON parsing with comprehensive error handling
- Modular architecture with separate concerns
- Comprehensive test coverage
- RuboCop compliance
- YARD documentation support

### Supported Languages
- Arabic (ar)
- Chinese (zh)
- Czech (cs)
- Danish (da)
- Dutch (nl)
- English (en)
- French (fr)
- German (de)
- Greek (el)
- Hebrew (he)
- Hindi (hi)
- Hungarian (hu)
- Italian (it)
- Japanese (ja)
- Korean (ko)
- Polish (pl)
- Portuguese (pt)
- Romanian (ro)
- Russian (ru)
- Slovak (sk)
- Spanish (es)
- Swedish (sv)
- Thai (th)
- Turkish (tr)
- Ukrainian (uk)

### API Endpoints
- Context: `https://context.reverso.net/bst-query-service`
- Translation: `https://api.reverso.net/translate/v1/translation`
- Spell Check: `https://orthographe.reverso.net/api/v1/Spelling`
- Synonyms: `https://synonyms.reverso.net/api/v1/synonyms`
- Conjugation: `https://conjugator.reverso.net/api/v1/conjugate`

[Unreleased]: https://github.com/themactep/reverso-ruby/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/themactep/reverso-ruby/releases/tag/v0.1.0
