# Multi-Variant Dictionary Solution for Rails

## PROBLEM ANALYSIS
- **NEED**: Multiple translation variants with contexts (лук → bow/onion/look)
- **REVERSO STATUS**: Cloudflare challenges Net::HTTP (403); the gem now mitigates this with a curl fallback and HTML/Datamuse fallbacks, but unofficial Reverso APIs remain rate-limited and subject to change
- **SOLUTION**: Multi-provider dictionary service with fallbacks

## PRIMARY SOLUTION: Alternative Dictionary APIs

### 1. Wiktionary API (Free, Reliable)
```ruby
# app/services/wiktionary_service.rb
class WiktionaryService
  BASE_URL = 'https://en.wiktionary.org/api/rest_v1'
  
  def get_translations(word, source_lang, target_lang)
    # Get word definition and translations from Wiktionary
    url = "#{BASE_URL}/page/definition/#{URI.encode_www_form_component(word)}"
    
    response = Net::HTTP.get_response(URI(url))
    return { ok: false, error: 'API error' } unless response.code == '200'
    
    data = JSON.parse(response.body)
    parse_wiktionary_response(data, word, source_lang, target_lang)
  rescue => e
    { ok: false, error: e.message }
  end
  
  private
  
  def parse_wiktionary_response(data, word, source_lang, target_lang)
    translations = []
    contexts = []
    
    data.dig('definitions')&.each do |definition|
      # Extract translations and contexts from definition
      if definition['text']&.include?('translation')
        # Parse translation variants
        variants = extract_translation_variants(definition['text'])
        translations.concat(variants)
      end
      
      # Extract usage examples
      if definition['examples']
        definition['examples'].each do |example|
          contexts << {
            source: example['text'],
            target: translate_example(example['text'], source_lang, target_lang),
            meaning: definition['partOfSpeech']
          }
        end
      end
    end
    
    {
      ok: true,
      word: word,
      source_lang: source_lang,
      target_lang: target_lang,
      translations: translations.uniq,
      contexts: contexts,
      provider: 'wiktionary'
    }
  end
end
```

### 2. MyMemory Translation API (Free, 10k requests/day)
```ruby
# app/services/mymemory_service.rb
class MymemoryService
  BASE_URL = 'https://api.mymemory.translated.net'
  
  def get_translations(word, source_lang, target_lang)
    # Convert language codes
    source_code = convert_language_code(source_lang)
    target_code = convert_language_code(target_lang)
    
    url = "#{BASE_URL}/get?q=#{URI.encode_www_form_component(word)}&langpair=#{source_code}|#{target_code}"
    
    response = Net::HTTP.get_response(URI(url))
    return { ok: false, error: 'API error' } unless response.code == '200'
    
    data = JSON.parse(response.body)
    parse_mymemory_response(data, word, source_lang, target_lang)
  rescue => e
    { ok: false, error: e.message }
  end
  
  private
  
  def parse_mymemory_response(data, word, source_lang, target_lang)
    translations = []
    contexts = []
    
    # Main translation
    if data['responseData'] && data['responseData']['translatedText']
      translations << data['responseData']['translatedText']
    end
    
    # Alternative translations from matches
    data['matches']&.each do |match|
      translations << match['translation'] if match['translation']
      
      contexts << {
        source: match['segment'],
        target: match['translation'],
        quality: match['quality'],
        subject: match['subject']
      } if match['segment'] && match['translation']
    end
    
    {
      ok: true,
      word: word,
      source_lang: source_lang,
      target_lang: target_lang,
      translations: translations.uniq,
      contexts: contexts,
      provider: 'mymemory'
    }
  end
  
  def convert_language_code(lang)
    codes = {
      'russian' => 'ru',
      'english' => 'en',
      'french' => 'fr',
      'german' => 'de',
      'spanish' => 'es',
      'italian' => 'it'
    }
    codes[lang.downcase] || lang
  end
end
```

