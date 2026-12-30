# Agent Handoff Document - Reverso Ruby Gem

## Workspace

- **Path**: `/home/paul/www/gems`
- **Gem**: `reverso` (`Reverso::VERSION = 0.1.0`)
- **Requirement**: Ruby `>= 2.7.0`; verified on Ruby `4.0.10`
- **Purpose**: Ruby client for Reverso.net translation, context, spell check, synonyms, and conjugation services.

## Current Status

- **Test suite**: `129 examples, 0 failures` (`bundle exec rspec`)
- **Live examples**: both `examples/basic_usage.rb` and `examples/advanced_usage.rb` complete successfully against live Reverso in the current environment.
- **Deprecation check**: `ruby -w` loads the gem without warnings; VCR updated to `6.4.1` for Ruby 4 compatibility.
- **Dependencies**:
  - Runtime: `json ~> 2.0`, `net-http ~> 0.3`
  - Development: `rspec`, `rubocop`, `vcr ~> 6.4`, `webmock`, `yard`
  - Optional external binary: `curl` on `PATH` for Cloudflare-fallback requests.

## Implemented Behavior

### Transport (`lib/reverso/client.rb`)
- Primary transport is `Net::HTTP`; WebMock/VCR specs intercept it normally.
- Requests do **not** set `Accept-Encoding` manually, allowing Net::HTTP to negotiate and decompress gzip responses automatically.
- If Reverso responds with HTTP `403` and `cf-mitigated: challenge`, `Client#perform_request` retries the request through the `curl` CLI (`--compressed`) using the same headers and JSON body.
- If `curl` is unavailable or fails, the original Net::HTTP response is handled normally (raise `APIError`).
- Empty language values raise `InvalidParameterError`; unsupported non-empty languages raise `UnsupportedLanguageError`.

### Feature Modules
- **Context / Translation** (`context.rb`, `translation.rb`): POST JSON APIs; confirmed working live through the curl fallback when Net::HTTP is challenged.
- **Spell Check** (`spell_check.rb`): POST JSON API with documented options (`auto_replace`, `check_grammar`, `check_spelling`, `check_style`, `interface_lang`, `is_html`, `get_correction_details`). Parses current Reverso fields (`mistakeText`, `correctionText`, `longDescription`) and handles inclusive and exclusive correction end offsets in `apply_corrections`.
- **Conjugation** (`conjugation.rb`): tries the JSON POST API first; on `403`/`404` falls back to the localized Reverso conjugation HTML page (`conjugator.reverso.net/conjugation-<language>-verb-<verb>.html`). The HTML parser handles localized tense names and compound auxiliary forms. Regular/irregular analysis is language-aware.
- **Synonyms** (`synonyms.rb`): tries the JSON POST API first; on failure falls back to scraping the Reverso synonyms HTML page with part-of-speech grouping; if that is unavailable, English requests fall back to Datamuse (`api.datamuse.com`, with part-of-speech metadata). Datamuse results include `fallback_provider: 'datamuse'`.

## Known Limitations / Gotchas

- The Reverso JSON endpoints `POST https://synonyms.reverso.net/api/v1/synonyms` and `POST https://conjugator.reverso.net/api/v1/conjugate` currently return `404` live. Unit specs assert the documented POST contract, and the runtime falls back to HTML pages. Do not remove the JSON primary path without updating specs and README.
- Cloudflare challenges Net::HTTP's TLS/HTTP fingerprint on dynamic Reverso endpoints. The curl fallback mitigates this when `curl` is installed; without `curl`, or if curl is also challenged, calls raise `APIError`.
- Datamuse synonyms fallback is English-only; other languages rely on Reverso's HTML page when available.
- Both example scripts make live network requests; unit tests use WebMock stubs and require no network.
- This workspace is not a Git repository. `reverso.gemspec` uses `git ls-files` for `spec.files`, so `bundle exec rake build` produces an empty package until the gem is built from a Git checkout or `spec.files` is made Git-independent.
- `rubocop` still reports pre-existing style/metrics offenses; tests and runtime behavior are unaffected.

## Verification Commands

```bash
cd /home/paul/www/gems
bundle exec rspec
bundle exec ruby examples/basic_usage.rb
bundle exec ruby examples/advanced_usage.rb
RUBYOPT="-W:deprecated -w" bundle exec ruby -Ilib -e 'require "reverso"; Reverso.new'
```

## Recent Session Changes

1. Updated VCR to `6.4.1` (`vcr ~> 6.4`) for Ruby 4 / removed CGI dependency issue; removed duplicate Gemfile dev dependencies that triggered a Bundler override warning.
2. Restored documented JSON POST request paths/options for synonyms, conjugation, and spell check.
3. Fixed gzip handling and spell-check response parsing/offset handling.
4. Added Cloudflare challenge detection and curl fallback.
5. Added conjugation/synonyms HTML fallbacks and Datamuse English synonyms fallback.
6. Fixed example expectations and invalid-language validation bug.
7. Updated `CHANGELOG.md`, `README.md`, `PROJECT_STATUS.md`, `RAILS_INTEGRATION_GUIDE.md`, and `DICTIONARY_SOLUTION.md`.

## Suggested Next Steps

- Add focused specs for the curl fallback and HTML/Datamuse fallback paths (stub `Open3.capture3` / Datamuse via WebMock).
- Make `reverso.gemspec` file list Git-independent so builds work outside a Git checkout.
- Add CI matrix coverage for supported Ruby versions (2.7 through 4.0).
- Consider optional configuration for disabling external fallbacks (`curl`, Datamuse) in restricted environments.
