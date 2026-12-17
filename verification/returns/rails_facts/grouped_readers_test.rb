# frozen_string_literal: true

require_relative "derive"
require "tmpdir"
Dir.mktmpdir do |root|
  Dir.mkdir("#{root}/db")
  Dir.mkdir("#{root}/app")
  File.write("#{root}/db/schema.rb","")
  source = <<~'APP'
    class Entry < ApplicationRecord
      attribute :count, :integer
      def self.by_slot
        Entry.all.group_by(&:id)
      end
    end
    class Panel < ApplicationRecord
      attr_accessor :entries
      def label
        (entries || []).map { |e| "#{e.count}" }.join(",")
      end
    end
    panel.entries = Entry.by_slot[1]
  APP
  check = lambda do |code,disabled = []|
    File.write("#{root}/app/models.rb",code)
    method = ->(name,line) { {"original"=>name,"line"=>line,"sha"=>Digest::SHA256.hexdigest(code)} }
    boot = {"Entry"=>{"methods"=>{"count"=>{"attribute"=>true},"self.by_slot"=>method.call("by_slot",3)}},
            "Panel"=>{"methods"=>{"label"=>method.call("label",9),"entries"=>method.call("entries",8),
                                   "entries="=>method.call("entries=",8)}}}
    job = RailsFacts::Derive.new(root,boot,[],disabled)
    job.run
    job.rows.last[:type]
  end
  raise unless check.call(source) == "::Integer?"
  raise if check.call(source,["grouped_reader"])
  raise if check.call(source + "panel.entries = something\n")
  raise if check.call(source.sub("e.count","e = other; e.count"))
  raise if check.call(source.sub("group_by","index_by"))
end
