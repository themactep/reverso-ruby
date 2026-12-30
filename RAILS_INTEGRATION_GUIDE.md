# Reverso Ruby Gem - Rails Integration Guide for AI Agents

## CRITICAL IMPLEMENTATION NOTES

### API Status (MUST READ FIRST)
- **WORKING**: Context Translation, Basic Translation, Spell Check, Language Detection, Batch Translation
- **SYNONYMS**: Reverso JSON endpoint returns 404 live; falls back to HTML scraping with part-of-speech grouping, then Datamuse (English) if Reverso is unavailable
- **CONJUGATION**: Reverso JSON endpoint returns 404 live; falls back to localized Reverso conjugation HTML pages
- **BOT DETECTION**: Cloudflare may challenge Net::HTTP with `403` + `cf-mitigated: challenge`; the gem retries through `curl` when available on `PATH`
- **PRODUCTION STRATEGY**: Install `curl` on hosts where possible, add caching and rate limiting, and handle `Reverso::APIError` 403/404 gracefully

## RAILS INTEGRATION ARCHITECTURE

### 1. Gemfile Configuration
```ruby
# Add to Gemfile
gem 'reverso-ruby', path: 'path/to/local/gem' # or gem 'reverso-ruby' when published
gem 'redis' # for caching and rate limiting
gem 'sidekiq' # for background jobs
```

### 2. Configuration Structure
```ruby
# config/initializers/reverso.rb
Rails.application.configure do
  config.reverso = ActiveSupport::OrderedOptions.new
  config.reverso.timeout = 30
  config.reverso.cache_ttl = 1.hour
  config.reverso.rate_limit_delay = 2.seconds
  config.reverso.max_retries = 3
  config.reverso.fallback_enabled = true
end
```

### 3. Service Layer Implementation
```ruby
# app/services/reverso_service.rb
class ReversoService
  include Singleton
  
  def initialize
    @client = Reverso.new(timeout: Rails.configuration.reverso.timeout)
    @cache = Rails.cache
    @rate_limiter = RateLimiter.new
  end
  
  # Spell Check API
  def spell_check(text, language = 'english', options = {})
    cache_key = "reverso:spell:#{Digest::MD5.hexdigest("#{text}:#{language}")}"
    
    @cache.fetch(cache_key, expires_in: Rails.configuration.reverso.cache_ttl) do
      with_rate_limiting do
        @client.get_spell_check(text, language, options)
      end
    end
  rescue => e
    handle_error(e, 'spell_check', { text: text, language: language })
  end
  
  # Context Translation API (uses the gem's Cloudflare curl fallback when needed)
  def context_translation(text, source, target, options = {})
    cache_key = "reverso:context:#{Digest::MD5.hexdigest("#{text}:#{source}:#{target}")}"
    
    @cache.fetch(cache_key, expires_in: Rails.configuration.reverso.cache_ttl) do
      with_rate_limiting do
        @client.get_context(text, source, target, options)
      end
    end
  rescue => e
    handle_error(e, 'context_translation', { text: text, source: source, target: target })
  end
  
  private
  
  def with_rate_limiting
    @rate_limiter.throttle('reverso_api') do
      sleep(Rails.configuration.reverso.rate_limit_delay)
      yield
    end
  end
  
  def handle_error(error, method, params)
    Rails.logger.error "Reverso API Error in #{method}: #{error.message}"
    Rails.logger.error "Params: #{params.inspect}"
    
    case error
    when Reverso::APIError
      if error.status_code == 403
        # Bot detection triggered - implement exponential backoff
        raise ReversoBlockedError.new("Reverso blocked request - implement delay/fallback")
      end
    end
    
    raise error
  end
end
```

### 4. Background Job Implementation
```ruby
# app/jobs/reverso_spell_check_job.rb
class ReversoSpellCheckJob < ApplicationJob
  queue_as :default
  retry_on Reverso::NetworkError, wait: :exponentially_longer
  discard_on ReversoBlockedError
  
  def perform(text, language, callback_id)
    result = ReversoService.instance.spell_check(text, language)
    
    # Store result or trigger callback
    SpellCheckResult.create!(
      callback_id: callback_id,
      original_text: text,
      language: language,
      corrections: result[:corrections],
      stats: result[:stats]
    )
  end
end
```

