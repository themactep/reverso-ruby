#!/usr/bin/env ruby
# frozen_string_literal: true

# Advanced usage examples for the Reverso Ruby gem

require_relative '../lib/reverso'

# Create a client with custom configuration
client = Reverso.new(
  timeout: 60,
  headers: {
    'User-Agent' => 'ReversoExample/1.0',
    'Accept-Language' => 'en-US,en;q=0.9'
  }
)

puts '=== Reverso Ruby Gem - Advanced Usage Examples ==='
puts

# 1. Advanced Context Translation
puts '1. Advanced Context Translation'
puts '-' * 40

begin
  # Get multiple pages of examples
  result = client.get_all_context_examples('make', 'english', 'french', max_pages: 3)

  if result[:ok]
    puts "Word: #{result[:text]}"
    puts "Total examples found: #{result[:total_examples]}"
    puts "Translations: #{result[:translations].join(', ')}"
    puts
    puts 'Sample examples:'
    result[:examples].first(5).each_with_index do |example, i|
      puts "  #{i + 1}. #{example[:source]}"
      puts "     #{example[:target]}"
      puts "     Highlighted: #{example[:source_highlighted].join(', ')}" if example[:source_highlighted].any?
      puts
    end
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

# 2. Advanced Spell Check with Auto-correction
puts '2. Advanced Spell Check with Auto-correction'
puts '-' * 50

begin
  text = 'Teh studnet recieved an excelent grade on there exams.'

  # Get detailed spell check
  result = client.get_spell_check(text, 'english', {
                                    check_grammar: true,
                                    check_spelling: true,
                                    check_style: true
                                  })

  if result[:ok]
    puts "Original: #{text}"
    puts "Errors found: #{result[:corrections].length}"
    puts

    result[:corrections].each_with_index do |correction, i|
      puts "#{i + 1}. Error: '#{correction[:text]}' (#{correction[:type]})"
      puts "   Position: #{correction[:start_index]}-#{correction[:end_index]}"
      puts "   Explanation: #{correction[:explanation]}"
      puts "   Suggestions: #{correction[:suggestions].map { |s| s[:text] }.join(', ')}"
      puts
    end
  end

  # Apply corrections automatically
  corrected = client.apply_corrections(text, 'english')
  if corrected[:ok]
    puts "Auto-corrected: #{corrected[:corrected_text]}"
    puts "Corrections applied: #{corrected[:total_corrections]}"
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '3. Advanced Synonyms with Similarity Scoring'
puts '-' * 50

begin
  # Get synonyms with similarity scoring
  result = client.search_similar_words('excellent', 'english')

  if result[:ok]
    puts "Word: #{result[:search_term]}"
    puts 'Synonyms with similarity scores:'

    result[:synonyms].first(10).each do |synonym|
      score = (synonym[:similarity_score] * 100).round(1)
      puts "  #{synonym[:synonym]} (#{score}% similar)"
    end
  end

  puts

  # Get synonyms grouped by part of speech
  pos_result = client.get_synonyms_by_pos('run', 'english')
  if pos_result[:ok]
    puts "Synonyms for 'run' by part of speech:"
    pos_result[:synonyms_by_pos].each do |pos, synonyms|
      puts "  #{pos.upcase}: #{synonyms.first(5).map { |s| s[:synonym] }.join(', ')}"
    end
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '4. Advanced Verb Conjugation Analysis'
puts '-' * 40

begin
  # Analyze verb conjugation patterns
  result = client.get_conjugation_info('hablar', 'spanish')

  if result[:ok]
    puts "Verb: #{result[:infinitive]}"
    info = result[:conjugation_info]
    puts "Type: #{info[:verb_type]}"
    puts "Regular: #{!info[:irregular]}"
    puts "Stem: #{info[:stem]}"
    puts "Common endings: #{info[:endings].first(5).join(', ')}"
    puts

    # Show conjugation by person
    by_person = client.get_conjugation_by_person('hablar', 'spanish')
    if by_person[:ok] && by_person[:by_person]['yo']
      present_tense = by_person[:by_person]['yo'].keys.find { |t| t.match?(/present/i) }
      if present_tense
        puts "#{present_tense} tense conjugation:"
        %w[yo tú él/ella nosotros vosotros ellos/ellas].each do |person|
          value = by_person[:by_person].dig(person, present_tense)
          puts "  #{person}: #{value}" if value
        end
      end
    end
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '5. Text Analysis and Statistics'
puts '-' * 35

begin
  text = 'The quick brown fox jumps over the lazy dog. This pangram contains every letter of the alphabet.'

  stats = client.get_text_stats(text, 'english')

  if stats[:ok]
    s = stats[:stats]
    puts "Text: #{text}"
    puts
    puts 'Statistics:'
    puts "  Length: #{s[:text_length]} characters"
    puts "  Words: #{s[:word_count]}"
    puts "  Sentences: #{s[:sentence_count]}"
    puts "  Average word length: #{s[:average_word_length].round(1)} characters"
    puts "  Average sentence length: #{s[:average_sentence_length].round(1)} words"
    puts "  Longest sentence: #{s[:longest_sentence]} words"
    puts "  Error rate: #{s[:error_rate]}%"

    if stats[:corrections_summary][:total].to_i > 0
      puts
      puts 'Error summary:'
      stats[:corrections_summary][:by_type].each do |type, count|
        puts "  #{type.capitalize}: #{count}"
      end
    end
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '6. Error Handling Demonstration'
puts '-' * 35

# Demonstrate different error types
error_examples = [
  -> { client.get_context('test', 'klingon', 'english') }, # UnsupportedLanguageError
  -> { client.get_context('', '', '') } # InvalidParameterError
]

error_examples.each_with_index do |example, i|
  puts "Example #{i + 1}:"
  example.call
  puts '  No error occurred'
rescue Reverso::UnsupportedLanguageError => e
  puts "  UnsupportedLanguageError: #{e.message}"
rescue Reverso::InvalidParameterError => e
  puts "  InvalidParameterError: #{e.message}"
rescue Reverso::NetworkError => e
  puts "  NetworkError: #{e.message}"
rescue Reverso::APIError => e
  puts "  APIError (#{e.status_code}): #{e.message}"
rescue Reverso::Error => e
  puts "  General Reverso Error: #{e.message}"
end

puts
puts '7. Language Detection Patterns'
puts '-' * 35

# Detection is script-based; Latin text always maps to English.
detection_examples = {
  'Hello world' => 'english',
  'Привет мир' => 'russian',
  '你好世界' => 'chinese',
  'こんにちは' => 'japanese',
  '안녕하세요' => 'korean',
  'مرحبا بالعالم' => 'arabic',
  'שלום עולם' => 'hebrew',
  'γεια σας' => 'greek',
  'สวัสดี' => 'thai'
}

puts 'Language detection examples:'
detection_examples.each do |text, expected|
  result = client.get_translation_with_detection(text, 'english')
  detected = result[:detected_language] || 'unknown'
  status = detected == expected ? '✓' : '✗'
  puts "  #{status} #{text} → #{detected} (expected: #{expected})"
rescue Reverso::Error => e
  puts "  ✗ #{text} → error: #{e.message}"
end

puts
puts '=== Advanced examples completed ==='
