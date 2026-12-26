# frozen_string_literal: true

require "blood_ruby/active_support"
BloodRuby::ActiveSupport.install!
abort "adapter did not take effect" unless
  ActiveSupport::Inflector.method(:underscore).owner == BloodRuby::ActiveSupport::FastMethods
