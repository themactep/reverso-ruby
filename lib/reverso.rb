# frozen_string_literal: true

require_relative 'reverso/version'
require_relative 'reverso/client'
require_relative 'reverso/errors'

module Reverso
  class Error < StandardError; end

  # Convenience method to create a new client
  def self.new(**options)
    Client.new(**options)
  end
end