### 5. Controller Integration
```ruby
# app/controllers/api/reverso_controller.rb
class Api::ReversoController < ApplicationController
  before_action :rate_limit_check
  
  def spell_check
    result = ReversoService.instance.spell_check(
      params[:text], 
      params[:language] || 'english',
      spell_check_options
    )
    
    render json: {
      success: true,
      data: result,
      cached: Rails.cache.exist?(cache_key_for_request)
    }
  rescue ReversoBlockedError => e
    render json: {
      success: false,
      error: 'service_temporarily_unavailable',
      message: 'Translation service is temporarily blocked. Please try again later.',
      retry_after: 300
    }, status: 503
  rescue => e
    render json: {
      success: false,
      error: 'api_error',
      message: e.message
    }, status: 500
  end
  
  private
  
  def spell_check_options
    params.permit(:auto_replace, :check_grammar, :check_spelling, :check_style).to_h.symbolize_keys
  end
  
  def rate_limit_check
    # Implement per-user rate limiting
    key = "rate_limit:reverso:#{request.remote_ip}"
    count = Rails.cache.increment(key, 1, expires_in: 1.hour)
    
    if count > 100 # 100 requests per hour per IP
      render json: { error: 'rate_limit_exceeded' }, status: 429
    end
  end
end
```

### 6. Model Integration
```ruby
# app/models/spell_check_result.rb
class SpellCheckResult < ApplicationRecord
  validates :original_text, presence: true
  validates :language, presence: true
  
  serialize :corrections, Array
  serialize :stats, Hash
  
  scope :recent, -> { where('created_at > ?', 1.day.ago) }
  scope :by_language, ->(lang) { where(language: lang) }
  
  def correction_count
    corrections&.size || 0
  end
  
  def has_corrections?
    correction_count > 0
  end
end
```

### 7. Database Migration
```ruby
# db/migrate/xxx_create_spell_check_results.rb
class CreateSpellCheckResults < ActiveRecord::Migration[7.0]
  def change
    create_table :spell_check_results do |t|
      t.string :callback_id, null: false, index: true
      t.text :original_text, null: false
      t.string :language, null: false
      t.json :corrections, default: []
      t.json :stats, default: {}
      t.timestamps
    end
    
    add_index :spell_check_results, [:language, :created_at]
  end
end
```

### 8. Rate Limiter Implementation
```ruby
# app/services/rate_limiter.rb
class RateLimiter
  def initialize(redis = Redis.current)
    @redis = redis
  end
  
  def throttle(key, limit: 10, period: 60)
    current_count = @redis.get("rate_limit:#{key}").to_i
    
    if current_count >= limit
      raise RateLimitExceededError.new("Rate limit exceeded for #{key}")
    end
    
    @redis.multi do |multi|
      multi.incr("rate_limit:#{key}")
      multi.expire("rate_limit:#{key}", period)
    end
    
    yield
  end
end
```

## PRODUCTION DEPLOYMENT CHECKLIST

### Environment Configuration
```ruby
# config/environments/production.rb
config.reverso.timeout = 45
config.reverso.cache_ttl = 4.hours
config.reverso.rate_limit_delay = 5.seconds
config.reverso.max_retries = 5
```

### Monitoring Setup
```ruby
# config/initializers/reverso_monitoring.rb
ActiveSupport::Notifications.subscribe('reverso.api_call') do |name, start, finish, id, payload|
  duration = finish - start
  
  Rails.logger.info "Reverso API Call: #{payload[:method]} took #{duration}ms"
  
  # Send to monitoring service
  StatsD.increment('reverso.api.calls', tags: ["method:#{payload[:method]}"])
  StatsD.histogram('reverso.api.duration', duration, tags: ["method:#{payload[:method]}"])
  
  if payload[:error]
    StatsD.increment('reverso.api.errors', tags: ["method:#{payload[:method]}", "error:#{payload[:error]}"])
  end
end
```

### Error Handling Classes
```ruby
# app/errors/reverso_errors.rb
class ReversoError < StandardError; end
class ReversoBlockedError < ReversoError; end
class RateLimitExceededError < ReversoError; end
```

## TESTING STRATEGY

### RSpec Configuration
```ruby
# spec/support/reverso_helpers.rb
RSpec.configure do |config|
  config.before(:each, :reverso) do
    allow(ReversoService.instance).to receive(:spell_check).and_return(mock_spell_check_response)
  end
end

def mock_spell_check_response
  {
    ok: true,
    text: "Test text",
    corrections: [
      { id: 0, text: "teh", type: "Spelling", corrected: "the", suggestions: ["the"] }
    ],
    stats: { words: 2, sentences: 1 }
  }
end
```

