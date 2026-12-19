# frozen_string_literal: true
module OptionPhaseCase
  SOURCE = <<~APP
  class Filters
    attr_reader :bucket, :ordering
    def initialize(data)
      @bucket = %w[notes articles].include?(data[:bucket]) ? data[:bucket].to_sym : :notes
      @ordering = %w[age votes].include?(data[:sort]) ? data[:sort].to_sym : :votes
    end
    def self.section
      Filters.new({bucket: "articles"}).bucket
    end
    def self.priority
      Filters.new({sort: "age"}).ordering
    end
  end
APP
end