### 3. Linguee API (Scraping-based, Rich Context)
```ruby
# app/services/linguee_service.rb
class LingueeService
  BASE_URL = 'https://www.linguee.com'
  
  def get_translations(word, source_lang, target_lang)
    # Build Linguee URL
    lang_pair = "#{convert_lang_code(source_lang)}-#{convert_lang_code(target_lang)}"
    url = "#{BASE_URL}/#{lang_pair}/search?source=#{convert_lang_code(source_lang)}&query=#{URI.encode_www_form_component(word)}"
    
    # Make request with proper headers
    uri = URI(url)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    
    request = Net::HTTP::Get.new(uri)
    request['User-Agent'] = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36'
    request['Accept'] = 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
    
    response = http.request(request)
    return { ok: false, error: 'API error' } unless response.code == '200'
    
    parse_linguee_html(response.body, word, source_lang, target_lang)
  rescue => e
    { ok: false, error: e.message }
  end
  
  private
  
  def parse_linguee_html(html, word, source_lang, target_lang)
    translations = []
    contexts = []
    
    # Extract translations using regex (simple approach)
    # Look for translation entries
    html.scan(/<a[^>]*class="[^"]*dictLink[^"]*"[^>]*>([^<]+)<\/a>/i) do |match|
      translation = match[0].strip
      translations << translation unless translation.empty?
    end
    
    # Extract example sentences
    html.scan(/<div[^>]*class="[^"]*example[^"]*"[^>]*>(.*?)<\/div>/mi) do |match|
      example_html = match[0]
      
      # Extract source and target from example
      if example_html =~ /<span[^>]*class="[^"]*source[^"]*"[^>]*>([^<]+)<\/span>.*?<span[^>]*class="[^"]*target[^"]*"[^>]*>([^<]+)<\/span>/mi
        source_text = $1.strip
        target_text = $2.strip
        
        contexts << {
          source: source_text,
          target: target_text,
          provider_context: 'linguee_example'
        }
      end
    end
    
    {
      ok: true,
      word: word,
      source_lang: source_lang,
      target_lang: target_lang,
      translations: translations.uniq.first(10), # Limit results
      contexts: contexts.first(5),
      provider: 'linguee'
    }
  end
  
  def convert_lang_code(lang)
    codes = {
      'russian' => 'russian',
      'english' => 'english',
      'french' => 'french',
      'german' => 'german',
      'spanish' => 'spanish'
    }
    codes[lang.downcase] || lang
  end
end
```

## UNIFIED DICTIONARY SERVICE

```ruby
# app/services/dictionary_service.rb
class DictionaryService
  include Singleton
  
  PROVIDERS = [
    MymemoryService,
    LingueeService,
    WiktionaryService,
    ReversoService # Fallback when working
  ].freeze
  
  def get_translation_variants(word, source_lang, target_lang, options = {})
    cache_key = "dict:#{word}:#{source_lang}:#{target_lang}"
    
    Rails.cache.fetch(cache_key, expires_in: 24.hours) do
      get_from_providers(word, source_lang, target_lang, options)
    end
  end
  
  private
  
  def get_from_providers(word, source_lang, target_lang, options)
    results = []
    errors = []
    
    PROVIDERS.each do |provider_class|
      begin
        provider = provider_class.new
        result = provider.get_translations(word, source_lang, target_lang)
        
        if result[:ok]
          results << result
          break if options[:first_success_only]
        else
          errors << "#{provider_class}: #{result[:error]}"
        end
        
        sleep(0.5) # Delay between providers
      rescue => e
        errors << "#{provider_class}: #{e.message}"
        Rails.logger.warn "Dictionary provider #{provider_class} failed: #{e.message}"
      end
    end
    
    if results.empty?
      {
        ok: false,
        word: word,
        source_lang: source_lang,
        target_lang: target_lang,
        errors: errors
      }
    else
      merge_results(results, word, source_lang, target_lang)
    end
  end
  
  def merge_results(results, word, source_lang, target_lang)
    all_translations = []
    all_contexts = []
    providers_used = []
    
    results.each do |result|
      all_translations.concat(result[:translations] || [])
      all_contexts.concat(result[:contexts] || [])
      providers_used << result[:provider]
    end
    
    {
      ok: true,
      word: word,
      source_lang: source_lang,
      target_lang: target_lang,
      translations: all_translations.uniq,
      contexts: all_contexts,
      providers_used: providers_used,
      total_variants: all_translations.uniq.size
    }
  end
end
```

## RAILS CONTROLLER INTEGRATION

```ruby
# app/controllers/api/dictionary_controller.rb
class Api::DictionaryController < ApplicationController
  before_action :rate_limit_check
  
  def translate_variants
    word = params[:word]&.strip
    source_lang = params[:source_lang] || 'russian'
    target_lang = params[:target_lang] || 'english'
    
    return render_error('Word is required', 400) if word.blank?
    
    result = DictionaryService.instance.get_translation_variants(
      word, source_lang, target_lang,
      first_success_only: params[:fast_mode] == 'true'
    )
    
    if result[:ok]
      render json: {
        success: true,
        data: {
          word: result[:word],
          source_language: result[:source_lang],
          target_language: result[:target_lang],
          variants: result[:translations],
          contexts: result[:contexts],
          total_variants: result[:total_variants],
          providers_used: result[:providers_used]
        }
      }
    else
      render json: {
        success: false,
        error: 'translation_failed',
        message: 'Could not find translations',
        details: result[:errors]
      }, status: 503
    end
  end
  
  private
  
  def render_error(message, status)
    render json: { success: false, error: message }, status: status
  end
  
  def rate_limit_check
    key = "rate_limit:dictionary:#{request.remote_ip}"
    count = Rails.cache.increment(key, 1, expires_in: 1.hour)

    if count > 200 # 200 requests per hour per IP
      render json: { error: 'rate_limit_exceeded' }, status: 429
    end
  end
end

## TESTING THE SOLUTION

### Test Script for лук Example
```ruby
# test_dictionary.rb
require_relative 'app/services/dictionary_service'