### Integration Tests
```ruby
# spec/services/reverso_service_spec.rb
RSpec.describe ReversoService, :reverso do
  describe '#spell_check' do
    it 'returns cached results on subsequent calls' do
      service = described_class.instance
      
      # First call
      result1 = service.spell_check("test text", "english")
      
      # Second call should be cached
      expect(Rails.cache).to receive(:fetch).and_call_original
      result2 = service.spell_check("test text", "english")
      
      expect(result1).to eq(result2)
    end
  end
end
```

## DEPLOYMENT CONSIDERATIONS

1. **Redis Configuration**: Ensure Redis is configured for caching and rate limiting
2. **Background Jobs**: Configure Sidekiq for async processing
3. **Monitoring**: Set up error tracking and performance monitoring
4. **Rate Limiting**: Implement both API-level and user-level rate limiting
5. **Fallback Strategy**: The gem includes curl/HTML/Datamuse fallbacks; still have backup translation services ready for production
6. **Caching Strategy**: Aggressive caching due to API limitations
7. **Error Handling**: Graceful degradation when APIs are blocked
8. **External Tools**: Install `curl` on the host to enable the Cloudflare challenge fallback

## API USAGE PRIORITIES

1. **PRIMARY**: Spell Check, Context Translation, and Basic Translation
2. **WITH FALLBACKS**: Synonyms and Conjugation (gem falls back to HTML pages; English synonyms also falls back to Datamuse)
3. **MONITOR**: Watch for `403`/`404` errors and rate limits; cache aggressively

## IMPLEMENTATION SEQUENCE

1. Set up the service layer with spell check and translation
2. Add caching and rate limiting
3. Implement background jobs for async processing
4. Add monitoring and error tracking
5. Enable the gem's built-in fallbacks (install `curl`, handle Datamuse opt-in/attribution expectations)
6. Implement application-level fallback providers

## ADVANCED PATTERNS

### Circuit Breaker Pattern
```ruby
# app/services/reverso_circuit_breaker.rb
class ReversoCircuitBreaker
  FAILURE_THRESHOLD = 5
  TIMEOUT_PERIOD = 300 # 5 minutes

  def initialize
    @failure_count = 0
    @last_failure_time = nil
    @state = :closed # :closed, :open, :half_open
  end

  def call
    case @state
    when :open
      if Time.current - @last_failure_time > TIMEOUT_PERIOD
        @state = :half_open
        attempt_call { yield }
      else
        raise CircuitBreakerOpenError
      end
    when :half_open
      attempt_call { yield }
    else
      attempt_call { yield }
    end
  end

  private

  def attempt_call
    result = yield
    reset_failure_count
    result
  rescue => e
    record_failure
    raise e
  end

  def record_failure
    @failure_count += 1
    @last_failure_time = Time.current
    @state = :open if @failure_count >= FAILURE_THRESHOLD
  end

  def reset_failure_count
    @failure_count = 0
    @state = :closed
  end
end
```

### Request Queue with Exponential Backoff
```ruby
# app/services/reverso_request_queue.rb
class ReversoRequestQueue
  def initialize
    @queue = Queue.new
    @processing = false
    @backoff_delay = 1
  end

  def enqueue(request)
    @queue.push(request)
    process_queue unless @processing
  end

  private

  def process_queue
    @processing = true

    while !@queue.empty?
      request = @queue.pop

      begin
        request.call
        @backoff_delay = 1 # Reset on success
        sleep(2) # Base delay between requests
      rescue Reverso::APIError => e
        if e.status_code == 403
          @backoff_delay = [@backoff_delay * 2, 300].min # Max 5 minutes
          sleep(@backoff_delay)
          @queue.push(request) # Retry later
        else
          request.handle_error(e)
        end
      end
    end

    @processing = false
  end
end
```

### Multi-Provider Fallback
```ruby
# app/services/translation_service.rb
class TranslationService
  PROVIDERS = [
    ReversoService,
    GoogleTranslateService,
    DeepLService
  ].freeze

  def spell_check(text, language, options = {})
    PROVIDERS.each do |provider|
      begin
        return provider.instance.spell_check(text, language, options)
      rescue => e
        Rails.logger.warn "#{provider} failed: #{e.message}"
        next
      end
    end

    raise AllProvidersFailedError.new("All translation providers failed")
  end
end
```

