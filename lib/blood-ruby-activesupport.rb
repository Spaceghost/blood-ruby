# frozen_string_literal: true

# Bundler's default require enables the runtime's recommended methods.
# For a specific selection use require: false and an initializer.
require_relative "blood_ruby/active_support"
BloodRuby::ActiveSupport.install!