# Test with your exact example
word = 'лук'
source = 'russian'
target = 'english'

puts "Testing dictionary for: #{word} (#{source} → #{target})"
puts "=" * 50

result = DictionaryService.instance.get_translation_variants(word, source, target)

if result[:ok]
  puts "✅ SUCCESS!"
  puts "Word: #{result[:word]}"
  puts "Variants found: #{result[:total_variants]}"
  puts "Providers used: #{result[:providers_used].join(', ')}"
  puts
  puts "TRANSLATIONS:"
  result[:translations].each_with_index do |translation, i|
    puts "  #{i+1}. #{translation}"
  end
  puts
  puts "CONTEXTS:"
  result[:contexts].first(3).each_with_index do |context, i|
    puts "  #{i+1}. #{context[:source]} → #{context[:target]}"
  end
else
  puts "❌ FAILED"
  puts "Errors: #{result[:errors]}"
end
```

## PRODUCTION DEPLOYMENT

### Database Schema
```ruby
# db/migrate/xxx_create_dictionary_cache.rb
class CreateDictionaryCache < ActiveRecord::Migration[7.0]
  def change
    create_table :dictionary_cache do |t|
      t.string :word, null: false
      t.string :source_lang, null: false
      t.string :target_lang, null: false
      t.json :translations, default: []
      t.json :contexts, default: []
      t.json :providers_used, default: []
      t.integer :total_variants, default: 0
      t.timestamps
    end

    add_index :dictionary_cache, [:word, :source_lang, :target_lang],
              unique: true, name: 'idx_dict_cache_lookup'
    add_index :dictionary_cache, :created_at
  end
end
```

### Background Job for Preloading
```ruby
# app/jobs/dictionary_preload_job.rb
class DictionaryPreloadJob < ApplicationJob
  queue_as :low_priority

  def perform(common_words_list)
    common_words_list.each do |word_data|
      word = word_data[:word]
      source = word_data[:source_lang]
      target = word_data[:target_lang]

      # Preload common words
      DictionaryService.instance.get_translation_variants(word, source, target)

      sleep(1) # Be respectful to APIs
    end
  end
end

# Usage: Preload common Russian words
common_russian_words = [
  { word: 'лук', source_lang: 'russian', target_lang: 'english' },
  { word: 'замок', source_lang: 'russian', target_lang: 'english' },
  { word: 'коса', source_lang: 'russian', target_lang: 'english' },
  # ... more ambiguous words
]

DictionaryPreloadJob.perform_later(common_russian_words)
```

### API Usage Examples
```bash
# Get translation variants for лук
curl -X GET "http://localhost:3000/api/dictionary/translate_variants" \
  -G \
  -d "word=лук" \
  -d "source_lang=russian" \
  -d "target_lang=english"

# Expected response:
{
  "success": true,
  "data": {
    "word": "лук",
    "source_language": "russian",
    "target_language": "english",
    "variants": ["bow", "onion", "look", "arc"],
    "contexts": [
      {
        "source": "стрелять из лука",
        "target": "shoot with a bow",
        "provider_context": "linguee_example"
      },
      {
        "source": "резать лук",
        "target": "cut onions",
        "provider_context": "mymemory_match"
      }
    ],
    "total_variants": 4,
    "providers_used": ["mymemory", "linguee"]
  }
}
```

## ADVANTAGES OF THIS SOLUTION

1. **Multiple Providers**: Not dependent on Reverso alone
2. **Free APIs**: MyMemory (10k/day), Wiktionary (unlimited), Linguee (scraping)
3. **Rich Context**: Real usage examples with translations
4. **Caching**: 24-hour cache reduces API calls
5. **Fallback Chain**: If one provider fails, others continue
6. **Rate Limiting**: Prevents abuse
7. **Background Preloading**: Common words cached in advance

## IMMEDIATE NEXT STEPS

1. **Implement MyMemory Service** (easiest, most reliable)
2. **Test with лук example**
3. **Add to Rails app**
4. **Set up caching**
5. **Add Linguee scraping** (for richer context)
6. **Implement preloading for common ambiguous words**

This solution gives you exactly what you need: **multiple translation variants with contexts** for ambiguous words like лук → bow/onion/look, without depending on the unofficial Reverso APIs.
```
