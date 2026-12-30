# frozen_string_literal: true

require_relative 'lib/reverso/version'

Gem::Specification.new do |spec|
  spec.name = 'reverso-ruby'
  spec.version = Reverso::VERSION
  spec.authors = ['Paul Philippov']
  spec.email = ['paul@themactep.com']

  spec.summary = 'Ruby client for Reverso.net API'
  spec.description = 'A Ruby gem for accessing Reverso.net translation, context, spell check, synonyms, and conjugation services'
  spec.homepage = 'https://github.com/themactep/reverso-ruby'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 2.7.0'

  spec.metadata['allowed_push_host'] = 'https://rubygems.org'
  spec.metadata['rubygems_mfa_required'] = 'true'
  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['source_code_uri'] = spec.homepage
  spec.metadata['changelog_uri'] = "#{spec.homepage}/blob/main/CHANGELOG.md"

  # Specify which files should be added to the gem when it is released.
  spec.files = Dir.chdir(__dir__) do
    `git ls-files -z`.split("\x0").reject do |f|
      (File.expand_path(f) == __FILE__) ||
        f.start_with?(*%w[bin/ test/ spec/ features/ .git .github appveyor Gemfile])
    end
  end
  spec.bindir = 'exe'
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ['lib']

  # Runtime dependencies
  spec.add_dependency 'json', '~> 2.0'
  spec.add_dependency 'net-http', '~> 0.3'

  # Development dependencies
  spec.add_development_dependency 'rspec', '~> 3.0'
  spec.add_development_dependency 'rubocop', '~> 1.0'
  spec.add_development_dependency 'vcr', '~> 6.4'
  spec.add_development_dependency 'webmock', '~> 3.0'
  spec.add_development_dependency 'yard', '~> 0.9'
end