## PERFORMANCE OPTIMIZATIONS

### Batch Processing
```ruby
# app/services/batch_reverso_service.rb
class BatchReversoService
  def batch_spell_check(texts, language = 'english')
    results = {}

    texts.each_slice(5) do |batch| # Process in small batches
      batch.each do |text|
        cache_key = "reverso:spell:#{Digest::MD5.hexdigest("#{text}:#{language}")}"

        cached_result = Rails.cache.read(cache_key)
        if cached_result
          results[text] = cached_result
        else
          # Queue for processing
          ReversoSpellCheckJob.perform_later(text, language, generate_callback_id)
        end
      end

      sleep(5) # Delay between batches
    end

    results
  end
end
```

### Database Optimization
```ruby
# Additional indexes for performance
class AddReversoIndexes < ActiveRecord::Migration[7.0]
  def change
    add_index :spell_check_results, [:original_text, :language],
              name: 'idx_spell_check_text_lang'
    add_index :spell_check_results, :created_at,
              where: "corrections != '[]'",
              name: 'idx_spell_check_with_corrections'
  end
end
```

## MONITORING AND ALERTING

### Custom Metrics
```ruby
# app/services/reverso_metrics.rb
class ReversoMetrics
  def self.track_api_call(method, duration, success)
    StatsD.increment('reverso.api.calls.total')
    StatsD.increment("reverso.api.calls.#{method}")
    StatsD.histogram('reverso.api.duration', duration)

    if success
      StatsD.increment('reverso.api.success')
    else
      StatsD.increment('reverso.api.errors')
    end
  end

  def self.track_cache_hit(method)
    StatsD.increment('reverso.cache.hits')
    StatsD.increment("reverso.cache.hits.#{method}")
  end

  def self.track_rate_limit
    StatsD.increment('reverso.rate_limit.triggered')
  end
end
```

### Health Check Endpoint
```ruby
# app/controllers/health_controller.rb
class HealthController < ApplicationController
  def reverso_status
    begin
      # Test spell check API
      result = ReversoService.instance.spell_check("test", "english")

      render json: {
        status: 'healthy',
        apis: {
          spell_check: 'operational',
          last_check: Time.current
        }
      }
    rescue ReversoBlockedError
      render json: {
        status: 'degraded',
        apis: {
          spell_check: 'blocked',
          last_check: Time.current
        }
      }, status: 503
    rescue => e
      render json: {
        status: 'unhealthy',
        error: e.message,
        last_check: Time.current
      }, status: 500
    end
  end
end
```

## SECURITY CONSIDERATIONS

### API Key Management (if available)
```ruby
# config/credentials.yml.enc
reverso:
  api_key: your_encrypted_api_key_here

# Usage in service
class ReversoService
  private

  def api_key
    Rails.application.credentials.reverso&.api_key
  end
end
```

### Request Sanitization
```ruby
# app/services/reverso_sanitizer.rb
class ReversoSanitizer
  MAX_TEXT_LENGTH = 5000
  ALLOWED_LANGUAGES = %w[english french spanish german italian].freeze

  def self.sanitize_text(text)
    return nil if text.blank?

    sanitized = text.to_s.strip
    sanitized = sanitized.truncate(MAX_TEXT_LENGTH)
    sanitized = ActionController::Base.helpers.sanitize(sanitized)

    sanitized
  end

  def self.validate_language(language)
    language = language.to_s.downcase
    return 'english' unless ALLOWED_LANGUAGES.include?(language)
    language
  end
end
```

## DEPLOYMENT SCRIPTS

### Docker Configuration
```dockerfile
# Add to Dockerfile
RUN bundle config set --local path 'vendor/bundle'
RUN bundle install --without development test

# Environment variables
ENV REVERSO_TIMEOUT=30
ENV REVERSO_CACHE_TTL=3600
ENV REVERSO_RATE_LIMIT_DELAY=2
```

### Kubernetes Health Checks
```yaml
# k8s/deployment.yaml
livenessProbe:
  httpGet:
    path: /health/reverso_status
    port: 3000
  initialDelaySeconds: 30
  periodSeconds: 60
readinessProbe:
  httpGet:
    path: /health/reverso_status
    port: 3000
  initialDelaySeconds: 5
  periodSeconds: 10
```
