# frozen_string_literal: true
require "test_helper"
require_relative "normal_selector"
Sigfactory::PlainShadows.prepend(NormalSelector)
load File.join(__dir__,"fresh_names_file.rb")
