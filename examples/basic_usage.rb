#!/usr/bin/env ruby
# frozen_string_literal: true

# Basic usage examples for the Reverso Ruby gem

require_relative '../lib/reverso'

# Create a client
client = Reverso.new

puts '=== Reverso Ruby Gem - Basic Usage Examples ==='
puts

# 1. Context Translation
puts '1. Context Translation'
puts '-' * 30

begin
  result = client.get_context('Hello world', 'english', 'french')

  if result[:ok]
    puts "Text: #{result[:text]}"
    puts "Translations: #{result[:translations].join(', ')}"
    puts 'Examples:'
    result[:examples].first(3).each_with_index do |example, i|
      puts "  #{i + 1}. #{example[:source]} → #{example[:target]}"
    end
  else
    puts "Error: #{result[:error]}"
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '2. Text Translation'
puts '-' * 30

begin
  result = client.get_translation('How are you?', 'english', 'spanish')

  if result[:ok]
    puts "Original: #{result[:text]}"
    puts "Translation: #{result[:translations].first}"
    puts "Detected language: #{result[:detected_language]}"
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '3. Spell Check'
puts '-' * 30

begin
  text = 'Teh quick brown fox jumps over teh lazy dog'
  result = client.get_spell_check(text, 'english')

  if result[:ok]
    puts "Original text: #{result[:text]}"
    puts "Corrections found: #{result[:corrections].length}"

    result[:corrections].each do |correction|
      puts "  • '#{correction[:text]}' → '#{correction[:suggestions].first[:text]}' (#{correction[:type]})"
    end

    puts 'Statistics:'
    puts "  - Words: #{result[:stats][:word_count]}"
    puts "  - Sentences: #{result[:stats][:sentence_count]}"
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '4. Synonyms'
puts '-' * 30

begin
  result = client.get_synonyms('beautiful', 'english')

  if result[:ok]
    puts "Word: #{result[:text]}"
    puts "Synonyms found: #{result[:total_synonyms]}"
    puts "Synonyms: #{result[:synonyms].first(5).map { |s| s[:synonym] }.join(', ')}"
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '5. Verb Conjugation'
puts '-' * 30

begin
  result = client.get_conjugation('go', 'english')

  if result[:ok]
    puts "Verb: #{result[:infinitive]}"
    puts 'Conjugations:'

    result[:verb_forms].first(3).each do |form|
      puts "  #{form[:conjugation]}: #{form[:verbs].join(', ')}"
    end
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '6. Language Detection'
puts '-' * 30

test_texts = [
  'Hello world',
  'Bonjour le monde',
  'Hola mundo',
  'Привет мир',
  '你好世界',
  'こんにちは世界'
]

test_texts.each do |text|
  result = client.get_translation_with_detection(text, 'english')
  detected = result[:detected_language] || 'unknown'
  puts "#{text} → detected: #{detected}"
rescue Reverso::Error => e
  puts "#{text} → error: #{e.message}"
end

puts
puts '7. Batch Translation'
puts '-' * 30

begin
  texts = ['Hello', 'Goodbye', 'Thank you', 'Please', 'Sorry']
  result = client.get_batch_translation(texts, 'english', 'french')

  if result[:ok]
    puts "Batch size: #{result[:batch_size]}"
    puts "Successful: #{result[:successful]}"
    puts "Failed: #{result[:failed]}"
    puts
    puts 'Results:'

    result[:results].each do |item|
      if item[:ok]
        translation = item[:translations].first
        puts "  #{item[:original_text]} → #{translation}"
      else
        puts "  #{item[:original_text]} → ERROR: #{item[:error]}"
      end
    end
  end
rescue Reverso::Error => e
  puts "Error: #{e.message}"
end

puts
puts '=== Examples completed ==='
